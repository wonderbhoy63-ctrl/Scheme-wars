class_name StoryMission
extends Node
## Runs one story mission written as data (see StoryData). Each step is a
## Dictionary with one action key; steps run in order and the mission fails
## if a step's fail condition hits (timer, target escapes, Mick dies, ...).
##
## Step keys:
##   say: [[speaker, line], ...]            subtitles, one after another
##   cut: [shot, ...]                         in-engine cutscene (Cutscene.play)
##   title: "CHAPTER 2\nGONNAE NO' DAE THAT"  big notice
##   spawn: id, kind, at, look/name/weapon/hostile/walk_to/one_punch
##   car: id, type, at, yaw                   park a vehicle
##   goto: place, radius, obj, time, vehicle  walk/drive to a marker (optional timer)
##   enter: id, obj                           get into vehicle `id`
##   fight: [ids], obj                        until all are down, dead or fled
##   chase: id (vehicle), to, obj             follow a getaway driver until it stops
##   escort: [ids], to, obj, time             people follow Mick to a marker
##   lights: n, around, radius, obj, time     put out n street lights (Blitz)
##   lose_polis: obj                          until the stars are gone
##   wanted: n                                set the wanted level
##   wait: seconds,  cash: n,  flag: name,  give: [weapon, ammo],  outfit: id
##   behaviour: n,  despawn: [ids],  weather: state,  time_of_day: hour,  teleport: place

signal done(passed: bool)

var id := ""
var def: Dictionary = {}
var actors := {}
var _blips: Array = []
var _markers: Array = []
var _failed := false
var _fail_why := ""
var _deadline := -1.0
var _rng := RandomNumberGenerator.new()


static func start(host: Node, mission_id: String) -> StoryMission:
	var m := StoryMission.new()
	m.id = mission_id
	m.def = StoryData.MISSIONS[mission_id]
	m.name = "Mission_" + mission_id
	host.add_child(m)
	m._run()
	return m


func _ready() -> void:
	_rng.randomize()
	Events.player_died.connect(func() -> void: _fail("Ye got wasted."))
	Events.player_busted.connect(func() -> void: _fail("Ye got lifted."))


func _process(dt: float) -> void:
	if _deadline >= 0.0 and not _failed:
		_deadline -= dt
		if _deadline <= 0.0:
			_fail(def.get("timeout_line", "Oot o' time."))


# --- Places ----------------------------------------------------------------------
## A place is a landmark name, "home", "mick" (where Mick is), "near:<landmark>:dx:dz",
## or a Vector3.
static func place(p) -> Vector3:
	var city = Game.city
	if p is Vector3:
		return city.find_open_spot(p, 0.8, 40.0)
	var s: String = str(p)
	if s == "home":
		return Game.main.home_pos
	if s == "mick":
		return Game.player.global_position
	if s.begins_with("ahead:"):
		var dist := float(s.split(":")[1])
		var f: Vector3 = -Game.player.model.global_basis.z
		f.y = 0.0
		return city.find_open_spot(Game.player.global_position + f.normalized() * dist, 0.8, 30.0)
	if s.begins_with("near:"):
		var parts := s.split(":")
		var base: Vector3 = Game.main.home_pos if parts[1] == "home" else (Game.player.global_position if parts[1] == "mick" else city.landmark(parts[1]))
		return city.find_open_spot(base + Vector3(float(parts[2]), 0, float(parts[3])), 0.8, 40.0)
	if s.begins_with("road:"):
		# Nearest road lane to a landmark (for parked cars).
		var base2: Vector3 = place(s.substr(5))
		var hit := RoadNet.nearest(Vector2(base2.x, base2.z), 120.0)
		if not hit.is_empty():
			return RoadNet.lane_point(hit[0], hit[1], 1)
		return base2
	if s.begins_with("geo:"):
		var g := s.split(":")
		return city.find_open_spot(city.geo(float(g[1]), float(g[2])), 0.8, 60.0)
	return city.find_open_spot(city.landmark(s), 0.8, 60.0)


