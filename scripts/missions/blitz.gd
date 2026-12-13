class_name Blitz
extends Node2D
## Clydebank, 13 March 1941: the world the Buchanan Time Box drops Mick into.
## Draws the night raid over the real map: searchlights, bomber shadows, flak,
## falling bombs (a growing shadow and a whistle, then a crump), craters and
## fires, Anderson shelters, street lamps that need putting out, fuse boxes and
## rubble with folk trapped under it. Missions drive it through `raid`,
## `blackout` and `shelters`; the lamp/fuse/rubble spots come from the
## mission's markers (labels LIGHT, FUSE, RUBBLE).

var raid := 0.0                 # bombs a second (0 = no raid yet)
var blackout := 0.0             # 0 = the town lit up like Blackpool, 1 = every light oot
var shelters: Array = []        # Vector2 positions of Anderson shelters
var safe_zone := 0.0            # no bombs within this many metres of a shelter

var _bombs: Array = []          # [pos, t_left, t_total]
var _fires: Array = []          # [pos, age, size]
var _craters: Array = []        # [pos, r]
var _flak: Array = []           # [pos, age]
var _planes: Array = []         # [pos, dir, age]
var _bomb_t := 3.0
var _plane_t := 2.0
var _rng := RandomNumberGenerator.new()
var _siren: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _whistle: AudioStreamWAV
var _crump: AudioStreamWAV


static var _cache: Array = []


func _ready() -> void:
	_rng.randomize()
	z_index = 7
	z_as_relative = false
	# The sounds are made once and kept (they take a moment on a phone).
	Game.crumb("time box: making the siren")
	if _cache.is_empty():
		_cache = [_siren_sound(), _drone_sound(), _whistle_sound(), _crump_sound()]
	Game.crumb("time box: sounds ready")
	_siren = AudioStreamPlayer.new()
	_siren.stream = _cache[0]
	_siren.volume_db = -9.0
	add_child(_siren)
	_drone = AudioStreamPlayer.new()
	_drone.stream = _cache[1]
	_drone.volume_db = -60.0
	add_child(_drone)
	_drone.play()
	_whistle = _cache[2]
	_crump = _cache[3]


func sirens(on: bool) -> void:
	if on and not _siren.playing:
		_siren.play()
	elif not on:
		_siren.stop()


func _process(dt: float) -> void:
	var pp: Vector2 = Game.player.global_position if Game.player else Vector2.ZERO
	# Bombers droning overhead get louder as the raid builds.
	var want := -60.0 if raid <= 0.0 else lerpf(-20.0, -8.0, clampf(raid, 0.0, 1.0))
	_drone.volume_db = move_toward(_drone.volume_db, want, dt * 12.0)
	# Formations of bomber shadows crossing the town.
	_plane_t -= dt
	if raid > 0.0 and _plane_t <= 0.0:
		_plane_t = _rng.randf_range(5.0, 10.0)
		var dir := Vector2.from_angle(_rng.randf_range(-0.5, 0.5) + PI * 0.1)
		var side := dir.orthogonal()
		var start := pp - dir * 140.0 + side * _rng.randf_range(-50.0, 50.0)
		for k in 3:
			_planes.append([start + side * (k - 1) * 14.0 - dir * absf(k - 1) * 10.0, dir, 0.0])
	for p in _planes:
		p[0] = (p[0] as Vector2) + (p[1] as Vector2) * 34.0 * dt
		p[2] = float(p[2]) + dt
	_planes = _planes.filter(func(p): return float(p[2]) < 9.0)
	# Flak bursting high up (we see the flashes).
	if raid > 0.0 and _rng.randf() < dt * 2.5:
		_flak.append([pp + Vector2(_rng.randf_range(-70, 70), _rng.randf_range(-45, 45)), 0.0])
	for f in _flak:
		f[1] = float(f[1]) + dt
	_flak = _flak.filter(func(f): return float(f[1]) < 0.5)
	# Bombs.
	if raid > 0.0:
		_bomb_t -= dt * raid
		if _bomb_t <= 0.0:
			_bomb_t = _rng.randf_range(0.6, 1.4)
			_drop(pp)
	for b in _bombs:
		b[1] = float(b[1]) - dt
		if float(b[1]) <= 0.0:
			_explode(b[0])
	_bombs = _bombs.filter(func(b): return float(b[1]) > 0.0)
	for f in _fires:
		f[1] = float(f[1]) + dt
	if _fires.size() > 40:
		_fires = _fires.slice(_fires.size() - 40)
	if _craters.size() > 60:
		_craters = _craters.slice(_craters.size() - 60)
	queue_redraw()


