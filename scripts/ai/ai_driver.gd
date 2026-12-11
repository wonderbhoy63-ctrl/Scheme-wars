class_name AIDriver
extends Node
## Drives a Vehicle along a route (list of lane points from Route.plan).
## Steers at a point ahead on the route, slows for bends and the end of the
## route, brakes for anything in front, and backs out (reverse gear) when
## stuck. If it is hopelessly stuck it hops forward along the route, so a
## taxi always turns up.

signal arrived

var vehicle: Vehicle
var path := PackedVector3Array()
var idx := 0
var cruise := 13.0          # m/s (about 30 mph)
var stop_at_end := true
var done := false

## Wandering traffic: keeps extending its own route at random junctions.
var wander := false
## Multiplier on how long we wait behind something before honking/squeezing past.
var patience := 1.0
var _w_edge := -1
var _w_dir := 1
var _speeds := PackedFloat32Array()
var _stops: Array = []      # [path index, axis "ns"/"ew"]
var _wrng := RandomNumberGenerator.new()
var _stuck_t := 0.0
var _reverse_t := 0.0
var _ray_t := 0.0
var _blocked := false


func start(v: Vehicle, p: PackedVector3Array) -> void:
	vehicle = v
	path = p
	idx = 0
	done = false
	# Skip points that are already behind us (replans start where we are).
	var f := -v.global_basis.z
	while idx < path.size() - 2:
		var to := path[idx] - v.global_position
		to.y = 0.0
		if to.length() < 15.0 and to.dot(f) < 0.5:
			idx += 1
		else:
			break
	v.set_driver(self)
	v.handbrake = false
	v.gear = 1


## Start driving around at random from a point on the road network.
func start_wander(v: Vehicle, edge: int, s: float, dir: int) -> void:
	vehicle = v
	wander = true
	done = false
	_wrng.randomize()
	_w_edge = edge
	_w_dir = dir
	path = PackedVector3Array()
	_speeds = PackedFloat32Array()
	_stops.clear()
	_add_edge(edge, s, RoadNet.length(edge) if dir > 0 else 0.0, dir)
	_extend()
	_extend()
	idx = 0
	v.set_driver(self)
	v.handbrake = false
	v.gear = 1


func _add_edge(e: int, s0: float, s1: float, dir: int) -> void:
	var n := maxi(1, ceili(absf(s1 - s0) / 7.0))
	var sp := RoadNet.speed_of(e) * _wrng.randf_range(0.8, 1.0)
	for i in n + 1:
		var p := RoadNet.lane_point(e, lerpf(s0, s1, float(i) / float(n)), dir)
		if path.size() > 0 and path[path.size() - 1].distance_to(p) < 2.0:
			continue
		path.append(p)
		_speeds.append(sp)


func _extend() -> void:
	var node := RoadNet.end_node(_w_edge, _w_dir)
	if RoadNet.is_signal(node) and path.size() > 1:
		var a := path[path.size() - 2]
		var b := path[path.size() - 1]
		var axis := "ns" if absf(b.z - a.z) > absf(b.x - a.x) else "ew"
		_stops.append([path.size() - 1, axis])
	var nxt := RoadNet.next_edge(node, _w_edge, Vector2.INF, _wrng)
	if nxt.is_empty():
		_w_dir = -_w_dir   # dead end: turn round
	else:
		_w_edge = nxt[0]
		_w_dir = nxt[1]
	var l := RoadNet.length(_w_edge)
	_add_edge(_w_edge, 0.0 if _w_dir > 0 else l, l if _w_dir > 0 else 0.0, _w_dir)


func _trim() -> void:
	var cut := idx - 4
	path = path.slice(cut)
	_speeds = _speeds.slice(cut)
	idx -= cut
	var keep: Array = []
	for st in _stops:
		if int(st[0]) - cut >= 0:
			keep.append([int(st[0]) - cut, st[1]])
	_stops = keep