# --- Runner ---------------------------------------------------------------------
func _run() -> void:
	await get_tree().process_frame
	var steps: Array = def.steps
	for st in steps:
		if _failed or not is_inside_tree():
			return
		await _step(st)
		if _failed:
			return
	_pass()


func _step(st: Dictionary) -> void:
	var hud = Game.hud
	if st.has("title"):
		hud.notify(st.title, 4.0)
		if Game.audio:
			Game.audio.play("click")
		await get_tree().create_timer(1.5).timeout
	elif st.has("say"):
		for line in st.say:
			if _failed:
				return
			var txt: String = line[1]
			var secs: float = clampf(1.6 + txt.length() * 0.055, 2.2, 6.0)
			hud.say(line[0], txt, secs)
			await get_tree().create_timer(secs + 0.15).timeout
	elif st.has("cut"):
		await Cutscene.play(Game.main, _resolve_shots(st.cut))
	elif st.has("wait"):
		await get_tree().create_timer(float(st.wait)).timeout
	elif st.has("fade"):
		# Fade to black with a caption (the polite way to skip a bit).
		hud.fade(1.2)
		await get_tree().create_timer(1.3).timeout
		hud.notify(str(st.fade), 1.4)
		await get_tree().create_timer(1.5).timeout
	elif st.has("spawn"):
		_spawn(st)
	elif st.has("car"):
		var at: Vector3 = place(st.get("at", "mick"))
		var v: Vehicle = Game.main.spawner.spawn(st.get("type", "hatchback"), at + Vector3(0, 0.4, 0), deg_to_rad(float(st.get("yaw", 0.0))))
		actors[st.car] = v
	elif st.has("goto"):
		await _goto(st)
	elif st.has("enter"):
		var v2: Vehicle = actors.get(st.enter)
		_objective(st.get("obj", "Get in the motor"))
		var b := _blip(v2.global_position, "V")
		while not _failed and is_instance_valid(v2) and Game.player.vehicle != v2:
			b.pos = v2.global_position
			await get_tree().create_timer(0.25).timeout
		_unblip(b)
	elif st.has("fight"):
		await _fight(st)
	elif st.has("chase"):
		await _chase(st)
	elif st.has("escort"):
		await _escort(st)
	elif st.has("lights"):
		await _lights(st)
	elif st.has("lose_polis"):
		_objective(st.get("obj", "Lose the polis"))
		while not _failed and Game.wanted_level > 0:
			await get_tree().create_timer(0.3).timeout
	elif st.has("wanted"):
		var lvl := int(st.wanted)
		Game.wanted.heat = WantedSystem.THRESHOLDS[lvl]
		Game.wanted._set_level(lvl)
	elif st.has("cash"):
		Game.add_cash(int(st.cash))
		if Game.audio:
			Game.audio.play("cash")
	elif st.has("flag"):
		Game.flags[st.flag] = true
	elif st.has("give"):
		if st.give[0] == "armour":
			Game.player.armour = 100.0
		else:
			Game.player.give_weapon(st.give[0], int(st.give[1]))
	elif st.has("pint"):
		_objective(st.get("obj", ""))
		var tries := 0
		while not _failed:
			var pg := PintGame.new()
			pg.pints = int(st.pint)
			Game.hud.add_child(pg)
			var ok: bool = await pg.finished
			if ok:
				break
			tries += 1
			Game.hud.say("AMY", ["That's a puddle, no' a pint. Again.", "Ye've spilled mair than ye've carried. Go on, again."][tries % 2], 3.0)
			await get_tree().create_timer(3.2).timeout
	elif st.has("ending"):
		await _ending()
	elif st.has("outfit"):
		if not Game.owned_outfits.has(st.outfit):
			Game.owned_outfits.append(st.outfit)
		Wardrobe.wear(st.outfit)
	elif st.has("unlock_outfit"):
		if not Game.owned_outfits.has(st.unlock_outfit):
			Game.owned_outfits.append(st.unlock_outfit)
	elif st.has("behaviour"):
		if Game.behaviour:
			Game.behaviour.add(float(st.behaviour), def.title)
	elif st.has("despawn"):
		for a in st.despawn:
			var n = actors.get(a)
			if n != null and is_instance_valid(n):
				(n as Node).queue_free()
			actors.erase(a)
	elif st.has("weather"):
		if Game.weather and Game.weather.has_method("set_state"):
			Game.weather.set_state(st.weather)
	elif st.has("time_of_day"):
		Game.time_of_day = float(st.time_of_day)
	elif st.has("teleport"):
		var tp: Vector3 = place(st.teleport)
		Game.hud.fade(0.6, Color.BLACK)
		await get_tree().create_timer(0.65).timeout
		if Game.player.vehicle:
			Game.player.exit_vehicle()
		Game.player.global_position = tp + Vector3(0, 0.3, 0)
		Game.city.load_around(tp)
	elif st.has("objective"):
		_objective(st.objective)