func _drop(pp: Vector2) -> void:
	for tries in 6:
		var a := _rng.randf() * TAU
		var close := _rng.randf() < 0.15
		var at := pp + Vector2(cos(a), sin(a)) * (_rng.randf_range(6.0, 12.0) if close else _rng.randf_range(14.0, 75.0))
		var near_shelter := false
		for s in shelters:
			if (s as Vector2).distance_to(at) < safe_zone:
				near_shelter = true
		if near_shelter:
			continue
		var fall := _rng.randf_range(2.0, 2.6)
		_bombs.append([at, fall, fall])
		if at.distance_to(pp) < 45.0:
			_play(_whistle, -6.0)
		return


func _explode(at: Vector2) -> void:
	_play(_crump, -2.0 if at.distance_to(Game.player.global_position) < 50.0 else -10.0)
	Game.main._shake = maxf(Game.main._shake, 0.45 if at.distance_to(Game.player.global_position) < 40.0 else 0.15)
	var in_bld: bool = Game.map.in_building(at)
	if not in_bld:
		_craters.append([at, _rng.randf_range(2.2, 3.4)])
	_fires.append([at, 0.0, _rng.randf_range(1.6, 3.2) * (1.6 if in_bld else 1.0)])
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		if p == null or p.dead:
			continue
		var d := p.global_position.distance_to(at)
		if d > 7.0:
			continue
		if p == Game.player:
			p.take_hit(38.0 * (1.0 - d / 7.0) + 6.0, self)
		elif p is NPC and (p as NPC).state == "follow":
			Game.main.bark(p, ["MAMMY!", "Ah'm no' feart! ...Ah'm a wee bit feart.", "Mister, that wis close!"][_rng.randi() % 3])
		elif not p.down:
			# Folk (and weans) get blown off their feet and shaken, no' killed.
			p.knock_down(2.5)


func _play(s: AudioStream, db: float) -> void:
	var pl := AudioStreamPlayer.new()
	pl.stream = s
	pl.volume_db = db
	add_child(pl)
	pl.play()
	pl.finished.connect(pl.queue_free)


