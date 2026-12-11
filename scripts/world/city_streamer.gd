class_name CityStreamer
extends Node3D
## Real Glasgow, streamed in 250 m tiles from data/map (made from Overture Maps /
## OpenStreetMap data by tools/osm/build_map.py).
##
## Each tile has two levels:
##   base   ground, river, parks, roads, rails, buildings, bridges (drawn out to the
##          view distance so the skyline is there)
##   extras trees, street lamps, traffic lights, bus shelters, benches, walls,
##          chimneys, collision and parking spots (only near the player)
## Tiles are built a few per frame so driving never stalls, and freed when far away.
##
## Other systems read:
##   parking_spots   kerbside spots in loaded tiles  [{id, pos, yaw}]
##   lamp_positions  lamp heads near the player (for the street-light pool)
##   signal_phase    "ns" / "ew" / "amber" for traffic
##   landmark(name)  world position of a named landmark

const TILE := 250.0
const DATA := "res://data/map/"
const EXTRAS_RADIUS := 380.0
const WATER_SURFACE := -2.0
const SHALLOW_SURFACE := -0.3

var index := {}
var tile_set := {}            # Vector2i -> true (tiles that exist on disk)
var tiles := {}               # Vector2i -> record
var parking_spots: Array = []
var lamp_positions := PackedVector3Array()
var signal_phase := "ns"
var view_radius := 700.0

var building_material: ShaderMaterial
var road_material: ShaderMaterial
var pave_material: ShaderMaterial
var plaza_material: ShaderMaterial
var ground_material: ShaderMaterial
var path_material: ShaderMaterial
var air_material: ShaderMaterial
var grass_material: ShaderMaterial
var water_material: ShaderMaterial
var quay_material: ShaderMaterial
var lamp_head_material: StandardMaterial3D
var prop_material: StandardMaterial3D
var tl_materials := {}        # "ns_r" etc.

var _meshes := {}             # shared prop meshes
var _focus := Vector3.ZERO
var _stream_timer := 0.0
var _queue: Array = []        # [[key, level]]
var _signal_time := 0.0
var _light_pool: Array = []
var _light_timer := 0.0
var _rng := RandomNumberGenerator.new()


# =============================================================================
# Setup
# =============================================================================
func build() -> void:
	var f := FileAccess.open(DATA + "index.json", FileAccess.READ)
	index = JSON.parse_string(f.get_as_text())
	for t in index.tiles:
		tile_set[Vector2i(int(t[0]), int(t[1]))] = true
	_make_materials()
	_make_meshes()
	_make_light_pool()
	# The river bed: anything that falls in the Clyde lands here.
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(cs)
	floor_body.position.y = -6.0
	add_child(floor_body)
	Landmarks.build(self)


## Build the ground around a point right now (start-up and teleports). Only
## the near tiles are built at once; the rest stream in over the next frames,
## so the phone never freezes long enough for Android to kill the game.
const LOAD_NOW_RADIUS := 260.0


func load_around(p: Vector3) -> void:
	_focus = p
	_update_wanted_tiles()
	_queue.sort_custom(func(a, b): return _tile_dist(a[0], p.x, p.z) < _tile_dist(b[0], p.x, p.z))
	var later: Array = []
	for job in _queue:
		if _tile_dist(job[0], p.x, p.z) < LOAD_NOW_RADIUS:
			_build_job(job)
		else:
			later.append(job)
	_queue = later


## Make sure the tiles under a spot have solid ground, without moving the
## streaming focus (spawning or rescuing someone away from Mick).
func ensure_ground(p: Vector3, radius := 0.0) -> void:
	var lo := Vector2i(floori((p.x - radius) / TILE), floori((p.z - radius) / TILE))
	var hi := Vector2i(floori((p.x + radius) / TILE), floori((p.z + radius) / TILE))
	for ix in range(lo.x, hi.x + 1):
		for iz in range(lo.y, hi.y + 1):
			var key := Vector2i(ix, iz)
			if not tile_set.has(key):
				continue
			var rec = tiles.get(key)
			if rec == null or int(rec.level) < 2:
				_build_job([key, 2])


## Is the ground at this point solid right now? Ground collision only exists
## in tiles near Mick; anything outside them must hold still or it falls
## through the world.
func solid_at(p: Vector3) -> bool:
	var key := Vector2i(int(floor(p.x / TILE)), int(floor(p.z / TILE)))
	if not tile_set.has(key):
		return true   # off the map: the river-bed floor catches it
	var rec = tiles.get(key)
	return rec != null and int(rec.level) >= 2


func landmark(name_: String) -> Vector3:
	var l: Array = index.landmarks.get(name_, [0, 0])
	return Vector3(l[0], 0, l[1])


## World position of a real longitude/latitude (same projection as build_map.py).
func geo(lon: float, lat: float) -> Vector3:
	var o: Array = index.origin
	var kx := cos(deg_to_rad(float(o[1]))) * 111320.0
	return Vector3((lon - float(o[0])) * kx, 0, -(lat - float(o[1])) * 110574.0)


func district_at(p: Vector3) -> String:
	var best := ""
	var bd := INF
	for d in index.districts:
		var dd: float = Vector2(d[1], d[2]).distance_squared_to(Vector2(p.x, p.z))
		if dd < bd:
			bd = dd
			best = d[0]
	return best


func bounds() -> Rect2:
	var b: Array = index.bounds
	return Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])


func _make_materials() -> void:
	building_material = _shader("building")
	building_material.set_shader_parameter("real_map", true)
	road_material = _shader("road")
	pave_material = _shader("pavement")
	plaza_material = _shader("pavement")
	ground_material = _shader("pavement")
	ground_material.set_shader_parameter("mixed", 1.0)
	plaza_material.set_shader_parameter("tint", Vector3(0.46, 0.41, 0.37))
	air_material = _shader("pavement")
	air_material.set_shader_parameter("tint", Vector3(0.3, 0.3, 0.3))
	path_material = _shader("pavement")
	path_material.set_shader_parameter("tint", Vector3(0.34, 0.31, 0.27))
	grass_material = _shader("grass")
	water_material = _shader("water")
	quay_material = _shader("quay")
	lamp_head_material = StandardMaterial3D.new()
	lamp_head_material.albedo_color = Color(1.0, 0.9, 0.7)
	lamp_head_material.emission_enabled = true
	lamp_head_material.emission = Color(1.0, 0.8, 0.5)
	prop_material = StandardMaterial3D.new()
	prop_material.vertex_color_use_as_albedo = true
	prop_material.roughness = 0.8
	for axis in ["ns", "ew"]:
		for l in ["r", "a", "g"]:
			var m := StandardMaterial3D.new()
			var col := {"r": Color(1, 0.1, 0.05), "a": Color(1, 0.6, 0.05), "g": Color(0.2, 1, 0.4)}[l] as Color
			m.albedo_color = col * 0.3
			m.emission_enabled = true
			m.emission = col
			tl_materials["%s_%s" % [axis, l]] = m


func _shader(name_: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % name_)
	return m


func _make_meshes() -> void:
	var box := BoxMesh.new()
	box.material = prop_material
	_meshes.box = box
	# Round props (pillar boxes, litter bins, bollards): unit cylinder like the box.
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.material = prop_material
	_meshes.cyl = cyl
	# Trees: a bark surface (fixed brown) and a leaf surface (coloured per instance),
	# so the per-tree leaf colour never tints the trunk or vice versa.
	var crown := SphereMesh.new()
	crown.radius = 1.0
	crown.height = 1.7
	crown.radial_segments = 8
	crown.rings = 5
	var bark_mat := StandardMaterial3D.new()
	bark_mat.albedo_color = Color(0.3, 0.24, 0.18)
	bark_mat.roughness = 0.95
	var birch_bark := StandardMaterial3D.new()
	birch_bark.albedo_color = Color(0.82, 0.8, 0.74)
	birch_bark.roughness = 0.9
	var tm := StandardMaterial3D.new()
	tm.vertex_color_use_as_albedo = true
	tm.roughness = 0.9
	tm.backlight_enabled = true
	tm.backlight = Color(0.25, 0.3, 0.12)
	_meshes.tree = _tree_mesh(
		[[0.22, 0.14, 3.2, Vector3(0, 1.6, 0), Basis()],
		 [0.1, 0.05, 1.8, Vector3(0, 3.4, 0), Basis(Vector3.FORWARD, 0.7)],
		 [0.1, 0.05, 1.8, Vector3(0, 3.4, 0), Basis(Vector3.UP, 2.1) * Basis(Vector3.FORWARD, -0.6)],
		 [0.1, 0.05, 1.8, Vector3(0, 3.4, 0), Basis(Vector3.UP, 4.0) * Basis(Vector3.FORWARD, 0.5)]],
		[[Vector3(0, 4.5, 0), Vector3.ONE * 2.2], [Vector3(1.1, 3.9, 0.5), Vector3.ONE * 1.6], [Vector3(-1.0, 4.0, -0.6), Vector3.ONE * 1.7],
		 [Vector3(0.3, 4.2, -1.1), Vector3.ONE * 1.5], [Vector3(-0.5, 4.1, 1.0), Vector3.ONE * 1.5],
		 [Vector3(0.5, 5.4, 0.3), Vector3.ONE * 1.6], [Vector3(-0.4, 5.7, -0.3), Vector3.ONE * 1.3], [Vector3(0.1, 6.3, 0.1), Vector3.ONE * 1.0]],
		crown, bark_mat, tm)
	_meshes.birch = _tree_mesh(
		[[0.14, 0.06, 6.5, Vector3(0, 3.25, 0), Basis()]],
		[[Vector3(0, 4.2, 0), Vector3(1.4, 1.6, 1.4)], [Vector3(0.2, 5.4, 0.1), Vector3(1.2, 1.8, 1.2)], [Vector3(-0.1, 6.6, 0), Vector3(0.9, 1.6, 0.9)]],
		crown, birch_bark, tm)
	# Cheap far-away versions of the trees: a trunk and two leaf blobs, no shadows.
	var far_crown := SphereMesh.new()
	far_crown.radius = 1.0
	far_crown.height = 2.0
	far_crown.radial_segments = 7
	far_crown.rings = 3
	_meshes.tree_far = _tree_mesh(
		[[0.22, 0.14, 3.4, Vector3(0, 1.7, 0), Basis()]],
		[[Vector3(0, 4.4, 0), Vector3(3.0, 2.4, 3.0)], [Vector3(0.2, 5.7, -0.1), Vector3(2.1, 1.9, 2.1)]],
		far_crown, bark_mat, tm)
	_meshes.birch_far = _tree_mesh(
		[[0.14, 0.06, 6.5, Vector3(0, 3.25, 0), Basis()]],
		[[Vector3(0, 4.6, 0), Vector3(1.5, 2.2, 1.5)], [Vector3(0.1, 6.3, 0), Vector3(1.1, 1.8, 1.1)]],
		far_crown, birch_bark, tm)
	# Shrub / hedge clump: three squashed low-poly blobs.
	var bs := SurfaceTool.new()
	bs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var blob := SphereMesh.new()
	blob.radius = 0.5
	blob.height = 0.8
	blob.radial_segments = 6
	blob.rings = 3
	bs.set_color(Color(1, 1, 1))
	for c in [[Vector3(0, 0.45, 0), Vector3(1.6, 1.1, 1.3)], [Vector3(0.45, 0.35, 0.25), Vector3(1.1, 0.9, 1.0)], [Vector3(-0.4, 0.38, -0.2), Vector3(1.2, 0.95, 1.1)]]:
		bs.append_from(blob, 0, Transform3D(Basis.from_scale(c[1]), c[0]))
	bs.generate_normals()
	var bush := bs.commit()
	var bmat := StandardMaterial3D.new()
	bmat.vertex_color_use_as_albedo = true
	bmat.roughness = 0.95
	bush.surface_set_material(0, bmat)
	_meshes.bush = bush
	# Glasgow lamp standard: tall grey pole with a flat head on an outreach arm.
	var pole := BoxMesh.new()
	pole.size = Vector3(0.16, 8.0, 0.16)
	pole.material = _flat(Color(0.25, 0.27, 0.29), 0.5, 0.5)
	_meshes.pole = pole
	var head := BoxMesh.new()
	head.size = Vector3(0.45, 0.16, 0.9)
	head.material = lamp_head_material
	_meshes.lamp_head = head
	var arm := BoxMesh.new()
	arm.size = Vector3(0.08, 0.08, 1.4)
	arm.material = pole.material
	_meshes.arm = arm
	var lens := BoxMesh.new()
	lens.size = Vector3(0.22, 0.22, 0.12)
	_meshes.lens = lens