func _objective(t: String) -> void:
	Events.objective_changed.emit(t)


func _blip(p: Vector3, label: String, col := Color(1.0, 0.85, 0.1)) -> Dictionary:
	var b := {"pos": p, "color": col, "label": label}
	Game.hud.minimap.blips.append(b)
	_blips.append(b)
	return b


func _unblip(b: Dictionary) -> void:
	if Game.hud.minimap.blips.has(b):
		Game.hud.minimap.blips.erase(b)
	_blips.erase(b)


func _resolve_shots(shots: Array) -> Array:
	# Shots may name places for from/to/look, offset by [dx, dy, dz].
	var out: Array = []
	for sh in shots:
		var d: Dictionary = sh.duplicate()
		for k in ["from", "to", "look"]:
			if d.has(k) and d[k] is Array:
				var a: Array = d[k]
				var base: Vector3 = Game.player.global_position if str(a[0]) == "mick" else (actors[a[0]].global_position if actors.has(a[0]) and is_instance_valid(actors[a[0]]) else place(a[0]))
				d[k] = base + Vector3(float(a[1]), float(a[2]), float(a[3]))
		out.append(d)
	return out


func _spawn(st: Dictionary) -> void:
	var at: Vector3 = place(st.get("at", "near:mick:6:0"))
	var n := NPC.new()
	n.setup_kind(st.get("kind", "punter"), _rng)
	if st.has("name"):
		n.display_name = st.name
	if st.has("weapon"):
		n.weapon = st.weapon
	Game.main.add_child(n)
	n.global_position = at + Vector3(_rng.randf_range(-1.5, 1.5), 0.3, _rng.randf_range(-1.5, 1.5))
	if st.has("look"):
		var l: Dictionary = st.look
		n.model.apply_look(l)
	elif st.has("colors"):
		n.model.recolor(st.colors[0], st.colors[1])
	if st.has("weapon") and st.weapon != "fists":
		n.model.set_weapon(st.weapon)
	n.one_punch = st.get("one_punch", false)
	if st.get("hostile", false):
		n.attack(Game.player)
	if st.has("walk_to"):
		n.walk_to = place(st.walk_to)
		n._set_state("walk")
	if st.get("face_mick", false):
		n.face = Game.player
	actors[st.spawn] = n