# --- Drawing ---------------------------------------------------------------------
func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var c := cam.get_screen_center_position()
	var tms := Time.get_ticks_msec() * 0.001
	# Craters: scorched rings with rubble.
	for cr in _craters:
		var p: Vector2 = cr[0]
		var r: float = cr[1]
		if p.distance_to(c) > 120.0:
			continue
		draw_circle(p, r * 1.5, Color(0.05, 0.04, 0.03, 0.45))
		draw_circle(p, r, Color(0.12, 0.1, 0.08, 0.95))
		draw_circle(p + Vector2(0.2, 0.3), r * 0.55, Color(0.04, 0.03, 0.03, 1.0))
		for k in 7:
			var ang := float(k) * 0.9 + r
			draw_rect(Rect2(p + Vector2(cos(ang), sin(ang)) * r * 1.15 - Vector2(0.2, 0.2), Vector2(0.45, 0.35)), Color(0.42, 0.33, 0.28))
	# Anderson shelters: corrugated arches half buried in a garden.
	for s in shelters:
		var sp: Vector2 = s
		if sp.distance_to(c) > 150.0:
			continue
		draw_rect(Rect2(sp + Vector2(-2.6, -1.7), Vector2(5.2, 3.4)), Color(0.18, 0.16, 0.12))
		for k in 7:
			var x := -2.2 + k * 0.72
			draw_rect(Rect2(sp + Vector2(x, -1.4), Vector2(0.62, 2.8)), Color(0.36, 0.38, 0.34) if k % 2 == 0 else Color(0.3, 0.32, 0.29))
		draw_rect(Rect2(sp + Vector2(-0.5, 1.3), Vector2(1.0, 0.7)), Color(0.05, 0.05, 0.05))
		draw_rect(Rect2(sp + Vector2(-2.9, -2.0), Vector2(5.8, 0.5)), Color(0.28, 0.4, 0.22, 0.9))
	# Mission spots: lit lamps, fuse boxes, rubble with folk under it.
	if Game.mission is StoryMission:
		for mk in (Game.mission as StoryMission).marks:
			var mp: Vector2 = mk[0]
			if mp.distance_to(c) > 150.0:
				continue
			match str(mk[2]):
				"LIGHT":
					draw_circle(mp + Vector2(0.15, 0.2), 0.3, Color(0, 0, 0, 0.4))
					draw_circle(mp, 0.25, Color(0.15, 0.15, 0.15))
					var fl := 0.85 + 0.15 * sin(tms * 7.0 + mp.x)
					draw_circle(mp, 7.0, Color(1.0, 0.8, 0.4, 0.10 * fl))
					draw_circle(mp, 3.5, Color(1.0, 0.85, 0.5, 0.18 * fl))
					draw_circle(mp, 0.5, Color(1.0, 0.95, 0.75))
				"FUSE":
					draw_rect(Rect2(mp + Vector2(-0.5, -0.7), Vector2(1.0, 1.4)), Color(0.2, 0.25, 0.2))
					draw_rect(Rect2(mp + Vector2(-0.38, -0.55), Vector2(0.76, 1.1)), Color(0.3, 0.36, 0.3))
					draw_rect(Rect2(mp + Vector2(-0.08, -0.35), Vector2(0.16, 0.5)), Color(0.85, 0.15, 0.1))
					draw_circle(mp + Vector2(0, -0.9), 0.15 + 0.08 * sin(tms * 12.0), Color(1, 0.9, 0.3, 0.9))
				"RUBBLE":
					for k in 9:
						var ang2 := float(k) * 2.1
						var rr := 0.6 + fmod(float(k) * 0.37, 1.0) * 1.3
						draw_rect(Rect2(mp + Vector2(cos(ang2), sin(ang2)) * rr - Vector2(0.4, 0.3), Vector2(0.8, 0.6)), Color(0.5, 0.36, 0.3).darkened(fmod(float(k) * 0.23, 0.4)))
					var wave := sin(tms * 6.0) * 0.25
					draw_line(mp + Vector2(0.3, 0), mp + Vector2(0.6, -0.7 + wave), Color(0.85, 0.7, 0.6), 0.18)
	# Falling bombs: a shadow that grows and darkens until it lands.
	for b in _bombs:
		var bp: Vector2 = b[0]
		var k2 := 1.0 - float(b[1]) / float(b[2])
		draw_circle(bp, 0.5 + k2 * 2.5, Color(0, 0, 0, 0.15 + 0.4 * k2))
		draw_arc(bp, 7.0, 0, TAU, 28, Color(1, 0.2, 0.1, 0.25 + 0.35 * k2 * (0.5 + 0.5 * sin(tms * 20.0))), 0.18)
	# Fires: flickering flames with smoke rolling off downwind.
	for f in _fires:
		var fp: Vector2 = f[0]
		if fp.distance_to(c) > 130.0:
			continue
		var age: float = f[1]
		var sz: float = f[2] * clampf(age * 2.0, 0.2, 1.0) * (1.0 if age < 50.0 else maxf(0.3, 1.0 - (age - 50.0) / 40.0))
		for k in 4:
			var ph := fmod(tms * 0.35 + float(k) * 0.25 + fp.x * 0.1, 1.0)
			draw_circle(fp + Vector2(3.0, -2.0) * ph * sz, sz * (0.8 + ph * 1.8), Color(0.12, 0.11, 0.1, 0.45 * (1.0 - ph)))
		for k in 6:
			var fl2 := 0.6 + 0.4 * sin(tms * (11.0 + k) + float(k) * 1.3 + fp.y)
			var off := Vector2(cos(float(k) * 1.1), sin(float(k) * 1.1)) * sz * 0.45
			draw_circle(fp + off, sz * (0.35 + 0.2 * fl2), Color(1.0, 0.35 + 0.3 * fl2, 0.05, 0.85))
		draw_circle(fp, sz * 0.3, Color(1.0, 0.92, 0.55, 0.95))
		draw_circle(fp, sz * 3.5, Color(1.0, 0.45, 0.1, 0.08))
	# Flak flashes.
	for fk in _flak:
		var t: float = fk[1]
		draw_circle(fk[0], 1.0 + t * 6.0, Color(1, 0.95, 0.8, 0.5 * (1.0 - t * 2.0)))
	# Bomber shadows high above.
	for pl in _planes:
		var pp2: Vector2 = pl[0]
		var d2: Vector2 = pl[1]
		var sd := d2.orthogonal()
		var sh := Color(0, 0, 0, 0.32)
		draw_colored_polygon(PackedVector2Array([pp2 + d2 * 5.5, pp2 + sd * 0.8, pp2 - d2 * 5.0, pp2 - sd * 0.8]), sh)
		draw_colored_polygon(PackedVector2Array([pp2 + d2 * 0.8 + sd * 9.0, pp2 + d2 * 1.6, pp2 + d2 * 0.8 - sd * 9.0, pp2 - d2 * 0.6 - sd * 8.5, pp2 - d2 * 0.6 + sd * 8.5]), sh)
	# Searchlights sweeping the sky from round the town.
	if raid > 0.0:
		for k in 4:
			var o := c + Vector2.from_angle(float(k) * 1.6 + 0.4) * 70.0
			var ang3 := sin(tms * (0.18 + 0.05 * k) + float(k) * 2.0) * 1.2 + float(k) * 1.6 + PI
			var dir := Vector2.from_angle(ang3)
			var sd2 := dir.orthogonal()
			var hot := Color(0.85, 0.9, 1.0, 0.13)
			var cold := Color(0.85, 0.9, 1.0, 0.0)
			draw_polygon(PackedVector2Array([o - sd2 * 0.6, o + dir * 150.0 - sd2 * 6.0, o + dir * 150.0 + sd2 * 6.0, o + sd2 * 0.6]), PackedColorArray([hot, cold, cold, hot]))