## Bark cylinders [bottom_r, top_r, height, centre, basis] + leaf blobs [centre, scale].
func _tree_mesh(limbs: Array, blobs: Array, crown: SphereMesh, bark: Material, leaves: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for l in limbs:
		var cyl := CylinderMesh.new()
		cyl.bottom_radius = l[0]
		cyl.top_radius = l[1]
		cyl.height = l[2]
		cyl.radial_segments = 6
		cyl.rings = 1
		var b: Basis = l[4]
		st.append_from(cyl, 0, Transform3D(b, l[3] + b * Vector3(0, 0.0, 0)))
	st.generate_normals()
	st.commit(am)
	am.surface_set_material(0, bark)
	var lt := SurfaceTool.new()
	lt.begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in blobs:
		lt.append_from(crown, 0, Transform3D(Basis(Vector3.UP, (c[0] as Vector3).x * 3.0) * Basis.from_scale(c[1]), c[0]))
	lt.generate_normals()
	lt.commit(am)
	am.surface_set_material(1, leaves)
	return am


func _flat(c: Color, metal := 0.0, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


# =============================================================================
# Per frame
# =============================================================================
func _process(delta: float) -> void:
	var night := Game.night_factor()
	var wet := 0.0
	if Game.weather:
		wet = Game.weather.wetness
	building_material.set_shader_parameter("night", night)
	for nm in Landmarks.night_mats:
		(nm[0] as StandardMaterial3D).emission_energy_multiplier = night * float(nm[1])
	for m in [building_material, road_material, pave_material, plaza_material, ground_material, path_material, grass_material, air_material]:
		(m as ShaderMaterial).set_shader_parameter("wet", wet)
	lamp_head_material.emission_energy_multiplier = 0.2 + night * 3.5
	if crowd_material:
		var hr := Game.time_of_day
		var out := 1.0
		if hr < 6.0 or hr > 23.5:
			out = 0.15
		elif hr < 8.0 or hr > 21.0:
			out = 0.5
		crowd_material.set_shader_parameter("crowd", out * (1.0 - wet * 0.35))
		crowd_material.set_shader_parameter("night", night)
	_update_signals(delta)

	var cam := get_viewport().get_camera_3d()
	if Game.player:
		_focus = Game.player.global_position
	elif cam:
		_focus = cam.global_position
	view_radius = [520.0, 750.0, 1050.0][clampi(int(Game.settings.graphics), 0, 2)]
	_stream_timer -= delta
	if _stream_timer <= 0.0:
		_stream_timer = 0.3
		_update_wanted_tiles()
	# Build within a time budget so frames stay smooth.
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < 6000:
		_build_job(_queue.pop_front())
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_update_light_pool(night)


func _update_wanted_tiles() -> void:
	var fx := _focus.x
	var fz := _focus.z
	var want := {}
	var r := int(ceil(view_radius / TILE))
	var cx := int(floor(fx / TILE))
	var cz := int(floor(fz / TILE))
	for ix in range(cx - r, cx + r + 1):
		for iz in range(cz - r, cz + r + 1):
			var key := Vector2i(ix, iz)
			if not tile_set.has(key):
				continue
			var d := _tile_dist(key, fx, fz)
			if d < view_radius:
				want[key] = 2 if d < EXTRAS_RADIUS else 1
	# Unload / downgrade.
	for key in tiles.keys():
		var rec: Dictionary = tiles[key]
		var lvl: int = want.get(key, 0)
		var d2 := _tile_dist(key, fx, fz)
		if lvl == 0 and d2 > view_radius + 120.0:
			_free_tile(key)
		elif rec.level == 2 and lvl < 2 and d2 > EXTRAS_RADIUS + 100.0:
			_free_extras(rec)
			rec.level = 1
	# Queue what is missing, nearest first.
	_queue.clear()
	for key in want.keys():
		var have: int = tiles[key].level if tiles.has(key) else 0
		if want[key] > have:
			_queue.append([key, want[key], _tile_dist(key, fx, fz)])
	_queue.sort_custom(func(a, b): return a[2] < b[2])


func _tile_dist(key: Vector2i, fx: float, fz: float) -> float:
	var x0 := key.x * TILE
	var z0 := key.y * TILE
	var dx := maxf(0.0, maxf(x0 - fx, fx - (x0 + TILE)))
	var dz := maxf(0.0, maxf(z0 - fz, fz - (z0 + TILE)))
	return sqrt(dx * dx + dz * dz)


func _build_job(job: Array) -> void:
	var key: Vector2i = job[0]
	var level: int = job[1]
	if not tiles.has(key):
		var f := FileAccess.open(DATA + "tiles/%d_%d.json" % [key.x, key.y], FileAccess.READ)
		if f == null:
			tile_set.erase(key)
			return
		var data: Dictionary = JSON.parse_string(f.get_as_text())
		var rec := {"level": 0, "data": data, "base": [], "extras": [], "body": RID(), "shapes": [], "spots": [], "lamps": PackedVector3Array()}
		tiles[key] = rec
		Game.step("building map tile %d,%d" % [key.x, key.y])
		_build_base(key, rec)
		rec.level = 1
	var r: Dictionary = tiles[key]
	if level >= 2 and r.level < 2:
		Game.step("adding street detail to tile %d,%d" % [key.x, key.y])
		_build_extras(key, r)
		r.level = 2
		_refresh_registries()


func _free_tile(key: Vector2i) -> void:
	var rec: Dictionary = tiles[key]
	_free_extras(rec)
	for n in rec.base:
		(n as Node).queue_free()
	tiles.erase(key)


func _free_extras(rec: Dictionary) -> void:
	for n in rec.extras:
		(n as Node).queue_free()
	rec.extras = []
	if rec.body.is_valid():
		PhysicsServer3D.free_rid(rec.body)
		rec.body = RID()
	for s in rec.shapes:
		PhysicsServer3D.free_rid(s)
	rec.shapes = []
	rec.spots = []
	rec.erase("shop_pts")
	rec.lamps = PackedVector3Array()
	_refresh_registries()


func _refresh_registries() -> void:
	parking_spots.clear()
	lamp_positions = PackedVector3Array()
	for key in tiles.keys():
		var rec: Dictionary = tiles[key]
		parking_spots.append_array(rec.spots)
		lamp_positions.append_array(rec.lamps)


func _exit_tree() -> void:
	for key in tiles.keys():
		var rec: Dictionary = tiles[key]
		if rec.body.is_valid():
			PhysicsServer3D.free_rid(rec.body)
		for s in rec.shapes:
			PhysicsServer3D.free_rid(s)


# =============================================================================
# Geometry helpers
# =============================================================================
class MeshBuf:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()

	## Adds a triangle whose front face points along `want` (Godot draws clockwise faces).
	func tri(a: Vector3, b: Vector3, cc: Vector3, normal: Vector3, col := Color.WHITE,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, u2 := Vector2.ZERO) -> void:
		if (b - a).cross(cc - a).dot(normal) > 0.0:
			var t := b
			b = cc
			cc = t
			var tu := ub
			ub = uc
			uc = tu
		v.append(a); v.append(b); v.append(cc)
		n.append(normal); n.append(normal); n.append(normal)
		c.append(col); c.append(col); c.append(col)
		uv.append(ua); uv.append(ub); uv.append(uc)
		uv2.append(u2); uv2.append(u2); uv2.append(u2)

	func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, normal: Vector3, col := Color.WHITE,
			ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO, ud := Vector2.ZERO, u2 := Vector2.ZERO) -> void:
		tri(a, b, cc, normal, col, ua, ub, uc, u2)
		tri(a, cc, d, normal, col, ua, uc, ud, u2)

	func commit(mat: Material) -> ArrayMesh:
		if v.is_empty():
			return null
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
		return m


func _add_mesh(rec: Dictionary, list: String, origin: Vector3, buf: MeshBuf, mat: Material, shadows := false, range_end := 0.0) -> MeshInstance3D:
	var mesh := buf.commit(mat)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = origin
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if range_end > 0.0:
		mi.visibility_range_end = range_end
		mi.visibility_range_end_margin = 20.0
	add_child(mi)
	(rec[list] as Array).append(mi)
	return mi


static func _pts(flat: Array, start := 0, count := -1) -> PackedVector2Array:
	var out := PackedVector2Array()
	var end := flat.size() if count < 0 else start + count * 2
	var i := start
	while i < end:
		out.append(Vector2(float(flat[i]) * 0.1, float(flat[i + 1]) * 0.1))
		i += 2
	return out


func _flat_tris(buf: MeshBuf, flat: Array, y: float, col := Color.WHITE) -> void:
	var i := 0
	while i + 5 < flat.size():
		var a := Vector3(flat[i] * 0.1, y, flat[i + 1] * 0.1)
		var b := Vector3(flat[i + 2] * 0.1, y, flat[i + 3] * 0.1)
		var c := Vector3(flat[i + 4] * 0.1, y, flat[i + 5] * 0.1)
		buf.tri(a, b, c, Vector3.UP, col)
		i += 6


# =============================================================================
# Base level
# =============================================================================
func _build_base(key: Vector2i, rec: Dictionary) -> void:
	var d: Dictionary = rec.data
	var origin := Vector3(key.x * TILE, 0, key.y * TILE)
	_rng.seed = hash(key)
	# Ground (pavement-grey), with holes where there is water.
	var g := MeshBuf.new()
	if d.has("ground"):
		_flat_tris(g, d.ground, 0.0)
	else:
		g.quad(Vector3(0, 0, 0), Vector3(TILE, 0, 0), Vector3(TILE, 0, TILE), Vector3(0, 0, TILE), Vector3.UP)
	_add_mesh(rec, "base", origin, g, ground_material)
	if d.has("green"):
		var gb := MeshBuf.new()
		_flat_tris(gb, d.green, 0.02)
		_add_mesh(rec, "base", origin, gb, grass_material)
	if d.has("air"):
		var ab := MeshBuf.new()
		_flat_tris(ab, d.air, 0.025)
		_add_mesh(rec, "base", origin, ab, air_material)
	if d.has("plaza"):
		var pb := MeshBuf.new()
		_flat_tris(pb, d.plaza, 0.015)
		_add_mesh(rec, "base", origin, pb, plaza_material)
	if d.has("water") or d.has("shallow"):
		var wb := MeshBuf.new()
		if d.has("water"):
			_flat_tris(wb, d.water, WATER_SURFACE)
		if d.has("shallow"):
			_flat_tris(wb, d.shallow, SHALLOW_SURFACE)
		_add_mesh(rec, "base", origin, wb, water_material)
	if d.has("quay"):
		var qb := MeshBuf.new()
		var q: Array = d.quay
		var i := 0
		while i + 4 < q.size():
			var a := Vector2(q[i], q[i + 1]) * 0.1
			var b := Vector2(q[i + 2], q[i + 3]) * 0.1
			var depth: float = float(q[i + 4]) * 0.1 + 1.0
			var nrm := Vector3(b.y - a.y, 0, a.x - b.x).normalized()
			qb.quad(Vector3(a.x, 0.02, a.y), Vector3(b.x, 0.02, b.y), Vector3(b.x, -depth, b.y), Vector3(a.x, -depth, a.y), nrm)
			i += 5
		_add_mesh(rec, "base", origin, qb, quay_material)
	if d.has("decks"):
		var db := MeshBuf.new()
		_flat_tris(db, d.decks, 0.0)
		var dk: Array = d.decks
		var j := 0
		while j + 5 < dk.size():
			var a2 := Vector3(dk[j] * 0.1, -1.4, dk[j + 1] * 0.1)
			var b2 := Vector3(dk[j + 2] * 0.1, -1.4, dk[j + 3] * 0.1)
			var c2 := Vector3(dk[j + 4] * 0.1, -1.4, dk[j + 5] * 0.1)
			db.tri(a2, b2, c2, Vector3.DOWN)
			j += 6
		_add_mesh(rec, "base", origin, db, pave_material, true)
	if d.has("roads"):
		Game.step("  tile part: roads")
		_build_roads(rec, origin, d.roads)
	if d.has("rails"):
		Game.step("  tile part: railways")
		_build_rails(rec, origin, d.rails)
	if d.has("bldg"):
		Game.step("  tile part: buildings")
		_build_buildings(rec, origin, d.bldg)


func _build_roads(rec: Dictionary, origin: Vector3, roads: Array) -> void:
	var rb := MeshBuf.new()
	var fb := MeshBuf.new()
	var pb := MeshBuf.new()
	for r in roads:
		var arr: Array = r
		var cid: int = arr[0]
		var hw: float = float(arr[1]) * 0.05
		var pts := _pts(arr, 2)
		if pts.size() < 2:
			continue
		var buf: MeshBuf = rb
		var y := 0.04 + (8 - cid) * 0.003
		var col := Color(1.0 if cid <= 4 else 0.0, 0.0, 1.0 if cid == 0 else 0.0)
		if cid == 8:
			buf = fb
			y = 0.03
		elif cid == 7:
			buf = pb
			y = 0.035
		_ribbon(buf, pts, hw, y, col)
	_add_mesh(rec, "base", origin, rb, road_material)
	_add_mesh(rec, "base", origin, fb, path_material, false, 400.0)
	_add_mesh(rec, "base", origin, pb, plaza_material)


## A flat strip along a polyline with mitred corners. UV.x across (0-1), UV.y metres along.
func _ribbon(buf: MeshBuf, pts: PackedVector2Array, hw: float, y: float, col: Color) -> void:
	var n := pts.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var dir_in := (pts[i] - pts[i - 1]).normalized() if i > 0 else (pts[1] - pts[0]).normalized()
		var dir_out := (pts[i + 1] - pts[i]).normalized() if i < n - 1 else dir_in
		var tangent := (dir_in + dir_out).normalized()
		if tangent.length_squared() < 0.01:
			tangent = dir_out
		var normal := Vector2(-tangent.y, tangent.x)
		var miter := hw / maxf(0.4, normal.dot(Vector2(-dir_out.y, dir_out.x)))
		left.append(pts[i] + normal * miter)
		right.append(pts[i] - normal * miter)
	var dist := 0.0
	for i in n - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		var a := Vector3(left[i].x, y, left[i].y)
		var b := Vector3(left[i + 1].x, y, left[i + 1].y)
		var c := Vector3(right[i + 1].x, y, right[i + 1].y)
		var d := Vector3(right[i].x, y, right[i].y)
		buf.quad(a, b, c, d, Vector3.UP, col, Vector2(0, dist), Vector2(0, dist + seg), Vector2(1, dist + seg), Vector2(1, dist))
		dist += seg


func _build_rails(rec: Dictionary, origin: Vector3, rails: Array) -> void:
	var bb := MeshBuf.new()
	for r in rails:
		var pts := _pts(r)
		if pts.size() < 2:
			continue
		_ribbon(bb, pts, 1.7, 0.06, Color(0.28, 0.25, 0.22))
		for side in [-0.72, 0.72]:
			var off := PackedVector2Array()
			for i in pts.size():
				var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
				off.append(pts[i] + Vector2(-dir.y, dir.x) * side)
			_ribbon(bb, off, 0.05, 0.2, Color(0.45, 0.42, 0.4))
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.8
	_add_mesh(rec, "base", origin, bb, m)


func _build_buildings(rec: Dictionary, origin: Vector3, blds: Array) -> void:
	var wb := MeshBuf.new()
	var faces := PackedVector3Array()   # collision, tile-relative
	var chimneys: Array = []
	var facade: Array = []   # [centre, size, colour, yaw] drainpipes, dishes, vents
	var footprints: Array = []   # world-space outer rings
	for bd in blds:
		var b: Dictionary = bd
		var h: float = float(b.h) * 0.1
		var style: float = float(b.s) * 0.01
		var cc: Array = b.c
		var col := Color(cc[0] / 255.0, cc[1] / 255.0, cc[2] / 255.0, style)
		var seed := _rng.randf()
		var rings: Array = b.n
		var flat: Array = b.p
		var all_pts := _pts(flat)
		if _cleared(origin, all_pts, int(rings[0])):
			continue
		var inset: float = float(b.get("i", 0)) * 0.1
		var rise: float = float(b.get("r", 0)) * 0.1
		var top := PackedVector2Array()
		var start := 0
		var edge_id := 0
		for rn in rings:
			var count: int = rn
			var u := 0.0
			for k in count:
				var p := all_pts[start + k]
				var q := all_pts[start + (k + 1) % count]
				var seg := p.distance_to(q)
				if seg < 0.05:
					continue
				var nrm := Vector3(q.y - p.y, 0, p.x - q.x) / seg   # outward (rings are CCW, holes CW)
				var a := Vector3(p.x, 0, p.y)
				var bq := Vector3(q.x, 0, q.y)
				var u2 := Vector2(seed, float(edge_id))
				wb.quad(a, bq, bq + Vector3(0, h, 0), a + Vector3(0, h, 0), nrm, col,
						Vector2(u, 0), Vector2(u + seg, 0), Vector2(u + seg, h), Vector2(u, h), u2)
				faces.append_array([a, bq, bq + Vector3(0, h, 0), a, bq + Vector3(0, h, 0), a + Vector3(0, h, 0)])
				if start == 0 and seg > 4.0:
					_facade_bits(facade, a, bq, nrm, seg, h, style, seed, edge_id, u)
				u += seg
				edge_id += 1
			# Inset ring for a hipped slate roof.
			for k in count:
				if inset <= 0.0:
					top.append(all_pts[start + k])
					continue
				var p0 := all_pts[start + (k - 1 + count) % count]
				var p1 := all_pts[start + k]
				var p2 := all_pts[start + (k + 1) % count]
				var e1 := (p1 - p0).normalized()
				var e2 := (p2 - p1).normalized()
				var in1 := Vector2(-e1.y, e1.x)   # inward (left of travel)
				var in2 := Vector2(-e2.y, e2.x)
				var bis := (in1 + in2).normalized()
				if bis.length_squared() < 0.01:
					bis = in1
				var s := inset / maxf(0.45, bis.dot(in1))
				top.append(p1 + bis * minf(s, inset * 2.2))
			start += count
		var tris: Array = b.t
		var roof_y := h + rise
		# Flat roofs: a parapet round the edge and plant on top (AC units,
		# lift housing, water tank), seen from the motorway and the air.
		if inset <= 0.0 and h > 6.0 and rings.size() > 0:
			var n0r: int = rings[0]
			if n0r <= 16:
				var cen := Vector2.ZERO
				for k in n0r:
					cen += all_pts[k]
					var pa := all_pts[k]
					var pb := all_pts[(k + 1) % n0r]
					var sl := pa.distance_to(pb)
					if sl < 1.0:
						continue
					var dd := (pb - pa) / sl
					var nn := Vector2(dd.y, -dd.x)   # outward
					var mid := (pa + pb) * 0.5 - nn * 0.15
					facade.append([Vector3(mid.x, h + 0.35, mid.y), Vector3(sl, 0.7, 0.3), Color(col.r, col.g, col.b) * 0.85, atan2(-dd.y, dd.x)])
				cen /= float(n0r)
				var rr := fposmod(seed * 97.3, 1.0)
				var plant := Color(0.55, 0.56, 0.57)
				facade.append([Vector3(cen.x, h + 0.6, cen.y), Vector3(2.2, 1.2, 1.6), plant, rr * TAU])
				if rr > 0.4:
					facade.append([Vector3(cen.x + 3.0, h + 1.4, cen.y - 1.5), Vector3(2.6, 2.8, 2.6), Color(col.r, col.g, col.b) * 0.7, rr * TAU])
				if rr > 0.7:
					facade.append([Vector3(cen.x - 2.5, h + 0.45, cen.y + 2.0), Vector3(1.0, 0.9, 1.8), plant, rr * TAU + 0.6])
					facade.append([Vector3(cen.x - 2.5, h + 2.0, cen.y + 2.0), Vector3(0.08, 2.4, 0.08), Color(0.3, 0.3, 0.3), 0.0])
		# Collision lid at eaves height, so nothing can be dropped or spawned inside,
		# and the footprint for the "am I inside a building?" check.
		var lt := 0
		while lt + 2 < tris.size():
			var la := all_pts[int(tris[lt])]
			var lb := all_pts[int(tris[lt + 1])]
			var lc := all_pts[int(tris[lt + 2])]
			faces.append_array([Vector3(la.x, h, la.y), Vector3(lb.x, h, lb.y), Vector3(lc.x, h, lc.y)])
			lt += 3
		if rings.size() > 0:
			var n_out: int = rings[0]
			var fp := PackedVector2Array()
			for k in n_out:
				fp.append(all_pts[k] + Vector2(origin.x, origin.z))
			var bb := Rect2(fp[0], Vector2.ZERO)
			for v2 in fp:
				bb = bb.expand(v2)
			footprints.append([bb, fp])
		var roof_col := col if inset <= 0.0 else Color(0.2, 0.21, 0.24, 0.35)
		# Roof top.
		var t := 0
		while t + 2 < tris.size():
			var a3 := top[int(tris[t])]
			var b3 := top[int(tris[t + 1])]
			var c3 := top[int(tris[t + 2])]
			wb.tri(Vector3(a3.x, roof_y, a3.y), Vector3(b3.x, roof_y, b3.y), Vector3(c3.x, roof_y, c3.y), Vector3.UP, roof_col)
			t += 3
		# Roof slopes.
		if inset > 0.0:
			var st := 0
			for rn in rings:
				var count2: int = rn
				for k in count2:
					var i0 := st + k
					var i1 := st + (k + 1) % count2
					var A := Vector3(all_pts[i0].x, h, all_pts[i0].y)
					var B := Vector3(all_pts[i1].x, h, all_pts[i1].y)
					var C := Vector3(top[i1].x, roof_y, top[i1].y)
					var D := Vector3(top[i0].x, roof_y, top[i0].y)
					var sn := (B - A).cross(D - A).normalized()
					if sn.y < 0.0:
						sn = -sn
					wb.quad(A, B, C, D, sn, roof_col)
				st += count2
			# Chimney stacks on tenements and houses.
			if style >= 0.79 and rings.size() > 0:
				var n0: int = rings[0]
				var step := maxi(2, n0 / 3)
				var k2 := 0
				while k2 < n0:
					chimneys.append(Vector3(top[k2].x, roof_y, top[k2].y))
					k2 += step
	var mi := _add_mesh(rec, "base", origin, wb, building_material, true, view_radius + 200.0)
	if mi:
		mi.visibility_range_end = 0.0
	rec["bfaces"] = faces
	rec["footprints"] = footprints
	rec["chimneys"] = chimneys
	rec["facade"] = facade


## Bits stuck on a wall: cast-iron drainpipes down tenements, satellite dishes
## and vent boxes on harled flats, air-con units on offices and sheds.
func _facade_bits(out: Array, a: Vector3, b: Vector3, nrm: Vector3, seg: float, h: float, style: float, seed: float, edge: int, u0 := 0.0) -> void:
	var along := (b - a) / seg
	var yaw := atan2(-along.z, along.x)
	var r := fposmod(sin(seed * 913.0 + float(edge) * 37.1) * 43758.5, 1.0)
	if style > 0.85 and style <= 0.95:
		# Wheelie bins lined up by the close mouths (the shader draws a close
		# every 14.4 m along the wall, starting 0.44 of the way in).
		var bin_cols := [Color(0.1, 0.3, 0.12), Color(0.1, 0.2, 0.55), Color(0.4, 0.25, 0.12), Color(0.25, 0.25, 0.27)]
		var k0 := ceilf((u0 - 0.44 * 14.4) / 14.4)
		var cu := k0 * 14.4 + 0.44 * 14.4 - u0
		var n := 0
		while cu < seg - 2.0 and n < 4:
			var rb := fposmod(sin(seed * 311.0 + (u0 + cu) * 1.7) * 9123.1, 1.0)
			if cu > 1.5 and rb < 0.55:
				for j in 2 + int(rb * 4.0) % 2:
					var bp := a + along * (cu + 1.6 + float(j) * 0.72) + nrm * 0.55
					out.append([bp + Vector3(0, 0.52, 0), Vector3(0.6, 1.04, 0.7), bin_cols[(int(rb * 97.0) + j) % 4], yaw])
					out.append([bp + Vector3(0, 1.07, 0.0), Vector3(0.62, 0.06, 0.74), Color(0.08, 0.08, 0.08), yaw])
			cu += 14.4
			n += 1
	if style > 0.85:
		# Drainpipe near one end, with a hopper at the top.
		if r < 0.6:
			var pp := a + along * minf(0.6, seg * 0.2) + nrm * 0.09
			out.append([pp + Vector3(0, h * 0.5, 0), Vector3(0.12, h, 0.12), Color(0.08, 0.08, 0.09), yaw])
			out.append([pp + Vector3(0, h - 0.4, 0), Vector3(0.28, 0.3, 0.22), Color(0.08, 0.08, 0.09), yaw])
		# Gutter line along the eaves.
		out.append([(a + b) * 0.5 + nrm * 0.1 + Vector3(0, h - 0.12, 0), Vector3(seg, 0.14, 0.18), Color(0.1, 0.1, 0.11), yaw])
	elif style > 0.75:
		# Satellite dishes on the odd flat, vents by the kitchens.
		var storeys := maxi(1, int(h / 2.7))
		for k in mini(3, int(seg / 6.0)):
			var rk := fposmod(r * 7.3 + float(k) * 0.37, 1.0)
			if rk > 0.35:
				continue
			var fl := int(rk * 100.0) % storeys
			var dp := a + along * (2.0 + float(k) * 6.0 + rk * 2.0) + nrm * 0.25 + Vector3(0, 2.0 + float(fl) * 2.7, 0)
			out.append([dp, Vector3(0.55, 0.55, 0.08), Color(0.82, 0.82, 0.8), yaw + 0.3])
			out.append([dp - nrm * 0.15 + Vector3(0, -0.25, 0), Vector3(0.06, 0.06, 0.3), Color(0.5, 0.5, 0.5), yaw])
		if r > 0.5:
			out.append([a + along * (seg * 0.7) + nrm * 0.06 + Vector3(0, 2.2, 0), Vector3(0.3, 0.3, 0.1), Color(0.75, 0.75, 0.72), yaw])
		# Downpipe.
		out.append([a + along * 0.3 + nrm * 0.08 + Vector3(0, h * 0.5, 0), Vector3(0.1, h, 0.1), Color(0.15, 0.15, 0.16), yaw])
	elif style <= 0.45 or r < 0.25:
		# Air-con unit or extractor box at low level.
		if r < 0.5 and seg > 6.0:
			out.append([a + along * (seg * 0.4) + nrm * 0.35 + Vector3(0, 0.5, 0), Vector3(0.9, 0.8, 0.6), Color(0.7, 0.72, 0.72), yaw])


# =============================================================================
# Extras level: props, collision, parking
# =============================================================================
func _build_extras(key: Vector2i, rec: Dictionary) -> void:
	var d: Dictionary = rec.data
	var origin := Vector3(key.x * TILE, 0, key.y * TILE)
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	PhysicsServer3D.body_set_state(body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), origin))
	PhysicsServer3D.body_set_collision_layer(body, 1)
	rec.body = body
	Game.step("  tile part: shops")
	_build_shops(rec, origin, d)

	# Ground collision: the tile square, or its land triangles where there is water.
	var gfaces := PackedVector3Array()
	if d.has("ground"):
		var gg: Array = d.ground
		var i := 0
		while i + 5 < gg.size():
			gfaces.append(Vector3(gg[i] * 0.1, 0, gg[i + 1] * 0.1))
			gfaces.append(Vector3(gg[i + 2] * 0.1, 0, gg[i + 3] * 0.1))
			gfaces.append(Vector3(gg[i + 4] * 0.1, 0, gg[i + 5] * 0.1))
			i += 6
	else:
		gfaces.append_array([Vector3(0, 0, 0), Vector3(TILE, 0, 0), Vector3(TILE, 0, TILE), Vector3(0, 0, 0), Vector3(TILE, 0, TILE), Vector3(0, 0, TILE)])
	if d.has("decks"):
		var dk: Array = d.decks
		var j := 0
		while j + 5 < dk.size():
			gfaces.append(Vector3(dk[j] * 0.1, 0, dk[j + 1] * 0.1))
			gfaces.append(Vector3(dk[j + 2] * 0.1, 0, dk[j + 3] * 0.1))
			gfaces.append(Vector3(dk[j + 4] * 0.1, 0, dk[j + 5] * 0.1))
			j += 6
	if d.has("quay"):
		var q: Array = d.quay
		var qi := 0
		while qi + 4 < q.size():
			var a := Vector3(q[qi] * 0.1, 0, q[qi + 1] * 0.1)
			var b := Vector3(q[qi + 2] * 0.1, 0, q[qi + 3] * 0.1)
			var dep := Vector3(0, -float(q[qi + 4]) * 0.1 - 1.0, 0)
			gfaces.append_array([a, b, b + dep, a, b + dep, a + dep])
			qi += 5
	gfaces.append_array(rec.get("bfaces", PackedVector3Array()))
	_add_concave(rec, gfaces)

	var props := _PropBatch.new()
	# Trees.
	if d.has("trees"):
		var tr: Array = d.trees
		var mm_x: Array = []
		var mm_c: Array = []
		var i := 0
		while i + 2 < tr.size():
			var p := Vector3(tr[i] * 0.1, 0, tr[i + 1] * 0.1)
			var s: float = float(tr[i + 2]) * 0.01
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.2), s))
			mm_x.append(Transform3D(basis, p))
			var leaf := Color(0.18, 0.31, 0.1).lerp(Color(0.33, 0.42, 0.14), _rng.randf())
			mm_c.append(leaf)
			_add_box_shape(rec, origin + p + Vector3(0, 1.5, 0), Vector3(0.25, 1.5, 0.25), 0.0)
			i += 3
		var bx_x: Array = []
		var bx_c: Array = []
		var keep_x: Array = []
		var keep_c: Array = []
		for ti in mm_x.size():
			if hash(Vector2i(int((mm_x[ti] as Transform3D).origin.x * 10.0), int((mm_x[ti] as Transform3D).origin.z * 10.0))) % 4 == 0:
				bx_x.append(mm_x[ti])
				bx_c.append(mm_c[ti])
			else:
				keep_x.append(mm_x[ti])
				keep_c.append(mm_c[ti])
		_add_lod_trees(rec, origin, _meshes.tree, _meshes.tree_far, keep_x, keep_c, 300.0)
		_add_lod_trees(rec, origin, _meshes.birch, _meshes.birch_far, bx_x, bx_c, 260.0)
	# Shrubs and garden hedges (no collision: Mick can barge through).
	if d.has("bush"):
		var bu: Array = d.bush
		var bx: Array = []
		var bc: Array = []
		var i := 0
		while i + 2 < bu.size():
			var p := Vector3(bu[i] * 0.1, 0, bu[i + 1] * 0.1)
			var s: float = float(bu[i + 2]) * 0.01
			bx.append(Transform3D(Basis(Vector3.UP, _rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * _rng.randf_range(0.7, 1.1), s)), p))
			var leaf := Color(0.12, 0.22, 0.08).lerp(Color(0.24, 0.33, 0.12), _rng.randf())
			if _rng.randf() < 0.08:
				leaf = Color(0.5, 0.42, 0.12)   # whin / gorse going yellow
			bc.append(leaf)
			i += 3
		_add_multimesh(rec, origin, _meshes.bush, bx, bc, 150.0, false)
	# Street lamps.
	if d.has("lamps"):
		var lp: Array = d.lamps
		var poles: Array = []
		var heads: Array = []
		var arms: Array = []
		var i := 0
		while i + 1 < lp.size():
			var p := Vector3(lp[i] * 0.1, 0, lp[i + 1] * 0.1)
			var yaw := _rng.randf() * TAU
			poles.append(Transform3D(Basis(), p + Vector3(0, 4.0, 0)))
			var b := Basis(Vector3.UP, yaw)
			arms.append(Transform3D(b, p + Vector3(0, 7.9, 0) + b * Vector3(0, 0, -0.7)))
			var hp := p + Vector3(0, 7.85, 0) + b * Vector3(0, 0, -1.3)
			heads.append(Transform3D(b, hp))
			rec.lamps.append(origin + hp)
			_add_box_shape(rec, origin + p + Vector3(0, 2.0, 0), Vector3(0.1, 2.0, 0.1), 0.0)
			i += 2
		_add_multimesh(rec, origin, _meshes.pole, poles, [], 260.0)
		_add_multimesh(rec, origin, _meshes.arm, arms, [], 200.0)
		_add_multimesh(rec, origin, _meshes.lamp_head, heads, [], 400.0)
	# Traffic lights: pole, head and three lenses lit by the signal phase.
	if d.has("signals"):
		var sg: Array = d.signals
		var lens := {}
		var i := 0
		while i + 2 < sg.size():
			var p := Vector3(sg[i] * 0.1, 0, sg[i + 1] * 0.1)
			var yaw: float = float(sg[i + 2]) * 0.01
			var axis := "ns" if absf(cos(yaw)) > 0.707 else "ew"
			var b := Basis(Vector3.UP, yaw)
			props.add(p + Vector3(0, 1.6, 0), Vector3(0.13, 3.2, 0.13), Color(0.12, 0.12, 0.12), yaw)
			props.add(p + Vector3(0, 3.0, 0), Vector3(0.36, 1.0, 0.3), Color(0.06, 0.06, 0.06), yaw)
			for l in ["r", "a", "g"]:
				var off := {"r": 0.3, "a": 0.0, "g": -0.3}[l] as float
				var k: String = "%s_%s" % [axis, l]
				if not lens.has(k):
					lens[k] = []
				# Faces oncoming traffic along the road.
				(lens[k] as Array).append(Transform3D(b, p + Vector3(0, 3.0 + off, 0) + b * Vector3(0, 0, 0.17)))
			_add_box_shape(rec, origin + p + Vector3(0, 1.6, 0), Vector3(0.1, 1.6, 0.1), 0.0)
			i += 3
		for k in lens.keys():
			var mesh: BoxMesh = _meshes.lens.duplicate()
			mesh.material = tl_materials[k]
			_add_multimesh(rec, origin, mesh, lens[k], [], 220.0)
	# Bus shelters.
	if d.has("bus"):
		var bs: Array = d.bus
		var i := 0
		while i + 2 < bs.size():
			var p := Vector3(bs[i] * 0.1, 0, bs[i + 1] * 0.1)
			var yaw: float = float(bs[i + 2]) * 0.01
			var b := Basis(Vector3.UP, yaw)
			var right := b * Vector3(1, 0, 0)
			var back := p + right * 1.0
			# Framed glass back: tinted panes, aluminium rails and posts.
			props.add(back + Vector3(0, 1.3, 0) + b * Vector3(0, 0, -0.45), Vector3(0.03, 1.9, 2.6), Color(0.2, 0.26, 0.3), yaw)
			props.add(back + Vector3(0, 0.22, 0), Vector3(0.08, 0.06, 3.7), Color(0.6, 0.62, 0.64), yaw)
			props.add(back + Vector3(0, 2.28, 0), Vector3(0.08, 0.06, 3.7), Color(0.6, 0.62, 0.64), yaw)
			for zz in [-1.82, -0.45, 0.92, 1.82]:
				props.add(back + Vector3(0, 1.25, 0) + b * Vector3(0, 0, zz), Vector3(0.08, 2.5, 0.08), Color(0.55, 0.57, 0.6), yaw)
			# Lit advert at one end and a timetable case.
			var ad_cols := [Color(0.95, 0.45, 0.1), Color(0.55, 0.2, 0.7), Color(0.1, 0.6, 0.35), Color(0.85, 0.1, 0.15)]
			props.add(back + Vector3(0, 1.3, 0) + b * Vector3(0, 0, 1.37), Vector3(0.1, 1.8, 0.86), ad_cols[(i / 3) % 4], yaw)
			props.add(back + Vector3(0, 1.5, 0) + b * Vector3(0, 0, -1.2) + right * -0.05, Vector3(0.04, 0.5, 0.35), Color(0.9, 0.9, 0.85), yaw)
			# Side screen.
			props.add(p + right * 0.45 + b * Vector3(0, 0, -1.8) + Vector3(0, 1.3, 0), Vector3(1.0, 1.9, 0.03), Color(0.2, 0.26, 0.3), yaw)
			props.add(p + right * 0.3 + Vector3(0, 2.5, 0), Vector3(1.6, 0.1, 3.8), Color(0.2, 0.22, 0.25), yaw)
			props.add(p + right * 0.6 + Vector3(0, 0.45, 0), Vector3(0.35, 0.08, 2.4), Color(0.25, 0.27, 0.3), yaw)
			props.add(p + b * Vector3(0, 0, 2.6) + Vector3(0, 1.4, 0), Vector3(0.08, 2.8, 0.08), Color(0.3, 0.3, 0.32), yaw)
			props.add(p + b * Vector3(0, 0, 2.6) + Vector3(0, 2.6, 0), Vector3(0.06, 0.5, 0.5), Color(0.95, 0.75, 0.1), yaw)
			_add_box_shape(rec, origin + back + Vector3(0, 1.25, 0), Vector3(0.05, 1.15, 1.8), yaw)
			i += 3
	# Benches and bollards.
	if d.has("bench"):
		var bn: Array = d.bench
		var i := 0
		while i + 2 < bn.size():
			var p := Vector3(bn[i] * 0.1, 0, bn[i + 1] * 0.1)
			var yaw: float = float(bn[i + 2]) * 0.01
			var b := Basis(Vector3.UP, yaw)
			props.add(p + Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.45), Color(0.35, 0.24, 0.15), yaw)
			props.add(p + Vector3(0, 0.75, 0) + b * Vector3(0, 0, 0.22), Vector3(1.8, 0.45, 0.06), Color(0.35, 0.24, 0.15), yaw)
			props.add(p + Vector3(0, 0.22, 0), Vector3(1.6, 0.44, 0.35), Color(0.12, 0.12, 0.12), yaw)
			i += 3
	if d.has("bollard"):
		var bl: Array = d.bollard
		var i := 0
		while i + 1 < bl.size():
			var p := Vector3(bl[i] * 0.1, 0, bl[i + 1] * 0.1)
			props.add(p + Vector3(0, 0.5, 0), Vector3(0.18, 1.0, 0.18), Color(0.12, 0.12, 0.13), 0.0)
			_add_box_shape(rec, origin + p + Vector3(0, 0.5, 0), Vector3(0.1, 0.5, 0.1), 0.0)
			i += 2
	# Walls, fences and hedges.
	if d.has("walls"):
		for w in d.walls:
			var arr: Array = w
			var kind: int = arr[0]
			var pts := _pts(arr, 1)
			var hh: float = [1.2, 1.4, 1.5][kind]
			var thick: float = [0.35, 0.06, 0.8][kind]
			var col: Color = [Color(0.42, 0.36, 0.31), Color(0.1, 0.12, 0.1), Color(0.13, 0.22, 0.09)][kind]
			for k in pts.size() - 1:
				var a := pts[k]
				var b := pts[k + 1]
				var len := a.distance_to(b)
				if len < 0.2:
					continue
				var mid := (a + b) * 0.5
				var yaw := atan2(b.x - a.x, b.y - a.y)
				var c := Vector3(mid.x, hh * 0.5, mid.y)
				props.add(c, Vector3(thick, hh, len + thick * 0.5), col, yaw)
				if kind == 1:
					# Railings: add a top rail and posts look via a second thin box.
					props.add(c + Vector3(0, hh * 0.5, 0), Vector3(0.08, 0.06, len), col, yaw)
				_add_box_shape(rec, origin + c, Vector3(maxf(thick, 0.15), hh, len) * 0.5, yaw)
	# Bridge parapets.
	if d.has("parapets"):
		var pp: Array = d.parapets
		var i := 0
		while i + 3 < pp.size():
			var a := Vector2(pp[i], pp[i + 1]) * 0.1
			var b := Vector2(pp[i + 2], pp[i + 3]) * 0.1
			var len := a.distance_to(b)
			var mid := (a + b) * 0.5
			var yaw := atan2(b.x - a.x, b.y - a.y)
			var c := Vector3(mid.x, 0.55, mid.y)
			props.add(c, Vector3(0.4, 1.1, len + 0.3), Color(0.36, 0.34, 0.3), yaw)
			props.add(Vector3(mid.x, -0.7, mid.y), Vector3(0.6, 1.4, len + 0.3), Color(0.3, 0.29, 0.27), yaw)
			_add_box_shape(rec, origin + c, Vector3(0.2, 0.55, len * 0.5), yaw)
			i += 4
	# Chimney stacks with clay pots.
	for ch in rec.get("chimneys", []):
		var p: Vector3 = ch
		props.add(p + Vector3(0, 0.6, 0), Vector3(0.9, 1.4, 2.2), Color(0.4, 0.3, 0.25), 0.0)
		props.add(p + Vector3(0, 1.45, 0.5), Vector3(0.25, 0.4, 0.25), Color(0.55, 0.3, 0.2), 0.0)
		props.add(p + Vector3(0, 1.45, -0.5), Vector3(0.25, 0.4, 0.25), Color(0.55, 0.3, 0.2), 0.0)
	# Quaysides: black railings, mooring bollards and lamp standards along the Clyde and docks.
	if d.has("quay"):
		var qd: Array = d.quay
		var qpoles: Array = []
		var qarms: Array = []
		var qheads: Array = []
		var acc_b := 0.0
		var acc_l := 12.0
		var qi := 0
		var rail := Color(0.07, 0.08, 0.08)
		while qi + 4 < qd.size():
			var a := Vector3(qd[qi] * 0.1, 0, qd[qi + 1] * 0.1)
			var b := Vector3(qd[qi + 2] * 0.1, 0, qd[qi + 3] * 0.1)
			qi += 5
			var L := a.distance_to(b)
			if L < 0.5:
				continue
			var dir := (b - a) / L
			var yaw := atan2(-dir.z, dir.x)
			var mid := (a + b) * 0.5
			props.add(mid + Vector3(0, 1.05, 0), Vector3(L, 0.06, 0.06), rail, yaw)
			props.add(mid + Vector3(0, 0.55, 0), Vector3(L, 0.04, 0.04), rail, yaw)
			var t := 0.0
			while t < L:
				props.add(a + dir * t + Vector3(0, 0.55, 0), Vector3(0.07, 1.1, 0.07), rail, yaw)
				t += 2.4
			acc_b += L
			acc_l += L
			if acc_b > 18.0:
				acc_b = 0.0
				props.add(mid + Vector3(0, 0.3, 0), Vector3(0.45, 0.6, 0.45), Color(0.05, 0.05, 0.05), yaw)
				props.add(mid + Vector3(0, 0.65, 0), Vector3(0.6, 0.12, 0.6), Color(0.05, 0.05, 0.05), yaw)
			if acc_l > 30.0:
				acc_l = 0.0
				var lb := Basis(Vector3.UP, yaw + PI * 0.5)
				qpoles.append(Transform3D(Basis(), mid + Vector3(0, 4.0, 0)))
				qarms.append(Transform3D(lb, mid + Vector3(0, 7.9, 0) + lb * Vector3(0, 0, -0.7)))
				var hp := mid + Vector3(0, 7.85, 0) + lb * Vector3(0, 0, -1.3)
				qheads.append(Transform3D(lb, hp))
				rec.lamps.append(origin + hp)
		if not qpoles.is_empty():
			_add_multimesh(rec, origin, _meshes.pole, qpoles, [], 260.0)
			_add_multimesh(rec, origin, _meshes.arm, qarms, [], 200.0)
			_add_multimesh(rec, origin, _meshes.lamp_head, qheads, [], 400.0)
	for fb in rec.get("facade", []):
		props.add(fb[0], fb[1], fb[2], fb[3])
	var round_props := _PropBatch.new()
	for sc in rec.get("shop_clutter", []):
		if (sc as Array).size() > 4 and sc[4]:
			round_props.add(sc[0], sc[1], sc[2], sc[3])
		else:
			props.add(sc[0], sc[1], sc[2], sc[3])
	if not props.xforms.is_empty():
		_add_multimesh(rec, origin, _meshes.box, props.xforms, props.colors, 260.0, true)
	if not round_props.xforms.is_empty():
		_add_multimesh(rec, origin, _meshes.cyl, round_props.xforms, round_props.colors, 180.0, true)
	Game.step("  tile part: far crowds")
	_build_crowd(rec, origin, d)
	# Parking spots.
	if d.has("parking"):
		var pk: Array = d.parking
		var i := 0
		while i + 2 < pk.size():
			var p := origin + Vector3(pk[i] * 0.1, 0.3, pk[i + 1] * 0.1)
			rec.spots.append({"id": "%d_%d_%d" % [key.x, key.y, i], "pos": p, "yaw": float(pk[i + 2]) * 0.01})
			i += 3


