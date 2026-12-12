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
	Events.player_entered_vehicle.connect(_on_player_entered)


func spawn(type_id: String, pos: Vector3, yaw: float, color = null) -> Vehicle:
	Game.step("putting a %s on the road" % type_id)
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
	_special_spawns(pp)
	var max_parked: int = [16, 30, 44][clampi(int(Game.settings.graphics), 0, 2)]
	if _spot_cars.size() >= max_parked:
		return
	var cam := get_viewport().get_camera_3d()
	# Nearest free spots first, so the streets round Mick fill up.
	var cands: Array = []
	for spot_v in city.parking_spots:
		var dd: float = (spot_v.pos as Vector3).distance_squared_to(pp)
		if dd < SPAWN_RADIUS * SPAWN_RADIUS and not _spot_cars.has(spot_v.id):
			cands.append([dd, spot_v])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var added := 0
	for cv in cands:
		var spot_v = cv[1]
		if _spot_cars.size() >= max_parked or added >= 6:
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
		added += 1
		_spot_cars[i] = v2
		_spot_pos[i] = sp



# --- Boats on the river, trains at stations, planes at the airport gates. ------
const SPECIAL_SPAWN := 420.0
const SPECIAL_DESPAWN := 650.0
var _special := {}       # key -> Vehicle
var _no_track := {}      # stations with no railway close enough

func _special_spawns(pp: Vector3) -> void:
	for k in _special.keys():
		var v: Vehicle = _special[k]
		if not is_instance_valid(v):
			_special.erase(k)
			continue
		if v.driver == null and v.global_position.distance_to(pp) > SPECIAL_DESPAWN:
			v.queue_free()
			_special.erase(k)
	var idx: Dictionary = city.index
	var boats: Array = idx.get("boat_spots", [])
	for i in boats.size():
		var b: Array = boats[i]
		_try_special("b%d" % i, "boat", Vector3(b[0], CityData.WATER_Y, b[1]), b[2], pp)
	var planes: Array = idx.get("plane_spots", [])
	for i in planes.size():
		if i % 3 != 0:
			continue   # every third gate has a plane
		var p: Array = planes[i]
		_try_special("p%d" % i, "plane", Vector3(p[0], 0.0, p[1]), p[2], pp)
	var stations: Array = idx.get("stations", [])
	for i in stations.size():
		var st: Array = stations[i]
		_try_special("t%d" % i, "train", Vector3(st[1], 0.0, st[2]), 0.0, pp)
		_station_staff("g%d" % i, Vector3(st[1], 0.0, st[2]), pp)


func _try_special(key: String, type_id: String, pos: Vector3, yaw: float, pp: Vector3) -> void:
	if _special.has(key) or _no_track.has(key):
		return
	var d := Vector2(pos.x - pp.x, pos.z - pp.z).length()
	if d > SPECIAL_SPAWN or d < 40.0:
		return
	var v := spawn(type_id, pos, yaw)
	v.locked = false
	if type_id == "train" and not v.snap_to_rails():
		v.queue_free()
		_no_track[key] = true
		return
	_special[key] = v



# --- Scot Trail's Track Safe team: purple vests, at every station. ------------
const STAFF_LINES := [
	"Haw! You! Get oot that cab!",
	"That's a Scot Trail train, pal! Ye need a ticket tae even LOOK at it!",
	"Ye cannae drive that! Ye're no' even in the union!",
	"Code purple! Code purple! Somebody's nicked the 17:42!",
]
var _staff := {}         # key -> Array of NPC

func _station_staff(key: String, pos: Vector3, pp: Vector3) -> void:
	var d := Vector2(pos.x - pp.x, pos.z - pp.z).length()
	if _staff.has(key):
		if d > 300.0:
			for n in _staff[key]:
				if is_instance_valid(n):
					n.queue_free()
			_staff.erase(key)
		return
	if d > 220.0:
		return
	var crew: Array = []
	for k in 2:
		var spot: Vector3 = city.find_open_spot(pos + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12)), 0.6, 25.0)
		var g := NPC.new()
		g.setup(Color(0.45, 0.12, 0.6), Color(0.1, 0.1, 0.13), "TRACK SAFE")
		add_child(g)
		g.global_position = spot
		g.face = Game.player
		g.add_to_group("track_safe")
		crew.append(g)
	_staff[key] = crew


func _on_player_entered(v: Node) -> void:
	if not (v is Vehicle) or (v as Vehicle).kind() != "train":
		return
	var said := false
	for n in get_tree().get_nodes_in_group("track_safe"):
		var g: NPC = n
		if g.down or g.global_position.distance_to(Game.player.global_position) > 80.0:
			continue
		g.walk_speed = 5.0
		g.walk_to = (v as Vehicle).global_position
		if not said and Game.hud:
			said = true
			Game.hud.say("TRACK SAFE", STAFF_LINES[_rng.randi() % STAFF_LINES.size()], 3.0)
