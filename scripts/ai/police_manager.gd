class_name PoliceManager
extends Node
## The polis. Turns wanted stars into actual police:
##   1-2 stars: patrol cars hunt Mick; officers on foot try to lift him (BUSTED).
##   3 stars:   officers carry pistols, roadblocks start.
##   4 stars:   the helicopter, with a searchlight at night.
##   5 stars:   armed response (shotguns and SMGs).
## Each tick works out whether any unit can see Mick and feeds that to the
## WantedSystem, which handles losing them.
## Hiding helps: under a roof or bridge, or sitting still in a parked car,
## the polis lose you twice as fast and the helicopter can't see you.

const CAR_SPAWN_MIN := 90.0
const CAR_SPAWN_MAX := 190.0
const SEE_RANGE_FOOT := 45.0
const SEE_RANGE_CAR := 60.0
const SEE_RANGE_HELI := 110.0
const BUST_RANGE := 2.6
const BUST_TIME := 1.6

## [{car: Vehicle, drv: AIDriver, cops: Array, state: String, replan: float, siren: AudioStreamPlayer3D}]
var units: Array = []
var foot_cops: Array = []
var heli: Node3D = null
var last_known: Vector3 = Vector3.INF
var seen := false
var hiding := false
var _t := 0.0
var _bust_t := 0.0
var _roadblock_cd := 20.0
var _roadblocks: Array = []   # [{cars: Array, cops: Array}]
var _rng := RandomNumberGenerator.new()
var _was_level := 0


func _ready() -> void:
	_rng.randomize()
	if Game.wanted:
		Game.wanted.external_tick = true
	Events.wanted_changed.connect(_on_wanted_changed)
	Events.player_died.connect(func() -> void: _stand_down(true))


func _on_wanted_changed(level: int) -> void:
	if level == 0:
		_stand_down(false)
	elif level > _was_level and Game.audio:
		Game.audio.play("siren", -10.0)
	_was_level = level


# -----------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	var p = Game.player
	if p == null or Game.wanted == null:
		return
	var level: int = Game.wanted.level
	_t -= dt
	if _t <= 0.0:
		_t = 0.3
		_think(level)
	if level > 0:
		Game.wanted.tick(dt * (2.0 if hiding and not seen else 1.0), seen)
		_check_bust(dt, level)
	if heli:
		_fly_heli(dt)


func _think(level: int) -> void:
	var p = Game.player
	var pp: Vector3 = p.global_position
	_tidy(pp)
	hiding = _is_hiding()
	seen = level > 0 and _anyone_sees(pp)
	if seen:
		last_known = pp
	if level == 0:
		return
	# Cars.
	var want_cars: int = [0, 1, 2, 3, 4, 5][level]
	if _active_units() < want_cars:
		_spawn_car(pp, level)
	for u in units:
		_drive_unit(u, pp, level)
	# Foot cops go for Mick when they can see him, or search where he was.
	for c in foot_cops:
		var cop: NPC = c
		if not is_instance_valid(cop) or cop.dead or cop.down:
			continue
		if cop.state != "fight":
			if seen and cop.global_position.distance_to(pp) < 60.0:
				cop.attack(p)
			elif last_known != Vector3.INF:
				cop.walk_to = last_known
				if cop.state != "walk":
					cop._set_state("walk")
	# Helicopter from 4 stars.
	if level >= 4 and heli == null:
		_spawn_heli(pp)
	elif level < 4 and heli:
		heli.queue_free()
		heli = null
	# Roadblocks from 3 stars, when Mick is driving.
	_roadblock_cd -= 0.3
	if level >= 3 and p.vehicle and _roadblock_cd <= 0.0:
		_roadblock_cd = 45.0
		_place_roadblock(p, level)


func _active_units() -> int:
	var n := 0
	for u in units:
		if u.state != "leaving":
			n += 1
	return n