# --- Shop fronts: real locations, made-up names --------------------------------
## Sign colours by kind id (mirrors tools/osm/shop_names.py KIND_IDS order).
const SHOP_COLS := [Color(0.12, 0.2, 0.14), Color(0.05, 0.25, 0.5), Color(0.6, 0.08, 0.06), Color(0.35, 0.22, 0.12),
	Color(0.15, 0.25, 0.55), Color(0.75, 0.1, 0.1), Color(0.1, 0.45, 0.2), Color(0.7, 0.4, 0.6), Color(0.85, 0.45, 0.1),
	Color(0.1, 0.55, 0.35), Color(0.1, 0.2, 0.45), Color(0.45, 0.2, 0.55), Color(0.08, 0.08, 0.1), Color(0.2, 0.3, 0.6),
	Color(0.35, 0.05, 0.4), Color(0.3, 0.3, 0.35), Color(0.25, 0.25, 0.3), Color(0.2, 0.2, 0.2)]
## Parody high-street chains, mixed in with the local names.
const CHAINS := {12: [["JB Sports", Color(0.05, 0.05, 0.05)], ["Sporty Indirect", Color(0.1, 0.15, 0.5)], ["Primate", Color(0.1, 0.55, 0.8)]],
	4: [["Greggors", Color(0.1, 0.25, 0.6)]], 5: [["Asdeh", Color(0.35, 0.6, 0.15)]], 17: [["PurGym", Color(0.1, 0.1, 0.12)]]}
