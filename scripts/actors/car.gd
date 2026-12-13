class_name Car
extends CharacterBody2D
## A motor seen from above, with arcade top-down handling. Driven by Mick, by
## traffic AI along the real roads (on the LEFT), by the polis, or by a
## mission getaway driver. Runs folk over, crashes, wrecks, sinks in the Clyde.

const TYPES := {
	"hatchback": {"size": Vector2(3.9, 1.75), "top": 36.0, "accel": 17.0, "turn": 3.3, "hp": 90.0, "colors": [Color(0.6, 0.1, 0.1), Color(0.15, 0.3, 0.55), Color(0.75, 0.75, 0.78), Color(0.2, 0.2, 0.22), Color(0.42, 0.5, 0.36)]},
	"saloon": {"size": Vector2(4.6, 1.85), "top": 42.0, "accel": 19.0, "turn": 3.0, "hp": 110.0, "colors": [Color(0.1, 0.1, 0.12), Color(0.55, 0.55, 0.6), Color(0.3, 0.05, 0.08), Color(0.9, 0.9, 0.92)]},
	"sports": {"size": Vector2(4.3, 1.8), "top": 54.0, "accel": 27.0, "turn": 3.5, "hp": 80.0, "colors": [Color(0.95, 0.75, 0.05), Color(0.85, 0.1, 0.1), Color(0.1, 0.6, 0.85)]},
	"cab": {"size": Vector2(4.5, 1.9), "top": 36.0, "accel": 15.0, "turn": 3.1, "hp": 130.0, "colors": [Color(0.06, 0.06, 0.07)]},
	"van": {"size": Vector2(5.2, 2.05), "top": 31.0, "accel": 12.0, "turn": 2.6, "hp": 140.0, "colors": [Color(0.92, 0.92, 0.92), Color(0.85, 0.85, 0.4), Color(0.25, 0.3, 0.45)]},
	"icecream": {"size": Vector2(5.0, 2.05), "top": 26.0, "accel": 10.0, "turn": 2.6, "hp": 120.0, "colors": [Color(0.97, 0.95, 0.9)]},
	"bus": {"size": Vector2(11.0, 2.55), "top": 24.0, "accel": 7.0, "turn": 1.5, "hp": 260.0, "colors": [Color(0.5, 0.2, 0.6)]},
	"police": {"size": Vector2(4.6, 1.85), "top": 46.0, "accel": 21.0, "turn": 3.2, "hp": 140.0, "colors": [Color(0.95, 0.95, 0.97)]},
}

var kind := "hatchback"
var paint := Color.RED
var size := Vector2(4, 1.8)
var top := 26.0
var accel := 9.0
var speed := 0.0                # along the nose (m/s, negative = reverse)
var health := 100.0
var max_hp := 100.0
var turn := 3.0
var wrecked := false
var burning := 0.0              # >0: on fire, counting doon to the bang
var exploded := false
var blamed := false             # Mick's to blame for whatever happens to it
var in_water := false
var siren := false
var ai := ""                    # "", "parked", "traffic", "chase", "police", "taxi"
var player_inside := false
var driver_look := {}
var horn_t := 0.0
var rock_t := 0.0               # >0: the motor's rockin' (dinnae come knockin')
# Inputs (from Mick or the AI): -1..1
var throttle := 0.0
var steer := 0.0
var handbrake := false
# AI state
var route := PackedVector2Array()
var route_i := 0
var cruise := 11.0
var dest := Vector2.INF
var arrived := false
var _edge := -1
var _dir := 1
var _s := 0.0
var _stuck := 0.0
var _sink := 0.0
var _replan := 0.0
var _driver_checked := false
var _rng := RandomNumberGenerator.new()
var dents: Array = []           # [local point, size] where it's been hit
var _rear := PackedVector2Array([Vector2.INF, Vector2.INF])
var _puff_t := 0.0


func setup(kind_: String, col = null) -> void:
	kind = kind_ if TYPES.has(kind_) else "hatchback"
	var d: Dictionary = TYPES[kind]
	size = d.size
	top = d.top
	accel = d.accel
	turn = d.turn
	max_hp = d.hp
	health = max_hp
	var cl: Array = d.colors
	paint = col if col is Color else cl[randi() % cl.size()]
	siren = false


func _ready() -> void:
	add_to_group("cars")
	_rng.randomize()
	collision_layer = 2
	collision_mask = 1 | 2
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = size * Vector2(0.95, 0.92)
	cs.shape = r
	add_child(cs)
	z_index = 1