# --- Seeing Mick ---------------------------------------------------------------
func _anyone_sees(pp: Vector3) -> bool:
	var space := get_viewport().world_3d.direct_space_state if get_viewport() else null
	if space == null:
		return false
	var eye := pp + Vector3(0, 1.2, 0)
	for c in get_tree().get_nodes_in_group("police"):
		var cop: NPC = c
		if cop.dead or cop.down:
			continue
		var dc := cop.global_position.distance_to(pp)
		if dc < 18.0:
			return true
		if dc < SEE_RANGE_FOOT and _clear(space, cop.global_position + Vector3(0, 1.6, 0), eye):
			return true
	for u in units:
		var car: Vehicle = u.car
		if is_instance_valid(car) and car.global_position.distance_to(pp) < SEE_RANGE_CAR:
			if car.global_position.distance_to(pp) < 14.0 or _clear(space, car.global_position + Vector3(0, 1.8, 0), eye):
				return true
	for rb in _roadblocks:
		for car2 in rb.cars:
			if is_instance_valid(car2) and (car2 as Node3D).global_position.distance_to(pp) < SEE_RANGE_CAR:
				if _clear(space, (car2 as Node3D).global_position + Vector3(0, 1.8, 0), eye):
					return true
	if heli and not hiding:
		var hp := heli.global_position
		if Vector2(hp.x - pp.x, hp.z - pp.z).length() < SEE_RANGE_HELI and _clear(space, hp - Vector3(0, 3, 0), eye):
			return true
	return false


func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	# Stop just short of Mick so whatever he's leaning on doesn't count.
	var d := b - a
	if d.length() > 1.0:
		b -= d.normalized() * 0.8
	var q := PhysicsRayQueryParameters3D.create(a, b, 1)
	return space.intersect_ray(q).is_empty()


## Under a roof or bridge, or sat still in a parked motor.
func _is_hiding() -> bool:
	var p = Game.player
	if p.vehicle:
		return absf((p.vehicle as Vehicle).speed) < 0.5
	var space := get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, 2.0, 0), p.global_position + Vector3(0, 40.0, 0), 1)
	return not space.intersect_ray(q).is_empty()


# --- Busted -------------------------------------------------------------------
func _check_bust(dt: float, level: int) -> void:
	var p = Game.player
	if p.dead or level > 3:
		_bust_t = 0.0
		return
	var near := false
	for c in get_tree().get_nodes_in_group("police"):
		var cop: NPC = c
		if cop.dead or cop.down:
			continue
		var d: float = cop.global_position.distance_to(p.global_position)
		if d < BUST_RANGE:
			near = true
			break
	var slow: bool = Vector2(p.velocity.x, p.velocity.z).length() < 2.5
	if p.vehicle:
		slow = absf((p.vehicle as Vehicle).speed) < 1.0
	if near and slow:
		_bust_t += dt
		if _bust_t > 0.4 and int(_bust_t * 4.0) != int((_bust_t - dt) * 4.0):
			Events.notify.emit("The polis have got a hold of ye! Move!", 1.0)
		if _bust_t >= BUST_TIME:
			_bust_t = 0.0
			_busted()
	else:
		_bust_t = maxf(0.0, _bust_t - dt * 2.0)


func _busted() -> void:
	var p = Game.player
	Events.player_busted.emit()
	if p.vehicle:
		p.exit_vehicle()
	var fine: int = mini(Game.cash, maxi(50, Game.cash / 5))
	Game.add_cash(-fine)
	var lost := ""
	if p.has_method("confiscate_guns"):
		lost = p.confiscate_guns()
	if Game.hud:
		Game.hud.fade(1.2, Color.BLACK)
	Game.audio.play("click")
	var lines := [
		"BUSTED. Spent the night in a cell wi' a guy fae Barlanark singin' Flower o' Scotland.",
		"BUSTED. The desk sergeant called ye 'son' four times. Mortifyin'.",
		"BUSTED. Out on a caution. Yer maw's gonnae hear aboot this.",
	]
	var msg: String = lines[_rng.randi() % lines.size()]
	msg += " Fined £%d." % fine
	if lost != "":
		msg += " They kept yer " + lost + "."
	await get_tree().create_timer(0.6).timeout
	Game.wanted.clear()
	# Clydebank polis office on Kilbowie Road.
	var at: Vector3 = Game.city.find_open_spot(Game.city.geo(-4.4045, 55.9035), 0.6, 120.0)
	p.respawn(at + Vector3(0, 0.3, 0))
	Events.notify.emit(msg, 6.0)
	if Game.behaviour:
		Game.behaviour.add(-2.0, "lifted")