var _shop_mat: StandardMaterial3D
var _glass_mat: ShaderMaterial
var _box := BoxMesh.new()


func _build_shops(rec: Dictionary, origin: Vector3, d: Dictionary) -> void:
	if not d.has("shops") or (d.shops as Array).is_empty():
		return
	if _shop_mat == null:
		_shop_mat = StandardMaterial3D.new()
		_shop_mat.vertex_color_use_as_albedo = true
		_shop_mat.roughness = 0.5
		_glass_mat = ShaderMaterial.new()
		_glass_mat.shader = load("res://shaders/shopfront.gdshader")
	var boards: Array = []
	var bcols: Array = []
	var glass: Array = []
	var gcols: Array = []
	var placed: Array = []
	for sh in d.shops:
		var x := float(sh[0]) * 0.1
		var z := float(sh[1]) * 0.1
		var yaw := float(sh[2]) * 0.01
		var kid := int(sh[3])
		var nm: String = sh[4]
		var col: Color = SHOP_COLS[clampi(kid, 0, SHOP_COLS.size() - 1)]
		if CHAINS.has(kid):
			var opts: Array = CHAINS[kid]
			var hsh := absi(nm.hash())
			if hsh % 100 < (45 if kid != 5 else 20):
				var pick: Array = opts[hsh % opts.size()]
				nm = pick[0]
				col = pick[1]
		var out := Vector3(sin(yaw), 0, cos(yaw))
		if not rec.has("shop_pts"):
			rec["shop_pts"] = []
		(rec.shop_pts as Array).append([origin + Vector3(x, 0, z) + out * 1.2, kid, nm, out])
		var w := clampf(nm.length() * 0.34 + 1.2, 3.0, 8.0)
		var c := Vector3(x, 3.5, z) + out * 0.12
		# Two shops in one unit: slide the second along the frontage, or
		# skip its sign if there's no room (it can still be walked into).
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		var clash := false
		for q in placed:
			if str(q[2]) == nm and (c - (q[0] as Vector3)).length() < 40.0:
				clash = true
				break
		if clash:
			continue
		for q in placed:
			var dq: Vector3 = c - (q[0] as Vector3)
			if absf(dq.dot(out)) < 1.5 and absf(dq.dot(along)) < (w + float(q[1])) * 0.5 + 0.2:
				clash = true
				break
		if clash:
			var moved := c + along * (w + 0.5)
			clash = false
			for q in placed:
				var dq: Vector3 = moved - (q[0] as Vector3)
				if absf(dq.dot(out)) < 1.5 and absf(dq.dot(along)) < (w + float(q[1])) * 0.5 + 0.2:
					clash = true
					break
			if clash:
				continue
			c = moved
			x = c.x
			z = c.z
		placed.append([c, w, nm])
		_shop_clutter(rec, origin, Vector3(x, 0, z), yaw, out, along, w, kid, absi(nm.hash()))
		boards.append(Transform3D((Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w, 0.85, 0.18))), c))
		bcols.append(col)
		glass.append(Transform3D((Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(w - 0.4, 2.2, 0.08))), Vector3(x, 1.55, z) + out * 0.06))
		gcols.append(col)
		var lbl := Label3D.new()
		lbl.text = nm
		lbl.font_size = 64
		lbl.pixel_size = 0.0055
		lbl.outline_size = 0
		lbl.modulate = Color(1, 1, 1) if col.get_luminance() < 0.55 else Color(0.05, 0.05, 0.05)
		lbl.position = origin + c + out * 0.1
		lbl.rotation.y = yaw
		lbl.width = w / 0.0055
		lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		lbl.visibility_range_end = 110.0
		lbl.double_sided = false
		lbl.shaded = false
		add_child(lbl)
		(rec.extras as Array).append(lbl)
	_shop_multimesh(rec, origin, boards, bcols, _shop_mat, 260.0)
	_shop_multimesh(rec, origin, glass, gcols, _glass_mat, 260.0)