func _physics_process(dt: float) -> void:
	if vehicle == null or not is_instance_valid(vehicle) or done:
		return
	if wander:
		if idx > path.size() - 14:
			_extend()
		if idx > 60:
			_trim()
	if path.size() < 2:
		_finish()
		return
	var pos := vehicle.global_position
	# Advance along the route.
	var look := 5.0 + absf(vehicle.speed) * 0.55
	while idx < path.size() - 1 and Vector2(path[idx].x - pos.x, path[idx].z - pos.z).length() < look:
		idx += 1
	var target := path[idx]
	var remaining := Vector2(path[path.size() - 1].x - pos.x, path[path.size() - 1].z - pos.z).length()
	if not wander and idx >= path.size() - 1 and remaining < 4.5:
		_finish()
		return
	var fwd := -vehicle.global_basis.z
	var to := Vector2(target.x - pos.x, target.z - pos.z)
	var f2 := Vector2(fwd.x, fwd.z).normalized()
	var ang := f2.angle_to(to.normalized())   # + is clockwise seen from above
	# Corner speed: slow down for the bend a little further on.
	var bend := 0.0
	if idx + 2 < path.size():
		var a := Vector2(path[idx + 1].x - path[idx].x, path[idx + 1].z - path[idx].z)
		var b := Vector2(path[idx + 2].x - path[idx + 1].x, path[idx + 2].z - path[idx + 1].z)
		if a.length() > 0.1 and b.length() > 0.1:
			bend = absf(a.angle_to(b))
	var base := cruise
	if wander and idx < _speeds.size():
		base = _speeds[idx]
	var want := base * clampf(1.0 - bend * 0.9, 0.35, 1.0)
	if not wander:
		want = minf(want, 3.0 + remaining * 0.45)
	# Traffic lights.
	if wander and Game.city:
		for st in _stops:
			var si: int = st[0]
			if si < idx - 1:
				continue
			var sp3 := path[si]
			var dd := Vector2(sp3.x - pos.x, sp3.z - pos.z).length()
			if dd > 40.0:
				break
			var phase: String = Game.city.signal_phase
			if phase != st[1] and dd > 3.0 and not (phase == "amber" and dd < 8.0):
				want = minf(want, maxf(0.0, (dd - 9.0) * 0.6))
			break
	if absf(ang) > 1.0:
		want = minf(want, 5.0)
	# Something in front?
	_ray_t -= dt
	if _ray_t <= 0.0:
		_ray_t = 0.15
		_blocked = _something_ahead(pos, fwd)
	if _ignore_t > 0.0:
		_ignore_t -= dt
		_blocked = false
	if _blocked:
		want = 0.0
		_blocked_t += dt
		var patience_k := (4.0 if wander else 1.0) * patience
		if _blocked_t > 1.5 * patience_k and not _honked:
			_honked = true
			vehicle.horn()
		if _blocked_t > 3.5 * patience_k:
			# Squeeze round it: back up a touch, then go regardless.
			_blocked_t = 0.0
			_honked = false
			_hops += 1
			if _hops >= 2:
				_hop_forward()
			else:
				_reverse_t = 1.0
				_ignore_t = 3.0
	else:
		_blocked_t = 0.0
		_honked = false
	# Backing out of a jam.
	if _reverse_t > 0.0:
		_reverse_t -= dt
		vehicle.gear = -1
		vehicle.throttle = 0.7
		vehicle.brake = 0.0
		vehicle.steer_input = -signf(ang)
		if _reverse_t <= 0.0:
			vehicle.gear = 1
		return
	vehicle.gear = 1
	vehicle.steer_input = clampf(ang * 2.2, -1.0, 1.0)
	var sp := vehicle.speed
	if sp < want - 0.5:
		vehicle.throttle = clampf((want - sp) * 0.4, 0.25, 1.0)
		vehicle.brake = 0.0
	elif sp > want + 1.0:
		vehicle.throttle = 0.0
		vehicle.brake = clampf((sp - want) * 0.25, 0.2, 1.0)
	else:
		vehicle.throttle = 0.15
		vehicle.brake = 0.0
	# Stuck detection (wants to move but isn't).
	if absf(sp) > 4.0:
		_hops = 0
	if want > 2.0 and absf(sp) < 0.8:
		_stuck_t += dt
	else:
		_stuck_t = maxf(0.0, _stuck_t - dt)
	if _stuck_t > 2.0 and not _blocked:
		_reverse_t = 1.2
		_stuck_t = 0.0
		_hops += 1
		if _hops >= 2:
			_reverse_t = 0.0
			_hop_forward()



var _hops := 0
var _blocked_t := 0.0
var _ignore_t := 0.0
var _honked := false


func _hop_forward() -> void:
	# Last resort: lift the car a few points further along the route.
	_hops = 0
	_stuck_t = 0.0
	var j := mini(idx + 4, path.size() - 1)
	var p := path[j]
	var nxt := path[mini(j + 1, path.size() - 1)]
	vehicle.global_position = Vector3(p.x, 0.4, p.z)
	if Vector2(nxt.x - p.x, nxt.z - p.z).length() > 0.5:
		vehicle.look_at(Vector3(nxt.x, 0.4, nxt.z), Vector3.UP)
	vehicle.speed = 0.0
	idx = j


func _something_ahead(pos: Vector3, fwd: Vector3) -> bool:
	var space := vehicle.get_world_3d().direct_space_state
	var half: float = float(vehicle.def.size.z) * 0.5
	var from := pos + Vector3(0, 0.6, 0) + fwd * (half + 0.3)
	var dist := 3.0 + absf(vehicle.speed) * 0.9
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * dist)
	q.collision_mask = 2 | 4 | 8
	q.exclude = [vehicle.get_rid()]
	var hit := space.intersect_ray(q)
	return not hit.is_empty()


func _finish() -> void:
	done = true
	vehicle.throttle = 0.0
	vehicle.brake = 1.0
	vehicle.steer_input = 0.0
	vehicle.gear = 1
	arrived.emit()


## Hand the car back (for example when the player takes over).
func release() -> void:
	if vehicle and is_instance_valid(vehicle) and vehicle.driver == self:
		vehicle.set_driver(null)
	vehicle = null
	done = true
