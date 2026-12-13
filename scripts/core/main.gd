class_name Main
extends Node2D
## The game: builds Glasgow round Mick, keeps the streets busy (traffic, folk,
## parked motors), runs the polis, shooting and fights, mission markers, and
## the opening of the story at the Titan crane.

const TRAFFIC_CARS := 20
const PEOPLE := 36
const PARKED := 18
const CRATES := 9
const SPAWN_MIN := 45.0
const SPAWN_MAX := 110.0
const DESPAWN := 160.0

var map: Map2D
var camera: Camera2D
var satnav: SatNav
var taxi: TaxiService
var transit: Transit
var phone: Phone
var night_life: NightLife
var _dust: Array = []          # [pos, age] running puffs
var hud: HUD
var home_pos := Vector2.ZERO
var markers: Array = []         # [mission_id, pos]
var _tick := 0.0
var _police_tick := 0.0
var _tracers: Array = []        # [from, to, life]
var _barks: Array = []          # [node, text, life]
var _night_layer: CanvasModulate
var _rain: Node2D
var _audio := {}
var _cam_zoom := 16.0
var _lost_sight := 0.0
var _decals: Array = []         # [pos, size, colour, rot] blood and scorch marks
var _booms: Array = []          # [pos, radius, life]
var _flames: Array = []         # [pos, vel, life]
var spray_shops: Array = []     # [pos, name]
var job_boxes: Array = []       # [pos, cooldown]
var _ring_t := 0.0
var _engine: AudioStreamPlayer
var _siren: AudioStreamPlayer
var _cop_foot_t := 0.0
var radio: Radio
var crushers: Array = []        # [pos]
var _crush_fx: Array = []       # [pos, rot, size, paint, life]
var _roadblock_t := 20.0
var _stag_t := 60.0
var _stags: Array = []
var _stag_hit_t := -1.0
var _page_t := 90.0
var era := ""                    # "" = the noo, "1941" = the Clydebank Blitz
var blitz: Blitz
var skids: Skids
var tins: Tins
var _sepia: CanvasLayer


func _ready() -> void:
	Game.main = self
	hud = HUD.new()
	add_child(hud)
	Game.hud = hud
	if Game.boot_report != "" or Game.play_crash != "":
		await hud.fault_screen()
	Game.step("loading screen")
	hud.show_loading(true)
	await get_tree().process_frame
	await get_tree().process_frame
	Game.step("reading the road network")
	RoadNet.load_net()
	Game.step("building the city")
	map = Map2D.new()
	map.name = "Map"
	add_child(map)
	Game.map = map
	var lm := Landmarks2D.new()
	lm.name = "Landmarks"
	add_child(lm)
	lm.setup(map)
	add_child(Birds.new())
	skids = Skids.new()
	add_child(skids)
	tins = Tins.new()
	add_child(tins)
	var smoke := Smoke.new()
	add_child(smoke)
	smoke.setup(map)
	var glow := LampGlow.new()
	add_child(glow)
	glow.setup(map)
	_night_layer = CanvasModulate.new()
	add_child(_night_layer)
	_add_vignette()
	_add_sepia()
	_overlay = Node2D.new()
	_overlay.z_index = 7
	_overlay.z_as_relative = false
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)
	_make_sounds()
	radio = Radio.new()
	add_child(radio)
	satnav = SatNav.new()
	satnav.process_mode = Node.PROCESS_MODE_ALWAYS    # plans while the map's open
	add_child(satnav)
	taxi = TaxiService.new()
	add_child(taxi)
	transit = Transit.new()
	add_child(transit)
	phone = Phone.new()
	add_child(phone)
	night_life = NightLife.new()
	add_child(night_life)
	var titan := map.landmark("titan_crane")
	map.load_around(titan + Vector2(-10, -30))
	home_pos = map.find_open_spot(map.landmark("dalmuir"), 1.0, 80.0)
	Game.step("making Mick")
	var mick := Mick.new()
	mick.name = "Mick"
	add_child(mick)
	Game.player = mick
	mick.global_position = map.find_open_spot(titan + Vector2(-14, -10), 0.6, 120.0)
	camera = Camera2D.new()
	camera.zoom = Vector2(_cam_zoom, _cam_zoom)
	camera.position_smoothing_enabled = true
	camera.position_smoothing_speed = 6.0
	add_child(camera)
	camera.global_position = mick.global_position
	camera.make_current()
	Game.step("parking Mick's motor")
	var mine := spawn_car("hatchback", map.find_open_spot(mick.global_position + Vector2(6, 2), 2.4, 40.0), 0.0, Color(0.42, 0.5, 0.36))
	mine.ai = "parked"
	_rain = Node2D.new()
	_rain.set_script(load("res://scripts/world/rain.gd"))
	add_child(_rain)
	_build_markers()
	_place_shops()
	transit.setup()
	Game.player_died.connect(_on_wasted)
	Game.player_busted.connect(_on_busted)
	Game.step("opening")
	hud.show_loading(false)
	_start.call_deferred()


func _start() -> void:
	if Game.has_save():
		Game.load_game()
	if Game.flags.get("chapter1_done", false):
		Game.player.global_position = map.find_open_spot(home_pos + Vector2(2, 2), 0.5, 20.0)
		camera.global_position = Game.player.global_position
		map.load_around(Game.player.global_position)
		hud.notify("Welcome back, Mick.\nDeepest Darkest Dalmuir", 4.0)
		Game.objective_changed.emit("Free roam. Red phone boxes: the story. Yellow: side jobs (or the Jobs app). Crates: goodies.")
	else:
		await Opening.play(self)
	_boot_ok()


func _boot_ok() -> void:
	await get_tree().create_timer(20.0).timeout
	Game.crumb("running")
	Game.playing = true


func _physics_process(dt: float) -> void:
	var p: Node2D = Game.player
	if p == null:
		return
	# Camera: closer on foot, pulls back with speed in a motor.
	var want := 15.0
	var veh: Node2D = Game.player.car if Game.player.car else Game.player.riding
	if veh and is_instance_valid(veh):
		want = lerpf(11.0, 4.8, clampf(absf(float(veh.get("speed"))) / 40.0, 0.0, 1.0))
		if veh is Ride:
			want = lerpf(8.0, 3.0, (veh as Ride).alt) if (veh as Ride).kind != "train" else lerpf(9.0, 4.5, clampf((veh as Ride).speed / 30.0, 0.0, 1.0))
	_cam_zoom = lerpf(_cam_zoom, want, clampf(dt * 1.5, 0.0, 1.0))
	camera.zoom = Vector2(_cam_zoom, _cam_zoom)
	if Game.high_t > 0.0 and veh == null:
		want = 6.5
	var lead := Vector2.ZERO
	if veh == null:
		lead = Game.player.velocity * 0.35
	if veh and is_instance_valid(veh):
		lead = (veh.get("velocity") as Vector2) * 0.75
	_shake = maxf(0.0, _shake - dt)
	_age_dust(dt)
	camera.global_position = p.global_position + lead + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * 2.0
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_populate()
		_unstick()
	_police(dt)
	_arcade(dt)
	_update_night()
	for t in _tracers:
		t[2] -= dt
	_tracers = _tracers.filter(func(t): return t[2] > 0.0)
	for b in _barks:
		b[2] -= dt
	_barks = _barks.filter(func(b): return b[2] > 0.0 and is_instance_valid(b[0]))
	for bm in _booms:
		bm[2] -= dt
	_booms = _booms.filter(func(bm): return bm[2] > 0.0)
	for fl in _flames:
		fl[0] += fl[1] * dt
		fl[2] -= dt
	_flames = _flames.filter(func(fl): return fl[2] > 0.0)
	queue_redraw()
	if _overlay:
		_overlay.queue_redraw()