## Pavement clutter outside a shop front: litter bins, A-boards, post boxes,
## phone boxes, bike racks, crates of fruit outside grocers. Deterministic per
## shop so it's the same every visit.
func _shop_clutter(rec: Dictionary, origin: Vector3, p: Vector3, yaw: float, out: Vector3, along: Vector3, w: float, kid: int, h: int) -> void:
	if not rec.has("shop_clutter"):
		rec["shop_clutter"] = []
	var cl: Array = rec.shop_clutter
	var r1 := float(h % 97) / 97.0
	var r2 := float((h / 97) % 89) / 89.0
	var r3 := float((h / 8633) % 83) / 83.0
	var kerb := p + out * 3.2
	# Litter bin at the kerb.
	if r1 < 0.45:
		var b := kerb + along * (w * 0.5 + 0.6)
		cl.append([b + Vector3(0, 0.5, 0), Vector3(0.55, 1.0, 0.55), Color(0.1, 0.12, 0.1), yaw, true])
		cl.append([b + Vector3(0, 1.03, 0), Vector3(0.6, 0.06, 0.6), Color(0.75, 0.6, 0.2), yaw, true])
		cl.append([b + Vector3(0, 0.82, 0) + out * 0.28, Vector3(0.3, 0.1, 0.02), Color(0.04, 0.04, 0.04), yaw])
		_add_box_shape(rec, origin + b + Vector3(0, 0.5, 0), Vector3(0.28, 0.5, 0.28), yaw)
	# A-board out front (cafes, chippies, pubs, bookies).
	if r2 < 0.5 and kid in [0, 1, 2, 3, 4, 6]:
		var a := p + out * 1.9 + along * (-w * 0.3)
		var board_cols := [Color(0.1, 0.1, 0.1), Color(0.15, 0.25, 0.15), Color(0.3, 0.1, 0.1)]
		cl.append([a + Vector3(0, 0.5, 0), Vector3(0.6, 0.95, 0.22), board_cols[h % 3], yaw])
		cl.append([a + Vector3(0, 0.6, 0) + out * 0.12, Vector3(0.48, 0.6, 0.02), Color(0.9, 0.88, 0.8), yaw])
	# Red post box on the odd corner.
	if r3 < 0.1:
		var pb := kerb + along * (-w * 0.5 - 0.8)
		# Pillar box: round body, black base, a wider cap and a domed top.
		cl.append([pb + Vector3(0, 0.08, 0), Vector3(0.56, 0.16, 0.56), Color(0.05, 0.05, 0.05), yaw, true])
		cl.append([pb + Vector3(0, 0.78, 0), Vector3(0.5, 1.24, 0.5), Color(0.75, 0.05, 0.05), yaw, true])
		cl.append([pb + Vector3(0, 1.45, 0), Vector3(0.6, 0.1, 0.6), Color(0.62, 0.04, 0.04), yaw, true])
		cl.append([pb + Vector3(0, 1.55, 0), Vector3(0.42, 0.12, 0.42), Color(0.62, 0.04, 0.04), yaw, true])
		cl.append([pb + Vector3(0, 1.22, 0) + out * 0.25, Vector3(0.28, 0.035, 0.03), Color(0.05, 0.05, 0.05), yaw])
		cl.append([pb + Vector3(0, 0.95, 0) + out * 0.25, Vector3(0.18, 0.12, 0.02), Color(0.95, 0.95, 0.92), yaw])
		_add_box_shape(rec, origin + pb + Vector3(0, 0.7, 0), Vector3(0.25, 0.7, 0.25), yaw)
	elif r3 < 0.16:
		# Red phone box (mostly full of fag ends now).
		var ph := kerb + along * (-w * 0.5 - 1.0)
		cl.append([ph + Vector3(0, 1.25, 0), Vector3(0.95, 2.5, 0.95), Color(0.72, 0.06, 0.05), yaw])
		cl.append([ph + Vector3(0, 1.3, 0) + out * 0.48, Vector3(0.7, 1.6, 0.02), Color(0.15, 0.2, 0.22), yaw])
		cl.append([ph + Vector3(0, 2.38, 0) + out * 0.49, Vector3(0.7, 0.14, 0.02), Color(0.95, 0.95, 0.9), yaw])
		_add_box_shape(rec, origin + ph + Vector3(0, 1.25, 0), Vector3(0.48, 1.25, 0.48), yaw)
	# Fruit and veg crates outside grocers and corner shops.
	if kid == 5 and r2 > 0.4:
		for k in 3:
			var cr := p + out * 1.0 + along * (-w * 0.35 + k * 0.7)
			cl.append([cr + Vector3(0, 0.35, 0), Vector3(0.6, 0.7, 0.45), Color(0.45, 0.32, 0.18), yaw])
			var fruit: Color = [Color(0.9, 0.5, 0.05), Color(0.2, 0.6, 0.1), Color(0.85, 0.1, 0.1)][k]
			cl.append([cr + Vector3(0, 0.72, 0), Vector3(0.52, 0.08, 0.38), fruit, yaw])
	# Sheffield bike stands.
	if r1 > 0.85:
		for k in 2:
			var bs := kerb + along * (w * 0.2 + k * 1.0)
			cl.append([bs + Vector3(0, 0.45, 0), Vector3(0.05, 0.9, 0.7), Color(0.4, 0.42, 0.45), yaw + PI * 0.5])


