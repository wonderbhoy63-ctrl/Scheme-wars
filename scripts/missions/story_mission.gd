class_name StoryMission
extends Node
## Runs one story mission written as data (see StoryData). Each step is a
## Dictionary with one action key; steps run in order and the mission fails
## if a step's fail condition hits (timer, target escapes, Mick dies, ...).
##
## Step keys:
##   say: [[speaker, line], ...]            subtitles, one after another (tap to skip)
##   title: "CHAPTER 2\nGONNAE NO' DAE THAT"  big notice
##   spawn: id, kind, at, look/name/weapon/hostile/walk_to/one_punch/face_mick/panic
##   car: id, type, at, yaw                   park a motor
##   goto: place, radius, obj, time, on_foot  walk/drive to a marker (optional timer)
##   enter: id, obj                           get into motor `id`
##   fight: [ids], obj                        until all are down, dead or fled
##   knock: id, obj                           punch one person over
##   flee: [ids]                              they leg it
##   chase: id (motor), to, speed, obj        follow a getaway driver until it stops
##   escort: [ids], to, obj, time             people follow Mick to a marker
##   lights: n, around, radius, obj, time     put out n street lights (Blitz)
##   era: "1941" | ""                         step through the Time Box (Blitz world on/off)
##   raid: n                                  bombs a second (0 stops the raid)
##   sirens: true|false                       air-raid sirens
##   shelter: id, at                          an Anderson shelter (escort to "spot:<id>")
##   fuses: n, around, radius, hold, obj, time  pull master switches (stand at each)
##   rubble: n, around, radius, hold, obj, time dig folk oot (they run tae a shelter)
##   lose_polis: obj                          until the stars are gone
##   wanted: n                                set the wanted level
##   wait, cash, flag, give, outfit, unlock_outfit, behaviour, despawn,
##   weather, time_of_day, teleport, objective, fade, pint, ending, look

signal done(passed: bool)

## Outfits as look changes on Mick (2D: colours on the wee man).
const OUTFITS := {
	"suit": {"jacket": Color(0.1, 0.1, 0.13), "trousers": Color(0.1, 0.1, 0.13)},
	"goth": {"jacket": Color(0.04, 0.04, 0.05), "trousers": Color(0.04, 0.04, 0.05)},
	"hivis": {"jacket": Color(0.95, 0.85, 0.05), "trousers": Color(0.15, 0.15, 0.2)},
	"arp": {"jacket": Color(0.2, 0.22, 0.25), "trousers": Color(0.2, 0.22, 0.25), "hat": "helmet", "hat_col": Color(0.1, 0.1, 0.1)},
	"trackie": {"jacket": Color(0.55, 0.55, 0.58), "trousers": Color(0.55, 0.55, 0.58)},
	"gallifreyan": {"jacket": Color(0.45, 0.15, 0.12), "scarf": Color(0.85, 0.55, 0.2)},
}

var id := ""
var def: Dictionary = {}
var actors := {}
var marks: Array = []           # [pos, color, label] shown on screen, map and arrows
var _failed := false
var _deadline := -1.0
var _rng := RandomNumberGenerator.new()
var _spots := {}                # named places set by steps (Blitz shelters)
var _lights_total := 0          # Blitz blackout progress: street lights + fuses
var _lights_out := 0


static func start(host: Node, mission_id: String, custom := {}) -> StoryMission:
	var m := StoryMission.new()
	m.id = mission_id
	m.def = custom if not custom.is_empty() else StoryData.MISSIONS[mission_id]
	m.name = "Mission_" + mission_id
	Game.mission = m
	host.add_child(m)
	m._run()
	return m


func _ready() -> void:
	_rng.randomize()
	Game.player_died.connect(_on_died)
	Game.player_busted.connect(_on_busted)
	Game.step("mission " + id)


func _on_died() -> void:
	_fail("Ye got wasted.")


func _on_busted() -> void:
	_fail("Ye got lifted.")


