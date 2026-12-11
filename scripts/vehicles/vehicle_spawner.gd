class_name VehicleSpawner
extends Node3D
## Keeps parked cars around the player: spawns them at kerbside spots that come
## into range and removes ones left far behind. Only cars near the player
## exist, which keeps CPU and draw calls low on phones.

const SPAWN_RADIUS := 190.0
const DESPAWN_RADIUS := 300.0
const MAX_PARKED := 22

var city = null          # CityStreamer
var _spot_cars := {}     # spot id -> Vehicle
var _spot_pos := {}      # spot id -> Vector3
var _timer := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()


func spawn(type_id: String, pos: Vector3, yaw: float, color = null) -> Vehicle:
	var v := Vehicle.new()
	v.setup(type_id, color)
	add_child(v)
	v.global_position = pos
	v.rotation.y = yaw
	return v


func _pick_type() -> String:
	var r := _rng.randf()
	var acc := 0.0
	for t in VehicleData.PARKED_ODDS.keys():
		acc += VehicleData.PARKED_ODDS[t]
		if r <= acc:
			return t
	return "hatchback"


func _process(delta: float) -> void:
	_timer -= delta
	if _timer > 0.0 or Game.player == null or city == null:
		return
	_timer = 1.0
	var pp: Vector3 = Game.player.global_position
	# Remove far-away parked cars that nobody is using.
	for idx in _spot_cars.keys():
		var v: Vehicle = _spot_cars[idx]
		if not is_instance_valid(v):
			_spot_cars.erase(idx)
			continue
		if v.driver == null and not v.is_player_owned and v.global_position.distance_to(pp) > DESPAWN_RADIUS:
			v.queue_free()
			_spot_cars.erase(idx)
		elif v.driver != null or v.global_position.distance_to(_spot_pos[idx]) > 6.0:
			# It has been moved: it no longer belongs to the spot.
			_spot_cars.erase(idx)
	if _spot_cars.size() >= MAX_PARKED:
		return
	var cam := get_viewport().get_camera_3d()
	for spot_v in city.parking_spots:
		if _spot_cars.size() >= MAX_PARKED:
			break
		var spot: Dictionary = spot_v
		var i: String = spot.id
		if _spot_cars.has(i):
			continue
		var sp: Vector3 = spot.pos
		var d := sp.distance_to(pp)
		if d > SPAWN_RADIUS or d < 25.0:
			continue
		# Don't pop cars into existence right in front of the camera.
		if cam and d < 90.0 and cam.is_position_in_frustum(sp):
			continue
		var v2 := spawn(_pick_type(), sp, spot.yaw)
		v2.locked = _rng.randf() < 0.35
		_spot_cars[i] = v2
		_spot_pos[i] = sp