func take_player() -> void:
	player_inside = true
	ai = ""
	route = PackedVector2Array()


func release_player() -> void:
	player_inside = false
	throttle = 0.0
	steer = 0.0
	ai = "parked"


## Throw the AI driver out (carjacking). Returns the NPC.
func eject_driver() -> NPC:
	if ai == "" or ai == "parked":
		return null
	ai = "parked"
	siren = false
	driver_look = {}
	var n := NPC.new()
	n.setup("police" if kind == "police" else "punter")
	if kind == "police":
		n.look["jacket"] = Color(0.05, 0.05, 0.1)
		n.look["hat"] = "cap"
		n.look["hat_col"] = Color(0.05, 0.05, 0.1)
	Game.main.add_actor(n, global_position + Vector2.from_angle(rotation + PI * 0.5) * 2.2)
	n.state = "flee"
	n.velocity = Vector2.from_angle(rotation + PI * 0.5) * 3.0
	Game.main.bark(n, ["Ma motor!", "Ya thievin' bastard!", "Haw! HAW!"][randi() % 3])
	return n


func _physics_process(dt: float) -> void:
	horn_t = maxf(0.0, horn_t - dt)
	if not _driver_checked:
		# ai is set just after the car's added, so look on the first frame.
		_driver_checked = true
		if ai == "traffic" or ai == "police" or ai == "chase" or ai == "taxi":
			driver_look = {"jacket": Color(0.2, 0.2, 0.25)}
	if player_inside:
		blamed = true
	if burning > 0.0 and not exploded:
		burning -= dt
		if burning <= 0.0:
			explode()
	if wrecked:
		speed = move_toward(speed, 0.0, 12.0 * dt)
		velocity = Vector2.from_angle(rotation) * speed
		move_and_slide()
		return
	if player_inside:
		_player_input()
	elif ai in ["traffic", "chase", "police"]:
		_ai_drive(dt)
	elif ai == "taxi":
		if route.is_empty():
			# Waiting at the kerb for Mick (or for the next job).
			throttle = clampf(-speed * 0.5, -1.0, 1.0)
			steer = 0.0
		else:
			_ai_drive(dt)
	else:
		throttle = 0.0
		steer = 0.0
	_drive(dt)
	_check_water(dt)


func _player_input() -> void:
	throttle = Input.get_action_strength("gas") - Input.get_action_strength("brake")
	steer = Input.get_axis("left", "right")
	handbrake = Input.is_action_pressed("handbrake")
	# Touch: point the stick where ye want to go and the motor goes there.
	var hud = Game.hud
	if hud and Game.settings.get("drive_stick", true) and hud.stick_active():
		var v: Vector2 = hud.stick_vector()
		if v.length() > 0.3:
			var ang := wrapf(v.angle() - rotation, -PI, PI)
			if absf(ang) > 2.5 and speed < 4.0 and Input.get_action_strength("gas") < 0.1:
				# Pointing behind ye from a standstill: back up.
				steer = clampf(-signf(ang) * 1.0, -1.0, 1.0)
				throttle = -0.8
			else:
				steer = clampf(ang * 2.6, -1.0, 1.0)
				if Input.get_action_strength("brake") < 0.1:
					throttle = maxf(throttle, clampf(v.length() * 1.15, 0.0, 1.0))
				if absf(ang) > 1.3 and speed > 18.0:
					handbrake = true      # yank it roond
	if Input.is_action_just_pressed("horn"):
		horn_t = 0.4 if kind != "icecream" else 1.6
		Game.main.sfx("chime" if kind == "icecream" else "horn")


