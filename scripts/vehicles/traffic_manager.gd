class_name TrafficManager
extends Node
## Keeps the roads busy: AI cars, vans, cabs, bikes and the odd bus drive
## around the player on the real road network, on the left, stopping at
## traffic lights. Spawned out of sight, removed when far away.
## Drivers can be dragged out (carjacked) by Mick.

const SPAWN_MIN := 70.0
const SPAWN_MAX := 230.0
const DESPAWN := 330.0
const TYPES := {"hatchback": 0.34, "saloon": 0.25, "cab": 0.13, "van": 0.14, "motorbike": 0.08, "bus": 0.06}

var cars: Array = []     # [Vehicle, AIDriver]
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func target_count() -> int:
	var n: int = [12, 22, 32][clampi(int(Game.settings.graphics), 0, 2)]
	if Game.night_factor() > 0.6:
		n = int(n * 0.6)
	return n


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0 or Game.player == null or not RoadNet.loaded:
		return
	_t = 0.35
	var pp: Vector3 = Game.player.global_position
	# Tidy up.
	for i in range(cars.size() - 1, -1, -1):
		var v: Vehicle = cars[i][0]
		var d: AIDriver = cars[i][1]
		if not is_instance_valid(v):
			if is_instance_valid(d):
				d.queue_free()
			cars.remove_at(i)
			continue
		if v.driver != d:
			# Carjacked or abandoned: it's an ordinary car now.
			if is_instance_valid(d):
				d.queue_free()
			cars.remove_at(i)
			continue
		if v.global_position.distance_to(pp) > DESPAWN and not _on_screen(v.global_position):
			d.queue_free()
			v.queue_free()
			cars.remove_at(i)
	var deficit := target_count() - cars.size()
	# Catch up fast after loading or a teleport, then trickle.
	var n_spawn: int = clampi(deficit / 4, 1, 4) if deficit > 0 else 0
	for k in n_spawn:
		_spawn_one(pp)


func _on_screen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.is_position_in_frustum(p + Vector3(0, 1, 0)) and cam.global_position.distance_to(p) < 400.0


func _spawn_one(pp: Vector3) -> void:
	# Pick from the streets round Mick, favouring main roads (that's where
	# the traffic is), at a random point along them.
	var near := RoadNet.edges_near(Vector2(pp.x, pp.z), SPAWN_MAX)
	if near.is_empty():
		return
	for attempt in 8:
		var e: int = near[_rng.randi() % near.size()]
		if RoadNet.e_cls[e] >= 6 or RoadNet.length(e) < 20.0:
			continue
		# Side streets get skipped more often than main roads.
		if _rng.randf() < float(RoadNet.e_cls[e]) * 0.14:
			continue
		var s: float = _rng.randf_range(5.0, RoadNet.length(e) - 5.0)
		var dir := 1 if _rng.randf() < 0.5 else -1
		var lp := RoadNet.lane_point(e, s, dir)
		var dl := lp.distance_to(pp)
		if dl < SPAWN_MIN or dl > SPAWN_MAX or (_on_screen(lp) and dl < 160.0):
			continue
		if _occupied(lp):
			continue
		var t: Vector2 = RoadNet.sample(e, s)[1] * float(dir)
		var type := _pick_type(e)
		var v: Vehicle = Game.main.spawner.spawn(type, lp + Vector3(0, 0.35, 0), atan2(-t.x, -t.y))
		v.set_meta("traffic", true)
		var drv := AIDriver.new()
		drv.name = "Driver"
		add_child(drv)
		drv.start_wander(v, e, s, dir)
		v.speed = RoadNet.speed_of(e) * 0.6
		cars.append([v, drv])
		return


func _pick_type(e: int) -> String:
	var r := _rng.randf()
	var acc := 0.0
	for k in TYPES.keys():
		acc += TYPES[k]
		if r <= acc:
			if k == "bus" and RoadNet.e_cls[e] > 3:
				return "saloon"
			return k
	return "hatchback"


func _occupied(p: Vector3) -> bool:
	for vv in get_tree().get_nodes_in_group("vehicles"):
		if (vv as Node3D).global_position.distance_to(p) < 14.0:
			return true
	return false