func _process(dt: float) -> void:
	if _deadline >= 0.0 and not _failed:
		_deadline -= dt
		if _deadline <= 0.0:
			_fail(_timeout_line)


var _timeout_line := "Oot o' time."
var pint_sway := 9.0            # where the swinging pint is now (tests read it)


# --- Places ----------------------------------------------------------------------
## A place is a landmark name, "home", "mick", "near:<landmark|home|mick>:dx:dz",
## "road:<place>", "ahead:<m>", "geo:lon:lat", or a Vector2.
static func place(p) -> Vector2:
	var map: Map2D = Game.map
	if p is Vector2:
		return map.find_open_spot(p, 0.6, 40.0)
	var s: String = str(p)
	if s == "home":
		return Game.main.home_pos
	if s == "mick":
		return Game.player.global_position
	if s.begins_with("ahead:"):
		var dist := float(s.split(":")[1])
		var f := Vector2.from_angle(Game.player.facing)
		return map.find_open_spot(Game.player.global_position + f * dist, 0.6, 30.0)
	if s.begins_with("near:"):
		var parts := s.split(":")
		var base: Vector2
		if parts[1] == "home":
			base = Game.main.home_pos
		elif parts[1] == "mick":
			base = Game.player.global_position
		else:
			base = map.landmark(parts[1])
		return map.find_open_spot(base + Vector2(float(parts[2]), float(parts[3])), 0.6, 40.0)
	if s.begins_with("pave:"):
		# On a pavement near the place, so it's never stuck in a walled-in back court.
		return pave_near(place(s.substr(5)))
	if s.begins_with("road:"):
		var base2: Vector2 = place(s.substr(5))
		var hit := RoadNet.nearest(base2, 120.0)
		if not hit.is_empty():
			return RoadNet.lane_point(hit[0], hit[1], 1)
		return base2
	if s.begins_with("geo:"):
		var g := s.split(":")
		return map.find_open_spot(map.geo(float(g[1]), float(g[2])), 0.6, 60.0)
	return map.find_open_spot(map.landmark(s), 0.6, 60.0)


static func pave_near(v: Vector2) -> Vector2:
	var hp := RoadNet.nearest(v, 120.0, false)
	if not hp.is_empty():
		return Game.map.find_open_spot(RoadNet.pavement_point(hp[0], hp[1], 1), 0.5, 10.0)
	return v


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


func _wait(secs: float) -> void:
	await get_tree().create_timer(secs).timeout