## Nobody stays stuck inside a building: Mick (or his motor) is put back on the street.
func _unstick() -> void:
	var m: Mick = Game.player
	var body: Node2D = m.car if m.car else m
	if map.in_building(body.global_position):
		var spot := map.find_open_spot(body.global_position, 2.0 if m.car else 0.5, 60.0)
		body.global_position = spot
		Game.step("moved oot a building")
	for n in get_tree().get_nodes_in_group("people"):
		if n != m and map.in_building((n as Node2D).global_position):
			(n as Node2D).global_position = map.find_open_spot((n as Node2D).global_position, 0.5, 30.0)


# --- Busy streets --------------------------------------------------------------------
func _populate() -> void:
	var pp: Vector2 = Game.player.global_position
	var cars := get_tree().get_nodes_in_group("cars")
	var traffic := 0
	var parked := 0
	for c in cars:
		var car := c as Car
		var d := car.global_position.distance_to(pp)
		var keep: bool = car.player_inside or Game.mission_actor(car) != "" or (car == Game.player.car) or car.ai == "taxi"
		if d > DESPAWN and not keep:
			car.queue_free()
			continue
		if car.ai == "traffic":
			traffic += 1
		elif car.ai == "parked":
			parked += 1
	var people := 0
	for n in get_tree().get_nodes_in_group("people"):
		if n is NPC:
			var d2: float = (n as Node2D).global_position.distance_to(pp)
			if d2 > DESPAWN * 0.8 and Game.mission_actor(n) == "":
				n.queue_free()
			else:
				people += 1
	var night := Game.night()
	if era != "":
		if people < 8:
			_spawn_1941_person(pp)
		return
	if traffic < TRAFFIC_CARS:
		_spawn_traffic(pp)
	if people < int(PEOPLE * (1.0 - night * 0.6)):
		_spawn_person(pp)
	if parked < PARKED:
		_spawn_parked(pp)
	var crates := 0
	for k in get_tree().get_nodes_in_group("crates"):
		if (k as Node2D).global_position.distance_to(pp) > 230.0:
			k.queue_free()
		else:
			crates += 1
	if crates < CRATES:
		_spawn_crate(pp)


func _ring_point(pp: Vector2) -> Vector2:
	var a := Game.rng.randf() * TAU
	return pp + Vector2(cos(a), sin(a)) * Game.rng.randf_range(SPAWN_MIN, SPAWN_MAX)


func _spawn_traffic(pp: Vector2) -> void:
	var hit := RoadNet.nearest(_ring_point(pp), 40.0)
	if hit.is_empty():
		return
	var e: int = hit[0]
	if RoadNet.e_cls[e] > 6:
		return
	var dir := 1 if Game.rng.randf() < 0.5 else -1
	var at := RoadNet.lane_point(e, hit[1], dir)
	if at.distance_to(pp) < SPAWN_MIN * 0.8 or _car_near(at, 7.0):
		return
	var t: Vector2 = RoadNet.sample(e, hit[1])[1] * dir
	var kinds := ["hatchback", "hatchback", "hatchback", "saloon", "saloon", "cab", "van", "bus", "sports", "hatchback", "saloon", "icecream"]
	var c := spawn_car(kinds[Game.rng.randi() % kinds.size()], at, t.angle())
	c.ai = "traffic"
	c.cruise = Game.rng.randf_range(9.0, 13.0)
	c.velocity = t * 6.0


func _spawn_parked(pp: Vector2) -> void:
	var at := _ring_point(pp)
	var t: Map2D.TileNode = map.tiles.get(Map2D.key_of(at))
	if t == null:
		return
	var pk: Array = t.data.get("parking", [])
	if pk.size() < 3:
		return
	var i := (Game.rng.randi() % (pk.size() / 3)) * 3
	var p := t.position + Vector2(pk[i], pk[i + 1]) * 0.1
	if p.distance_to(pp) < SPAWN_MIN * 0.7 or _car_near(p, 4.0):
		return
	var c := spawn_car(["hatchback", "hatchback", "saloon", "van", "sports", "saloon"][Game.rng.randi() % 6], p, deg_to_rad(float(pk[i + 2])))
	c.ai = "parked"


func _spawn_1941_person(pp: Vector2) -> void:
	var hit := RoadNet.nearest(_ring_point(pp), 40.0, false)
	if hit.is_empty():
		return
	var at := RoadNet.pavement_point(hit[0], hit[1], 1 if Game.rng.randf() < 0.5 else -1)
	if map.is_water(at) or map.in_building(at):
		return
	var n := NPC.new()
	var woman := Game.rng.randf() < 0.5
	n.setup("granny" if woman and Game.rng.randf() < 0.4 else "worker")
	var browns := [Color(0.3, 0.24, 0.18), Color(0.22, 0.22, 0.24), Color(0.35, 0.3, 0.22), Color(0.18, 0.2, 0.26)]
	n.look["jacket"] = browns[Game.rng.randi() % browns.size()]
	n.look["trousers"] = Color(0.16, 0.15, 0.14)
	if not woman:
		n.look["hat"] = "cap"
		n.look["hat_col"] = Color(0.2, 0.18, 0.15)
	add_actor(n, at)
	n.state = "walk"


func _spawn_person(pp: Vector2) -> void:
	var hit := RoadNet.nearest(_ring_point(pp), 40.0, false)
	if hit.is_empty():
		return
	var side := 1 if Game.rng.randf() < 0.5 else -1
	var at := RoadNet.pavement_point(hit[0], hit[1], side)
	if map.is_water(at):
		return
	var kinds := ["punter", "punter", "punter", "ned", "goth", "worker", "granny", "student"]
	if Game.night() > 0.5:
		kinds = ["punter", "ned", "ned", "goth", "goth", "student"]
	var kind: String = kinds[Game.rng.randi() % kinds.size()]
	var roll := Game.rng.randf()
	if roll < (0.07 if Game.night() > 0.5 else 0.035):
		kind = "dealer"
	elif Game.night() > 0.5 and roll < 0.2 and map.district_at(at) in NightLife.RED_LIGHT:
		kind = "lady"
	var n := NPC.new()
	n.setup(kind)
	add_actor(n, at)
	if kind == "lady" or kind == "dealer":
		n.state = "stand"


func _spawn_crate(pp: Vector2) -> void:
	var a := Game.rng.randf() * TAU
	var hit := RoadNet.nearest(pp + Vector2(cos(a), sin(a)) * Game.rng.randf_range(35.0, 170.0), 40.0, false)
	if hit.is_empty():
		return
	var at := RoadNet.pavement_point(hit[0], hit[1], 1 if Game.rng.randf() < 0.5 else -1)
	if map.is_water(at) or map.in_building(at) or at.distance_to(pp) < 25.0:
		return
	var k := Crate.new()
	k.kind = Crate.roll(Game.rng)
	add_child(k)
	k.global_position = at


func _car_near(p: Vector2, r: float) -> bool:
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Node2D).global_position.distance_to(p) < r:
			return true
	return false


func spawn_car(kind: String, at: Vector2, yaw: float, col = null) -> Car:
	var c := Car.new()
	c.setup(kind, col)
	c.global_position = at
	c.rotation = yaw
	add_child(c)
	return c


func add_actor(n: Node2D, at: Vector2) -> void:
	add_child(n)
	n.global_position = at