func _drive(dt: float) -> void:
	var fwd := Vector2.from_angle(rotation)
	var right := fwd.orthogonal() * -1.0
	right = Vector2(-fwd.y, fwd.x)
	var lateral := velocity.dot(right)
	speed = velocity.dot(fwd)
	_tyre_marks(dt, lateral)
	# A battered motor's down on power and pulls tae one side.
	var hurt := health < max_hp * 0.4 and not wrecked
	var topv := top * (0.72 if hurt else 1.0)
	if hurt and absf(speed) > 3.0:
		steer = clampf(steer + 0.12 * signf(sin(float(get_instance_id()))), -1.0, 1.0)
	if throttle > 0.05:
		if speed < -0.5:
			speed += throttle * 16.0 * dt        # braking out of reverse
		else:
			speed += throttle * accel * dt * (1.0 - clampf(speed / topv, 0.0, 1.0) * 0.7)
	elif throttle < -0.05:
		if speed > 0.5:
			speed += throttle * 18.0 * dt        # brakes
		else:
			speed = maxf(speed + throttle * accel * 0.6 * dt, -topv * 0.3)   # reverse
	else:
		speed = move_toward(speed, 0.0, 2.5 * dt)
	speed = clampf(speed, -topv * 0.3, topv)
	# Steering scales with speed; reversing steers the other way.
	var sf := clampf(absf(speed) / 6.0, 0.0, 1.0) * signf(speed)
	# Tighter at low speed, a wee bit lazier flat oot.
	var tr := turn * (1.0 - clampf(absf(speed) / topv, 0.0, 1.0) * 0.35)
	rotation += steer * tr * sf * dt * (1.45 if handbrake else 1.0)
	# Grip: sideways slide dies away fast, slower on the handbrake (drift).
	lateral = move_toward(lateral, 0.0, (5.0 if handbrake else 26.0) * dt)
	if handbrake:
		speed = move_toward(speed, 0.0, 9.0 * dt)
	velocity = Vector2.from_angle(rotation) * speed + Vector2(-sin(rotation), cos(rotation)) * lateral
	var before := velocity.length()
	move_and_slide()
	var after := velocity.length()
	if before - after > 6.0 and get_slide_collision_count() > 0:
		var col := get_slide_collision(0)
		var hp := col.get_position()
		var sk: Skids = Game.main.skids if Game.main else null
		if sk and global_position.distance_to(Game.main.camera.global_position) < 90.0:
			sk.sparks(hp, col.get_normal(), clampi(int(before - after), 6, 18))
		if dents.size() < 8:
			dents.append([to_local(hp), clampf((before - after) * 0.06, 0.25, 0.8)])
		_crash(before - after)
	speed = velocity.dot(Vector2.from_angle(rotation))
	_run_over()



## Rubber on the road: rear wheels leave marks when the motor's sliding,
## on the handbrake or braking hard, with a puff o' tyre smoke.
func _tyre_marks(dt: float, lateral: float) -> void:
	var sk: Skids = Game.main.skids if Game.main else null
	if sk == null or in_water:
		return
	var near := global_position.distance_to(Game.main.camera.global_position) < 90.0
	var sliding := near and absf(speed) > 4.0 and (absf(lateral) > 2.2 or (handbrake and absf(speed) > 6.0) or (throttle < -0.5 and speed > 11.0))
	var L := size.x
	var W := size.y
	for k in 2:
		var w := to_global(Vector2(-L * 0.32, (W * 0.38) * (1.0 if k == 0 else -1.0)))
		if sliding and _rear[k] != Vector2.INF:
			sk.add_mark(_rear[k], w)
		_rear[k] = w if sliding else Vector2.INF
	if sliding:
		_puff_t -= dt
		if _puff_t <= 0.0:
			_puff_t = 0.12
			sk.puff(to_global(Vector2(-L * 0.4, 0.0)), absf(lateral) > 5.0)

func _crash(impact: float, by_player := false) -> void:
	if exploded:
		return
	if by_player:
		blamed = true
	health -= impact * (1.4 if player_inside else 2.2)
	Game.main.sfx("crash")
	if health <= 0.0 and not wrecked:
		wreck()


## Knackered: it catches fire and goes up a few seconds later.
func wreck() -> void:
	wrecked = true
	health = 0.0
	if in_water:
		return
	if burning <= 0.0:
		burning = 3.5
	if player_inside:
		Game.notify.emit("It's on fire! Get OOT!", 2.5)
	elif ai == "traffic" or ai == "police":
		ai = "parked"
		siren = false
		var who := eject_driver_quiet()
		if who:
			who.state = "flee"


func eject_driver_quiet() -> NPC:
	if driver_look.is_empty():
		return null
	driver_look = {}
	var n := NPC.new()
	n.setup("police" if kind == "police" else "punter")
	Game.main.add_actor(n, global_position + Vector2.from_angle(rotation + PI * 0.5) * 2.4)
	return n