func _step(st: Dictionary) -> void:
	var hud: HUD = Game.hud
	if st.has("title"):
		hud.notify(st.title, 4.0)
		Game.main.sfx("blip")
		await _wait(1.8)
	elif st.has("say"):
		for line in st.say:
			if _failed:
				return
			await hud.say_wait(line[0], line[1])
			await _wait(0.12)
	elif st.has("wait"):
		await _wait(float(st.wait))
	elif st.has("fade"):
		hud.fade(1.0)
		await _wait(0.8)
		hud.notify(str(st.fade), 2.0)
		await _wait(2.2)
		hud.fade(0.0)
	elif st.has("spawn"):
		_spawn(st)
	elif st.has("car"):
		var at: Vector2 = place(st.get("at", "mick"))
		var yaw := deg_to_rad(float(st.get("yaw", 0.0)))
		var hit := RoadNet.nearest(at, 30.0)
		if not hit.is_empty() and not st.has("yaw"):
			var t: Vector2 = RoadNet.sample(hit[0], hit[1])[1]
			yaw = t.angle()
		var c: Car = Game.main.spawn_car(st.get("type", "hatchback"), at, yaw)
		c.ai = "parked"
		actors[st.car] = c
	elif st.has("goto"):
		await _goto(st)
	elif st.has("enter"):
		var v: Car = actors.get(st.enter)
		_objective(st.get("obj", "Get in the motor (MOTOR button)"))
		var mk := [v.global_position, Color(0.3, 0.8, 1.0), "MOTOR"]
		marks.append(mk)
		while not _failed and is_instance_valid(v) and Game.player.car != v:
			mk[0] = v.global_position
			await _wait(0.2)
		marks.erase(mk)
	elif st.has("fight"):
		await _fight(st.fight, st.get("obj", "Sort them oot"))
	elif st.has("knock"):
		await _fight([st.knock], st.get("obj", "Put him on the deck"), false)
	elif st.has("flee"):
		for a in st.flee:
			var n = actors.get(a)
			if n is NPC and is_instance_valid(n):
				(n as NPC).hostile_to_player = false
				(n as NPC).state = "flee"
	elif st.has("look"):
		var n2 = actors.get(st.look)
		if n2 is Person and is_instance_valid(n2):
			for k in st.set:
				(n2 as Person).look[k] = st.set[k]
			if n2 is NPC and (n2 as NPC).state == "panic":
				(n2 as NPC).state = "stand"
	elif st.has("chase"):
		await _chase(st)
	elif st.has("escort"):
		await _escort(st)
	elif st.has("lights"):
		await _lights(st)
	elif st.has("era"):
		hud.fade(1.0)
		await _wait(0.7)
		Game.main.set_era(str(st.era))
		await _wait(0.3)
		hud.fade(0.0)
	elif st.has("raid"):
		if Game.main.blitz:
			Game.main.blitz.raid = float(st.raid)
	elif st.has("sirens"):
		if Game.main.blitz:
			Game.main.blitz.sirens(bool(st.sirens))
	elif st.has("shelter"):
		var sp: Vector2 = place(st.get("at", "near:mick:30:30"))
		_spots[st.shelter] = sp
		if Game.main.blitz:
			Game.main.blitz.shelters.append(sp)
			Game.main.blitz.safe_zone = 22.0
	elif st.has("fuses"):
		await _hold_spots(st, "FUSE", int(st.fuses), float(st.get("hold", 1.5)), "Pullin' the switch...", "Fuse pulled. That street's black.")
	elif st.has("rubble"):
		await _hold_spots(st, "RUBBLE", int(st.rubble), float(st.get("hold", 2.5)), "Diggin'...", "Got them oot!")
	elif st.has("lose_polis"):
		_objective(st.get("obj", "Lose the polis"))
		while not _failed and Game.wanted_level > 0:
			await _wait(0.3)
	elif st.has("wanted"):
		Game.set_wanted(int(st.wanted))
	elif st.has("cash"):
		Game.add_cash(int(st.cash))
		Game.main.sfx("cash")
	elif st.has("flag"):
		Game.flags[st.flag] = true
	elif st.has("give"):
		if st.give[0] == "armour":
			Game.player.armour = 100.0
		else:
			Game.player.give_weapon(st.give[0], int(st.give[1]))
			hud.toast("Got: " + str(st.give[0]).capitalize() + " (SWAP button changes weapon)", 3.0)
	elif st.has("pint"):
		await _pint(int(st.pint), st.get("obj", ""))
	elif st.has("ending"):
		await _ending()
	elif st.has("outfit"):
		_wear(st.outfit)
	elif st.has("unlock_outfit"):
		var owned: Array = Game.flags.get("outfits", [])
		if not owned.has(st.unlock_outfit):
			owned.append(st.unlock_outfit)
		Game.flags["outfits"] = owned
		hud.toast("New outfit unlocked: " + str(st.unlock_outfit).capitalize(), 3.0)
	elif st.has("behaviour"):
		Game.add_behaviour(float(st.behaviour))
	elif st.has("despawn"):
		for a in st.despawn:
			var n3 = actors.get(a)
			if n3 != null and is_instance_valid(n3) and n3 != Game.player.car:
				(n3 as Node).queue_free()
			actors.erase(a)
	elif st.has("weather"):
		if Game.main._rain:
			Game.main._rain.call("set_state", st.weather)
	elif st.has("time_of_day"):
		Game.time_of_day = float(st.time_of_day)
	elif st.has("teleport"):
		var tp: Vector2 = place(st.teleport)
		hud.fade(1.0)
		await _wait(0.6)
		if Game.player.car:
			Game.player.exit_car()
		Game.map.load_around(tp)
		Game.player.global_position = Game.map.find_open_spot(tp, 0.6, 60.0)
		Game.main.camera.global_position = Game.player.global_position
		Game.main.camera.reset_smoothing()
		await _wait(0.3)
		hud.fade(0.0)
	elif st.has("objective"):
		_objective(st.objective)