func _goto(st: Dictionary) -> void:
	var p: Vector3 = place(st.goto)
	var r: float = float(st.get("radius", 4.0))
	var col := Color(1.0, 0.85, 0.1)
	var m := MissionMarker.make(Game.main, p, "", col)
	_markers.append(m)
	var b := _blip(p, st.get("label", "!"))
	if st.has("time"):
		_deadline = float(st.time)
	var base_obj: String = st.get("obj", "Go to the marker")
	Game.gps.set_target(p, base_obj) if Game.gps and st.get("gps", true) else null
	while not _failed:
		var pp: Vector3 = Game.player.global_position
		var d := Vector2(pp.x - p.x, pp.z - p.z).length()
		var ok := d < r + (3.0 if Game.player.vehicle else 0.0)
		if st.get("on_foot", false) and Game.player.vehicle:
			ok = false
		if ok:
			break
		if _deadline >= 0.0:
			var secs := maxi(0, int(ceil(_deadline)))
			_objective("%s  %d:%02d" % [base_obj, secs / 60, secs % 60])
		else:
			_objective(base_obj)
		await get_tree().create_timer(0.2).timeout
	_deadline = -1.0
	if Game.gps:
		Game.gps.clear()
	_unblip(b)
	if is_instance_valid(m):
		m.queue_free()
	_markers.erase(m)


func _alive(n) -> bool:
	return n != null and is_instance_valid(n) and not n.dead and not n.down and n.state != "flee"


func _fight(st: Dictionary) -> void:
	var ids: Array = st.fight
	_objective(st.get("obj", "Sort them oot"))
	for a in ids:
		var n = actors.get(a)
		if n and is_instance_valid(n) and not n.dead:
			n.attack(Game.player)
	var bl: Dictionary = {}
	while not _failed:
		var left := 0
		var any_pos := Vector3.ZERO
		for a in ids:
			var n = actors.get(a)
			if _alive(n):
				left += 1
				any_pos = n.global_position
				# Anyone wandering off gets back in.
				if n.state != "fight":
					n.attack(Game.player)
		if left == 0:
			break
		if bl.is_empty():
			bl = _blip(any_pos, "X", Color(0.9, 0.15, 0.15))
		else:
			bl.pos = any_pos
		_objective("%s (%d left)" % [st.get("obj", "Sort them oot"), left])
		await get_tree().create_timer(0.3).timeout
	if not bl.is_empty():
		_unblip(bl)


## A getaway driver heads for `to`. Keep up: more than 220 m back for 15 s and it's over.
## Ends when they get there with Mick close, or the motor is wrecked.
func _chase(st: Dictionary) -> void:
	var v: Vehicle = actors.get(st.chase)
	var dest: Vector3 = place(st.to)
	var path := Route.plan(v.global_position, dest)
	var drv := AIDriver.new()
	drv.name = "GetawayDriver"
	add_child(drv)
	drv.cruise = float(st.get("speed", 17.0))
	drv.patience = 0.3
	drv.start(v, path)
	var b := _blip(v.global_position, "!", Color(0.9, 0.2, 0.2))
	var lost := 0.0
	var obj: String = st.get("obj", "Chase them")
	var start_hp: float = v.health
	while not _failed:
		if not is_instance_valid(v):
			break
		b.pos = v.global_position
		var d: float = v.global_position.distance_to(Game.player.global_position)
		_objective("%s  (%d m)" % [obj, int(d)])
		if d > 220.0:
			lost += 0.25
			if lost >= 5.0 and fmod(lost, 5.0) < 0.25:
				Events.notify.emit("Ye're losin' them! Get after them!", 2.0)
			if lost > 15.0:
				_fail(st.get("lost_line", "They got away."))
				break
		else:
			lost = 0.0
		var wrecked: bool = v.health < start_hp * 0.35
		if wrecked or (drv.done and d < 45.0):
			break
		if drv.done and d >= 45.0:
			# Waiting at the end for Mick to catch up (he's close behind).
			pass
		await get_tree().create_timer(0.25).timeout
	_unblip(b)
	if is_instance_valid(drv):
		if is_instance_valid(v) and v.driver == drv:
			v.set_driver(null)
			v.throttle = 0.0
			v.brake = 1.0
		drv.queue_free()


