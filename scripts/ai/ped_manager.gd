class_name PedManager
extends Node
## Fills the pavements with folk: neds, goths, grannies, workers, students,
## football fans on match days, the odd polis. Who you meet depends on the
## district and the time. Spawned out of sight, removed far away.
## Also runs street encounters ("Where ye fae?" / "Whit team?") and the
## amber stroll band that walks down the main road now and then.

const SPAWN_MIN := 22.0
const SPAWN_MAX := 120.0
const DESPAWN := 170.0

var peds: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _encounter_cd := 40.0
var _band_cd := 240.0
var band: Array = []
var _band_t := 0.0
var _band_path := PackedVector3Array()
var _band_s := 0.0
var _band_player: AudioStreamPlayer3D
var _fight_cd := 10.0
## Folk hanging about outside shops and pubs (door key -> Array of NPCs).
var _loiter: Dictionary = {}
var _loiter_cd := 1.0
## Seconds left in which folk may appear right beside Mick (after loading or a
## jump across the map, while the screen is still fading in).
var _warm := 4.0
var _last_pp := Vector3.INF
## Folk wandering open ground (quays, parks, squares) away from streets.
var strollers: Array = []

const SCHEMES := ["Dalmuir", "Clydebank", "Yoker", "Scotstoun", "Whiteinch", "Maryhill", "Possilpark", "Springburn", "Govan", "Ibrox", "Calton", "Bridgeton", "Parkhead", "Gorbals", "Dennistoun", "Firhill"]
const POSH := ["West End", "Kelvingrove", "Finnieston", "Garnethill", "Merchant City", "Pollokshields", "Queen's Park"]


func _ready() -> void:
	_rng.randomize()


func target_count() -> int:
	var n: int = [14, 26, 44][clampi(int(Game.settings.graphics), 0, 2)]
	var h: float = Game.time_of_day
	if h < 6.0 or h > 23.5:
		n = int(n * 0.45)
	var dname: String = Game.city.district_at(Game.player.global_position) if Game.city else ""
	if dname in ["City Centre", "Merchant City"]:
		n = int(n * 1.4)
	return n


func _pick_kind() -> String:
	var dname: String = Game.city.district_at(Game.player.global_position)
	var h: float = Game.time_of_day
	var night := h > 21.0 or h < 5.0
	var w := {"punter": 4.0, "worker": 3.0, "student": 1.5, "granny": 1.5, "ned": 1.5, "goth": 0.6}
	if dname in SCHEMES:
		w.ned += 2.5
		w.granny += 1.0
	if dname in POSH:
		w.student += 3.0
		w.goth += 1.0
		w.ned -= 1.0
	if dname in ["City Centre", "Merchant City", "Garnethill"]:
		w.goth += 1.5
		w.worker += 2.0
	if night:
		w.granny = 0.1
		w.goth += 1.5
		w.ned += 1.5
		w.worker *= 0.4
	if Football.is_match_day(Game.day) and h > 9.0 and h < 23.0:
		w["clovers"] = 4.0
		w["sevco"] = 3.0
	w["police"] = 0.35
	var total := 0.0
	for k in w.keys():
		total += maxf(0.0, w[k])
	var r := _rng.randf() * total
	for k in w.keys():
		r -= maxf(0.0, w[k])
		if r <= 0.0:
			return k
	return "punter"


func _process(dt: float) -> void:
	if Game.player == null or not RoadNet.loaded or Game.city == null:
		return
	_band_update(dt)
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	var pp: Vector3 = Game.player.global_position
	if _last_pp != Vector3.INF and _last_pp.distance_to(pp) > 80.0:
		_warm = 3.0
		_loiter_cd = 0.0
	_last_pp = pp
	_warm -= 0.25
	for i in range(peds.size() - 1, -1, -1):
		var n = peds[i]
		if not is_instance_valid(n):
			peds.remove_at(i)
			continue
		var d: float = (n as Node3D).global_position.distance_to(pp)
		if d > DESPAWN and not (n.state == "fight" and n.target == Game.player):
			n.queue_free()
			peds.remove_at(i)
	var want := target_count() - peds.size()
	for k in mini(want, 3):
		_spawn(pp)
	_update_strollers(pp)
	_encounter_cd -= 0.25
	if _encounter_cd <= 0.0:
		_try_encounter(pp)
	_loiter_cd -= 0.25
	if _loiter_cd <= 0.0:
		_loiter_cd = 0.5 if _warm > 0.0 else 1.5
		_update_loiterers(pp)
	_fight_cd -= 0.25
	if _fight_cd <= 0.0:
		_fight_cd = 6.0
		_fan_fights()
	_band_cd -= 0.25
	if _band_cd <= 0.0 and band.is_empty():
		_band_cd = _rng.randf_range(300.0, 520.0)
		_start_band(pp)