# --- Patrol cars -----------------------------------------------------------------
func _spawn_car(pp: Vector3, level: int) -> void:
	for attempt in 6:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(CAR_SPAWN_MIN, CAR_SPAWN_MAX)
		var q := Vector2(pp.x + cos(ang) * r, pp.z + sin(ang) * r)
		var hit := RoadNet.nearest(q, 60.0)
		if hit.is_empty():
			continue
		var e: int = hit[0]
		if RoadNet.e_cls[e] >= 6:
			continue
		var dir := 1 if _rng.randf() < 0.5 else -1
		var s: float = hit[1]
		var lp := RoadNet.lane_point(e, s, dir)
		if lp.distance_to(pp) < CAR_SPAWN_MIN * 0.7:
			continue
		var path := Route.plan(lp, pp)
		if path.size() < 2:
			continue
		var k2: int = mini(3, path.size() - 1)
		var hd := path[k2] - path[0]
		var car: Vehicle = Game.main.spawner.spawn("police", path[0] + Vector3(0, 0.35, 0), atan2(-hd.x, -hd.z))
		car.set_meta("police", true)
		car.siren_on = true
		var drv := AIDriver.new()
		drv.name = "PolisDriver"
		add_child(drv)
		drv.cruise = 24.0
		drv.patience = 0.35
		drv.start(car, path)
		var siren := AudioStreamPlayer3D.new()
		siren.stream = Game.audio.sfx["siren"] if Game.audio else null
		siren.unit_size = 14.0
		siren.volume_db = -4.0
		siren.pitch_scale = _rng.randf_range(0.95, 1.05)
		car.add_child(siren)
		if siren.stream:
			siren.play()
			siren.finished.connect(siren.play)
		var u := {"car": car, "drv": drv, "cops": [], "state": "chase", "replan": 0.0, "siren": siren, "level": level}
		units.append(u)
		return


func _drive_unit(u: Dictionary, pp: Vector3, level: int) -> void:
	var car: Vehicle = u.car
	if not is_instance_valid(car):
		return
	var drv: AIDriver = u.drv
	if u.state == "leaving":
		return
	if car.health <= 0.0 or (is_instance_valid(drv) and car.driver != drv):
		# Wrecked or nicked by Mick: the crew bail out on foot.
		_unload(u, level)
		u.state = "wreck"
		return
	if u.state != "chase":
		return
	var target := last_known if last_known != Vector3.INF else pp
	var d := car.global_position.distance_to(target)
	var mick_driving: bool = Game.player.vehicle != null
	u.replan -= 0.3
	var at_end: bool = drv.done or drv.idx >= drv.path.size() - 3
	var stuck: bool = absf(car.speed) < 1.0 and u.get("slow_t", 0.0) > 4.0
	u.slow_t = (u.get("slow_t", 0.0) + 0.3) if absf(car.speed) < 1.0 else 0.0
	if (d < 22.0 or (d < 70.0 and (at_end or stuck))) and (not mick_driving or absf((Game.player.vehicle as Vehicle).speed) < 3.0):
		# Pull up and pile out.
		drv.start(car, PackedVector3Array([car.global_position, car.global_position - car.global_basis.z * 4.0]))
		_unload(u, level)
		u.state = "parked"
		return
	if d < 35.0 and seen:
		# Close enough to ram.
		drv.start(car, PackedVector3Array([car.global_position, pp, pp + (pp - car.global_position).normalized() * 15.0]))
		drv.cruise = 26.0
		return
	var end_far: bool = drv.path.size() == 0 or drv.path[drv.path.size() - 1].distance_to(target) > 25.0
	if (u.replan <= 0.0 and end_far) or drv.done:
		u.replan = 2.0
		var path := Route.plan(car.global_position, target)
		if path.size() >= 2:
			path.append(target)
			drv.start(car, path)
			drv.cruise = 24.0 if level < 4 else 28.0


func _unload(u: Dictionary, level: int) -> void:
	var car: Vehicle = u.car
	if not u.cops.is_empty():
		return
	var crew := 2
	for k in crew:
		var side := -1.0 if k == 0 else 1.0
		var at: Vector3 = car.global_position + car.global_basis.x * side * 1.8 + Vector3(0, 0.2, 0)
		var cop := _make_cop(at, level)
		u.cops.append(cop)


func _make_cop(at: Vector3, level: int) -> NPC:
	var cop := NPC.new()
	cop.setup_kind("police", _rng)
	cop.weapon = _cop_weapon(level)
	Game.main.add_child(cop)
	cop.global_position = at
	cop.model.set_weapon(cop.weapon if cop.weapon != "fists" else "")
	foot_cops.append(cop)
	if Game.player and not Game.player.dead:
		cop.attack(Game.player)
	return cop


func _cop_weapon(level: int) -> String:
	if level >= 5:
		return "smg" if _rng.randf() < 0.5 else "shotgun"
	if level >= 3:
		return "pistol"
	return "fists"