# --- Crime and the polis -------------------------------------------------------------
## A crime at p: if a cop's about, or a passer-by phones it in, the heat rises.
func witness_crime(p: Vector2, amount: float) -> void:
	var seen := false
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Car).kind == "police" and (c as Node2D).global_position.distance_to(p) < 60.0:
			seen = true
	if not seen:
		for n in get_tree().get_nodes_in_group("people"):
			if n is NPC and (n as Node2D).global_position.distance_to(p) < 25.0 and not (n as NPC).down:
				seen = true
				break
	if seen:
		Game.add_heat(amount)
	for n in get_tree().get_nodes_in_group("people"):
		if n is NPC and (n as Node2D).global_position.distance_to(p) < 18.0:
			(n as NPC).scare()


func ran_over(_p: Node) -> void:
	pass


func _police(dt: float) -> void:
	var lvl := Game.wanted_level
	var pp: Vector2 = Game.player.global_position
	var cops: Array = []
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Car).kind == "police" and (c as Car).ai == "police":
			cops.append(c)
	_police_tick -= dt
	if lvl > 0 and _police_tick <= 0.0:
		_police_tick = 3.0
		if cops.size() < mini(lvl + 1, 5):
			var ra := Game.rng.randf() * TAU
			var hit := RoadNet.nearest(pp + Vector2(cos(ra), sin(ra)) * Game.rng.randf_range(40.0, 70.0), 50.0)
			if not hit.is_empty():
				var at := RoadNet.lane_point(hit[0], hit[1], 1)
				var c := spawn_car("police", at, (pp - at).angle())
				c.ai = "police"
				c.siren = true
	if lvl == 0:
		for c in cops:
			(c as Car).ai = "traffic"
			(c as Car).siren = false
		for n in get_tree().get_nodes_in_group("cops"):
			if (n as NPC).state == "arrest":
				(n as NPC).state = "walk"
		return
	# A cop car that's caught up stops and the polis jump oot after ye.
	_cop_foot_t -= dt
	if _cop_foot_t <= 0.0:
		_cop_foot_t = 1.0
		var on_foot := get_tree().get_nodes_in_group("cops").filter(func(n): return (n as NPC).state == "arrest" and not (n as NPC).down)
		for c in cops:
			var car := c as Car
			if on_foot.size() >= 2 + lvl or car.wrecked:
				break
			if car.global_position.distance_to(pp) < 16.0 and absf(car.speed) < 6.0 and not car.driver_look.is_empty():
				for k in (2 if lvl >= 2 else 1):
					var cop := NPC.new()
					cop.setup("police")
					cop.state = "arrest"
					if lvl >= 3:
						cop.weapon = "pistol"
					add_actor(cop, map.find_open_spot(car.global_position + Vector2.from_angle(car.rotation + PI * 0.5 * (1 - 2 * k)) * 2.2, 0.4, 8.0))
					on_foot.append(cop)
					bark(cop, ["Polis! Stay where ye are!", "Right, you're lifted!", "Doon on the ground!"][Game.rng.randi() % 3])
				car.driver_look = {}
				car.ai = "parked"
	# Seen? Any cop within 70 m keeps the heat on; out of sight it cools.
	var near := 999.0
	for c in cops:
		near = minf(near, (c as Node2D).global_position.distance_to(pp))
	if near < 70.0:
		_lost_sight = 0.0
		Game.heat = maxf(Game.heat, Game.STAR_HEAT[lvl])
		# Lifted: on foot next to a stopped cop car, or boxed in a motor.
		var still: bool = Game.player.car != null and absf(Game.player.car.speed) < 1.0
		if near < 5.0 and still:
			_bust_t += dt
			if _bust_t > 3.0:
				_bust_t = 0.0
				Game.player_busted.emit()
		else:
			_bust_t = maxf(0.0, _bust_t - dt)
	else:
		_lost_sight += dt
		if _lost_sight > 6.0:
			Game.heat = maxf(0.0, Game.heat - dt * 0.6)
			Game._update_level()


var _bust_t := 0.0


func _on_wasted() -> void:
	Game.lives -= 1
	hud.big("WASTED", Color(0.9, 0.1, 0.1))
	sfx("boom")
	await get_tree().create_timer(3.0).timeout
	if Game.lives <= 0:
		hud.big("GAME OWER, PAL", Color(1, 0.8, 0.2))
		await get_tree().create_timer(3.0).timeout
		Game.lives = 3
		Game.multiplier = 1
		Game.add_cash(-Game.cash / 2)
		_respawn("Ye've used up a' yer lives. Half yer cash is gone, the multiplier's back to x1. Start again, wee man.")
	else:
		_respawn("Ye wake up in the Royal. The nurse says ye were 'very sweary'. -£100. %d %s left." % [Game.lives, "life" if Game.lives == 1 else "lives"])


func _on_busted() -> void:
	if Game.player.dead or hud.big_showing():
		return
	hud.big("LIFTED", Color(0.3, 0.5, 1.0))
	var m := Game.player as Mick
	await get_tree().create_timer(2.5).timeout
	m.weapons = {"fists": 1}
	m.weapon = "fists"
	if Game.multiplier > 1:
		Game.multiplier -= 1
	_respawn("A night in the cells at Helen Street. They took yer guns and fined ye £150.")


func _respawn(msg: String) -> void:
	var m := Game.player as Mick
	if m.car:
		m.exit_car(true)
	Game.add_cash(-100 if msg.contains("Royal") else (-150 if msg.contains("cells") else 0))
	Game.clear_wanted()
	for n in get_tree().get_nodes_in_group("cops"):
		n.queue_free()
	m.dead = false
	m.down = false
	m.health = m.max_health
	m.global_position = map.find_open_spot(home_pos + Vector2(3, 3), 0.5, 30.0)
	map.load_around(m.global_position)
	camera.global_position = m.global_position
	camera.reset_smoothing()
	hud.notify(msg, 4.5)
	Game.save_game()


## A shot from `from` along dir: hits the first person or motor in the way.
func shoot(from: Node2D, dir: Vector2, dmg: float, reach := 30.0) -> void:
	var space := get_world_2d().direct_space_state
	var a := from.global_position + dir * 0.2
	var b := a + dir * reach
	var q := PhysicsRayQueryParameters2D.create(a, b, 1 | 2 | 4)
	q.exclude = [from.get_rid()]
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	var end := b
	if not hit.is_empty():
		end = hit.position
		var col = hit.collider
		if col is Person:
			var pz := col as Person
			var was_down := pz.down
			pz.take_hit(dmg, from)
			blood(pz.global_position, dir, 0.5)
			if pz.down and not was_down and from == Game.player and pz != Game.player:
				pz.die()
				blood(pz.global_position, dir, 1.1)
		elif col is Car:
			(col as Car)._crash(dmg * 0.6, from == Game.player)
	_tracers.append([a, end, 0.08])
	sfx("shot")
	witness_crime(from.global_position, 2.0 if from == Game.player else 0.0)


## Rocket: flies straight and goes bang at the first thing it hits.
func rocket(from: Node2D, dir: Vector2) -> void:
	var space := get_world_2d().direct_space_state
	var a := from.global_position + dir * 0.2
	var q := PhysicsRayQueryParameters2D.create(a, a + dir * 45.0, 1 | 2 | 4)
	q.exclude = [from.get_rid()]
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	var end: Vector2 = hit.position if not hit.is_empty() else a + dir * 45.0
	_tracers.append([a, end, 0.25])
	if not hit.is_empty() and hit.collider is Car:
		var hc := hit.collider as Car
		hc.blamed = hc.blamed or from == Game.player
		hc.explode()
	sfx("shot")
	explode(end, 6.0, from)
	witness_crime(from.global_position, 3.0)