## The shop front nearest p within radius: [door position, kind id, name], or [].
## Every shop door within radius (for folk hanging about outside).
func shops_within(p: Vector3, radius: float) -> Array:
	var res: Array = []
	var key := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	var n := int(ceil(radius / TILE))
	for dx in range(-n, n + 1):
		for dz in range(-n, n + 1):
			var rec = tiles.get(key + Vector2i(dx, dz))
			if rec == null or not (rec as Dictionary).has("shop_pts"):
				continue
			for sp in rec.shop_pts:
				if Vector2(sp[0].x - p.x, sp[0].z - p.z).length() < radius:
					res.append(sp)
	return res


func shop_near(p: Vector3, radius: float) -> Array:
	var best: Array = []
	var best_d := radius
	var key := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			var rec = tiles.get(key + Vector2i(dx, dz))
			if rec == null or not (rec as Dictionary).has("shop_pts"):
				continue
			for sp in rec.shop_pts:
				var d: float = Vector2(sp[0].x - p.x, sp[0].z - p.z).length()
				if d < best_d:
					best_d = d
					best = sp
	return best


func _shop_multimesh(rec: Dictionary, origin: Vector3, xf: Array, cols: Array, mat: Material, range_end: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _box
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.position = origin
	mmi.visibility_range_end = range_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	(rec.extras as Array).append(mmi)


class _PropBatch:
	var xforms: Array = []
	var colors: Array = []

	func add(center: Vector3, size: Vector3, col: Color, yaw: float) -> void:
		xforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), center))
		colors.append(col)