func _objective(t: String) -> void:
	Game.objective_changed.emit(t)


func _wear(outfit: String) -> void:
	var m: Mick = Game.player
	for k in ["hat", "hat_col", "scarf"]:
		m.look.erase(k)
	m.look["jacket"] = Color(0.12, 0.42, 0.22)
	m.look["trousers"] = Color(0.14, 0.15, 0.2)
	var o: Dictionary = OUTFITS.get(outfit, {})
	for k in o:
		m.look[k] = o[k]
	m.queue_redraw()


func _spawn(st: Dictionary) -> void:
	var at: Vector2 = place(st.get("at", "near:mick:6:0"))
	var n := NPC.new()
	n.setup(st.get("kind", "punter"))
	if st.has("name"):
		n.display_name = st.name
	if st.has("look"):
		var l: Dictionary = st.look
		for k in l:
			n.look[k] = l[k]
	if st.has("weapon"):
		n.weapon = st.weapon
	n.one_punch = st.get("one_punch", false)
	actors[st.spawn] = n
	Game.main.add_actor(n, at + Vector2(_rng.randf_range(-0.8, 0.8), _rng.randf_range(-0.8, 0.8)))
	n.state = "stand"
	if st.get("hostile", false):
		n.attack(Game.player)
	if st.has("walk_to"):
		n.walk_to = place(st.walk_to)
		n.state = "walk"
	if st.get("face_mick", false):
		n.face = Game.player
	if st.get("panic", false):
		n.panic_centre = at
		n.state = "panic"


func _goto(st: Dictionary) -> void:
	var p: Vector2 = place(st.goto)
	var r: float = float(st.get("radius", 4.0))
	var mk := [p, Color(1.0, 0.85, 0.1), "!"]
	marks.append(mk)
	if st.has("time"):
		_deadline = float(st.time)
		_timeout_line = st.get("timeout_line", def.get("timeout_line", "Oot o' time."))
	var base_obj: String = st.get("obj", "Go tae the yellow marker")
	while not _failed:
		var d: float = Game.player.global_position.distance_to(p)
		var ok := d < r + (3.0 if Game.player.car else 0.0)
		if st.get("on_foot", false) and Game.player.car:
			ok = false
			if d < r + 12.0:
				base_obj = st.get("obj", "") + " (on foot: get oot the motor)"
		if ok:
			break
		if _deadline >= 0.0:
			var secs := maxi(0, int(ceil(_deadline)))
			_objective("%s  %d:%02d" % [base_obj, secs / 60, secs % 60])
		else:
			_objective(base_obj)
		await _wait(0.2)
	_deadline = -1.0
	marks.erase(mk)


func _alive(n) -> bool:
	return n != null and is_instance_valid(n) and not n.dead and not n.down and n.state != "flee"


func _fight(ids: Array, obj: String, make_hostile := true) -> void:
	_objective(obj)
	if make_hostile:
		for a in ids:
			var n = actors.get(a)
			if n is NPC and is_instance_valid(n) and not n.dead:
				(n as NPC).attack(Game.player)
	var mk := [Vector2.ZERO, Color(0.95, 0.2, 0.2), "X"]
	marks.append(mk)
	var beaten := {}
	while not _failed:
		var left := 0
		for a in ids:
			var n = actors.get(a)
			if beaten.has(a):
				continue
			if n is Person and is_instance_valid(n) and (n as Person).down:
				beaten[a] = true
				(n as Person).set("_down_t", 9999.0)   # stays on the deck till it's over
				continue
			if _alive(n):
				left += 1
				mk[0] = (n as Node2D).global_position
				if make_hostile and (n as NPC).state != "fight":
					(n as NPC).attack(Game.player)
		if left == 0:
			break
		_objective("%s (%d left)" % [obj, left] if ids.size() > 1 else obj)
		await _wait(0.25)
	marks.erase(mk)
	Game.main.sfx("punch")
	await _wait(0.6)