## Flamethrower: a short cone of fire that sets folk and motors alight.
func flame(from: Node2D, dir: Vector2) -> void:
	var o := from.global_position + dir * 0.7
	for k in 2:
		_flames.append([o, dir.rotated(randf_range(-0.2, 0.2)) * randf_range(9.0, 13.0), 0.55])
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		if p == from or p.dead:
			continue
		var to := p.global_position - o
		if to.length() < 7.0 and to.normalized().dot(dir) > 0.8:
			if p is NPC:
				(p as NPC).ignite(from)
				p.take_hit(4.0, from)
			else:
				p.take_hit(3.0, from)
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		var to2 := car.global_position - o
		if to2.length() < 7.5 and to2.normalized().dot(dir) > 0.75 and not car.exploded:
			car._crash(2.5, from == Game.player)
	if Game.rng.randf() < 0.1:
		witness_crime(from.global_position, 1.0)


## A big bang: kills folk close by, knocks the rest flat, sets off other motors.
func explode(at: Vector2, radius: float, blame: Node) -> void:
	_booms.append([at, radius, 0.6])
	scorch(at, radius * 0.45)
	sfx("boom")
	if camera:
		_shake = 0.5
	var by_mick: bool = blame == Game.player or (blame is Car and (blame as Car).blamed)
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		var d := p.global_position.distance_to(at)
		if d > radius or (p == Game.player and Game.player.car):
			continue
		var who: Node = Game.player if by_mick else blame
		if Game.mission_actor(p) != "":
			if not p.down:
				p.knock_down(3.0)
			continue
		if d < radius * 0.55:
			if p == Game.player:
				p.take_hit(60.0, blame)
			else:
				p.take_hit(999.0, who)
				p.die()
				blood(p.global_position, (p.global_position - at).normalized(), 0.8)
				if p is NPC:
					(p as NPC).ignite(who)
		else:
			p.take_hit(20.0, who)
			if not p.down:
				p.knock_down(3.0)
	for c in get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car.exploded or car == blame:
			continue
		var d2 := car.global_position.distance_to(at)
		if d2 < radius * 1.3:
			if by_mick:
				car.blamed = true
			car.velocity += (car.global_position - at).normalized() * 8.0
			car._crash(140.0 * (1.0 - d2 / (radius * 1.3)) + 20.0)
	if by_mick:
		witness_crime(at, 2.0)


var _shake := 0.0


func blood(at: Vector2, dir: Vector2, amount: float) -> void:
	if not Game.settings.get("blood", true):
		return
	for k in int(2 + amount * 3):
		var p := at + dir * randf_range(0.0, 0.9 * amount) + Vector2(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35)) * amount
		_decal(p, randf_range(0.12, 0.3) * (0.6 + amount), Color(0.45, 0.02, 0.02, 0.85))


func splat(at: Vector2, dir: Vector2) -> void:
	blood(at, dir, 1.4)
	sfx("splat")


func scorch(at: Vector2, r: float) -> void:
	_decal(at, r, Color(0.05, 0.05, 0.05, 0.6))


func _decal(p: Vector2, r: float, c: Color) -> void:
	_decals.append([p, r, c])
	if _decals.size() > 160:
		_decals.pop_front()


func bark(who: Node2D, text: String) -> void:
	_barks.append([who, Game.clean(text), 2.5])


# --- Day and night -------------------------------------------------------------------
## A soft dark edge round the screen: pulls the eye to the middle, like a lens.
func _add_sepia() -> void:
	_sepia = CanvasLayer.new()
	_sepia.layer = 9
	_sepia.visible = false
	add_child(_sepia)
	var r := ColorRect.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sepia.gdshader")
	r.material = mat
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sepia.add_child(r)


## Step through the Time Box: "1941" clears the modern world off the streets
## and starts the Blitz overlay; "" brings the present back.
func set_era(e: String) -> void:
	era = e
	Game.crumb("time box: era '%s'" % e)
	if e != "":
		for c in get_tree().get_nodes_in_group("cars"):
			if c != Game.player.car and Game.mission_actor(c) == "":
				c.queue_free()
		for n in get_tree().get_nodes_in_group("people"):
			if n is NPC and Game.mission_actor(n) == "":
				n.queue_free()
		for k in get_tree().get_nodes_in_group("crates"):
			k.queue_free()
		Game.set_wanted(0)
		if blitz == null:
			Game.crumb("time box: starting the Blitz")
			blitz = Blitz.new()
			add_child(blitz)
		map.window_lit = 1.7
		map.lamp_level = 1.0
		Game.crumb("time box: old-photo look")
		_sepia.visible = true
		Game.crumb("time box: redrawing the streets")
		_redraw_tiles()
		if radio:
			radio.turn_off()
	else:
		if blitz:
			blitz.queue_free()
			blitz = null
		map.window_lit = 1.0
		map.lamp_level = 1.0
		_sepia.visible = false
		_redraw_tiles()


func _redraw_tiles() -> void:
	for k in map.tiles:
		(map.tiles[k] as CanvasItem).queue_redraw()


## How dark the Blitz town is: 0 = lit up, 1 = full blackout.
func set_blackout(k: float) -> void:
	if blitz == null:
		return
	blitz.blackout = clampf(k, 0.0, 1.0)
	map.window_lit = lerpf(1.7, 0.03, blitz.blackout)
	map.lamp_level = 1.0 - blitz.blackout