func _add_multimesh(rec: Dictionary, origin: Vector3, mesh: Mesh, xforms: Array, colors: Array, range_end: float, shadows := false) -> void:
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = origin
	mmi.visibility_range_end = range_end
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	(rec.extras as Array).append(mmi)


## Trees in 125 m cells: the detailed tree with shadows close up, a cheap one
## with no shadows further away. Keeps phones from drowning in leaves.
const TREE_CELL := 125.0
const TREE_NEAR := 150.0


func _add_lod_trees(rec: Dictionary, origin: Vector3, near_mesh: Mesh, far_mesh: Mesh, xforms: Array, colors: Array, far_end: float) -> void:
	if xforms.is_empty():
		return
	var cells := {}
	for i in xforms.size():
		var o: Vector3 = (xforms[i] as Transform3D).origin
		var k := Vector2i(floori(o.x / TREE_CELL), floori(o.z / TREE_CELL))
		if not cells.has(k):
			cells[k] = [[], []]
		cells[k][0].append(xforms[i])
		cells[k][1].append(colors[i])
	var near_end: float = [90.0, 120.0, TREE_NEAR][clampi(int(Game.settings.graphics), 0, 2)]
	for k in cells:
		for far in [false, true]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = far_mesh if far else near_mesh
			var xs: Array = cells[k][0]
			mm.instance_count = xs.size()
			for i in xs.size():
				mm.set_instance_transform(i, xs[i])
				mm.set_instance_color(i, cells[k][1][i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = origin
			if far:
				mmi.visibility_range_begin = near_end
				mmi.visibility_range_end = far_end
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				mmi.visibility_range_end = near_end
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			add_child(mmi)
			(rec.extras as Array).append(mmi)


func _add_concave(rec: Dictionary, faces: PackedVector3Array) -> void:
	if faces.is_empty():
		return
	var shape := PhysicsServer3D.concave_polygon_shape_create()
	PhysicsServer3D.shape_set_data(shape, {"faces": faces, "backface_collision": true})
	PhysicsServer3D.body_add_shape(rec.body, shape)
	rec.shapes.append(shape)


func _add_box_shape(rec: Dictionary, world_center: Vector3, half: Vector3, yaw: float) -> void:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, half)
	var origin: Vector3 = PhysicsServer3D.body_get_state(rec.body, PhysicsServer3D.BODY_STATE_TRANSFORM).origin
	PhysicsServer3D.body_add_shape(rec.body, shape, Transform3D(Basis(Vector3.UP, yaw), world_center - origin))
	rec.shapes.append(shape)


# =============================================================================
# Finding safe places to stand (spawns, respawns, getting out of the river)
# =============================================================================
## Nearest point to `p` with solid ground and nothing in the way. Loads tiles there first.
## True if p (x/z) is inside a building's outline (walled-in back courts count).
func inside_building(p: Vector3) -> bool:
	var key := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	var q := Vector2(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var rec = tiles.get(key + Vector2i(dx, dz))
			if rec == null:
				continue
			for fp in (rec as Dictionary).get("footprints", []):
				if not (fp[0] as Rect2).has_point(q):
					continue
				if Geometry2D.is_point_in_polygon(q, fp[1]):
					return true
	return false


func find_open_spot(p: Vector3, clearance := 0.8, max_radius := 60.0) -> Vector3:
	ensure_ground(p, minf(max_radius, 60.0))
	var space := get_world_3d().direct_space_state
	var sphere := SphereShape3D.new()
	sphere.radius = clearance
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sphere
	q.collision_mask = 1 | 2
	var r := 0.0
	while r <= max_radius:
		var steps := maxi(1, int(r * 0.8))
		for k in steps:
			var ang := TAU * k / steps
			var c := p + Vector3(cos(ang), 0, sin(ang)) * r
			var ray := PhysicsRayQueryParameters3D.create(Vector3(c.x, 400.0, c.z), Vector3(c.x, -3.0, c.z), 1)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.position.y > 0.3 or hit.position.y < -0.3:
				continue
			if inside_building(c):
				continue
			q.transform = Transform3D(Basis(), Vector3(c.x, clearance + 0.15, c.z))
			if space.intersect_shape(q, 1).is_empty():
				return Vector3(c.x, 0.05, c.z)
		r += 1.5
	return p


# =============================================================================
# Traffic signals and the street-light pool
# =============================================================================
func _update_signals(delta: float) -> void:
	_signal_time = fmod(_signal_time + delta, 42.0)
	var ns := "g" if _signal_time < 18.0 else ("a" if _signal_time < 21.0 else "r")
	var ew := "r" if _signal_time < 21.0 else ("g" if _signal_time < 39.0 else "a")
	signal_phase = "ns" if ns == "g" else ("ew" if ew == "g" else "amber")
	for axis in ["ns", "ew"]:
		var state: String = ns if axis == "ns" else ew
		for l in ["r", "a", "g"]:
			var m: StandardMaterial3D = tl_materials["%s_%s" % [axis, l]]
			m.emission_energy_multiplier = 3.0 if l == state else 0.04


func _make_light_pool() -> void:
	for k in 8:
		var l := OmniLight3D.new()
		l.omni_range = 18.0
		l.light_energy = 0.0
		l.light_color = Color(1.0, 0.78, 0.5)
		l.shadow_enabled = false
		l.omni_attenuation = 1.3
		add_child(l)
		_light_pool.append(l)


func _update_light_pool(night: float) -> void:
	if _glass_mat:
		_glass_mat.set_shader_parameter("night", night)
	var cam := get_viewport().get_camera_3d()
	if cam == null or night <= 0.01:
		for l in _light_pool:
			(l as OmniLight3D).visible = false
		if road_material:
			road_material.set_shader_parameter("lamp_night", 0.0)
		return
	var cp := cam.global_position
	var forward := -cam.global_basis.z
	var best: Array = []
	for lp in lamp_positions:
		var d := cp.distance_squared_to(lp)
		if d > 4900.0:
			continue
		if (lp - cp).dot(forward) < -8.0:
			d *= 3.0
		best.append([d, lp])
	best.sort_custom(func(x, y): return x[0] < y[0])
	# Feed the nearest lamps in front to the road shader for wet reflections.
	var lam: Array = []
	for b in best:
		if lam.size() >= 8:
			break
		var lp3: Vector3 = b[1]
		if (lp3 - cp).dot(forward) > 2.0:
			lam.append(Vector4(lp3.x, lp3.y, lp3.z, 1.0))
	while lam.size() < 8:
		lam.append(Vector4(0, 0, 0, 0))
	road_material.set_shader_parameter("lamps", lam)
	road_material.set_shader_parameter("lamp_night", night)
	for k in _light_pool.size():
		var l: OmniLight3D = _light_pool[k]
		if k < best.size():
			l.visible = true
			l.global_position = best[k][1] - Vector3(0, 0.5, 0)
			l.light_energy = night * 2.4
		else:
			l.visible = false

# --- Distant crowds -----------------------------------------------------------
## Stand-in pedestrians on every pavement (see shaders/crowd.gdshader). Busy
## in the city centre and on main streets, a few on quiet ones.
const BUSY_DISTRICTS := ["City Centre", "Merchant City", "West End", "Finnieston", "Partick", "Clydebank", "Govan", "Shawlands", "Paisley"]
var _crowd_mesh: ArrayMesh
var crowd_material: ShaderMaterial


func _person_mesh() -> ArrayMesh:
	# Boxes with the body part in the vertex colour's red channel:
	# 0 skin, 0.25 hair, 0.5 top, 0.75 legs, 1 shoes.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := [
		[Vector3(-0.19, 0.08, -0.08), Vector3(-0.02, 0.88, 0.08), 0.75], [Vector3(0.02, 0.08, -0.08), Vector3(0.19, 0.88, 0.08), 0.75],
		[Vector3(-0.2, 0.0, -0.12), Vector3(-0.02, 0.09, 0.1), 1.0], [Vector3(0.02, 0.0, -0.12), Vector3(0.2, 0.09, 0.1), 1.0],
		[Vector3(-0.21, 0.86, -0.12), Vector3(0.21, 1.46, 0.12), 0.5],
		[Vector3(-0.3, 0.9, -0.07), Vector3(-0.21, 1.44, 0.07), 0.5], [Vector3(0.21, 0.9, -0.07), Vector3(0.3, 1.44, 0.07), 0.5],
		[Vector3(-0.29, 0.78, -0.05), Vector3(-0.22, 0.9, 0.05), 0.0], [Vector3(0.22, 0.78, -0.05), Vector3(0.29, 0.9, 0.05), 0.0],
		[Vector3(-0.05, 1.46, -0.05), Vector3(0.05, 1.53, 0.05), 0.0],
		[Vector3(-0.1, 1.52, -0.11), Vector3(0.1, 1.76, 0.1), 0.0],
		[Vector3(-0.11, 1.68, -0.12), Vector3(0.11, 1.8, 0.11), 0.25]]
	for pt in parts:
		var a: Vector3 = pt[0]
		var b: Vector3 = pt[1]
		var c := Color(float(pt[2]), 0, 0)
		var cs := [Vector3(a.x, a.y, a.z), Vector3(b.x, a.y, a.z), Vector3(b.x, b.y, a.z), Vector3(a.x, b.y, a.z),
			Vector3(a.x, a.y, b.z), Vector3(b.x, a.y, b.z), Vector3(b.x, b.y, b.z), Vector3(a.x, b.y, b.z)]
		var faces := [[0, 3, 2, 1, Vector3.FORWARD], [4, 5, 6, 7, Vector3.BACK], [0, 4, 7, 3, Vector3.LEFT],
			[1, 2, 6, 5, Vector3.RIGHT], [3, 7, 6, 2, Vector3.UP], [0, 1, 5, 4, Vector3.DOWN]]
		for f in faces:
			var n: Vector3 = f[4]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(c)
				st.set_uv(Vector2(c.r, 0.0))   # body part again, for the OpenGL renderer
				st.set_normal(n)
				st.add_vertex(cs[f[idx]])
	return st.commit()


func _build_crowd(rec: Dictionary, origin: Vector3, d: Dictionary) -> void:
	if not d.has("roads") or Game.safe_mode:
		return
	if _crowd_mesh == null:
		_crowd_mesh = _person_mesh()
		crowd_material = ShaderMaterial.new()
		crowd_material.shader = load("res://shaders/crowd.gdshader")
		_crowd_mesh.surface_set_material(0, crowd_material)
	var centre := origin + Vector3(TILE * 0.5, 0, TILE * 0.5)
	var busy := district_at(centre) in BUSY_DISTRICTS
	var gfx: int = clampi(int(Game.settings.graphics), 0, 2)
	var dens: float = [0.5, 0.8, 1.0][gfx]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(origin) + 17
	var xforms: Array = []
	var custom: Array = []
	for r in d.roads:
		var cid: int = int(r[0])
		if cid <= 1:
			continue   # motorways: nobody walks there
		var hw: float = float(r[1]) * 0.05
		var spacing: float = 40.0
		if cid <= 4:
			spacing = 9.0 if busy else 22.0
		elif cid <= 6:
			spacing = 18.0 if busy else 40.0
		else:
			spacing = 30.0
		spacing /= dens
		var off: float = 0.6 if cid > 6 else hw + 1.85
		var i := 2
		while i + 3 < (r as Array).size():
			var a := Vector3(r[i] * 0.1, 0.0, r[i + 1] * 0.1)
			var b := Vector3(r[i + 2] * 0.1, 0.0, r[i + 3] * 0.1)
			i += 2
			var seg := b - a
			var L := seg.length()
			if L < 8.0:
				continue
			var dir := seg / L
			var n := Vector3(-dir.z, 0, dir.x)
			var count := int(L / spacing + rng.randf())
			for k in count:
				var side := 1.0 if rng.randf() < 0.5 else -1.0
				var p0 := a + n * off * side
				var fw := dir
				if rng.randf() < 0.5:
					p0 = b + n * off * side
					fw = -dir
				p0 += n * rng.randf_range(-0.4, 0.4)
				var basis := Basis.looking_at(fw, Vector3.UP)
				xforms.append(Transform3D(basis, p0))
				custom.append(Color(L, rng.randf_range(1.05, 1.55), rng.randf(), rng.randf()))
	if xforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _crowd_mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		mm.set_instance_custom_data(k, custom[k])
	# Paths can run off the tile edge; give the culling box some slack.
	mm.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(TILE + 120, 4, TILE + 120))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = origin
	mmi.visibility_range_end = 260.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	(rec.extras as Array).append(mmi)


## Is this building one that a landmark model replaces (Armadillo, Hydro)?
func _cleared(origin: Vector3, pts: PackedVector2Array, n: int) -> bool:
	if n <= 0:
		return false
	var c := Vector2.ZERO
	for k in n:
		c += pts[k]
	c = c / float(n) + Vector2(origin.x, origin.z)
	for z in Landmarks.CLEAR_ZONES:
		if c.distance_to(Vector2(z[0], z[1])) < float(z[2]):
			return true
	return false