## A getaway driver heads for `to`. Ends when they get there with Mick close,
## the motor is wrecked, or Mick nicks it. Too far back for too long and they're gone.
func _chase(st: Dictionary) -> void:
	var v: Car = actors.get(st.chase)
	var dest: Vector2 = place(st.to)
	v.ai = "chase"
	v.cruise = float(st.get("speed", 15.0))
	v.plan_to(dest)
	if v.route.size() > 1:
		dest = v.route[v.route.size() - 1]   # where the roads actually end up
	var mk := [v.global_position, Color(0.95, 0.2, 0.2), "!"]
	marks.append(mk)
	var lost := 0.0
	var stopped := 0.0
	var last_pos := v.global_position
	var obj: String = st.get("obj", "Chase them")
	var start_hp: float = v.health
	var close := 0.0
	while not _failed:
		if not is_instance_valid(v) or v.player_inside:
			break
		mk[0] = v.global_position
		var d: float = v.global_position.distance_to(Game.player.global_position)
		_objective("%s  (%d m)" % [obj, int(d)])
		if d > 160.0:
			lost += 0.25
			if lost >= 5.0 and fmod(lost, 5.0) < 0.25:
				Game.hud.toast("Ye're losin' them! Get after them!", 2.0)
			if lost > 25.0:
				_fail(st.get("lost_line", "They got away."))
				break
		else:
			lost = 0.0
		# Waits at the end for Mick if he's behind.
		var there: bool = v.arrived or v.global_position.distance_to(dest) < 35.0
		if v.global_position.distance_to(last_pos) < 0.4:
			stopped += 0.25
		else:
			stopped = 0.0
		last_pos = v.global_position
		# Caught: wrecked, got there with Mick on his tail, or boxed in an' gave up.
		close = close + 0.25 if d < 12.0 else maxf(0.0, close - 0.5)
		if v.health < start_hp * 0.35 or v.wrecked or (there and d < 40.0) or (stopped > 12.0 and d < 15.0) or close > 20.0:
			break
		await _wait(0.25)
	marks.erase(mk)
	if is_instance_valid(v) and not v.player_inside:
		v.ai = "parked"
		v.throttle = 0.0


var _stuck_pos := {}
var _stuck_t := {}


