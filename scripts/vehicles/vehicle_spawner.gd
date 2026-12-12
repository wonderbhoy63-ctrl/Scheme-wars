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


func spawn(type_id: String, pos: Vector3, yaw: float, color = null, clear_parked := true) -> Vehicle:
	Game.step("putting a %s on the road" % type_id)
	if clear_parked:
		# Missions and specials put vehicles where they like: move any parked car
		# out of the way first, or the two get jammed together and wreck.
		for sid in _spot_cars.keys():
			var pv = _spot_cars[sid]
			if is_instance_valid(pv) and pv.driver == null and pv.global_position.distance_to(pos) < 6.0:
				pv.queue_free()
				_spot_cars.erase(sid)
				_taken[sid] = true
		for spot_v in city.parking_spots if city else []:
			if (spot_v.pos as Vector3).distance_to(pos) < 6.0:
				_taken[spot_v.id] = true
		_ghost_sig = ""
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
	_timer = 0.5
	var pp: Vector3 = Game.player.global_position
	# Parked cars: real ones near Mick, cheap stand-ins further out.
	for idx in _spot_cars.keys():
		var v = _spot_cars[idx]
		if not is_instance_valid(v):
			_spot_cars.erase(idx)
			_taken[idx] = true
			continue
		if v.driver != null or v.global_position.distance_to(_spot_pos[idx]) > 6.0:
			# It has been moved: the spot stays empty for now.
			_spot_cars.erase(idx)
			_taken[idx] = true
		elif not v.is_player_owned and v.global_position.distance_to(pp) > REAL_DROP:
			v.queue_free()
			_spot_cars.erase(idx)
	_special_spawns(pp)
	if _taken.size() > 400:
		_taken.clear()
	var max_parked: int = [20, 34, 48][clampi(int(Game.settings.graphics), 0, 2)]
	if int(Game.settings.safe_level) >= 3:
		max_parked = 0
	var cands: Array = []
	for spot_v in city.parking_spots:
		var sid: String = spot_v.id
		if _spot_cars.has(sid) or _taken.has(sid):
			continue
		var dd: float = (spot_v.pos as Vector3).distance_squared_to(pp)
		# Never drop a car on Mick's head (it shoves him through the pavement).
		if dd < 16.0:
			continue
		if dd < REAL_RADIUS * REAL_RADIUS and not spot_car(sid).is_empty():
			cands.append([dd, spot_v])
	cands.sort_custom(func(a, b): return a[0] < b[0])
	var added := 0
	for cv in cands:
		if _spot_cars.size() >= max_parked or added >= 8:
			break
		var spot: Dictionary = cv[1]
		var sid: String = spot.id
		if _someone_on((spot.pos as Vector3)):
			continue
		var sc := spot_car(sid)
		# Same type and colour as the stand-in it replaces, so the swap is invisible.
		var v2 := spawn(sc[0], spot.pos, spot.yaw, sc[1], false)
		v2.locked = posmod(hash(sid) >> 12, 100) < 35
		added += 1
		_spot_cars[sid] = v2
		_spot_pos[sid] = spot.pos
	_update_ghosts(pp)


## Is a person standing where a car would go?
func _someone_on(p: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(2.4, 2.0, 5.0)
	q.shape = sh
	q.transform = Transform3D(Basis(), p + Vector3(0, 1.0, 0))
	q.collision_mask = 4 | 2   # people and other vehicles
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


# --- Stand-in parked cars ------------------------------------------------------
const REAL_RADIUS := 70.0     # parked cars this close are real: solid and stealable
const REAL_DROP := 120.0      # unmoved ones further than this go back to stand-ins
const GHOST_RANGE := 200.0
const SPOT_TYPES := {"hatchback": 0.38, "saloon": 0.3, "cab": 0.07, "van": 0.19, "motorbike": 0.06}
var _taken := {}              # spot id -> true once its car was driven off or wrecked
var _ghost_mm := {}           # type -> MultiMeshInstance3D


## What is parked at a spot, decided by its id so it is the same every visit:
## [] for an empty spot, else [type, colour].
func spot_car(sid: String) -> Array:
	var h := hash(sid)
	if posmod(h, 100) >= 74:
		return []
	var r := float(posmod(h >> 8, 1000)) / 1000.0
	var acc := 0.0
	var t := "hatchback"
	for k in SPOT_TYPES:
		acc += SPOT_TYPES[k]
		if r <= acc:
			t = k
			break
	var cols: Array = VehicleData.TYPES[t].colors
	return [t, cols[posmod(h >> 4, cols.size())]]


func _ghost_for(t: String) -> MultiMeshInstance3D:
	if _ghost_mm.has(t):
		return _ghost_mm[t]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	Game.step("making far-off parked %ss" % t)
	mm.mesh = VehicleModel.ghost_mesh(t)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.top_level = true
	mmi.visibility_range_end = GHOST_RANGE
	mmi.visibility_range_end_margin = 20.0
	# Far parked cars don't need shadows: halves their cost on a phone.
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	_ghost_mm[t] = mmi
	return mmi


var _ghost_at := Vector3(INF, 0, 0)
var _ghost_sig := ""


func _update_ghosts(pp: Vector3) -> void:
	if Game.safe_mode or not VehicleModel.can_merge():
		for t in _ghost_mm:
			(_ghost_mm[t] as MultiMeshInstance3D).multimesh.instance_count = 0
		return
	# Only redo the stand-ins when something changed: Mick moved a bit, a real
	# car came or went, or tiles streamed in or out.
	var sig := "%d|%d|%d" % [_spot_cars.size(), _taken.size(), city.parking_spots.size()]
	if sig == _ghost_sig and pp.distance_to(_ghost_at) < 15.0:
		return
	_ghost_sig = sig
	_ghost_at = pp
	var per := {}
	for spot_v in city.parking_spots:
		var sid: String = spot_v.id
		if _spot_cars.has(sid) or _taken.has(sid):
			continue
		var pos: Vector3 = spot_v.pos
		var gd := pos.distance_squared_to(pp)
		if gd > GHOST_RANGE * GHOST_RANGE or gd < 16.0:
			continue
		var sc := spot_car(sid)
		if sc.is_empty() or sc[0] == "motorbike":
			continue
		if not per.has(sc[0]):
			per[sc[0]] = [[], []]
		per[sc[0]][0].append(Transform3D(Basis(Vector3.UP, float(spot_v.yaw)), pos - Vector3(0, 0.3, 0)))
		per[sc[0]][1].append(sc[1])
	for t in SPOT_TYPES:
		if t == "motorbike":
			continue
		if not per.has(t) and not _ghost_mm.has(t):
			continue
		var mm: MultiMesh = _ghost_for(t).multimesh
		var xs: Array = per[t][0] if per.has(t) else []
		var cs: Array = per[t][1] if per.has(t) else []
		mm.instance_count = xs.size()
		for i in xs.size():
			mm.set_instance_transform(i, xs[i])
			mm.set_instance_color(i, cs[i])


# --- Boats on the river, trains at stations, planes at the airport gates. ------
const SPECIAL_SPAWN := 420.0
const SPECIAL_DESPAWN := 650.0
var _special := {}       # key -> Vehicle
var _no_track := {}      # stations with no railway close enough

func _special_spawns(pp: Vector3) -> void:
	for k in _special.keys():
		var v = _special[k]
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