func explode() -> void:
	if exploded:
		return
	exploded = true
	wrecked = true
	burning = 0.0
	if player_inside and Game.player:
		var m = Game.player
		m.exit_car(true)
		m.take_hit(999.0, self)
	Game.main.explode(global_position, 7.0, self if blamed else null)
	if blamed and not player_inside:
		Game.award(100, global_position, "BOOM")
		if kind == "police":
			Game.award(300, global_position + Vector2(0, -2), "POLIS MOTOR!")


## Knock down anyone on foot in our way when moving.
func _run_over() -> void:
	if absf(speed) < 3.5 or exploded:
		return
	var half := size.x * 0.5 + 0.35
	var fwd := Vector2.from_angle(rotation)
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		if p.down or not p.visible:
			continue
		if p is Mick and ((p as Mick).jump_t > 0.0 or Game.high_t > 0.0):
			continue      # leapt clear, or away wi' the fairies
		var to := p.global_position - global_position
		var along := to.dot(fwd)
		var side := to.dot(Vector2(-fwd.y, fwd.x))
		if absf(along) < half and absf(side) < size.y * 0.5 + 0.35:
			var fast := absf(speed) > 13.0
			p.hit_by_car(self)
			if fast and p != Game.player:
				p.die()
				Game.main.splat(p.global_position, Vector2.from_angle(rotation))
			if player_inside and p != Game.player:
				Game.main.witness_crime(p.global_position, 1.5)
				Game.add_behaviour(-2.0)
				Game.main.ran_over(p)


func _check_water(dt: float) -> void:
	in_water = Game.map != null and Game.map.is_water(global_position)
	if in_water:
		speed *= 0.9
		velocity *= 0.9
		_sink += dt
		if _sink > 2.5 and not wrecked:
			wreck()
			if player_inside:
				Game.notify.emit("Splash! The motor's in the Clyde.", 2.5)
				Game.player.exit_car()
	else:
		_sink = 0.0


# --- AI driving ----------------------------------------------------------------------
## Follow the road network: a planned route (chase), or random turns (traffic).
func _ai_drive(dt: float) -> void:
	var target := Vector2.INF
	var want := cruise
	if ai == "police" and Game.player:
		var pp: Vector2 = Game.player.global_position
		var d := pp.distance_to(global_position)
		_replan -= get_physics_process_delta_time()
		if d < 45.0:
			target = pp
			want = 24.0 if d > 14.0 else 7.0
			if d < 5.0:
				want = 0.0
		elif _replan <= 0.0:
			_replan = 2.5
			plan_to(pp)
		if target == Vector2.INF and route.size() > 0:
			want = 22.0
	if target == Vector2.INF:
		if route.size() > 0:
			while route_i < route.size() - 1 and route[route_i].distance_to(global_position) < 7.0:
				route_i += 1
			target = route[route_i]
			if route_i >= route.size() - 1 and target.distance_to(global_position) < 9.0:
				arrived = true
				want = 0.0
		else:
			target = _lane_target()
			if _edge >= 0:
				want = minf(cruise, RoadNet.speed_of(_edge) * 0.8)
	if target == Vector2.INF:
		throttle = 0.0
		return
	var to := target - global_position
	var ang := wrapf(to.angle() - rotation, -PI, PI)
	steer = clampf(ang * 2.0, -1.0, 1.0)
	# Slow for corners, and for anything in front.
	if absf(ang) > 0.6:
		want = minf(want, 7.0)
	if _blocked_ahead():
		want = 0.0
	throttle = clampf((want - speed) * 0.4, -1.0, 1.0)
	handbrake = false
	# Unstick: reverse a bit if jammed.
	if absf(speed) < 0.5 and want > 1.0:
		_stuck += dt
		if _stuck > 2.5:
			throttle = -1.0
			steer = -steer
			if _stuck > 3.6:
				_stuck = 0.0
	else:
		_stuck = 0.0


func _lane_target() -> Vector2:
	if not RoadNet.loaded:
		return Vector2.INF
	if _edge < 0:
		var hit := RoadNet.nearest(global_position, 30.0)
		if hit.is_empty():
			return Vector2.INF
		_edge = hit[0]
		_s = hit[1]
		var t: Vector2 = RoadNet.sample(_edge, _s)[1]
		_dir = 1 if t.dot(Vector2.from_angle(rotation)) >= 0.0 else -1
	var look := 9.0 + absf(speed) * 0.5
	var p := RoadNet.lane_point(_edge, _s + _dir * look, _dir)
	if global_position.distance_to(RoadNet.lane_point(_edge, _s, _dir)) < look:
		_s += _dir * maxf(absf(speed), 2.0) * get_physics_process_delta_time()
	var ln := RoadNet.length(_edge)
	if _s > ln or _s < 0.0:
		var node := RoadNet.end_node(_edge, _dir)
		var goal := dest if dest != Vector2.INF else Vector2.INF
		var nx := RoadNet.next_edge(node, _edge, goal, _rng)
		if nx.is_empty():
			_dir = -_dir
			_s = clampf(_s, 0.0, ln)
		else:
			_edge = nx[0]
			_dir = nx[1]
			_s = 0.0 if _dir > 0 else RoadNet.length(_edge)
	return p