func _escort(st: Dictionary) -> void:
	var ids: Array = st.escort
	var p: Vector2 = _spots[str(st.to).substr(5)] if str(st.to).begins_with("spot:") else place(st.to)
	var wait_marks := {}
	var mk := [p, Color(0.3, 0.8, 1.0), "SAFE"]
	marks.append(mk)
	if st.has("time"):
		_deadline = float(st.time)
	var obj: String = st.get("obj", "Get them tae safety")
	while not _failed:
		var pp: Vector2 = Game.player.global_position
		var safe := 0
		var total := 0
		for a in ids:
			var n = actors.get(a)
			if not (n is NPC) or not is_instance_valid(n) or n.dead:
				continue
			var npc: NPC = n
			total += 1
			if npc.global_position.distance_to(p) < 5.0:
				safe += 1
				npc.follow = null
				npc.walk_to = p
				npc.state = "walk"
				continue
			var dn := npc.global_position.distance_to(pp)
			# Show where the ones still waitin' for Mick are.
			if npc.state != "follow":
				if not wait_marks.has(a):
					wait_marks[a] = [npc.global_position, Color(1.0, 0.9, 0.3), npc.display_name if npc.display_name != "" else "HERE"]
					marks.append(wait_marks[a])
				wait_marks[a][0] = npc.global_position
			elif wait_marks.has(a):
				marks.erase(wait_marks[a])
				wait_marks.erase(a)
			if (dn < 16.0 or npc.state == "follow") and not npc.down:
				npc.follow = Game.player
				npc.state = "follow"
				# Fell way behind, or stuck on a wall or a motor: catch up.
				# "Stuck" = no' getting any closer to Mick for 3 seconds.
				var best_d: float = _stuck_pos.get(a, dn)
				var st_t: float = _stuck_t.get(a, 0.0)
				if dn < best_d - 0.5 or dn < 6.0:
					best_d = dn
					st_t = 0.0
				else:
					st_t += 0.25
				_stuck_pos[a] = best_d
				_stuck_t[a] = st_t
				if dn > 32.0 or st_t > 3.0:
					_stuck_t[a] = 0.0
					_stuck_pos.erase(a)
					npc.global_position = Game.map.find_open_spot(pp - (pp - npc.global_position).normalized() * 3.0, 0.4, 12.0)
		if total > 0 and safe >= total:
			break
		if total == 0:
			_fail("Naebody made it.")
			break
		var tail := ""
		if _deadline >= 0.0:
			tail = "  %d:%02d" % [int(_deadline) / 60, int(_deadline) % 60]
		_objective("%s (%d/%d safe)%s" % [obj, safe, total, tail])
		await _wait(0.25)
	_deadline = -1.0
	marks.erase(mk)
	for wm in wait_marks.values():
		marks.erase(wm)


## Stand at each spot for `hold` seconds (fuse boxes, rubble). Rubble lets
## somebody oot, who legs it tae the nearest shelter.
func _hold_spots(st: Dictionary, label: String, n: int, hold: float, doing: String, did: String) -> void:
	var centre: Vector2 = place(st.get("around", "mick"))
	var rad: float = float(st.get("radius", 60.0))
	var spots: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + _rng.randf_range(-0.4, 0.4)
		var at: Vector2 = pave_near(centre + Vector2(cos(a), sin(a)) * rad * _rng.randf_range(0.55, 1.0))
		var mk := [at, Color(1.0, 0.5, 0.2) if label == "RUBBLE" else Color(0.5, 1.0, 0.5), label, 0.0]
		marks.append(mk)
		spots.append(mk)
	if label == "FUSE":
		_lights_total += n
	if st.has("time"):
		_deadline = float(st.time)
	var obj: String = st.get("obj", "Get it done")
	var step := 0.1
	while not _failed:
		var pp: Vector2 = Game.player.global_position
		var busy := ""
		for sp in spots.duplicate():
			if pp.distance_to(sp[0]) < 3.0 and Game.player.car == null:
				sp[3] = float(sp[3]) + step
				busy = "%s %d%%" % [doing, int(minf(1.0, float(sp[3]) / hold) * 100.0)]
				if float(sp[3]) >= hold:
					spots.erase(sp)
					marks.erase(sp)
					Game.main.sfx("blip")
					Game.hud.toast(did, 1.5)
					if label == "FUSE":
						_lights_out += 1
						Game.main.set_blackout(float(_lights_out) / maxf(1.0, float(_lights_total)))
					else:
						_free_survivor(sp[0])
		if spots.is_empty():
			break
		var tail := ""
		if _deadline >= 0.0:
			tail = "  %d:%02d" % [int(_deadline) / 60, int(_deadline) % 60]
		_objective(busy if busy != "" else "%s (%d left)%s" % [obj, spots.size(), tail])
		await _wait(step)
	_deadline = -1.0
	for sp in spots:
		marks.erase(sp)