# --- Roadblocks ----------------------------------------------------------------
func _place_roadblock(p, level: int) -> void:
	var v: Vehicle = p.vehicle
	var fwd := -v.global_basis.z
	fwd.y = 0.0
	var ahead: Vector3 = v.global_position + fwd.normalized() * 130.0
	var hit := RoadNet.nearest(Vector2(ahead.x, ahead.z), 40.0)
	if hit.is_empty():
		return
	var e: int = hit[0]
	if RoadNet.e_cls[e] == 0:
		return
	var smp: Array = RoadNet.sample(e, hit[1])
	var c: Vector2 = smp[0]
	var t: Vector2 = smp[1]
	var n := Vector2(-t.y, t.x)
	var rb := {"cars": [], "cops": []}
	for side in [-1.0, 1.0]:
		var at := Vector3(c.x + n.x * side * 2.6, 0.35, c.y + n.y * side * 2.6)
		at = Game.city.find_open_spot(at, 1.2, 8.0) + Vector3(0, 0.35, 0)
		var car: Vehicle = Game.main.spawner.spawn("police", at, atan2(-n.x, -n.y) + _rng.randf_range(-0.2, 0.2))
		car.siren_on = true
		car.set_meta("police", true)
		rb.cars.append(car)
		var cop := _make_cop(at + Vector3(t.x, 0, t.y) * -3.0 * side, level)
		rb.cops.append(cop)
	_roadblocks.append(rb)
	Events.notify.emit("Roadblock ahead!", 2.0)


# --- Helicopter ------------------------------------------------------------------
func _spawn_heli(pp: Vector3) -> void:
	heli = Node3D.new()
	heli.name = "PolisHeli"
	Game.main.add_child(heli)
	heli.global_position = pp + Vector3(160, 60, 160)
	var body_m := StandardMaterial3D.new()
	body_m.albedo_color = Color(0.1, 0.12, 0.2)
	body_m.metallic = 0.4
	body_m.roughness = 0.4
	var yel := StandardMaterial3D.new()
	yel.albedo_color = Color(0.9, 0.85, 0.05)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.2, 0.3, 0.35)
	glass.metallic = 0.8
	glass.roughness = 0.1
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 1.2
	cap.height = 5.0
	body.mesh = cap
	body.rotation.x = PI * 0.5
	body.material_override = body_m
	heli.add_child(body)
	var stripe := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(2.42, 0.35, 3.0)
	stripe.mesh = sb
	stripe.material_override = yel
	heli.add_child(stripe)
	var nose := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 1.05
	sp.height = 1.6
	nose.mesh = sp
	nose.position = Vector3(0, 0.15, -1.9)
	nose.material_override = glass
	heli.add_child(nose)
	var tail := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(0.35, 0.4, 5.0)
	tail.mesh = tb
	tail.position = Vector3(0, 0.4, 4.5)
	tail.material_override = body_m
	heli.add_child(tail)
	var fin := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.12, 1.4, 0.8)
	fin.mesh = fb
	fin.position = Vector3(0, 1.0, 6.8)
	fin.material_override = yel
	heli.add_child(fin)
	for sx in [-1.0, 1.0]:
		var skid := MeshInstance3D.new()
		var kb := BoxMesh.new()
		kb.size = Vector3(0.12, 0.12, 4.0)
		skid.mesh = kb
		skid.position = Vector3(sx * 1.0, -1.5, 0)
		skid.material_override = body_m
		heli.add_child(skid)
	var rotor := MeshInstance3D.new()
	var rb := BoxMesh.new()
	rb.size = Vector3(11.0, 0.06, 0.35)
	rotor.mesh = rb
	rotor.position = Vector3(0, 1.45, 0)
	rotor.material_override = body_m
	rotor.name = "Rotor"
	heli.add_child(rotor)
	var rotor2 := rotor.duplicate()
	rotor2.rotation.y = PI * 0.5
	rotor.add_child(rotor2)
	rotor2.position = Vector3.ZERO
	var light := SpotLight3D.new()
	light.name = "Searchlight"
	light.spot_range = 120.0
	light.spot_angle = 9.0
	light.light_energy = 0.0
	light.light_color = Color(1.0, 0.97, 0.88)
	light.position = Vector3(0, -1.4, -1.6)
	heli.add_child(light)
	var snd := AudioStreamPlayer3D.new()
	snd.stream = Game.audio.sfx["heli"] if Game.audio else null
	snd.unit_size = 40.0
	snd.volume_db = 2.0
	heli.add_child(snd)
	if snd.stream:
		snd.play()
		snd.finished.connect(snd.play)
	Events.notify.emit("Polis helicopter's up! Get under cover.", 3.0)