func _add_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 9
	add_child(layer)
	var g := Gradient.new()
	g.set_color(0, Color(0, 0, 0, 0.0))
	g.set_color(1, Color(0, 0, 0, 0.42))
	g.add_point(0.55, Color(0, 0, 0, 0.0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.08, 1.08)
	tex.width = 256
	tex.height = 256
	var r := TextureRect.new()
	r.texture = tex
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(r)


func _update_night() -> void:
	var n := Game.night()
	var dusk := 0.0
	var t := Game.time_of_day
	if t > 18.5 and t < 21.0:
		dusk = 1.0 - absf(t - 19.75) / 1.25
	var c := Color(1, 1, 1).lerp(Color(0.52, 0.56, 0.74), n)
	c = c.lerp(Color(1.0, 0.82, 0.68), dusk * 0.35)
	if _rain and _rain.get("raining"):
		c = c.darkened(0.12)
	_night_layer.color = c


func _draw() -> void:
	for dc in _decals:
		draw_circle(dc[0], dc[1], dc[2])
	_draw_route()
	_draw_transit()
	for d in _dust:
		var a: float = 1.0 - float(d[1]) / 0.6
		draw_circle(d[0], 0.25 + float(d[1]) * 0.9, Color(0.75, 0.72, 0.65, 0.35 * a))
	for ss in spray_shops:
		var sp: Vector2 = ss[0]
		if sp.distance_to(Game.player.global_position) < 120.0:
			draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0.15, 0.6, 0.85, 0.25))
			draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0.2, 0.8, 1.0, 0.8), false, 0.25)
			_world_text(sp + Vector2(0, -6.2), "SPRAY YA BASS", 0.05, Color(0.5, 0.95, 1.0))
	for cr in crushers:
		var cp: Vector2 = cr[0]
		if cp.distance_to(Game.player.global_position) < 120.0:
			draw_rect(Rect2(cp - Vector2(5, 5), Vector2(10, 10)), Color(0.5, 0.45, 0.1, 0.3))
			for k in 5:
				draw_line(cp + Vector2(-5 + k * 2.5, -5), cp + Vector2(-5 + k * 2.5 + 2.5, 5), Color(0.9, 0.75, 0.1, 0.7), 0.25)
			_world_text(cp + Vector2(0, -6.2), "SCRAPPY'S CRUSHER", 0.05, Color(1, 0.85, 0.3))
	for fx in _crush_fx:
		var k2: float = clampf(1.0 - (fx[4] - 1.0), 0.0, 1.0)
		var sz: Vector2 = (fx[2] as Vector2).lerp(Vector2(1.2, 1.2), k2)
		draw_set_transform(fx[0], fx[1], Vector2.ONE)
		draw_rect(Rect2(-sz * 0.5, sz), (fx[3] as Color).darkened(0.3 * k2))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	for cr in crushers:
		var cp: Vector2 = cr[0]
		if cp.distance_to(Game.player.global_position) < 120.0:
			draw_rect(Rect2(cp - Vector2(5, 5), Vector2(10, 10)), Color(0.5, 0.45, 0.1, 0.3))
			for k in 5:
				draw_line(cp + Vector2(-5 + k * 2.5, -5), cp + Vector2(-5 + k * 2.5 + 2.5, 5), Color(0.9, 0.75, 0.1, 0.7), 0.25)
			_world_text(cp + Vector2(0, -6.2), "SCRAPPY'S CRUSHER", 0.05, Color(1, 0.85, 0.3))
	for fx in _crush_fx:
		var k2: float = clampf(1.0 - (fx[4] - 1.0), 0.0, 1.0)
		var sz: Vector2 = (fx[2] as Vector2).lerp(Vector2(1.2, 1.2), k2)
		draw_set_transform(fx[0], fx[1], Vector2.ONE)
		draw_rect(Rect2(-sz * 0.5, sz), (fx[3] as Color).darkened(0.3 * k2))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	for fl in _flames:
		var life: float = fl[2]
		draw_circle(fl[0], 0.3 + (0.55 - life) * 1.6, Color(1.0, 0.35 + life, 0.05, life * 1.4))
	for bm in _booms:
		var k: float = 1.0 - bm[2] / 0.6
		var r: float = bm[1] * (0.4 + k * 0.8)
		draw_circle(bm[0], r, Color(1.0, 0.55, 0.1, 0.8 * (1.0 - k)))
		draw_circle(bm[0], r * 0.6, Color(1.0, 0.9, 0.5, 0.9 * (1.0 - k)))
		draw_arc(bm[0], r * 1.2, 0, TAU, 24, Color(0.3, 0.3, 0.3, 0.5 * (1.0 - k)), 0.6)
	for t in _tracers:
		draw_line(t[0], t[1], Color(1, 0.9, 0.5, 0.9), 0.08)
	var f := ThemeDB.fallback_font
	for b in _barks:
		var n: Node2D = b[0]
		var p := n.global_position + Vector2(0, -1.6)
		var txt: String = b[1]
		var w := txt.length() * 0.2 + 0.6
		draw_rect(Rect2(p.x - w * 0.5, p.y - 0.45, w, 0.7), Color(1, 1, 1, 0.9))
		draw_set_transform(p, 0, Vector2(0.025, 0.025))
		draw_string(f, Vector2(-w * 20.0, 6.0), txt, HORIZONTAL_ALIGNMENT_CENTER, w * 40.0, 18, Color(0.05, 0.05, 0.05))
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Story missions: a red phone box that rings when ye're close.
	var ring := fmod(Time.get_ticks_msec() * 0.001, 1.6) < 0.8
	for m in markers:
		var mp: Vector2 = m[1]
		if mp.distance_to(Game.player.global_position) < 110.0:
			if m[0] != "blitz":
				_phone_box(mp, Color(0.8, 0.08, 0.08), ring)
	for jb in job_boxes:
		var jp: Vector2 = jb[0]
		if jp.distance_to(Game.player.global_position) < 110.0:
			_phone_box(jp, Color(0.95, 0.75, 0.1), ring and jb[1] <= 0.0 and Game.mission == null)


## The Buchanan Time Box: a red phone box that hums, with a lamp on top and
## the air round it all wobbly. Drawn on its own layer above the buildings.
var _overlay: Node2D


func _draw_overlay() -> void:
	if Game.player == null:
		return
	for m in markers:
		if m[0] == "blitz" and (m[1] as Vector2).distance_to(Game.player.global_position) < 110.0:
			_time_box(_overlay, m[1])


func _time_box(ci: CanvasItem, p: Vector2) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for k in 3:
		var ph := fmod(t * 0.5 + k / 3.0, 1.0)
		ci.draw_arc(p, 1.4 + ph * 4.0, t + k, t + k + 4.2, 24, Color(0.6, 0.8, 1.0, 0.45 * (1.0 - ph)), 0.12)
	ci.draw_rect(Rect2(p + Vector2(-0.75, -0.75) + Vector2(0.3, 0.35), Vector2(1.5, 1.5)), Color(0, 0, 0, 0.35))
	ci.draw_rect(Rect2(p + Vector2(-0.75, -0.75), Vector2(1.5, 1.5)), Color(0.62, 0.05, 0.05))
	ci.draw_rect(Rect2(p + Vector2(-0.6, -0.6), Vector2(1.2, 1.2)), Color(0.82, 0.1, 0.08))
	ci.draw_circle(p, 0.42, Color(0.7, 0.07, 0.06))
	for k in 4:
		var d := Vector2.from_angle(k * PI * 0.5)
		ci.draw_rect(Rect2(p + d * 0.62 - Vector2(0.18, 0.18), Vector2(0.36, 0.36)), Color(0.95, 0.9, 0.6) if Game.night() > 0.3 else Color(0.85, 0.85, 0.8))
	var flash := 0.5 + 0.5 * sin(t * 4.0)
	ci.draw_circle(p, 0.2, Color(1, 1, 0.9).lerp(Color(0.7, 0.85, 1.0), flash))
	ci.draw_circle(p, 0.9 + flash * 0.4, Color(0.8, 0.9, 1.0, 0.15 * flash))
	if p.distance_to(Game.player.global_position) < 35.0:
		ci.draw_set_transform(p + Vector2(0, -2.4), 0, Vector2(0.05, 0.05))
		ci.draw_string(ThemeDB.fallback_font, Vector2(-200, 8), "TIME BOX", HORIZONTAL_ALIGNMENT_CENTER, 400, 22, Color(1, 0.95, 0.7))
		ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func _phone_box(p: Vector2, c: Color, ringing: bool) -> void:
	draw_rect(Rect2(p + Vector2(-0.55, -0.55) + Vector2(0.2, 0.25), Vector2(1.1, 1.1)), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(p + Vector2(-0.55, -0.55), Vector2(1.1, 1.1)), c)
	draw_rect(Rect2(p + Vector2(-0.4, -0.4), Vector2(0.8, 0.8)), c.lightened(0.25))
	draw_rect(Rect2(p + Vector2(-0.12, -0.12), Vector2(0.24, 0.24)), Color(1, 1, 0.85))
	if ringing:
		var ph := fmod(Time.get_ticks_msec() * 0.002, 1.0)
		for k in 2:
			var rr := 1.2 + fmod(ph + k * 0.5, 1.0) * 2.2
			draw_arc(p, rr, 0, TAU, 20, Color(1, 1, 1, 0.8 * (1.0 - fmod(ph + k * 0.5, 1.0))), 0.15)