func _spawn(pp: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	# Pick a random street or path near Mick, then a random spot along it.
	var near := RoadNet.edges_near(Vector2(pp.x, pp.z), SPAWN_MAX)
	if near.is_empty():
		return
	for attempt in 6:
		var e: int = near[_rng.randi() % near.size()]
		if RoadNet.e_cls[e] <= 1:
			continue   # nae walking on the motorway
		var s := _rng.randf() * RoadNet.length(e)
		var side := 1 if _rng.randf() < 0.5 else -1
		var p := RoadNet.pavement_point(e, s, side)
		var d := p.distance_to(pp)
		if d < SPAWN_MIN or d > SPAWN_MAX:
			continue
		if cam and cam.is_position_in_frustum(p + Vector3(0, 1, 0)) and d < 45.0:
			continue
		spawn_ped(_pick_kind(), p, e, s, side)
		return


func spawn_ped(kind: String, p: Vector3, e := -1, s := 0.0, side := 1) -> NPC:
	Game.step("adding a %s to the street" % kind)
	var n := NPC.new()
	n.setup_kind(kind, _rng)
	_maybe_brolly(n, kind)
	n.managed = true
	n.ped_edge = e
	n.ped_s = s
	n.ped_dir = 1 if _rng.randf() < 0.5 else -1
	n.ped_side = side
	if e >= 0:
		n.state = "walk"
	Game.main.add_child(n)
	n.global_position = Vector3(p.x, 0.2, p.z)
	peds.append(n)
	return n


# --- "Where ye fae?" -----------------------------------------------------------
func _try_encounter(pp: Vector3) -> void:
	_encounter_cd = _rng.randf_range(45.0, 90.0)
	var pl = Game.player
	if pl.vehicle or pl.riding or Game.phone_open or Game.in_cutscene or Game.hud.choice_open():
		_encounter_cd = 10.0
		return
	var best: NPC = null
	for n in peds:
		if not is_instance_valid(n) or n.down or n.state != "walk":
			continue
		if n.kind in ["ned", "clovers", "sevco"] and n.global_position.distance_to(pp) < 30.0:
			best = n
			break
	if best == null:
		_encounter_cd = 15.0
		return
	Encounter.new().begin(best, self)


## Neds and fans who'll back up their pal.
func pals_of(n: NPC, radius := 18.0) -> Array:
	var out: Array = []
	for m in peds:
		if m != n and is_instance_valid(m) and not m.down and m.kind in ["ned", n.kind] and m.global_position.distance_to(n.global_position) < radius:
			out.append(m)
	return out


# --- Match-day square goes ---------------------------------------------------
func _fan_fights() -> void:
	if not Football.is_match_day(Game.day):
		return
	for a in peds:
		if not is_instance_valid(a) or a.kind != "clovers" or a.state != "walk" or not a.brave:
			continue
		for b in peds:
			if not is_instance_valid(b) or b.kind != "sevco" or b.state != "walk":
				continue
			if a.global_position.distance_to(b.global_position) < 16.0 and _rng.randf() < 0.5:
				a.attack(b)
				b.attack(a)
				var lines := ["Mon then, ya bawbag!", "Square go, you!", "Ye're gettin' it noo!"]
				if a.global_position.distance_to(Game.player.global_position) < 40.0:
					Game.hud.say("FAN", lines[_rng.randi() % lines.size()], 2.0)
				return


# --- The amber stroll ----------------------------------------------------------
func _start_band(pp: Vector3) -> void:
	# A main road nearby, out of sight to start with.
	for attempt in 10:
		var ang := _rng.randf() * TAU
		var q := Vector2(pp.x + cos(ang) * 140.0, pp.z + sin(ang) * 140.0)
		var hit := RoadNet.nearest(q, 60.0)
		if hit.is_empty():
			continue
		var e: int = hit[0]
		if RoadNet.e_cls[e] < 2 or RoadNet.e_cls[e] > 5:
			continue
		var target := pp + (pp - Vector3(q.x, 0, q.y)).normalized() * 160.0
		_band_path = Route.plan(Vector3(q.x, 0, q.y), target)
		if _band_path.size() < 10:
			continue
		_band_s = 0.0
		for i in 14:
			var n := spawn_ped("amber", _band_path[0], -1)
			n.walk_speed = 1.25
			n.state = "walk"
			n.walk_to = _band_path[0]
			n.set_meta("band_slot", i)
			band.append(n)
		_band_player = AudioStreamPlayer3D.new()
		if Game.audio and Game.audio.sfx.has("band"):
			_band_player.stream = Game.audio.sfx["band"]
		_band_player.unit_size = 14.0
		_band_player.max_db = -2.0
		Game.main.add_child(_band_player)
		_band_player.global_position = _band_path[0]
		_band_player.play()
		Events.notify.emit("Ye can hear drums and flutes. The amber stroll's oot.", 3.0)
		return


func _band_update(dt: float) -> void:
	if band.is_empty():
		return
	_band_s += 1.15 * dt
	var total := Route.length_of(_band_path)
	var alive := 0
	var lead := Vector3.ZERO
	for n in band:
		if not is_instance_valid(n) or n.down or n.dead or n.state != "walk":
			continue
		alive += 1
		var slot: int = n.get_meta("band_slot")
		var row := slot / 2
		var col := (slot % 2) * 2 - 1
		var p := _point_at(_band_s - row * 2.2)
		var t := _point_at(_band_s - row * 2.2 + 1.0) - p
		var side := Vector3(-t.z, 0, t.x).normalized()
		n.walk_to = p + side * col * 1.1
		if row == 0:
			lead = p
	if _band_player and is_instance_valid(_band_player) and lead != Vector3.ZERO:
		_band_player.global_position = lead + Vector3(0, 1.5, 0)
	if alive == 0 or _band_s > total + 30.0:
		for n in band:
			if is_instance_valid(n) and n.state == "walk":
				n.walk_to = Vector3.INF
		band.clear()
		if _band_player:
			_band_player.queue_free()
			_band_player = null


func _point_at(s: float) -> Vector3:
	if s <= 0.0:
		return _band_path[0]
	var acc := 0.0
	for i in range(1, _band_path.size()):
		var seg := _band_path[i].distance_to(_band_path[i - 1])
		if acc + seg >= s:
			return _band_path[i - 1].lerp(_band_path[i], (s - acc) / maxf(seg, 0.01))
		acc += seg
	return _band_path[_band_path.size() - 1]


# --- Folk outside shops ---------------------------------------------------------
## Smokers outside pubs, a queue at the chippy, neds at the corner shop,
## a granny at the bookies' door. Spawned near doors out of view, removed
## when Mick walks off.
func _update_loiterers(pp: Vector3) -> void:
	var h: float = Game.time_of_day
	var cap: int = [4, 10, 16][clampi(int(Game.settings.graphics), 0, 2)]
	# Tidy far or broken groups.
	var live := 0
	for k in _loiter.keys():
		var grp: Array = _loiter[k]
		var keep: Array = []
		for n in grp:
			if is_instance_valid(n):
				if (n as Node3D).global_position.distance_to(pp) > 110.0:
					n.queue_free()
				else:
					keep.append(n)
		if keep.is_empty():
			_loiter.erase(k)
		else:
			_loiter[k] = keep
			live += keep.size()
	if live >= cap:
		return
	var cam := get_viewport().get_camera_3d()
	var doors: Array = Game.city.shops_within(pp, 75.0)
	doors.shuffle()
	for sp in doors:
		if live >= cap:
			return
		var p: Vector3 = sp[0]
		var key := "%d:%d" % [int(p.x), int(p.z)]
		if _loiter.has(key):
			continue
		var d := p.distance_to(pp)
		if _warm <= 0.0:
			if d < 18.0:
				continue
			if cam and cam.is_position_in_frustum(p + Vector3(0, 1, 0)) and d < 40.0:
				continue
		elif d < 3.0:
			continue
		var kid: int = sp[1]
		var who := _loiter_kinds(kid, h)
		_loiter[key] = []   # mark the door even when nobody stands there
		if who.is_empty():
			continue
		var out: Vector3 = sp[3] if (sp as Array).size() > 3 else Vector3.FORWARD
		var side := out.cross(Vector3.UP)
		var centre := p + out * 0.8
		var grp: Array = []
		for i in who.size():
			var n := NPC.new()
			n.setup_kind(who[i], _rng)
			_maybe_brolly(n, str(who[i]))
			n.managed = true
			n.state = "idle"
			Game.main.add_child(n)
			var off := side * (float(i) - (who.size() - 1) * 0.5) * 0.9 + out * _rng.randf_range(-0.2, 0.4)
			n.global_position = Vector3(centre.x + off.x, 0.2, centre.z + off.z)
			# Face the middle of the group (a wee blether), or the street if alone.
			var look := centre + out * 2.0 if who.size() == 1 else centre
			var dir := look - n.global_position
			dir.y = 0.0
			if dir.length() > 0.05:
				n.model.rotation.y = atan2(-dir.x, -dir.z)
			if kid == 0 and _rng.randf() < 0.6:
				n.model.set_pose("smoke")
			elif who.size() > 1:
				n.model.set_pose("chat" if _rng.randf() < 0.5 else "pockets")
			else:
				n.model.set_pose("pockets")
			grp.append(n)
		_loiter[key] = grp
		live += grp.size()


## Who hangs about outside each kind of shop, by time of day.
func _loiter_kinds(kid: int, h: float) -> Array:
	var r := _rng.randf()
	var night := h > 21.0 or h < 6.0
	match kid:
		0, 14:   # pub, club
			if r < 0.7:
				return ["punter", "punter"] if r < 0.35 else (["goth", "goth"] if kid == 14 else ["punter", "worker", "punter"])
		1, 2:    # chippy, takeaway
			if r < 0.55:
				return ["punter", "ned"] if night else ["worker", "granny"]
		5:       # corner shop
			if r < 0.5:
				return ["ned", "ned", "ned"] if r < 0.3 else ["granny"]
		6:       # bookies
			if r < 0.45 and not night:
				return ["punter"] if r < 0.3 else ["granny", "punter"]
		3, 4:    # cafe, bakery
			if r < 0.4 and not night:
				return ["worker"] if r < 0.2 else ["student", "student"]
		12, 13, 16:
			if r < 0.25 and not night:
				return ["student"]
	if Football.is_match_day(Game.day) and kid == 0 and h > 11.0 and h < 22.0:
		return ["clovers", "clovers", "clovers"] if r < 0.6 else ["sevco", "sevco"]
	return []


# --- Strollers -------------------------------------------------------------------
## Dog walkers and wanderers on open ground: quaysides, parks, squares. They
## pick a spot on dry land nearby, amble there, stop for a look, move on.
func _update_strollers(pp: Vector3) -> void:
	var cap: int = [3, 6, 9][clampi(int(Game.settings.graphics), 0, 2)]
	if Game.time_of_day < 6.0 or Game.time_of_day > 23.0:
		cap = cap / 2
	for i in range(strollers.size() - 1, -1, -1):
		var n = strollers[i]
		if not is_instance_valid(n):
			strollers.remove_at(i)
			continue
		if (n as Node3D).global_position.distance_to(pp) > 140.0:
			n.queue_free()
			strollers.remove_at(i)
			continue
		if n.state == "walk" and n.ped_edge < 0 and (n.walk_to == Vector3.INF or Vector2(n.global_position.x - n.walk_to.x, n.global_position.z - n.walk_to.z).length() < 0.5):
			if _rng.randf() < 0.08:
				var nxt := _land_spot(n.global_position, 6.0, 22.0)
				if nxt != Vector3.INF:
					n.walk_to = nxt
	if strollers.size() >= cap:
		return
	var cam := get_viewport().get_camera_3d()
	var p := _land_spot(pp, 25.0, 70.0)
	if p == Vector3.INF:
		return
	if cam and cam.is_position_in_frustum(p + Vector3(0, 1, 0)) and p.distance_to(pp) < 40.0:
		return
	var kind: String = ["punter", "granny", "student", "punter", "worker"][_rng.randi() % 5]
	var n := NPC.new()
	n.setup_kind(kind, _rng)
	_maybe_brolly(n, kind)
	n.managed = true
	n.state = "walk"
	n.walk_speed = 1.1
	Game.main.add_child(n)
	n.global_position = Vector3(p.x, 0.2, p.z)
	n.walk_to = _land_spot(p, 6.0, 22.0)
	if _rng.randf() < 0.45:
		_add_dug(n)
	strollers.append(n)


## A random spot on dry, open ground between r0 and r1 from c (INF if none).
func _land_spot(c: Vector3, r0: float, r1: float) -> Vector3:
	var space: PhysicsDirectSpaceState3D = (Game.main as Node3D).get_world_3d().direct_space_state
	for k in 4:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(r0, r1)
		var q := c + Vector3(cos(ang), 0, sin(ang)) * r
		var ray := PhysicsRayQueryParameters3D.create(Vector3(q.x, 30.0, q.z), Vector3(q.x, -3.0, q.z), 1)
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or absf(hit.position.y) > 0.3:
			continue
		return Vector3(q.x, 0.0, q.z)
	return Vector3.INF


## A wee dug on an invisible lead, trotting at its owner's side.
func _add_dug(owner_: NPC) -> void:
	var dug := Node3D.new()
	dug.name = "Dug"
	dug.position = Vector3(0.7, 0, -0.4)
	owner_.model.add_child(dug)
	var col: Color = [Color(0.12, 0.1, 0.08), Color(0.85, 0.82, 0.75), Color(0.6, 0.4, 0.2), Color(0.3, 0.3, 0.32)][_rng.randi() % 4]
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	var size := _rng.randf_range(0.7, 1.3)   # Westie to Staffie
	var parts := [
		[Vector3(0.18, 0.16, 0.42), Vector3(0, 0.3, 0)],         # body
		[Vector3(0.15, 0.15, 0.17), Vector3(0, 0.42, -0.26)],    # head
		[Vector3(0.08, 0.07, 0.1), Vector3(0, 0.39, -0.38)],     # snout
		[Vector3(0.05, 0.09, 0.03), Vector3(-0.05, 0.53, -0.24)],
		[Vector3(0.05, 0.09, 0.03), Vector3(0.05, 0.53, -0.24)], # ears
		[Vector3(0.04, 0.04, 0.16), Vector3(0, 0.4, 0.26)],      # tail
	]
	for lx in [-0.06, 0.06]:
		for lz in [-0.15, 0.15]:
			parts.append([Vector3(0.05, 0.22, 0.05), Vector3(lx, 0.11, lz)])
	for pr in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pr[0] * size
		mi.mesh = bm
		mi.material_override = m
		mi.position = pr[1] * size
		mi.visibility_range_end = 90.0
		dug.add_child(mi)


## In the rain about half the sensible folk have a brolly up. Neds don't.
func _maybe_brolly(n: NPC, kind: String) -> void:
	if Game.weather == null or float(Game.weather.rain) < 0.4:
		return
	if not kind in ["punter", "granny", "student", "worker", "goth"]:
		return
	if _rng.randf() > 0.5:
		return
	var cols := [Color(0.08, 0.08, 0.1), Color(0.55, 0.08, 0.1), Color(0.1, 0.2, 0.5), Color(0.15, 0.45, 0.2), Color(0.85, 0.75, 0.1), Color(0.45, 0.15, 0.5)]
	n.model.set_umbrella(true, cols[_rng.randi() % cols.size()])