func _free_survivor(at: Vector2) -> void:
	var n := NPC.new()
	n.setup("granny" if _rng.randf() < 0.5 else "worker")
	n.look["jacket"] = Color(0.32, 0.27, 0.2)
	n.display_name = "SURVIVOR"
	Game.main.add_actor(n, Game.map.find_open_spot(at, 0.4, 8.0))
	var best := at + Vector2(40, 0)
	var bd := INF
	for s in _spots.values():
		var d: float = (s as Vector2).distance_to(at)
		if d < bd:
			bd = d
			best = s
	n.walk_to = best
	n.state = "walk"
	Game.main.bark(n, ["Thank God! Ah thought that wis me!", "Ma teeth's still in there somewhere.", "Ye're an angel, son. A big hairy angel."][_rng.randi() % 3])
	n.get_tree().create_timer(25.0).timeout.connect(n.queue_free)


func _lights(st: Dictionary) -> void:
	var n := int(st.lights)
	var centre: Vector2 = place(st.get("around", "mick"))
	var rad: float = float(st.get("radius", 70.0))
	var spots: Array = []
	for i in n:
		var a := TAU * float(i) / float(n) + _rng.randf_range(-0.3, 0.3)
		var at: Vector2 = Game.map.find_open_spot(centre + Vector2(cos(a), sin(a)) * rad * _rng.randf_range(0.5, 1.0), 0.6, 30.0)
		var mk := [at, Color(1.0, 0.6, 0.2), "LIGHT"]
		marks.append(mk)
		spots.append(mk)
	if Game.main.blitz:
		_lights_total += n
	if st.has("time"):
		_deadline = float(st.time)
	var obj: String = st.get("obj", "Put oot the lights")
	while not _failed:
		for sp in spots.duplicate():
			if Game.player.global_position.distance_to(sp[0]) < 3.5:
				spots.erase(sp)
				marks.erase(sp)
				Game.main.sfx("blip")
				Game.hud.toast("Light oot.", 1.0)
				if Game.main.blitz:
					_lights_out += 1
					Game.main.set_blackout(float(_lights_out) / maxf(1.0, float(_lights_total + 3)))
		if spots.is_empty():
			break
		var tail := ""
		if _deadline >= 0.0:
			tail = "  %d:%02d" % [int(_deadline) / 60, int(_deadline) % 60]
		_objective("%s (%d left)%s" % [obj, spots.size(), tail])
		await _wait(0.2)
	_deadline = -1.0
	for sp in spots:
		marks.erase(sp)


## The Cathouse stairs: carry the pints down without spilling. In 2D it's a
## timing game: tap when the swinging pint is in the middle, `pints` times.
func _pint(pints: int, obj: String) -> void:
	_objective(obj if obj != "" else "Doon the stairs wi' the pints: tap PUNCH when the pint's level")
	var tries := 0
	while not _failed:
		var ok := true
		for i in pints:
			Game.hud.toast("Pint %d of %d... steady..." % [i + 1, pints], 1.5)
			var t := 0.0
			var hit := false
			var was_down := true      # ignore a finger still on the button from before
			while t < 4.0:
				t += get_process_delta_time()
				var sway := sin(t * (2.2 + i * 0.6) + 1.6)
				pint_sway = sway
				Game.hud.notify("STEADY\n" + _sway_bar(sway), 0.2)
				var down := Input.is_action_pressed("punch") or Input.is_action_pressed("enter")
				var tapped := down and not was_down
				was_down = down
				if tapped:
					hit = absf(sway) < 0.35
					break
				await get_tree().process_frame
			if not hit:
				ok = false
				break
			Game.main.sfx("blip")
		if ok:
			pint_sway = 9.0
			Game.hud.notify("NAE SPILLS!", 2.0)
			return
		tries += 1
		await Game.hud.say_wait("AMY", ["That's a puddle, no' a pint. Again.", "Ye've spilled mair than ye've carried. Go on, again."][tries % 2])


func _sway_bar(s: float) -> String:
	var pos := int(round((s + 1.0) * 6.0))
	var bar := ""
	for k in 13:
		bar += "O" if k == pos else ("|" if k == 6 else "-")
	return bar