func _world_text(p: Vector2, txt: String, sc: float, c: Color) -> void:
	draw_set_transform(p, 0, Vector2(sc, sc))
	draw_string(ThemeDB.fallback_font, Vector2(-200, 8), txt, HORIZONTAL_ALIGNMENT_CENTER, 400, 22, c)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


## A wee puff o' dust (running, landing a jump).
func dust(p: Vector2) -> void:
	_dust.append([p, 0.0])
	if _dust.size() > 40:
		_dust.pop_front()


func _age_dust(dt: float) -> void:
	for d in _dust:
		d[1] = float(d[1]) + dt
	_dust = _dust.filter(func(d): return float(d[1]) < 0.6)


func riding_anything() -> bool:
	return Game.player != null and Game.player.riding != null


func ride_out() -> void:
	if taxi.riding():
		taxi.get_out()
	elif transit.riding():
		Game.notify.emit("Ye cannae jump aff a movin' train. Well, ye can. Once.", 2.0)


func ride_skip() -> void:
	if taxi.riding():
		taxi.skip()
	elif transit.riding():
		transit.skip()


## Station, bus stop and departure signs on the ground.
func _draw_transit() -> void:
	if transit == null or Game.player == null:
		return
	var pp: Vector2 = Game.player.global_position
	for st in transit.stations:
		var p: Vector2 = st[1]
		if p.distance_to(pp) < 140.0:
			draw_circle(p, Transit.STATION_R, Color(0.1, 0.2, 0.55, 0.12))
			draw_rect(Rect2(p - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), Color(0.08, 0.16, 0.38))
			draw_rect(Rect2(p - Vector2(2.2, 2.2), Vector2(4.4, 4.4)), Color(1, 1, 1, 0.9), false, 0.3)
			_world_text(p + Vector2(0, -3.2), "SCOT TRAIL", 0.045, Color(0.85, 0.9, 1))
			_world_text(p + Vector2(0, 4.2), String(st[0]).to_upper(), 0.035, Color(1, 1, 1))
	for bs in transit.stops:
		var p2: Vector2 = bs[1]
		if p2.distance_to(pp) < 120.0:
			draw_rect(Rect2(p2 - Vector2(2.0, 0.6), Vector2(4.0, 1.2)), Color(0.45, 0.15, 0.6, 0.9))
			draw_circle(p2 + Vector2(0, -1.4), 0.7, Color(0.95, 0.85, 0.15))
			_world_text(p2 + Vector2(0, -2.6), "BUS", 0.04, Color(1, 0.9, 1))
	for fp in [transit.airport, transit.heliport]:
		var p3: Vector2 = fp
		if p3 != Vector2.INF and p3.distance_to(pp) < 160.0:
			draw_circle(p3, 6.0, Color(0.95, 0.85, 0.15, 0.25))
			draw_arc(p3, 6.0, 0, TAU, 24, Color(0.95, 0.85, 0.15), 0.4)
			_world_text(p3 + Vector2(0, -7.5), "DEPARTURES", 0.05, Color(1, 0.95, 0.6))


## The sat nav line painted along the road ahead, GTA-style.
func _draw_route() -> void:
	if satnav == null or satnav.route.size() < 2 or Game.settings.get("satnav", true) == false:
		return
	var r := satnav.route
	var pts := PackedVector2Array()
	pts.append(Game.player.global_position)
	var acc := 0.0
	for i in range(satnav.idx, r.size()):
		if i > satnav.idx:
			acc += r[i].distance_to(r[i - 1])
		pts.append(r[i])
		if acc > 450.0:
			break
	if pts.size() < 2:
		return
	var pulse := 0.75 + sin(Time.get_ticks_msec() * 0.004) * 0.15
	draw_polyline(pts, Color(0.05, 0.1, 0.25, 0.45), 2.4)
	draw_polyline(pts, Color(0.25, 0.65, 1.0, pulse), 1.3)
	# Chevrons every 12 m so ye can see the way.
	var step := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		if seg < 0.1:
			continue
		var d := (b - a) / seg
		var t := 12.0 - step
		while t < seg:
			var c := a + d * t
			var sd := d.orthogonal()
			# draw_primitive: nae triangulation (tiny shapes far from 0,0 fail it).
			draw_primitive(PackedVector2Array([c + d * 0.8, c - d * 0.4 + sd * 0.55, c - d * 0.4 - sd * 0.55]), PackedColorArray([Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.8)]), PackedVector2Array())
			t += 12.0
		step = fmod(step + seg, 12.0)


# --- Missions ------------------------------------------------------------------------
func _build_markers() -> void:
	markers.clear()
	for id in StoryData.ORDER + StoryData.SPECIALS:
		if StoryData.MISSIONS[id].steps.is_empty():
			continue
		if StoryData.unlocked(id):
			var start: String = StoryData.MISSIONS[id].start
			markers.append([id, StoryMission.place(start)])
	hud.set_markers(markers)


func _process(dt: float) -> void:
	for jb in job_boxes:
		jb[1] = maxf(0.0, float(jb[1]) - dt)
	if Game.mission or Game.player == null or Game.player.dead:
		return
	for jb in job_boxes:
		var jp: Vector2 = jb[0]
		if jb[1] <= 0.0 and Game.player.car == null and Game.player.riding == null and Game.player.global_position.distance_to(jp) < 2.0:
			jb[1] = 90.0
			_start_job(jp)
			return
	for m in markers:
		var mp: Vector2 = m[1]
		if Game.player.global_position.distance_to(mp) < 2.4 and Game.player.car == null and Game.player.riding == null:
			_start_mission(m[0])
			break


func _start_mission(id: String) -> void:
	markers.clear()
	hud.set_markers(markers)
	var m := StoryMission.start(self, id)
	await m.done
	Game.mission = null
	Game.save_game()
	_build_markers()


func _start_job(at: Vector2, job_id := "") -> void:
	var j := OddJob.start(self, at, job_id)
	await j.done
	Game.mission = null
	Game.save_game()


## Spray Ya Bass (respray, loses the polis) and Tam's yellow phone boxes.
func _place_shops() -> void:
	spray_shops.clear()
	for lm in [["dalmuir", Vector2(60, 40)], ["finnieston_crane", Vector2(-40, -70)], ["barrowland", Vector2(50, -40)], ["byres_road", Vector2(-50, 60)], ["peoples_palace", Vector2(-60, -50)], ["paisley_abbey", Vector2(60, 50)], ["shawlands", Vector2(-50, 40)], ["shettleston", Vector2(40, -40)], ["knightswood", Vector2(50, 30)]]:
		var base: Vector2 = map.landmark(lm[0])
		if base == Vector2.ZERO:
			continue
		var hit := RoadNet.nearest(base + lm[1], 60.0)
		if not hit.is_empty():
			spray_shops.append([RoadNet.sample(hit[0], hit[1])[0], lm[0]])
	crushers.clear()
	for lm3 in [["riverside_museum", Vector2(60, 160)], ["clydebank_station", Vector2(-90, 120)], ["barrowland", Vector2(120, 110)], ["braehead", Vector2(-120, 80)], ["drumchapel", Vector2(90, -60)], ["tollcross_park", Vector2(-80, 120)]]:
		var b3: Vector2 = map.landmark(lm3[0])
		if b3 == Vector2.ZERO:
			continue
		var h3 := RoadNet.nearest(b3 + lm3[1], 80.0)
		if not h3.is_empty():
			crushers.append([RoadNet.sample(h3[0], h3[1])[0]])
	job_boxes.clear()
	for lm2 in ["dalmuir", "clydebank_station", "george_square", "byres_road", "barrowland", "kelvingrove", "central_station", "riverside_museum", "cathedral", "peoples_palace", "titan_crane", "hydro", "university", "queen_street", "city_chambers", "clyde_arc", "hampden", "paisley_abbey", "pollok_park", "braehead", "tollcross_park", "shawlands", "knightswood", "drumchapel", "shettleston", "clovers_park", "sevco_park", "erskine_bridge"]:
		var b2: Vector2 = map.landmark(lm2)
		if b2 == Vector2.ZERO:
			continue
		var h2 := RoadNet.nearest(b2 + Vector2(22, -18), 60.0, false)
		if not h2.is_empty():
			var jp := RoadNet.pavement_point(h2[0], h2[1], 1)
			if not map.is_water(jp):
				job_boxes.append([jp, 0.0])