## People follow Mick (walking fast) to a marker.
func _escort(st: Dictionary) -> void:
	var ids: Array = st.escort
	var p: Vector3 = place(st.to)
	var m := MissionMarker.make(Game.main, p, "", Color(0.3, 0.8, 1.0))
	_markers.append(m)
	var b := _blip(p, "S", Color(0.3, 0.8, 1.0))
	if st.has("time"):
		_deadline = float(st.time)
	var obj: String = st.get("obj", "Get them tae safety")
	while not _failed:
		var pp: Vector3 = Game.player.global_position
		var safe := 0
		var total := 0
		for a in ids:
			var n = actors.get(a)
			if n == null or not is_instance_valid(n) or n.dead:
				continue
			total += 1
			var np: Vector3 = n.global_position
			if Vector2(np.x - p.x, np.z - p.z).length() < 5.0:
				safe += 1
				n.walk_to = p
				continue
			if np.distance_to(pp) < 14.0:
				n.walk_speed = 3.4
				n.walk_to = pp + (np - pp).normalized() * 1.8
				if n.state != "walk":
					n._set_state("walk")
		if total > 0 and safe >= total:
			break
		if total == 0:
			_fail("Naebody made it.")
			break
		var tail := ""
		if _deadline >= 0.0:
			tail = "  %d:%02d" % [int(_deadline) / 60, int(_deadline) % 60]
		_objective("%s (%d/%d safe)%s" % [obj, safe, total, tail])
		await get_tree().create_timer(0.25).timeout
	_deadline = -1.0
	_unblip(b)
	if is_instance_valid(m):
		m.queue_free()


## Walk up to each burning street light to put it out (or cut the fuse).
func _lights(st: Dictionary) -> void:
	var n := int(st.lights)
	var centre: Vector3 = place(st.get("around", "mick"))
	var rad: float = float(st.get("radius", 70.0))
	var spots: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + _rng.randf_range(-0.3, 0.3)
		var at: Vector3 = Game.city.find_open_spot(centre + Vector3(cos(a), 0, sin(a)) * rad * _rng.randf_range(0.5, 1.0), 0.8, 30.0)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(1.0, 0.8, 0.45)
		lamp.light_energy = 3.0
		lamp.omni_range = 9.0
		Game.main.add_child(lamp)
		lamp.global_position = at + Vector3(0, 4.0, 0)
		var mk := MissionMarker.make(Game.main, at, "", Color(1.0, 0.6, 0.2))
		_markers.append(mk)
		spots.append([at, lamp, mk, _blip(at, "L", Color(1.0, 0.6, 0.2))])
	if st.has("time"):
		_deadline = float(st.time)
	var obj: String = st.get("obj", "Put oot the lights")
	while not _failed:
		var left := 0
		for sp in spots:
			if sp[1] == null:
				continue
			var at2: Vector3 = sp[0]
			if Game.player.global_position.distance_to(at2) < 3.5:
				(sp[1] as Node).queue_free()
				sp[1] = null
				if is_instance_valid(sp[2]):
					(sp[2] as Node).queue_free()
				_unblip(sp[3])
				if Game.audio:
					Game.audio.play("click")
				Events.notify.emit("Light oot.", 1.0)
			else:
				left += 1
		if left == 0:
			break
		var tail := ""
		if _deadline >= 0.0:
			tail = "  %d:%02d" % [int(_deadline) / 60, int(_deadline) % 60]
		_objective("%s (%d left)%s" % [obj, left, tail])
		await get_tree().create_timer(0.2).timeout
	_deadline = -1.0
	for sp in spots:
		if sp[1] != null and is_instance_valid(sp[1]):
			(sp[1] as Node).queue_free()