func _blocked_ahead() -> bool:
	if ai == "chase":
		return false     # a getaway driver doesnae queue
	var fwd := Vector2.from_angle(rotation)
	var reach := size.x * 0.5 + 3.0 + maxf(speed, 0.0) * 0.6
	for c in get_tree().get_nodes_in_group("cars"):
		if c == self:
			continue
		var to: Vector2 = (c as Node2D).global_position - global_position
		var a := to.dot(fwd)
		if a > 0.0 and a < reach and absf(to.dot(Vector2(-fwd.y, fwd.x))) < 1.6:
			return true
	if ai != "police" and Game.player and not Game.player.car and not Game.player.riding:
		var tp: Vector2 = Game.player.global_position - global_position
		var a2 := tp.dot(fwd)
		if a2 > 0.0 and a2 < reach and absf(tp.dot(Vector2(-fwd.y, fwd.x))) < 1.4:
			return true
	return false


func plan_to(p: Vector2) -> void:
	dest = p
	route = Route.plan(global_position, p)
	route_i = 0
	arrived = false


# --- Drawing -----------------------------------------------------------------------
func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var rock := Vector2.ZERO
	if rock_t > 0.0:
		rock_t = maxf(0.0, rock_t - get_process_delta_time())
		rock = Vector2(sin(Time.get_ticks_msec() * 0.03) * 0.25, cos(Time.get_ticks_msec() * 0.041) * 0.15)
	var L := size.x
	var W := size.y
	var body := paint
	if exploded:
		body = Color(0.13, 0.12, 0.11)
	elif wrecked:
		body = paint.darkened(0.6)
	# Shadow, thrown away fae the sun whichever way the motor points; softer edge.
	draw_set_transform(Vector2(0.45, 0.6).rotated(-rotation), 0.0, Vector2.ONE)
	draw_rect(Rect2(-L * 0.5 - 0.1, -W * 0.5 - 0.1, L + 0.2, W + 0.2), Color(0, 0, 0, 0.12))
	draw_rect(Rect2(-L * 0.5 + 0.1, -W * 0.5 + 0.05, L - 0.2, W - 0.1), Color(0, 0, 0, 0.25))
	draw_set_transform(rock, 0.0, Vector2.ONE)
	# Dark outline so the motor reads against any ground.
	draw_rect(Rect2(-L * 0.5 + 0.1, -W * 0.5 - 0.06, L - 0.2, W + 0.12), Color(0.02, 0.02, 0.03, 0.85))
	draw_rect(Rect2(-L * 0.5 - 0.06, -W * 0.5 + 0.15, L + 0.12, W - 0.3), Color(0.02, 0.02, 0.03, 0.85))
	# Wheels poke out a touch.
	for wx in [L * 0.32, -L * 0.32]:
		for wy in [-W * 0.5, W * 0.5 - 0.22]:
			draw_rect(Rect2(wx - 0.35, wy, 0.7, 0.22), Color(0.05, 0.05, 0.05))
	# Body with rounded-ish corners.
	draw_rect(Rect2(-L * 0.5 + 0.2, -W * 0.5, L - 0.4, W), body)
	draw_rect(Rect2(-L * 0.5, -W * 0.5 + 0.2, L, W - 0.4), body)
	# Shading: darker flanks, a bright crease down the middle, lit fae the sun's side.
	var sun_side := Vector2(-0.55, -0.75).rotated(-rotation).y      # >0: the +y flank faces the sun
	draw_rect(Rect2(-L * 0.5 + 0.25, -W * 0.5, L - 0.5, 0.16), body.darkened(0.25 if sun_side > 0.0 else 0.1))
	draw_rect(Rect2(-L * 0.5 + 0.25, W * 0.5 - 0.16, L - 0.5, 0.16), body.darkened(0.1 if sun_side > 0.0 else 0.25))
	draw_rect(Rect2(-L * 0.42, -0.06, L * 0.84, 0.12), body.lightened(0.12))
	if kind == "bus":
		draw_rect(Rect2(-L * 0.5 + 0.4, -W * 0.5 + 0.25, L - 0.8, W - 0.5), body.lightened(0.12))
		for k in 6:
			draw_rect(Rect2(-L * 0.5 + 1.0 + k * 1.6, -W * 0.5 + 0.15, 1.2, 0.18), Color(0.15, 0.2, 0.25))
			draw_rect(Rect2(-L * 0.5 + 1.0 + k * 1.6, W * 0.5 - 0.33, 1.2, 0.18), Color(0.15, 0.2, 0.25))
		draw_rect(Rect2(L * 0.5 - 0.5, -W * 0.5 + 0.25, 0.35, W - 0.5), Color(0.15, 0.2, 0.25))
	elif kind == "icecream":
		draw_rect(Rect2(L * 0.5 - 1.5, -W * 0.5 + 0.15, 0.5, W - 0.3), Color(0.15, 0.2, 0.25))
		draw_rect(Rect2(-L * 0.5 + 0.2, -W * 0.5, L - 1.8, 0.3), Color(0.95, 0.45, 0.65))
		draw_rect(Rect2(-L * 0.5 + 0.2, W * 0.5 - 0.3, L - 1.8, 0.3), Color(0.95, 0.45, 0.65))
		# The big cone on the roof.
		draw_colored_polygon(PackedVector2Array([Vector2(-1.4, 0), Vector2(0.2, -0.45), Vector2(0.2, 0.45)]), Color(0.85, 0.65, 0.35))
		draw_circle(Vector2(0.35, 0), 0.5, Color(1, 0.97, 0.9))
		draw_circle(Vector2(0.55, 0.1), 0.15, Color(0.8, 0.1, 0.15))
	elif kind == "van":
		draw_rect(Rect2(L * 0.5 - 1.6, -W * 0.5 + 0.15, 0.55, W - 0.3), Color(0.15, 0.2, 0.25))
		draw_rect(Rect2(-L * 0.5 + 0.3, -W * 0.5 + 0.2, L - 2.0, W - 0.4), body.darkened(0.05))
	else:
		var cab0 := -L * 0.22
		var cab1 := L * 0.2
		draw_rect(Rect2(cab1, -W * 0.5 + 0.18, 0.45, W - 0.36), Color(0.14, 0.18, 0.24))       # windscreen
		draw_rect(Rect2(cab0 - 0.35, -W * 0.5 + 0.2, 0.35, W - 0.4), Color(0.14, 0.18, 0.24))  # back window
		draw_rect(Rect2(cab0, -W * 0.5 + 0.12, cab1 - cab0, W - 0.24), body.lightened(0.1))    # roof
		draw_rect(Rect2(cab0 + 0.1, -W * 0.5 + 0.25, (cab1 - cab0) * 0.5, 0.12), body.lightened(0.3))  # roof shine
		# A glint across the windscreen.
		draw_line(Vector2(cab1 + 0.08, -W * 0.5 + 0.3), Vector2(cab1 + 0.35, -W * 0.5 + 0.75), Color(1, 1, 1, 0.35), 0.07)
		if kind == "cab":
			draw_rect(Rect2(-0.2, -0.22, 0.45, 0.44), Color(1.0, 0.75, 0.1) if ai != "" else Color(0.3, 0.25, 0.1))
		elif kind == "police":
			draw_rect(Rect2(-L * 0.5 + 0.2, -W * 0.5, L - 0.4, 0.22), Color(0.1, 0.25, 0.75))
			draw_rect(Rect2(-L * 0.5 + 0.2, W * 0.5 - 0.22, L - 0.4, 0.22), Color(0.1, 0.25, 0.75))
			var flash := int(Time.get_ticks_msec() / 200) % 2 == 0 and siren
			draw_rect(Rect2(-0.15, -0.6, 0.3, 0.55), Color(0.2, 0.4, 1.0) if flash else Color(0.1, 0.15, 0.4))
			draw_rect(Rect2(-0.15, 0.05, 0.3, 0.55), Color(1.0, 0.15, 0.15) if not flash else Color(0.4, 0.1, 0.1))
	# Dents and scrapes where it's been hit; a cracked windscreen when it's bad.
	for dn in dents:
		var dp: Vector2 = dn[0]
		var ds: float = dn[1]
		dp = Vector2(clampf(dp.x, -L * 0.5 + 0.2, L * 0.5 - 0.2), clampf(dp.y, -W * 0.5 + 0.15, W * 0.5 - 0.15))
		draw_circle(dp, ds, body.darkened(0.35))
		draw_line(dp - Vector2(ds, ds * 0.3), dp + Vector2(ds, -ds * 0.2), Color(0.75, 0.75, 0.72, 0.6), 0.06)
	if health < max_hp * 0.5 and not exploded and kind != "bus":
		var cx := L * 0.2 + 0.22
		for k2 in 4:
			var a2 := 0.6 + k2 * 1.4
			draw_line(Vector2(cx, 0.1), Vector2(cx, 0.1) + Vector2(cos(a2) * 0.25, sin(a2) * 0.55), Color(0.85, 0.9, 0.95, 0.7), 0.04)
	# Lights.
	var n := Game.night()
	draw_rect(Rect2(L * 0.5 - 0.15, -W * 0.5 + 0.2, 0.15, 0.35), Color(1, 1, 0.85))
	draw_rect(Rect2(L * 0.5 - 0.15, W * 0.5 - 0.55, 0.15, 0.35), Color(1, 1, 0.85))
	var brake := throttle < -0.1 and speed > 0.5
	var tail := Color(1, 0.1, 0.1) if brake else Color(0.6, 0.05, 0.05)
	draw_rect(Rect2(-L * 0.5, -W * 0.5 + 0.2, 0.14, 0.32), tail)
	draw_rect(Rect2(-L * 0.5, W * 0.5 - 0.52, 0.14, 0.32), tail)
	if n > 0.2 and not wrecked:
		# Two soft beams that fade out down the road, and a red glow off the back.
		var hot := Color(1, 0.95, 0.75, 0.42 * n)
		var cold := Color(1, 0.95, 0.75, 0.0)
		for sd in [-1.0, 1.0]:
			var y0: float = sd * (W * 0.5 - 0.38)
			var beam := PackedVector2Array([Vector2(L * 0.5, y0 - 0.15), Vector2(L * 0.5 + 13.0, y0 - 2.6 + sd * 0.8), Vector2(L * 0.5 + 13.0, y0 + 2.6 + sd * 0.8), Vector2(L * 0.5, y0 + 0.15)])
			draw_polygon(beam, PackedColorArray([hot, cold, cold, hot]))
		var tg := Color(1, 0.1, 0.05, (0.5 if brake else 0.25) * n)
		var tz := Color(1, 0.1, 0.05, 0.0)
		draw_polygon(PackedVector2Array([Vector2(-L * 0.5, -W * 0.45), Vector2(-L * 0.5 - 2.2, -W * 0.8), Vector2(-L * 0.5 - 2.2, W * 0.8), Vector2(-L * 0.5, W * 0.45)]), PackedColorArray([tg, tz, tz, tg]))
	# Smoke when it's hurtin', flames when it's on fire.
	var tms := Time.get_ticks_msec() * 0.001
	if (health < max_hp * 0.3 or wrecked) and not exploded:
		for k in 3:
			var ph := fmod(tms * 0.9 + k * 0.33, 1.0)
			draw_circle(Vector2(L * 0.3 - ph * 2.5, sin(tms * 3.0 + k) * 0.5), 0.5 + ph * 1.2, Color(0.25, 0.25, 0.25, 0.5 * (1.0 - ph)))
	if burning > 0.0:
		for k in 5:
			var fl := 0.6 + 0.4 * sin(tms * 17.0 + k * 1.7)
			draw_circle(Vector2(L * (0.35 - k * 0.15), sin(tms * 9.0 + k) * W * 0.25), 0.45 + fl * 0.45, Color(1.0, 0.45 + fl * 0.3, 0.05, 0.85))
		draw_circle(Vector2(L * 0.1, 0), 0.5, Color(1, 0.95, 0.6, 0.9))
	if exploded:
		draw_circle(Vector2(L * 0.1, 0.2), 0.7, Color(0.2, 0.2, 0.2, 0.5))
	if horn_t > 0.0:
		draw_arc(Vector2(L * 0.5 + 0.6, 0), 0.8, -0.8, 0.8, 8, Color(1, 1, 1, 0.6), 0.1)