## The arcade bits every frame: frenzy clock, sprays, ringing phones, engine noise.
func _arcade(dt: float) -> void:
	var m: Mick = Game.player
	if Game.frenzy_t > 0.0:
		Game.frenzy_t -= dt
		if Game.frenzy_count >= Game.frenzy_goal:
			Game.frenzy_t = 0.0
			Game.award(1000, m.global_position, "RAMMY!")
			Game.bump_multiplier()
			hud.big("RAMMY COMPLETE!", Color(1, 0.85, 0.2))
			_end_frenzy()
		elif Game.frenzy_t <= 0.0:
			hud.big("RAMMY OWER", Color(1, 0.4, 0.3))
			_end_frenzy()
	# Spray Ya Bass: drive in, lose the polis.
	if m.car and not m.car.wrecked:
		for ss in spray_shops:
			if m.car.global_position.distance_to(ss[0]) < 5.5 and absf(m.car.speed) < 8.0 and _spray_cool <= 0.0:
				_spray_cool = 6.0
				if Game.wanted_level == 0:
					hud.notify("SPRAY YA BASS: 'Ye're no' even wanted, pal. Come back when ye're hot.'", 3.0)
				elif Game.cash < 500:
					hud.notify("SPRAY YA BASS: 'Five hunner for a respray. Ye're skint. Bolt.'", 3.0)
				else:
					Game.add_cash(-500)
					Game.clear_wanted()
					m.car.paint = Color.from_hsv(randf(), 0.7, 0.75)
					m.car.health = m.car.max_hp
					m.car.blamed = false
					sfx("cash")
					hud.big("FRESH PAINT", Color(0.4, 0.9, 1))
					hud.notify("SPRAY YA BASS: 'New colour, new plates, nae questions. Five hunner.'", 3.5)
	_spray_cool = maxf(0.0, _spray_cool - dt)
	_crusher(dt)
	_roadblocks(dt)
	_stag_do(dt)
	_page_t -= dt
	if era != "":
		_page_t = maxf(_page_t, 30.0)     # nae pagers in 1941
	if _page_t <= 0.0:
		_page_t = Game.rng.randf_range(120.0, 220.0)
		hud.pager(PAGES[Game.rng.randi() % PAGES.size()], 6.0)
	# Ringing phones nearby.
	_ring_t -= dt
	if _ring_t <= 0.0:
		_ring_t = 1.6
		if Game.mission == null:
			var near := 999.0
			for mk in markers:
				near = minf(near, (mk[1] as Vector2).distance_to(m.global_position))
			for jb in job_boxes:
				if jb[1] <= 0.0:
					near = minf(near, (jb[0] as Vector2).distance_to(m.global_position))
			if near < 35.0:
				sfx("ring")
	# Engine hum rises wi' speed; sirens get louder as the polis close in.
	if m.car and not m.car.exploded:
		if not _engine.playing:
			_engine.play()
		_engine.pitch_scale = 0.55 + clampf(absf(m.car.speed) / m.car.top, 0.0, 1.0) * 1.5 + absf(m.car.throttle) * 0.1
	elif _engine.playing:
		_engine.stop()
	var sd := 999.0
	for c in get_tree().get_nodes_in_group("cars"):
		if (c as Car).siren:
			sd = minf(sd, (c as Node2D).global_position.distance_to(m.global_position))
	if sd < 120.0:
		if not _siren.playing:
			_siren.play()
		_siren.volume_db = lerpf(-6.0, -30.0, sd / 120.0)
	elif _siren.playing:
		_siren.stop()


var _spray_cool := 0.0

const PAGES := [
	"MAW: get milk n a loaf. n dinnae get lifted x",
	"AMY: u still alive? x",
	"TAM: got work for ye. yella phone box.",
	"THOMAS: Michael, your bins are out on the wrong day.",
	"MAW: yer da's chair is still yer da's chair. dinnae sit in it",
	"SCRAPPY: crusher's open. cash for motors. nae questions",
	"UNKNOWN: Is this Mick? Ye left yer jaicket in the Clutha",
	"AMY: the cat's been sick in yer trainer. sorry. no really",
]
const CRUSH_PRICE := {"hatchback": 150, "saloon": 250, "sports": 600, "cab": 300, "van": 300, "bus": 500, "police": 800, "icecream": 400}


## Scrappy's Crusher: drive a motor in, get oot, and it's a wee cube. Cash.
func _crusher(dt: float) -> void:
	for fx in _crush_fx:
		fx[4] -= dt
	_crush_fx = _crush_fx.filter(func(fx): return fx[4] > 0.0)
	var m: Mick = Game.player
	if m.car == null or m.car.wrecked or Game.mission_actor(m.car) != "":
		return
	for cr in crushers:
		if m.car.global_position.distance_to(cr[0]) < 5.0 and absf(m.car.speed) < 3.0:
			var c: Car = m.car
			m.exit_car(true)
			m.global_position = map.find_open_spot(cr[0] + Vector2(7, 0), 0.5, 12.0)
			var price: int = CRUSH_PRICE.get(c.kind, 150)
			_crush_fx.append([c.global_position, c.rotation, c.size, c.paint, 2.0])
			c.queue_free()
			sfx("crunch")
			Game.award(price, cr[0], "CRUSHED")
			hud.notify("SCRAPPY: 'Lovely. Ah never saw it. Ah never saw YOU.'", 3.0)
			return


## At 3 stars an' up, the polis park motors across the road ahead o' ye.
func _roadblocks(dt: float) -> void:
	_roadblock_t -= dt
	var m: Mick = Game.player
	if _roadblock_t > 0.0:
		return
	_roadblock_t = 25.0
	if Game.wanted_level < 3 or m.car == null or absf(m.car.speed) < 8.0:
		return
	var ahead: Vector2 = m.car.global_position + m.car.velocity.normalized() * 130.0
	var hit := RoadNet.nearest(ahead, 40.0)
	if hit.is_empty():
		return
	var smp: Array = RoadNet.sample(hit[0], hit[1])
	var at: Vector2 = smp[0]
	var tan: Vector2 = smp[1]
	if _car_near(at, 8.0):
		return
	for k in [-1, 1]:
		var c := spawn_car("police", at + tan.orthogonal() * 2.3 * k + tan * k * 0.8, tan.angle() + PI * 0.5)
		c.ai = "parked"
		c.siren = true
		var cop := NPC.new()
		cop.setup("police")
		cop.state = "arrest"
		cop.weapon = "pistol"
		add_actor(cop, map.find_open_spot(at - tan * 6.0 + tan.orthogonal() * 3.0 * k, 0.4, 8.0))
	hud.pager("POLIS SCANNER: roadblock set up ahead. Suspect in a %s." % m.car.kind)