## The finale's choice, then the epilogue.
func _ending() -> void:
	var pick: int = await Game.hud.ask("Kerr's ledger, Tam's stash. Whit noo?", ["The Papers (hand the ledger tae a journalist)", "The Money (take Tam's stash an' go)"])
	var lines: Array
	if pick == 0:
		lines = [["", "Kerr goes doon. Tam goes doon. Mick does eighteen month."], ["", "Shannon visits every week an' reads him her essays."], ["", "Da's old cab is waitin' at the gate. Shannon's drivin'. Meter runnin', for a laugh."], ["MICK", "Best day o' my life, that. Lasted aboot eleven minutes."]]
		Game.flags["ending"] = "papers"
	else:
		lines = [["", "Mick takes Tam's stash an' drives aff. Shannon refuses tae come."], ["AMY", "Spain? Ah'm a goth, Mick. Ah'll burst intae flames."], ["", "A beach in Spain. Sunburnt tae a crisp. The Clovers on a pub telly. They lose 4-0."], ["MICK", "Aye. Sounds aboot right."]]
		Game.flags["ending"] = "money"
	for l in lines:
		await Game.hud.say_wait(l[0], l[1])
	if Game.behaviour >= 30.0:
		var fm := [["GLESGALIVE", "Clydebank man who brought doon a bent polis an' a crime firm is the most-watched video in Scotland."], ["", "The Key to the City. Then a by-election. Then a landslide."], ["FIRST MINISTER MICK REID", "People o' Scotland. I've got one thing tae say."], ["FIRST MINISTER MICK REID", "We're no' daein' 45 per cent again. Here's tae us. Wha's like us? Damn few. An' they're aw deid."], ["AMY", "That's no' a policy, Mick."], ["THOMAS", "Bravo, Mick! Alba gu bràth!"]]
		for l in fm:
			await Game.hud.say_wait(l[0], l[1])
		Game.flags["first_minister"] = true
	Game.flags["game_complete"] = true
	Game.hud.notify("THE END\n(Free roam carries on. Glasgow's still here.)", 6.0)
	await _wait(3.0)


# --- End ------------------------------------------------------------------------
func _cleanup() -> void:
	marks.clear()
	if Game.main.era != "":
		Game.main.set_era("")
		var back: Vector2 = place(def.get("start", "mick"))
		Game.map.load_around(back)
		Game.player.global_position = back
		Game.main.camera.global_position = back
		Game.main.camera.reset_smoothing()
		Game.hud.fade(0.0)
	_deadline = -1.0
	# People stay in the world a bit, calm down, then get tidied away.
	for a in actors.values():
		if a is NPC and is_instance_valid(a):
			var n: NPC = a
			n.one_punch = false
			n.look.erase("fire")
			if n.down and not n.dead:
				n.set("_down_t", 4.0)
			if n.state in ["fight", "panic", "follow"]:
				n.target = null
				n.follow = null
				n.hostile_to_player = false
				n.state = "walk"
			n.get_tree().create_timer(30.0).timeout.connect(n.queue_free)
		elif a is Car and is_instance_valid(a) and a.ai == "chase":
			(a as Car).ai = "parked"
	actors.clear()


func _fail(why: String) -> void:
	if _failed:
		return
	_failed = true
	_cleanup()
	Game.step("mission failed: " + why)
	Game.hud.notify(why, 5.0)
	Game.hud.big("MISSION FAILED", Color(1, 0.3, 0.2))
	Game.mission_failed.emit(id)
	_objective("")
	Game.mission = null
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
	Game.hud.notify(msg.substr(msg.find("\n") + 1), 5.0)
	Game.hud.big("MISSION PASSED", Color(0.3, 1.0, 0.4))
	Game.main.sfx("cash")
	Game.bump_multiplier()
	Game.mission_passed.emit(id)
	_objective("")
	Game.mission = null
	done.emit(true)
	queue_free()