var _heli_ang := 0.0
func _fly_heli(dt: float) -> void:
	var pp: Vector3 = last_known if (not seen and last_known != Vector3.INF) else Game.player.global_position
	_heli_ang += dt * 0.25
	var goal := pp + Vector3(cos(_heli_ang) * 30.0, 55.0, sin(_heli_ang) * 30.0)
	var to := goal - heli.global_position
	var step := minf(to.length(), 32.0 * dt)
	if to.length() > 0.01:
		heli.global_position += to.normalized() * step
	var face := Vector3(pp.x, heli.global_position.y, pp.z)
	if face.distance_to(heli.global_position) > 1.0:
		var want := atan2(-(face.x - heli.global_position.x), -(face.z - heli.global_position.z))
		heli.rotation.y = lerp_angle(heli.rotation.y, want, clampf(dt * 1.5, 0.0, 1.0))
	heli.rotation.x = lerpf(heli.rotation.x, -clampf(step / (32.0 * dt + 0.001), 0.0, 1.0) * 0.15, dt * 2.0)
	var rotor := heli.get_node_or_null("Rotor")
	if rotor:
		rotor.rotation.y += dt * 28.0
	var light: SpotLight3D = heli.get_node("Searchlight")
	light.light_energy = 18.0 * clampf(Game.night_factor() * 1.4 + 0.1, 0.0, 1.0)
	var aim: Vector3 = Game.player.global_position if seen else pp
	if light.global_position.distance_to(aim) > 1.0:
		light.look_at(aim, Vector3.UP)


# --- Tidying up ------------------------------------------------------------------
func _stand_down(instant: bool) -> void:
	last_known = Vector3.INF
	seen = false
	_bust_t = 0.0
	if heli:
		heli.queue_free()
		heli = null
	for u in units:
		var car: Vehicle = u.car
		if is_instance_valid(u.siren):
			u.siren.stop()
		if is_instance_valid(car):
			car.siren_on = false
			if is_instance_valid(u.drv) and car.driver == u.drv:
				var hit := RoadNet.nearest(Vector2(car.global_position.x, car.global_position.z), 40.0)
				if not hit.is_empty():
					(u.drv as AIDriver).cruise = 12.0
					(u.drv as AIDriver).start_wander(car, hit[0], hit[1], 1)
		u.state = "leaving"
	for c in foot_cops:
		if is_instance_valid(c) and not c.dead:
			var cop: NPC = c
			cop.target = null
			cop.hostile_to_player = false
			cop._set_state("walk")
			cop.walk_to = cop.global_position + Vector3(_rng.randf_range(-40, 40), 0, _rng.randf_range(-40, 40))
	for rb in _roadblocks:
		for car2 in rb.cars:
			if is_instance_valid(car2):
				(car2 as Vehicle).siren_on = false
	if instant:
		Game.wanted.clear()


func _tidy(pp: Vector3) -> void:
	var cam := get_viewport().get_camera_3d()
	for i in range(units.size() - 1, -1, -1):
		var u: Dictionary = units[i]
		var car: Vehicle = u.car
		var gone := not is_instance_valid(car)
		if not gone and car.global_position.distance_to(pp) > 320.0 and (cam == null or not cam.is_position_in_frustum(car.global_position)):
			if car.driver == u.drv or car.driver == null:
				car.queue_free()
			gone = true
		if gone:
			if is_instance_valid(u.drv):
				(u.drv as Node).queue_free()
			units.remove_at(i)
	for i in range(foot_cops.size() - 1, -1, -1):
		var c = foot_cops[i]
		if not is_instance_valid(c):
			foot_cops.remove_at(i)
			continue
		var far: bool = (c as Node3D).global_position.distance_to(pp) > 220.0
		if far or ((c as NPC).dead and (c as Node3D).global_position.distance_to(pp) > 80.0):
			(c as Node).queue_free()
			foot_cops.remove_at(i)
	for i in range(_roadblocks.size() - 1, -1, -1):
		var rb: Dictionary = _roadblocks[i]
		var any_near := false
		for car2 in rb.cars:
			if is_instance_valid(car2) and (car2 as Node3D).global_position.distance_to(pp) < 300.0:
				any_near = true
		if not any_near:
			for car2 in rb.cars:
				if is_instance_valid(car2) and (car2 as Vehicle).driver == null:
					(car2 as Node).queue_free()
			_roadblocks.remove_at(i)