## A stag do in kilts, roamin' the toon. Knock the lot doon quick for a bonus.
func _stag_do(dt: float) -> void:
	_stags = _stags.filter(func(n): return is_instance_valid(n))
	var m: Mick = Game.player
	if _stags.is_empty():
		_stag_t -= dt
		if _stag_t <= 0.0 and Game.mission == null:
			_stag_t = Game.rng.randf_range(90.0, 160.0)
			var hit := RoadNet.nearest(_ring_point(m.global_position), 40.0, false)
			if hit.is_empty():
				return
			var at := RoadNet.pavement_point(hit[0], hit[1], 1)
			if map.is_water(at) or map.in_building(at):
				return
			var lead: NPC = null
			for i in 7:
				var n := NPC.new()
				n.setup("stag")
				if i == 0:
					n.look["veil"] = true
					n.look["kilt"] = Color(0.1, 0.35, 0.2)
				add_actor(n, map.find_open_spot(at + Vector2(-1.2 * i, 0.4 * (i % 2)), 0.3, 6.0))
				if lead:
					n.follow = lead if i == 1 else _stags[i - 1]
					n.state = "follow"
				lead = n if lead == null else lead
				_stags.append(n)
			_stag_hit_t = -1.0
		return
	# Count how many are doon; all of them inside 15 seconds = bonus.
	var downs := 0
	for n in _stags:
		if (n as NPC).down:
			downs += 1
	if downs > 0 and _stag_hit_t < 0.0:
		_stag_hit_t = 15.0
	if _stag_hit_t >= 0.0:
		_stag_hit_t -= dt
		if downs >= _stags.size():
			Game.award(1000, (_stags[0] as Node2D).global_position, "")
			hud.big("PURE DEAD BRILLIANT!", Color(1, 0.85, 0.2))
			hud.notify("The whole stag do! The best man's speech is cancelled.", 3.0)
			_stags.clear()
			_stag_t = Game.rng.randf_range(150.0, 240.0)
		elif _stag_hit_t < 0.0:
			_stag_hit_t = -2.0
	if not _stags.is_empty() and (_stags[0] as Node2D).global_position.distance_to(m.global_position) > DESPAWN:
		for n in _stags:
			n.queue_free()
		_stags.clear()


func start_frenzy() -> void:
	Game.frenzy_t = 60.0
	Game.frenzy_count = 0
	Game.frenzy_goal = 12
	var m: Mick = Game.player
	m.weapons["smg"] = int(m.weapons.get("smg", 0)) + 200
	if m.car == null:
		m.weapon = "smg"
	hud.big("RAMMY!", Color(1, 0.15, 0.15))
	hud.notify("Knock doon %d folk in 60 seconds! Here's an Uzi." % Game.frenzy_goal, 3.5)


func _end_frenzy() -> void:
	Game.frenzy_t = 0.0


# --- Sound: short effects made in code ---------------------------------------------
func _make_sounds() -> void:
	_audio["punch"] = _noise(0.08, 900.0, 0.8)
	_audio["swing"] = _noise(0.12, 2500.0, 0.25)
	_audio["shot"] = _noise(0.18, 600.0, 1.0)
	_audio["crash"] = _noise(0.35, 300.0, 1.0)
	_audio["door"] = _tone(0.08, 180.0, 0.5)
	_audio["horn"] = _tone(0.35, 420.0, 0.5)
	_audio["cash"] = _tone(0.15, 1200.0, 0.4)
	_audio["blip"] = _tone(0.06, 880.0, 0.3)
	_audio["boom"] = _noise(0.9, 160.0, 1.0)
	_audio["splat"] = _noise(0.12, 500.0, 0.7)
	_audio["pickup"] = _tone(0.18, 1500.0, 0.35)
	_audio["ring"] = _ring_sound()
	_audio["chime"] = _chime_sound()
	_audio["crunch"] = _noise(1.0, 220.0, 0.9)
	_engine = AudioStreamPlayer.new()
	_engine.stream = _loop(_engine_wave())
	_engine.volume_db = -14.0
	add_child(_engine)
	_siren = AudioStreamPlayer.new()
	_siren.stream = _loop(_siren_wave())
	_siren.volume_db = -20.0
	add_child(_siren)
	for i in 6:
		var pl := AudioStreamPlayer.new()
		pl.name = "Sfx%d" % i
		add_child(pl)


func sfx(name_: String) -> void:
	if not _audio.has(name_):
		return
	for i in 6:
		var pl := get_node_or_null("Sfx%d" % i) as AudioStreamPlayer
		if pl and not pl.playing:
			pl.stream = _audio[name_]
			pl.play()
			return


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.data = bytes
	return w


static func _noise(secs: float, cutoff: float, vol: float) -> AudioStreamWAV:
	var n := int(secs * 22050)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var k := clampf(cutoff / 22050.0 * 6.0, 0.01, 1.0)
	for i in n:
		lp += (randf() * 2.0 - 1.0 - lp) * k
		s[i] = lp * vol * pow(1.0 - float(i) / n, 2.0)
	return _wav(s)


static func _loop(w: AudioStreamWAV) -> AudioStreamWAV:
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = w.data.size() / 2
	return w


## A rough engine: a buzzy low note wi' a wee bit o' rattle (exactly one loop long).
static func _engine_wave() -> AudioStreamWAV:
	var n := 2205
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / n
		var v := sin(TAU * 8.0 * t) * 0.5 + sin(TAU * 16.0 * t) * 0.25 + (fmod(t * 24.0, 1.0) - 0.5) * 0.35
		s[i] = v * 0.6
	return _wav(s)


## Nee-naw: two tones, half a second each.
static func _siren_wave() -> AudioStreamWAV:
	var n := 22050
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var hz := 720.0 if i < n / 2 else 960.0
		ph += TAU * hz / 22050.0
		s[i] = (sin(ph) * 0.6 + sin(ph * 2.0) * 0.15) * 0.5
	return _wav(s)


## The ice-cream van tune: a wee jingle (no' any real one).
static func _chime_sound() -> AudioStreamWAV:
	var notes := [72, 76, 79, 76, 72, 74, 77, 74, 72]
	var each := 0.16
	var n := int(notes.size() * each * 22050)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var k := mini(int(float(i) / (each * 22050)), notes.size() - 1)
		var hz := 440.0 * pow(2.0, (notes[k] - 69) / 12.0)
		var lt := fmod(float(i) / 22050.0, each)
		s[i] = (sin(TAU * hz * float(i) / 22050.0) + 0.3 * sin(TAU * hz * 2.0 * float(i) / 22050.0)) * exp(-lt * 6.0) * 0.35
	return _wav(s)


## A phone box ringin': brrring-brrring.
static func _ring_sound() -> AudioStreamWAV:
	var n := int(0.9 * 22050)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / 22050.0
		var on := 1.0 if fmod(t, 0.45) < 0.32 else 0.0
		s[i] = sin(TAU * 1100.0 * t) * (0.6 + 0.4 * signf(sin(TAU * 25.0 * t))) * on * 0.25
	return _wav(s)


static func _tone(secs: float, hz: float, vol: float) -> AudioStreamWAV:
	var n := int(secs * 22050)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / 22050.0
		s[i] = (sin(TAU * hz * t) + 0.4 * sin(TAU * hz * 1.5 * t)) * vol * minf(1.0, (1.0 - float(i) / n) * 4.0)
	return _wav(s)