## The finale's choice, then the epilogue.
func _ending() -> void:
	var pick := [0]
	var waiting := [true]
	Game.hud.ask("Kerr's ledger, Tam's stash. Whit noo?", ["The Papers (hand the ledger tae a journalist)", "The Money (take Tam's stash an' go)"], func(i: int) -> void:
		pick[0] = i
		waiting[0] = false, 120.0)
	while waiting[0]:
		await get_tree().create_timer(0.2).timeout
	var lines: Array
	if pick[0] == 0:
		lines = [["", "Kerr goes doon. Tam goes doon. Mick does eighteen month."], ["", "Shannon visits every week an' reads him her essays."], ["", "Da's old cab is waitin' at the gate. Shannon's drivin'. Meter runnin', for a laugh."], ["MICK", "Best day o' my life, that. Lasted aboot eleven minutes."]]
		Game.flags["ending"] = "papers"
	else:
		lines = [["", "Mick takes Tam's stash an' drives aff. Shannon refuses tae come."], ["AMY", "Spain? Ah'm a goth, Mick. Ah'll burst intae flames."], ["", "A beach in Spain. Sunburnt tae a crisp. The Clovers on a pub telly. They lose 4-0."], ["MICK", "Aye. Sounds aboot right."]]
		Game.flags["ending"] = "money"
	for l in lines:
		Game.hud.say(l[0], l[1], 4.0)
		await get_tree().create_timer(4.2).timeout
	# The guid ending: a man who saved a stag, a neighbour, four weans in 1941
	# and the Duke's cone becomes the most popular man in Scotland.
	var guid: float = Game.behaviour.value if Game.behaviour else 0.0
	if guid >= 30.0:
		var fm := [["GLESGALIVE", "Clydebank man who brought doon a bent polis an' a crime firm is the most-watched video in Scotland."], ["", "The Key to the City. Then a by-election. Then a landslide."], ["FIRST MINISTER MICK REID", "People o' Scotland. I've got one thing tae say."], ["FIRST MINISTER MICK REID", "We're no' daein' 45 per cent again. Here's tae us. Wha's like us? Damn few. An' they're aw deid."], ["AMY", "That's no' a policy, Mick."], ["THOMAS", "Bravo, Mick! Alba gu bràth!"]]
		for l in fm:
			Game.hud.say(l[0], l[1], 4.5)
			await get_tree().create_timer(4.7).timeout
		Game.flags["first_minister"] = true
	Game.flags["game_complete"] = true
	Game.hud.notify("THE END\n(Free roam carries on. Glasgow's still here.)", 6.0)


# --- End ------------------------------------------------------------------------
func _cleanup() -> void:
	for b in _blips.duplicate():
		_unblip(b)
	for m in _markers:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_markers.clear()
	if Game.gps:
		Game.gps.clear()
	# Leave the people and motors in the world: they wander off naturally,
	# but anything still hostile calms down.
	for a in actors.values():
		if a is NPC and is_instance_valid(a):
			var n: NPC = a
			n.one_punch = false
			if n.state == "fight":
				n.target = null
				n.hostile_to_player = false
				n._set_state("walk")
			n.get_tree().create_timer(40.0).timeout.connect(func() -> void:
				if is_instance_valid(n):
					n.queue_free())


func _fail(why: String) -> void:
	if _failed:
		return
	_failed = true
	_deadline = -1.0
	_cleanup()
	print("Mission failed: ", why)
	Game.hud.notify("MISSION FAILED\n" + why, 5.0)
	Events.mission_failed.emit(id)
	Events.objective_changed.emit("")
	done.emit(false)
	queue_free()


func _pass() -> void:
	_cleanup()
	var reward := int(def.get("reward", 0))
	if reward > 0:
		Game.add_cash(reward)
	Game.flags["done_" + id] = true
	var msg := "MISSION PASSED\n" + str(def.title).to_upper()
	if reward > 0:
		msg += "\n+£%d" % reward
	Game.hud.notify(msg, 5.0)
	if Game.audio:
		Game.audio.play("cash")
	Events.mission_passed.emit(id)
	Events.objective_changed.emit("")
	SaveGame.save()
	done.emit(true)
	queue_free()