# --- Sounds (made here, nae samples) -------------------------------------------
static func _siren_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 8
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / rate
		var f := 300.0 + 260.0 * (0.5 - 0.5 * cos(t / 8.0 * TAU))
		ph += f / rate
		s[i] = (sin(ph * TAU) * 0.6 + sin(ph * TAU * 2.0) * 0.15) * 0.5
	var w := Main._wav(s)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


static func _drone_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := rate * 4
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / rate
		var a := fmod(t * 82.0, 1.0) * 2.0 - 1.0
		var b := fmod(t * 84.5, 1.0) * 2.0 - 1.0
		s[i] = (a + b) * 0.18 * (0.8 + 0.2 * sin(t * TAU * 0.5))
	var w := Main._wav(s)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	return w


static func _whistle_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.8)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / n
		ph += lerpf(1500.0, 500.0, t) / rate
		s[i] = sin(ph * TAU) * 0.35 * minf(1.0, t * 4.0)
	return Main._wav(s)


static func _crump_sound() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 1.6)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / n
		lp += (randf() * 2.0 - 1.0 - lp) * 0.04
		s[i] = lp * 4.0 * pow(1.0 - t, 2.5) + sin(t * 40.0 * TAU * (1.0 - t * 0.5)) * 0.5 * pow(1.0 - t, 4.0)
	return Main._wav(s)
