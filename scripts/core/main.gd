class_name Main
extends Node2D
## The game: builds Glasgow round Mick, keeps the streets busy (traffic, folk,
## parked motors), runs the polis, shooting and fights, mission markers, and
## the opening of the story at the Titan crane.

const TRAFFIC_CARS := 14
const PEOPLE := 26
const PARKED := 18
const SPAWN_MIN := 45.0
const SPAWN_MAX := 110.0
const DESPAWN := 160.0

var map: Map2D
var camera: Camera2D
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
	var glow := LampGlow.new()
	add_child(glow)
	glow.setup(map)
	_night_layer = CanvasModulate.new()
	add_child(_night_layer)
	_make_sounds()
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
		Game.objective_changed.emit("Free roam. Find the green M markers on the MAP for the next mission.")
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
	var want := 16.0
	if Game.player.car:
		want = lerpf(12.0, 7.0, clampf(absf(Game.player.car.speed) / 28.0, 0.0, 1.0))
	_cam_zoom = lerpf(_cam_zoom, want, clampf(dt * 1.5, 0.0, 1.0))
	camera.zoom = Vector2(_cam_zoom, _cam_zoom)
	var lead := Vector2.ZERO
	if Game.player.car:
		lead = Game.player.car.velocity * 0.6
	camera.global_position = p.global_position + lead
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_populate()
		_unstick()
	_police(dt)
	_update_night()
	for t in _tracers:
		t[2] -= dt
	_tracers = _tracers.filter(func(t): return t[2] > 0.0)
	for b in _barks:
		b[2] -= dt
	_barks = _barks.filter(func(b): return b[2] > 0.0 and is_instance_valid(b[0]))
	queue_redraw()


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
		var keep: bool = car.player_inside or Game.mission_actor(car) != "" or (car == Game.player.car)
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
	if traffic < TRAFFIC_CARS:
		_spawn_traffic(pp)
	if people < int(PEOPLE * (1.0 - night * 0.6)):
		_spawn_person(pp)
	if parked < PARKED:
		_spawn_parked(pp)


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
	var kinds := ["hatchback", "hatchback", "saloon", "saloon", "cab", "van", "bus"]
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
	var c := spawn_car(["hatchback", "hatchback", "saloon", "van"][Game.rng.randi() % 4], p, deg_to_rad(float(pk[i + 2])))
	c.ai = "parked"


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
	var n := NPC.new()
	n.setup(kinds[Game.rng.randi() % kinds.size()])
	add_actor(n, at)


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
			var hit := RoadNet.nearest(_ring_point(pp), 50.0)
			if not hit.is_empty():
				var at := RoadNet.lane_point(hit[0], hit[1], 1)
				var c := spawn_car("police", at, (pp - at).angle())
				c.ai = "police"
				c.siren = true
	if lvl == 0:
		for c in cops:
			(c as Car).ai = "traffic"
			(c as Car).siren = false
		return
	# Seen? Any cop within 70 m keeps the heat on; out of sight it cools.
	var near := 999.0
	for c in cops:
		near = minf(near, (c as Node2D).global_position.distance_to(pp))
	if near < 70.0:
		_lost_sight = 0.0
		Game.heat = maxf(Game.heat, Game.STAR_HEAT[lvl])
		# Lifted: on foot next to a stopped cop car, or boxed in a motor.
		var still: bool = Game.player.car == null or absf(Game.player.car.speed) < 1.0
		if near < 5.0 and still:
			_bust_t += dt
			if _bust_t > (1.2 if Game.player.car == null else 3.0):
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
	hud.notify("WASTED", 3.0)
	await get_tree().create_timer(3.0).timeout
	_respawn("Ye wake up in the Royal. The nurse says ye were 'very sweary'. -£100")


func _on_busted() -> void:
	hud.notify("LIFTED", 3.0)
	await get_tree().create_timer(2.5).timeout
	_respawn("A night in the cells at Helen Street. -£150 fine.")


func _respawn(msg: String) -> void:
	var m := Game.player as Mick
	if m.car:
		m.exit_car()
	Game.add_cash(-100 if msg.contains("Royal") else -150)
	Game.clear_wanted()
	m.dead = false
	m.down = false
	m.health = m.max_health
	m.global_position = map.find_open_spot(home_pos + Vector2(3, 3), 0.5, 30.0)
	map.load_around(m.global_position)
	camera.global_position = m.global_position
	camera.reset_smoothing()
	hud.notify(msg, 4.0)


## A shot from `from` along dir: hits the first person or motor in the way.
func shoot(from: Node2D, dir: Vector2, dmg: float) -> void:
	var space := get_world_2d().direct_space_state
	var a := from.global_position + dir * 0.5
	var b := a + dir * 30.0
	var q := PhysicsRayQueryParameters2D.create(a, b, 1 | 2 | 4)
	q.exclude = [from.get_rid()]
	var hit := space.intersect_ray(q)
	var end := b
	if not hit.is_empty():
		end = hit.position
		var col = hit.collider
		if col is Person:
			(col as Person).take_hit(dmg, from)
		elif col is Car:
			(col as Car)._crash(dmg * 0.6)
	_tracers.append([a, end, 0.08])
	sfx("shot")
	witness_crime(from.global_position, 2.0 if from == Game.player else 0.0)


func bark(who: Node2D, text: String) -> void:
	_barks.append([who, Game.clean(text), 2.5])


# --- Day and night -------------------------------------------------------------------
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
	# Mission markers (green M) nearby.
	for m in markers:
		var mp: Vector2 = m[1]
		if mp.distance_to(Game.player.global_position) < 90.0:
			var pulse := 1.6 + sin(Time.get_ticks_msec() * 0.005) * 0.2
			draw_circle(mp, pulse, Color(0.1, 0.9, 0.3, 0.35))
			draw_arc(mp, pulse, 0, TAU, 20, Color(0.1, 1.0, 0.4), 0.15)
			draw_set_transform(mp, 0, Vector2(0.06, 0.06))
			draw_string(f, Vector2(-20, 12), "M", HORIZONTAL_ALIGNMENT_CENTER, 40, 32, Color.WHITE)
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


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


func _process(_dt: float) -> void:
	if Game.mission or Game.player == null or Game.player.dead:
		return
	for m in markers:
		var mp: Vector2 = m[1]
		if Game.player.global_position.distance_to(mp) < 2.4 and Game.player.car == null:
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


static func _tone(secs: float, hz: float, vol: float) -> AudioStreamWAV:
	var n := int(secs * 22050)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / 22050.0
		s[i] = (sin(TAU * hz * t) + 0.4 * sin(TAU * hz * 1.5 * t)) * vol * minf(1.0, (1.0 - float(i) / n) * 4.0)
	return _wav(s)
