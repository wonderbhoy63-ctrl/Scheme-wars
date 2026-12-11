class_name CityBuilder
extends Node3D
## Builds stylised Glasgow at startup from CityData.
##
## Everything is procedural (no external art), deterministic (fixed seed) and
## batched for mobile: buildings, lamps and trees are drawn with MultiMeshes,
## one per 400 m chunk, so the GPU only draws chunks in view. Collision is
## added straight to the PhysicsServer (no scene nodes per building).
##
## Other systems read the results:
##   edges          road graph, used by the minimap and traffic AI
##   parking_spots  kerbside positions for parked cars
##   lamp_positions used by the street-light pool

const CHUNK := 400.0
const SEED := 1986

var edges: Array = []          # [{a: Vector2, b: Vector2, type: String}]
var parking_spots: Array = []  # [{pos: Vector3, yaw: float}]
var lamp_positions: PackedVector3Array = PackedVector3Array()
var park_rects: Array = []
var sign_count := 0

var building_material: ShaderMaterial
var road_material: ShaderMaterial
var lamp_head_material: StandardMaterial3D
var ground_material: StandardMaterial3D

var _rng := RandomNumberGenerator.new()
var _batches := {}   # type -> {chunk_key -> {xforms: Array, colors: Array}}
var _batch_types := {}
var _bodies := {}    # chunk_key -> body RID
var _shapes: Array = []
var _mat_cache := {}
var _light_pool: Array = []
var _light_timer := 0.0


func build() -> void:
	_rng.seed = SEED
	_make_materials()
	_register_batch_types()
	_build_ground_and_river()
	_build_roads()
	_build_cells()
	_build_bridges_and_quays()
	_build_river_cranes()
	_build_parks()
	_build_street_furniture()
	_build_horizon()
	_build_billboards()
	_flush_batches()
	_make_light_pool()


func _exit_tree() -> void:
	for body in _bodies.values():
		PhysicsServer3D.free_rid(body)
	for s in _shapes:
		PhysicsServer3D.free_rid(s)


func _process(delta: float) -> void:
	var night := Game.night_factor()
	building_material.set_shader_parameter("night", night)
	lamp_head_material.emission_energy_multiplier = 0.2 + night * 3.0
	var wet := 0.0
	if Game.weather:
		wet = Game.weather.wetness
	building_material.set_shader_parameter("wet", wet)
	road_material.set_shader_parameter("wet", wet)
	ground_material.roughness = lerpf(0.9, 0.3, wet)
	_light_timer -= delta
	if _light_timer <= 0.0:
		_light_timer = 0.5
		_update_light_pool(night)


# =============================================================================
# Materials and batching
# =============================================================================
func _make_materials() -> void:
	building_material = ShaderMaterial.new()
	building_material.shader = load("res://shaders/building.gdshader")
	road_material = ShaderMaterial.new()
	road_material.shader = load("res://shaders/road.gdshader")
	lamp_head_material = StandardMaterial3D.new()
	lamp_head_material.albedo_color = Color(1.0, 0.9, 0.7)
	lamp_head_material.emission_enabled = true
	lamp_head_material.emission = Color(1.0, 0.82, 0.55)
	ground_material = mat(Color(0.4, 0.4, 0.41))


## Returns a cached StandardMaterial3D for a colour (so equal colours share one material).
func mat(color: Color, metallic := 0.0, roughness := 0.9, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [color.to_html(), metallic, roughness, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	_mat_cache[key] = m
	return m


func _register_batch_types() -> void:
	var box := BoxMesh.new()
	box.material = building_material
	_batch_types["building"] = {"mesh": box, "colors": true, "range": 0.0, "shadow": true}

	var plain := BoxMesh.new()
	var plain_mat := StandardMaterial3D.new()
	plain_mat.vertex_color_use_as_albedo = true
	plain_mat.roughness = 0.85
	plain.material = plain_mat
	_batch_types["prop"] = {"mesh": plain, "colors": true, "range": 450.0, "shadow": true}

	var pole := BoxMesh.new()
	pole.material = mat(Color(0.22, 0.24, 0.26), 0.4, 0.6)
	_batch_types["lamp_pole"] = {"mesh": pole, "colors": false, "range": 350.0, "shadow": false}

	var head := BoxMesh.new()
	head.material = lamp_head_material
	_batch_types["lamp_head"] = {"mesh": head, "colors": false, "range": 600.0, "shadow": false}

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.18
	trunk.bottom_radius = 0.25
	trunk.height = 1.0
	trunk.radial_segments = 5
	trunk.rings = 1
	trunk.material = mat(Color(0.25, 0.19, 0.14))
	_batch_types["trunk"] = {"mesh": trunk, "colors": false, "range": 350.0, "shadow": false}

	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1.0
	crown.radial_segments = 7
	crown.rings = 4
	var crown_mat := StandardMaterial3D.new()
	crown_mat.vertex_color_use_as_albedo = true
	crown_mat.roughness = 1.0
	crown.material = crown_mat
	_batch_types["crown"] = {"mesh": crown, "colors": true, "range": 450.0, "shadow": true}


func _chunk_key(p: Vector3) -> Vector2i:
	return Vector2i(int(floor((p.x + 1200.0) / CHUNK)), int(floor((p.z + 1200.0) / CHUNK)))


## Queue one instance of a batch type. Flushed into MultiMeshes at the end of build().
func batch(type: String, xf: Transform3D, color := Color.WHITE) -> void:
	if not _batches.has(type):
		_batches[type] = {}
	var key := _chunk_key(xf.origin)
	var per: Dictionary = _batches[type]
	if not per.has(key):
		per[key] = {"xforms": [], "colors": []}
	per[key].xforms.append(xf)
	per[key].colors.append(color)


func _flush_batches() -> void:
	for type in _batches.keys():
		var info: Dictionary = _batch_types[type]
		for key in _batches[type].keys():
			var data: Dictionary = _batches[type][key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = info.colors
			mm.mesh = info.mesh
			mm.instance_count = data.xforms.size()
			for i in data.xforms.size():
				mm.set_instance_transform(i, data.xforms[i])
				if info.colors:
					mm.set_instance_color(i, data.colors[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d" % [type, key.x, key.y]
			mmi.multimesh = mm
			if info.range > 0.0:
				mmi.visibility_range_end = info.range
				mmi.visibility_range_end_margin = 30.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if info.shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
	_batches.clear()


# =============================================================================
# Collision helpers (PhysicsServer3D, no nodes)
# =============================================================================
func _body_for(p: Vector3) -> RID:
	var key := _chunk_key(p)
	if _bodies.has(key):
		return _bodies[key]
	var body := PhysicsServer3D.body_create()
	PhysicsServer3D.body_set_mode(body, PhysicsServer3D.BODY_MODE_STATIC)
	PhysicsServer3D.body_set_space(body, get_world_3d().space)
	PhysicsServer3D.body_set_collision_layer(body, 1)
	PhysicsServer3D.body_set_collision_mask(body, 0)
	_bodies[key] = body
	return body


func collide_box(center: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := PhysicsServer3D.box_shape_create()
	PhysicsServer3D.shape_set_data(shape, size * 0.5)
	_shapes.append(shape)
	var xf := Transform3D(Basis(Vector3.UP, yaw), center)
	PhysicsServer3D.body_add_shape(_body_for(center), shape, xf)


## Adds a building-shaded box (with collision unless told otherwise).
func add_box(center: Vector3, size: Vector3, color: Color, style := 1.0, collide := true, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(size) if yaw != 0.0 else Basis.from_scale(size)
	batch("building", Transform3D(b, center), Color(color.r, color.g, color.b, style))
	if collide:
		collide_box(center, size, yaw)


## Adds a plain vertex-coloured box (props: benches, rails, statues).
func add_prop(center: Vector3, size: Vector3, color: Color, collide := false, yaw := 0.0) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis.from_scale(size) if yaw != 0.0 else Basis.from_scale(size)
	batch("prop", Transform3D(b, center), color)
	if collide:
		collide_box(center, size, yaw)


## Adds a single mesh instance (spheres, cylinders and other one-off shapes).
func add_mesh(mesh: Mesh, xf: Transform3D, material: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.transform = xf
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func sphere(radius := 1.0, segs := 16) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = segs
	s.rings = segs / 2
	return s


func cylinder(top: float, bottom: float, height: float, segs := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = segs
	c.rings = 1
	return c


## A flat coloured quad lying on the ground (parks, plazas, paths).
func ground_patch(rect: Rect2, y: float, color: Color) -> void:
	var pm := PlaneMesh.new()
	pm.size = rect.size
	var xf := Transform3D(Basis(), Vector3(rect.get_center().x, -0.04 + y * 0.75, rect.get_center().y))
	add_mesh(pm, xf, mat(color), false)


func sign_label(text: String, pos: Vector3, yaw: float, color: Color, size := 64, emissive := true, vis := 140.0) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.01
	l.modulate = color
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.05, 0.05)
	l.position = pos
	l.rotation.y = yaw
	l.shaded = not emissive
	l.double_sided = false
	l.visibility_range_end = vis
	add_child(l)
	sign_count += 1
	return l


# =============================================================================
# Ground, river, map boundary
# =============================================================================
func _build_ground_and_river() -> void:
	var h := CityData.HALF
	var north_depth := CityData.RIVER_NORTH + h
	var south_depth := h - CityData.RIVER_SOUTH
	var thick := 12.0
	# North and south banks as thick slabs; their inner faces are the quay walls.
	for slab in [
		[Vector3(0, -thick * 0.5, -h + north_depth * 0.5), Vector3(h * 2 + 400, thick, north_depth)],
		[Vector3(0, -thick * 0.5, CityData.RIVER_SOUTH + south_depth * 0.5), Vector3(h * 2 + 400, thick, south_depth)],
	]:
		var bm := BoxMesh.new()
		bm.size = slab[1]
		add_mesh(bm, Transform3D(Basis(), slab[0] - Vector3(0, 0.04, 0)), ground_material, false)
		collide_box(slab[0], slab[1])
	# Quay wall face colour strip (dark stone) just below the ground line.
	for z in [CityData.RIVER_NORTH + 0.05, CityData.RIVER_SOUTH - 0.05]:
		var wall := BoxMesh.new()
		wall.size = Vector3(h * 2 + 400, 9.0, 0.2)
		add_mesh(wall, Transform3D(Basis(), Vector3(0, -4.4, z)), mat(Color(0.25, 0.24, 0.23)), false)
	# River bed and water.
	var bed_size := Vector3(h * 2 + 400, 2.0, CityData.RIVER_SOUTH - CityData.RIVER_NORTH)
	var bed_pos := Vector3(0, CityData.RIVER_BED_Y - 1.0, (CityData.RIVER_NORTH + CityData.RIVER_SOUTH) * 0.5)
	collide_box(bed_pos, bed_size)
	var water := PlaneMesh.new()
	water.size = Vector2(h * 2 + 2400, CityData.RIVER_SOUTH - CityData.RIVER_NORTH)
	water.subdivide_width = 0
	var wmat := ShaderMaterial.new()
	wmat.shader = load("res://shaders/water.gdshader")
	var wmi := add_mesh(water, Transform3D(Basis(), Vector3(0, CityData.WATER_Y, bed_pos.z)), wmat, false)
	wmi.name = "RiverClyde"
	# Invisible walls at the map edge.
	for w in [
		[Vector3(0, 20, -h - 4), Vector3(h * 2 + 20, 60, 4)],
		[Vector3(0, 20, h + 4), Vector3(h * 2 + 20, 60, 4)],
		[Vector3(-h - 4, 20, 0), Vector3(4, 60, h * 2 + 20)],
		[Vector3(h + 4, 20, 0), Vector3(4, 60, h * 2 + 20)],
	]:
		collide_box(w[0], w[1])


func _build_horizon() -> void:
	# Countryside beyond the map edge, split around the river so the Clyde runs on.
	var land := mat(Color(0.3, 0.34, 0.28), 0.0, 1.0)
	var rn := CityData.RIVER_NORTH
	var rs := CityData.RIVER_SOUTH
	var outer := [
		Rect2(-6000, -6000, 12000, 5000), Rect2(-6000, 1000, 12000, 5000),
		Rect2(-6000, -1000, 4800, 1000 + rn), Rect2(-6000, rs, 4800, 1000 - rs),
		Rect2(1200, -1000, 4800, 1000 + rn), Rect2(1200, rs, 4800, 1000 - rs),
	]
	for r in outer:
		ground_patch(r, -0.15, Color(0.3, 0.34, 0.28))
	# Low hills: the Campsies to the north, Cathkin Braes to the south.
	var hills := [
		[Vector3(-1500, 0, -2600), Vector3(1800, 280, 700)],
		[Vector3(500, 0, -2900), Vector3(2200, 360, 800)],
		[Vector3(2300, 0, -2200), Vector3(1200, 200, 700)],
		[Vector3(800, 0, 2600), Vector3(1700, 180, 600)],
		[Vector3(-1800, 0, 2400), Vector3(1300, 150, 600)],
		[Vector3(-2900, 0, -1600), Vector3(700, 220, 500)],
	]
	var hs := sphere(1.0, 12)
	for hdef in hills:
		add_mesh(hs, Transform3D(Basis.from_scale(hdef[1]), hdef[0]), land, false)


# =============================================================================
# Roads
# =============================================================================
func _build_roads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var paving := SurfaceTool.new()
	paving.begin(Mesh.PRIMITIVE_TRIANGLES)
	var node_width := {}
	# Horizontal and vertical edges of the grid.
	for i in CityData.N:
		for j in CityData.N:
			var a := CityData.node_pos(i, j)
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				if i + d.x >= CityData.N or j + d.y >= CityData.N:
					continue
				var b := CityData.node_pos(i + d.x, j + d.y)
				var t := CityData.edge_type(a, b)
				if t == "":
					continue
				edges.append({"a": a, "b": b, "type": t})
				var w := CityData.road_width(t)
				node_width[a] = maxf(node_width.get(a, 0.0), w)
				node_width[b] = maxf(node_width.get(b, 0.0), w)
	# Each junction is an asphalt square as wide as its widest road's carriageway.
	var node_asphalt := {}
	for n in node_width.keys():
		var w: float = node_width[n]
		node_asphalt[n] = CityData.MOTORWAY_ASPHALT if w > 25.0 else CityData.ROAD_ASPHALT
	for e in edges:
		var a: Vector2 = e.a
		var b: Vector2 = e.b
		var dir := (b - a).normalized()
		var t: String = e.type
		var p0: Vector2 = a + dir * node_asphalt[a] * 0.5
		var p1: Vector2 = b - dir * node_asphalt[b] * 0.5
		if t == "pedestrian":
			_quad(paving, p0, p1, CityData.ROAD_W, 0.0, Color(0, 0, 0))
			continue
		var cob := 1.0 if t == "cobbled" else 0.0
		var mot := 1.0 if t == "motorway" else 0.0
		_quad(st, p0, p1, CityData.asphalt_width(t), 0.0, Color(1.0, cob, mot))
		if t != "motorway":
			_parking_along(p0, p1, dir)
	for n in node_asphalt.keys():
		var aw: float = node_asphalt[n]
		_quad(st, n - Vector2(0, aw * 0.5), n + Vector2(0, aw * 0.5), aw, 0.0, Color(0, 0, 0))
	var road_mesh := st.commit()
	var mi := add_mesh(road_mesh, Transform3D(), road_material, false)
	mi.name = "Roads"
	var pave_mesh := paving.commit()
	var pave_mat := mat(Color(0.55, 0.47, 0.44), 0.0, 0.8).duplicate() as StandardMaterial3D
	pave_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	add_mesh(pave_mesh, Transform3D(), pave_mat, false)


## Adds a flat road quad from p0 to p1 (centreline) of the given width.
func _quad(st: SurfaceTool, p0: Vector2, p1: Vector2, width: float, y: float, flags: Color) -> void:
	var dir := (p1 - p0)
	var length := dir.length()
	if length < 0.01:
		return
	dir /= length
	var side := Vector2(-dir.y, dir.x) * width * 0.5
	var a := Vector3(p0.x - side.x, y, p0.y - side.y)
	var b := Vector3(p0.x + side.x, y, p0.y + side.y)
	var c := Vector3(p1.x + side.x, y, p1.y + side.y)
	var d := Vector3(p1.x - side.x, y, p1.y - side.y)
	var verts := [a, b, c, a, c, d]
	var uvs := [Vector2(0, 0), Vector2(1, 0), Vector2(1, length), Vector2(0, 0), Vector2(1, length), Vector2(0, length)]
	# Make sure the triangles face up.
	if (b - a).cross(c - a).y < 0.0:
		verts = [a, c, b, a, d, c]
		uvs = [Vector2(0, 0), Vector2(1, length), Vector2(1, 0), Vector2(0, 0), Vector2(0, length), Vector2(1, length)]
	for k in 6:
		st.set_normal(Vector3.UP)
		st.set_color(flags)
		st.set_uv(uvs[k])
		st.add_vertex(verts[k])


func _parking_along(p0: Vector2, p1: Vector2, dir: Vector2) -> void:
	var length := p0.distance_to(p1)
	if length < 40.0:
		return
	var count := _rng.randi_range(0, 2)
	for k in count:
		var t := _rng.randf_range(0.15, 0.85)
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var normal := Vector2(-dir.y, dir.x) * side
		var p := p0.lerp(p1, t) + normal * (CityData.ROAD_ASPHALT * 0.5 - 1.3)
		# Cars park facing the direction of traffic on their side (drive on the left).
		var heading := dir if side > 0.0 else -dir
		var yaw := atan2(-heading.x, -heading.y)
		parking_spots.append({"pos": Vector3(p.x, 0.3, p.y), "yaw": yaw})


# =============================================================================
# City blocks
# =============================================================================
func _edge_width(a: Vector2, b: Vector2) -> float:
	var t := CityData.edge_type(a, b)
	if t == "":
		return 4.0
	return CityData.road_width(t)


func _build_cells() -> void:
	for i in CityData.N - 1:
		for j in CityData.N - 1:
			var p := CityData.node_pos(i, j)
			var x0 := p.x
			var z0 := p.y
			var centre := Vector2(x0 + 50, z0 + 50)
			if CityData.is_river(centre.y):
				continue
			var cell := Vector2i(int(x0), int(z0))
			var park := CityData.park_at(centre.x, centre.y)
			if not park.is_empty():
				continue
			# Block rectangle inside the surrounding roads.
			var wn := _edge_width(Vector2(x0, z0), Vector2(x0 + 100, z0)) * 0.5 + 1.5
			var ws := _edge_width(Vector2(x0, z0 + 100), Vector2(x0 + 100, z0 + 100)) * 0.5 + 1.5
			var ww := _edge_width(Vector2(x0, z0), Vector2(x0, z0 + 100)) * 0.5 + 1.5
			var we := _edge_width(Vector2(x0 + 100, z0), Vector2(x0 + 100, z0 + 100)) * 0.5 + 1.5
			var block := Rect2(x0 + ww, z0 + wn, 100.0 - ww - we, 100.0 - wn - ws)
			if CityData.LANDMARKS.has(cell):
				_build_landmark(CityData.LANDMARKS[cell], block)
				continue
			_build_block(block, CityData.district_at(centre.x, centre.y), x0, z0)


func _row_height(d: Dictionary) -> float:
	return _rng.randf_range(d.heights[0], d.heights[1])


func _pick_color(d: Dictionary) -> Color:
	var c: Color = d.colors[_rng.randi() % d.colors.size()]
	var v := _rng.randf_range(-0.05, 0.05)
	return Color(clampf(c.r + v, 0, 1), clampf(c.g + v, 0, 1), clampf(c.b + v, 0, 1))


func _build_block(block: Rect2, d: Dictionary, x0: float, z0: float) -> void:
	var id: String = d.id
	# Industrial yards in the East End.
	if id == "east_end" and _rng.randf() < 0.55:
		_industrial_block(block, d)
		return
	# Big single office blocks in the City Centre.
	if id == "city_centre" and _rng.randf() < 0.3:
		var h := _rng.randf_range(d.heights[0], d.heights[1] + 10.0)
		add_box(Vector3(block.get_center().x, h * 0.5, block.get_center().y), Vector3(block.size.x, h, block.size.y), _pick_color(d), d.style)
		if _rng.randf() < 0.5:
			var th := _rng.randf_range(d.tower_height[0], d.tower_height[1])
			var ts := Vector3(minf(28, block.size.x * 0.4), th, minf(28, block.size.y * 0.4))
			add_box(Vector3(block.get_center().x, th * 0.5, block.get_center().y), ts, Color(0.35, 0.42, 0.5), 0.6)
		return
	var depth := _rng.randf_range(d.depth[0], d.depth[1])
	if block.size.x < depth * 2.0 + 8.0 or block.size.y < depth * 2.0 + 8.0:
		var h2 := _row_height(d)
		add_box(Vector3(block.get_center().x, h2 * 0.5, block.get_center().y), Vector3(block.size.x, h2, block.size.y), _pick_color(d), d.style)
		return
	var bx0 := block.position.x
	var bx1 := block.end.x
	var bz0 := block.position.y
	var bz1 := block.end.y
	# North and south rows run the full width; west and east rows fill between them.
	_row(Vector2(bx0, bz0), Vector2(bx1, bz0), depth, Vector2(0, 1), d, Vector2(x0, z0), Vector2(x0 + 100, z0))
	_row(Vector2(bx0, bz1), Vector2(bx1, bz1), depth, Vector2(0, -1), d, Vector2(x0, z0 + 100), Vector2(x0 + 100, z0 + 100))
	_row(Vector2(bx0, bz0 + depth), Vector2(bx0, bz1 - depth), depth, Vector2(1, 0), d, Vector2(x0, z0), Vector2(x0, z0 + 100))
	_row(Vector2(bx1, bz0 + depth), Vector2(bx1, bz1 - depth), depth, Vector2(-1, 0), d, Vector2(x0 + 100, z0), Vector2(x0 + 100, z0 + 100))
	# A tower block in the back court (Clydebank high-rises, city offices).
	if _rng.randf() < d.tower_chance:
		var th := _rng.randf_range(d.tower_height[0], d.tower_height[1])
		var c := block.get_center()
		var tc := Color(0.55, 0.55, 0.56) if id != "city_centre" else Color(0.35, 0.42, 0.5)
		add_box(Vector3(c.x, th * 0.5, c.y), Vector3(18, th, 18), tc, 0.6 if id == "city_centre" else 1.0)
	else:
		# Back court greenery.
		var c2 := block.get_center()
		if _rng.randf() < 0.6:
			ground_patch(Rect2(c2 - Vector2(10, 10), Vector2(20, 20)), 0.02, Color(0.27, 0.36, 0.22))


## Builds one terrace row of lots from a to b. inward points into the block.
func _row(a: Vector2, b: Vector2, depth: float, inward: Vector2, d: Dictionary, ea: Vector2, eb: Vector2) -> void:
	var length := a.distance_to(b)
	if length < 6.0:
		return
	var along := (b - a) / length
	var base_h := _row_height(d)
	var terrace: bool = d.style > 0.8
	var shops := _is_high_street(ea, eb)
	var pos := 0.0
	while pos < length - 0.5:
		var w := _rng.randf_range(12.0, 26.0)
		if length - (pos + w) < 8.0:
			w = length - pos
		var gap: bool = _rng.randf() < d.gap_chance and w < length * 0.6
		if not gap:
			var h: float = base_h + _rng.randf_range(-0.6, 0.6) if terrace else _row_height(d)
			var centre2 := a + along * (pos + w * 0.5) + inward * depth * 0.5
			var size := Vector3(absf(along.x) * w + absf(inward.x) * depth, h, absf(along.y) * w + absf(inward.y) * depth)
			var col: Color = _pick_color(d) if not terrace or pos == 0.0 else _pick_color(d).lerp(d.colors[0], 0.5)
			add_box(Vector3(centre2.x, h * 0.5, centre2.y), size, col, d.style)
			if shops and _rng.randf() < 0.45 and sign_count < 90:
				var front := a + along * (pos + w * 0.5) - inward * 0.12
				var yaw := atan2(-inward.x, -inward.y)
				var name: String = CityData.SHOP_NAMES[_rng.randi() % CityData.SHOP_NAMES.size()]
				var colors := [Color(1, 0.85, 0.3), Color(0.4, 0.9, 1.0), Color(1, 0.4, 0.4), Color(0.6, 1, 0.5)]
				sign_label(name, Vector3(front.x, 3.6, front.y), yaw, colors[_rng.randi() % colors.size()], 56)
		pos += w


func _is_high_street(a: Vector2, b: Vector2) -> bool:
	var mid := (a + b) * 0.5
	for hs in CityData.HIGH_STREETS:
		if hs.has("x"):
			if is_equal_approx(a.x, b.x) and is_equal_approx(a.x, hs.x) and mid.y > hs.z0 and mid.y < hs.z1:
				return true
		else:
			if is_equal_approx(a.y, b.y) and is_equal_approx(a.y, hs.z) and mid.x > hs.x0 and mid.x < hs.x1:
				return true
	return false


func _industrial_block(block: Rect2, d: Dictionary) -> void:
	var halves := 2 if block.size.x > 50 else 1
	for k in halves:
		var w := block.size.x / halves - 6.0
		var dd := block.size.y * _rng.randf_range(0.5, 0.85)
		var h := _rng.randf_range(d.heights[0], d.heights[1])
		var cx := block.position.x + (k + 0.5) * block.size.x / halves
		var cz := block.position.y + dd * 0.5 + 2.0
		add_box(Vector3(cx, h * 0.5, cz), Vector3(w, h, dd), _pick_color(d), 0.2)
	# Yard clutter: containers and pallets.
	for k in _rng.randi_range(1, 4):
		var p := Vector2(_rng.randf_range(block.position.x + 4, block.end.x - 4), block.end.y - 6.0)
		var cc := [Color(0.6, 0.15, 0.1), Color(0.1, 0.3, 0.55), Color(0.2, 0.45, 0.25)]
		add_prop(Vector3(p.x, 1.3, p.y), Vector3(6, 2.6, 2.5), cc[_rng.randi() % 3], true)


# =============================================================================
# Landmarks
# =============================================================================
func _build_landmark(id: String, block: Rect2) -> void:
	var c := block.get_center()
	match id:
		"university":
			_university(c)
		"kelvin_galleries":
			_kelvin_galleries(c)
		"the_shell":
			_the_shell(c)
		"the_dome":
			_the_dome(c)
		"george_square":
			_george_square(block)
		"city_chambers":
			_city_chambers(c)
		"central_station":
			_central_station(block)
		"duke_statue":
			_duke_statue(block)
		"barrowfield_ballroom":
			_ballroom(c)
		"cathedral":
			_cathedral(c)
		"shipyard":
			_shipyard(block)


func _spire(base: Vector3, width: float, height: float, color: Color) -> void:
	var steps := 5
	for k in steps:
		var f := float(k) / steps
		var w := width * (1.0 - f * 0.85)
		var hh := height / steps
		add_box(base + Vector3(0, hh * (k + 0.5), 0), Vector3(w, hh, w), color, 1.0, k == 0)


func _university(c: Vector2) -> void:
	var stone := Color(0.6, 0.58, 0.52)
	ground_patch(Rect2(c - Vector2(40, 40), Vector2(80, 80)), 0.02, Color(0.3, 0.4, 0.25))
	add_box(Vector3(c.x, 11, c.y + 10), Vector3(78, 22, 24), stone)
	add_box(Vector3(c.x - 33, 10, c.y - 12), Vector3(12, 20, 22), stone)
	add_box(Vector3(c.x + 33, 10, c.y - 12), Vector3(12, 20, 22), stone)
	add_box(Vector3(c.x, 33, c.y + 10), Vector3(11, 22, 11), stone)
	_spire(Vector3(c.x, 44, c.y + 10), 9.0, 42.0, Color(0.45, 0.46, 0.45))
	for dx in [-38.0, -20.0, 20.0, 38.0]:
		_spire(Vector3(c.x + dx, 22, c.y + 21), 2.2, 7.0, stone)
	sign_label("UNIVERSITY OF THE CLYDE", Vector3(c.x, 6, c.y + 22.3), 0.0, Color(0.9, 0.85, 0.7), 80, false, 180)


func _kelvin_galleries(c: Vector2) -> void:
	var red := Color(0.64, 0.31, 0.22)
	add_box(Vector3(c.x, 10, c.y), Vector3(70, 20, 38), red)
	for dx in [-31.0, 31.0]:
		for dz in [-15.0, 15.0]:
			add_box(Vector3(c.x + dx, 13, c.y + dz), Vector3(9, 26, 9), red)
			_spire(Vector3(c.x + dx, 26, c.y + dz), 6.0, 6.0, Color(0.4, 0.42, 0.4))
	for dx in [-8.0, 8.0]:
		add_box(Vector3(c.x + dx, 18, c.y + 19), Vector3(7, 36, 7), red)
		_spire(Vector3(c.x + dx, 36, c.y + 19), 5.0, 9.0, Color(0.4, 0.42, 0.4))
	add_box(Vector3(c.x, 23, c.y), Vector3(14, 6, 14), red, 1.0, false)
	sign_label("KELVIN GALLERIES", Vector3(c.x, 8, c.y + 19.2), 0.0, Color(1, 0.9, 0.7), 90, false, 180)


func _the_shell(c: Vector2) -> void:
	var silver := mat(Color(0.78, 0.8, 0.84), 0.55, 0.3)
	var s := sphere(1.0, 24)
	for k in 5:
		var l := 30.0 - k * 4.0
		var h := 20.0 - k * 2.6
		var w := 26.0 - k * 2.0
		add_mesh(s, Transform3D(Basis.from_scale(Vector3(l * 0.5, h, w * 0.5)), Vector3(c.x - 22 + k * 10.5, 0, c.y)), silver)
	collide_box(Vector3(c.x, 7, c.y), Vector3(70, 14, 24))
	sign_label("THE SHELL", Vector3(c.x, 4, c.y + 13.5), 0.0, Color(0.9, 0.95, 1.0), 72, true, 200)


func _the_dome(c: Vector2) -> void:
	var silver := mat(Color(0.7, 0.72, 0.75), 0.5, 0.35)
	add_mesh(cylinder(32, 32, 12, 32), Transform3D(Basis(), Vector3(c.x, 6, c.y)), silver)
	add_mesh(sphere(1.0, 32), Transform3D(Basis.from_scale(Vector3(32, 11, 32)), Vector3(c.x, 12, c.y)), silver)
	collide_box(Vector3(c.x, 10, c.y), Vector3(56, 20, 56))
	sign_label("CLYDE DOME", Vector3(c.x, 9, c.y + 32.5), 0.0, Color(0.6, 0.8, 1.0), 90, true, 220)


func _george_square(block: Rect2) -> void:
	var c := block.get_center()
	ground_patch(block, 0.04, Color(0.5, 0.33, 0.3))  # the famous red tarmac
	add_prop(Vector3(c.x, 1.5, c.y), Vector3(4, 3, 4), Color(0.55, 0.53, 0.5), true)
	add_mesh(cylinder(1.0, 1.3, 24.0, 10), Transform3D(Basis(), Vector3(c.x, 15, c.y)), mat(Color(0.6, 0.58, 0.55)))
	add_prop(Vector3(c.x, 28, c.y), Vector3(1.2, 2.5, 1.2), Color(0.2, 0.25, 0.22))
	collide_box(Vector3(c.x, 15, c.y), Vector3(2.4, 24, 2.4))
	for dx in [-28.0, 28.0]:
		for dz in [-28.0, 28.0]:
			add_prop(Vector3(c.x + dx, 1.25, c.y + dz), Vector3(2.5, 2.5, 2.5), Color(0.55, 0.53, 0.5), true)
			add_prop(Vector3(c.x + dx, 3.4, c.y + dz), Vector3(0.9, 1.8, 0.9), Color(0.18, 0.24, 0.2))
	for k in 8:
		var a := TAU * k / 8.0
		add_prop(Vector3(c.x + cos(a) * 16, 0.45, c.y + sin(a) * 16), Vector3(2.2, 0.5, 0.7), Color(0.3, 0.2, 0.12), true, a)
	sign_label("GEORGE SQUARE", Vector3(c.x, 3.6, c.y + 2.05), 0.0, Color(0.9, 0.9, 0.85), 40, false, 60)


func _city_chambers(c: Vector2) -> void:
	var stone := Color(0.74, 0.67, 0.53)
	add_box(Vector3(c.x + 4, 14, c.y), Vector3(72, 28, 76), stone)
	add_box(Vector3(c.x - 33, 25, c.y), Vector3(10, 50, 10), stone)
	add_mesh(sphere(5.0, 16), Transform3D(Basis(), Vector3(c.x - 33, 52, c.y)), mat(Color(0.35, 0.45, 0.4), 0.3, 0.5))
	for dz in [-34.0, 34.0]:
		add_box(Vector3(c.x - 30, 17, c.y + dz), Vector3(9, 34, 9), stone)
	sign_label("CITY CHAMBERS", Vector3(c.x - 38.3, 9, c.y), -PI * 0.5, Color(0.95, 0.9, 0.75), 70, false, 150)


func _central_station(block: Rect2) -> void:
	var c := block.get_center()
	var brick := Color(0.5, 0.26, 0.2)
	# Hotel frontage on the north side, open concourse under a glass roof behind it.
	add_box(Vector3(c.x, 12, block.position.y + 8), Vector3(block.size.x, 24, 16), brick)
	var roof_z0 := block.position.y + 16
	var roof_depth := block.end.y - roof_z0
	add_prop(Vector3(c.x, 14.5, roof_z0 + roof_depth * 0.5), Vector3(block.size.x, 1.0, roof_depth), Color(0.2, 0.26, 0.3), true)
	for k in 5:
		for side in [-1.0, 1.0]:
			var px: float = c.x + side * (block.size.x * 0.5 - 1.0)
			var pz := roof_z0 + 6 + k * (roof_depth - 10) / 4.0
			add_prop(Vector3(px, 7, pz), Vector3(1.0, 14, 1.0), Color(0.2, 0.22, 0.25), true)
	for k in 4:
		var px := block.position.x + 12 + k * (block.size.x - 24) / 3.0
		add_prop(Vector3(px, 0.5, roof_z0 + roof_depth * 0.5 + 6), Vector3(5, 1.0, roof_depth - 18), Color(0.45, 0.43, 0.4), true)
	# A train waiting at platform 1.
	add_prop(Vector3(block.position.x + 18.5, 2.0, roof_z0 + roof_depth * 0.5 + 6), Vector3(3.0, 3.6, roof_depth - 22), Color(0.3, 0.12, 0.35), true)
	sign_label("CENTRAL STATION", Vector3(c.x, 20, block.position.y - 0.15), PI, Color(1, 0.9, 0.6), 110, true, 250)


func _duke_statue(block: Rect2) -> void:
	var c := block.get_center()
	# Gallery behind, plaza with the Duke in front.
	var stone := Color(0.73, 0.68, 0.58)
	add_box(Vector3(c.x, 9, c.y + 16), Vector3(50, 18, 36), stone)
	for k in 8:
		add_prop(Vector3(c.x - 17.5 + k * 5, 6, c.y - 3.5), Vector3(1.4, 12, 1.4), stone.lightened(0.1), true)
	add_prop(Vector3(c.x, 12.5, c.y - 3.5), Vector3(40, 1.4, 4), stone)
	ground_patch(Rect2(block.position, Vector2(block.size.x, block.size.y * 0.5)), 0.04, Color(0.5, 0.48, 0.45))
	var sp := Vector3(c.x, 0, c.y - 22)
	var bronze := Color(0.2, 0.24, 0.22)
	add_prop(sp + Vector3(0, 1.5, 0), Vector3(3.2, 3, 5.5), Color(0.6, 0.58, 0.55), true)
	add_prop(sp + Vector3(0, 4.4, 0), Vector3(1.3, 1.4, 3.4), bronze)        # horse body
	for lx in [-0.45, 0.45]:
		for lz in [-1.3, 1.3]:
			add_prop(sp + Vector3(lx, 3.4, lz), Vector3(0.3, 1.6, 0.3), bronze)
	add_prop(sp + Vector3(0, 5.5, -1.9), Vector3(0.6, 1.6, 0.7), bronze)      # neck
	add_prop(sp + Vector3(0, 6.1, -2.4), Vector3(0.5, 0.6, 1.0), bronze)      # head
	add_prop(sp + Vector3(0, 5.9, 0.2), Vector3(0.9, 1.6, 0.6), bronze)       # rider
	add_mesh(sphere(0.32, 8), Transform3D(Basis(), sp + Vector3(0, 7.0, 0.2)), mat(bronze))
	# The cone. Of course.
	var cone := cylinder(0.04, 0.3, 0.75, 10)
	add_mesh(cone, Transform3D(Basis(), sp + Vector3(0, 7.65, 0.2)), mat(Color(1.0, 0.42, 0.05), 0.0, 0.6))
	add_mesh(cylinder(0.17, 0.2, 0.1, 10), Transform3D(Basis(), sp + Vector3(0, 7.6, 0.2)), mat(Color(0.95, 0.95, 0.95)))
	sign_label("THE DUKE", sp + Vector3(0, 2.2, -2.8), PI, Color(0.9, 0.85, 0.6), 36, false, 40)


func _ballroom(c: Vector2) -> void:
	add_box(Vector3(c.x, 7, c.y + 4), Vector3(72, 14, 64), Color(0.3, 0.2, 0.18), 1.0)
	var l := sign_label("BARROWFIELD BALLROOM", Vector3(c.x, 17, c.y - 28), PI, Color(1.0, 0.25, 0.35), 220, true, 400)
	l.outline_modulate = Color(0.1, 0.2, 0.9)
	l.outline_size = 24
	add_prop(Vector3(c.x, 16.5, c.y - 27), Vector3(46, 4.5, 0.6), Color(0.05, 0.05, 0.1))


func _cathedral(c: Vector2) -> void:
	var dark := Color(0.34, 0.32, 0.3)
	add_box(Vector3(c.x, 11, c.y), Vector3(24, 22, 72), dark)
	add_box(Vector3(c.x, 9, c.y + 6), Vector3(44, 18, 14), dark)
	add_box(Vector3(c.x, 30, c.y + 6), Vector3(10, 18, 10), dark)
	_spire(Vector3(c.x, 39, c.y + 6), 8.0, 26.0, Color(0.3, 0.33, 0.3))
	ground_patch(Rect2(c + Vector2(-40, -40), Vector2(80, 80)), 0.02, Color(0.24, 0.32, 0.22))


func _shipyard(block: Rect2) -> void:
	var c := block.get_center()
	ground_patch(block, 0.03, Color(0.36, 0.36, 0.35))
	add_box(Vector3(c.x, 11, c.y + 14), Vector3(block.size.x - 10, 22, 40), Color(0.55, 0.62, 0.68), 0.2)
	# Goliath gantry crane on the quay.
	var yellow := Color(0.95, 0.72, 0.08)
	var qz := block.position.y + 8.0
	for dx in [-24.0, 24.0]:
		add_prop(Vector3(c.x + dx, 20, qz), Vector3(3, 40, 3), yellow, true)
	add_prop(Vector3(c.x, 41.5, qz), Vector3(56, 4.5, 4), yellow)
	add_prop(Vector3(c.x + 8, 38, qz), Vector3(4, 3, 5), Color(0.2, 0.2, 0.22))


# =============================================================================
# Bridges, quays and river cranes
# =============================================================================
func _build_bridges_and_quays() -> void:
	var rail_col := Color(0.35, 0.36, 0.38)
	var z0 := CityData.RIVER_NORTH
	var z1 := CityData.RIVER_SOUTH
	var span := z1 - z0
	var bridge_x := CityData.BRIDGES.keys()
	bridge_x.sort()
	# Bridge decks.
	for bx in bridge_x:
		var w := CityData.MOTORWAY_W if bx == int(CityData.M8_X) else CityData.ROAD_W
		var deck_c := Vector3(bx, -1.0, (z0 + z1) * 0.5)
		add_prop(deck_c, Vector3(w, 2.0, span + 2.0), Color(0.42, 0.42, 0.43), true)
		for side in [-1.0, 1.0]:
			add_prop(Vector3(bx + side * (w * 0.5 - 0.2), 0.6, deck_c.z), Vector3(0.35, 1.2, span), rail_col, true)
		for pz in [z0 + span * 0.33, z0 + span * 0.66]:
			add_prop(Vector3(bx, -6.0, pz), Vector3(w * 0.6, 8.0, 4.0), Color(0.3, 0.3, 0.3), true)
		sign_label(CityData.BRIDGES[bx], Vector3(bx + w * 0.5 + 0.3, 1.3, z0 + 3), PI * 0.5, Color(0.9, 0.9, 0.9), 28, false, 50)
	# The Clyde Arc: a single steel arch along the east edge of its deck.
	var arc_x := -600.0 + CityData.ROAD_W * 0.5 - 0.6
	var segs := 14
	for k in segs:
		var t0 := float(k) / segs
		var t1 := float(k + 1) / segs
		var p0 := Vector3(arc_x, 4.0 * 26.0 * t0 * (1.0 - t0), z0 - 4 + (span + 8) * t0)
		var p1 := Vector3(arc_x, 4.0 * 26.0 * t1 * (1.0 - t1), z0 - 4 + (span + 8) * t1)
		var mid := (p0 + p1) * 0.5
		var length := p0.distance_to(p1)
		var pitch := atan2(p1.y - p0.y, p1.z - p0.z)
		var b := Basis(Vector3.RIGHT, -pitch) * Basis.from_scale(Vector3(1.2, 1.6, length + 0.2))
		batch("prop", Transform3D(b, mid), Color(0.85, 0.86, 0.88))
		if k > 1 and k < segs - 1:
			add_prop(Vector3(arc_x, (mid.y + 1.2) * 0.5, mid.z), Vector3(0.12, mid.y - 1.2, 0.12), Color(0.8, 0.8, 0.8))
	# Quay railings, broken where bridges meet the bank.
	for z in [z0 - 0.4, z1 + 0.4]:
		var x := -CityData.HALF
		for bx in bridge_x + [int(CityData.HALF) + 100]:
			var w := (CityData.MOTORWAY_W if bx == int(CityData.M8_X) else CityData.ROAD_W) * 0.5
			var x_end := float(bx) - w
			if x_end > x:
				add_prop(Vector3((x + x_end) * 0.5, 0.55, z), Vector3(x_end - x, 1.1, 0.3), rail_col, true)
			x = float(bx) + w


func _build_river_cranes() -> void:
	# The Finnieston Crane and the Titan crane at Clydebank: cantilever cranes on the quay.
	var cranes := [
		[Vector3(-450, 0, 116), Color(0.12, 0.12, 0.13), 46.0, "Finnieston Crane"],
		[Vector3(-880, 0, 116), Color(0.62, 0.64, 0.66), 50.0, "Titan Crane"],
	]
	for cr in cranes:
		var p: Vector3 = cr[0]
		var col: Color = cr[1]
		var h: float = cr[2]
		var bottom := CityData.RIVER_BED_Y
		add_prop(Vector3(p.x, (bottom + h) * 0.5, p.z), Vector3(6, h - bottom, 6), col, true)
		add_prop(Vector3(p.x + 12, h + 3, p.z), Vector3(80, 6, 5), col)
		add_prop(Vector3(p.x - 20, h + 1, p.z), Vector3(10, 6, 7), col)
		add_prop(Vector3(p.x + 4, h - 2, p.z), Vector3(5, 4, 5), Color(0.8, 0.8, 0.75))
		add_prop(Vector3(p.x + 40, h - 8, p.z), Vector3(0.2, 16, 0.2), Color(0.1, 0.1, 0.1))


# =============================================================================
# Parks
# =============================================================================
func _build_parks() -> void:
	for p in CityData.PARKS:
		var r: Rect2 = p.rect
		var inner := r.grow(-CityData.ROAD_W * 0.5 - 1.5)
		park_rects.append(inner)
		ground_patch(inner, 0.03, Color(0.26, 0.38, 0.2))
		# Paths: a cross through the park.
		ground_patch(Rect2(Vector2(inner.position.x, inner.get_center().y - 2), Vector2(inner.size.x, 4)), 0.035, Color(0.55, 0.5, 0.42))
		ground_patch(Rect2(Vector2(inner.get_center().x - 2, inner.position.y), Vector2(4, inner.size.y)), 0.036, Color(0.55, 0.5, 0.42))
		var pond: Vector2 = p.pond
		if inner.has_point(pond):
			ground_patch(Rect2(pond - Vector2(18, 12), Vector2(36, 24)), 0.04, Color(0.12, 0.2, 0.22))
		var count := int(inner.get_area() / 500.0)
		for k in count:
			var tp := Vector2(_rng.randf_range(inner.position.x, inner.end.x), _rng.randf_range(inner.position.y, inner.end.y))
			if absf(tp.x - inner.get_center().x) < 4 or absf(tp.y - inner.get_center().y) < 4:
				continue
			if tp.distance_to(pond) < 22:
				continue
			_tree(Vector3(tp.x, 0, tp.y), _rng.randf_range(0.9, 1.5))
		# Benches along the paths.
		for k in 6:
			var bx := inner.position.x + 10 + k * (inner.size.x - 20) / 5.0
			add_prop(Vector3(bx, 0.45, inner.get_center().y + 3.5), Vector3(2.0, 0.5, 0.6), Color(0.3, 0.2, 0.12))
	# Glasgow Green: glasshouse and monument. Kelvingrove: fountain.
	add_prop(Vector3(760, 5, 50), Vector3(40, 10, 18), Color(0.55, 0.7, 0.72), true)
	add_mesh(sphere(1.0, 16), Transform3D(Basis.from_scale(Vector3(20, 8, 9)), Vector3(760, 10, 50)), mat(Color(0.6, 0.78, 0.8), 0.2, 0.15))
	add_prop(Vector3(620, 1.5, 50), Vector3(4, 3, 4), Color(0.6, 0.58, 0.55), true)
	_spire(Vector3(620, 3, 50), 3.0, 40.0, Color(0.62, 0.6, 0.56))
	collide_box(Vector3(620, 20, 50), Vector3(3, 40, 3))
	sign_label("GLASGOW GREEN", Vector3(560, 2.5, 8), PI, Color(0.8, 1, 0.8), 40, false, 60)
	sign_label("KELVINGROVE PARK", Vector3(-750, 2.5, -592), PI, Color(0.8, 1, 0.8), 40, false, 60)
	sign_label("QUEEN'S PARK", Vector3(150, 2.5, 608), PI, Color(0.8, 1, 0.8), 40, false, 60)


func _build_billboards() -> void:
	var k := 0
	for bb in CityData.BILLBOARDS:
		var p: Vector3 = bb[0]
		var yaw: float = bb[1]
		var fwd := Vector3(sin(yaw), 0, cos(yaw))
		for side in [-3.5, 3.5]:
			var post: Vector3 = p + fwd.cross(Vector3.UP) * side
			add_prop(post + Vector3(0, 4, 0), Vector3(0.4, 8, 0.4), Color(0.2, 0.2, 0.22), true)
		add_prop(p + Vector3(0, 9.5, 0), Vector3(10.5, 4, 0.4), Color(0.95, 0.45, 0.05), false, yaw)
		var line: String = CityData.BILLBOARD_LINES[k % CityData.BILLBOARD_LINES.size()]
		var l := sign_label(line, p + Vector3(0, 9.5, 0) + fwd * 0.25, yaw, Color(1, 1, 1), 96, true, 400)
		l.width = 980
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.outline_modulate = Color(0.45, 0.12, 0.0)
		k += 1


func _tree(p: Vector3, s: float) -> void:
	var trunk_h := 3.0 * s
	batch("trunk", Transform3D(Basis.from_scale(Vector3(s, trunk_h, s)), p + Vector3(0, trunk_h * 0.5, 0)))
	var g := _rng.randf_range(0.0, 0.08)
	batch("crown", Transform3D(Basis.from_scale(Vector3(5, 5.5, 5) * s), p + Vector3(0, trunk_h + 2.0 * s, 0)), Color(0.18 + g, 0.3 + g, 0.14))


# =============================================================================
# Lamps and street trees
# =============================================================================
func _build_street_furniture() -> void:
	for e in edges:
		var t: String = e.type
		if t == "pedestrian":
			continue
		var a: Vector2 = e.a
		var b: Vector2 = e.b
		var dir := (b - a).normalized()
		var normal := Vector2(-dir.y, dir.x)
		var off := CityData.asphalt_width(t) * 0.5 + 1.0
		var leafy := false
		var mid := (a + b) * 0.5
		var d := CityData.district_at(mid.x, mid.y)
		if d.id == "west_end" or d.id == "southside":
			leafy = true
		var bridge := t == "bridge" or (t == "motorway" and is_equal_approx(a.x, b.x) and a.y < CityData.RIVER_NORTH and b.y > CityData.RIVER_SOUTH)
		var spacing := 40.0
		var s := 20.0
		while s < 100.0 - 12.0:
			for side in [-1.0, 1.0]:
				var p: Vector2 = a + dir * s + normal * off * side
				_lamp(Vector3(p.x, 0, p.y), Vector2(-normal.x * side, -normal.y * side))
				if leafy and not bridge and s + 20.0 < 90.0:
					var tp: Vector2 = a + dir * (s + 20.0) + normal * (off + 0.5) * side
					_tree(Vector3(tp.x, 0, tp.y), _rng.randf_range(0.6, 0.85))
			s += spacing


func _lamp(p: Vector3, toward_road: Vector2) -> void:
	batch("lamp_pole", Transform3D(Basis.from_scale(Vector3(0.18, 7.0, 0.18)), p + Vector3(0, 3.5, 0)))
	var head := p + Vector3(toward_road.x * 1.0, 7.0, toward_road.y * 1.0)
	batch("lamp_head", Transform3D(Basis.from_scale(Vector3(0.6, 0.18, 0.6)), head))
	lamp_positions.append(head)


# =============================================================================
# Street-light pool: a few real lights moved to the lamps nearest the camera.
# =============================================================================
func _make_light_pool() -> void:
	for k in 8:
		var l := OmniLight3D.new()
		l.omni_range = 16.0
		l.light_energy = 0.0
		l.light_color = Color(1.0, 0.8, 0.55)
		l.shadow_enabled = false
		l.omni_attenuation = 1.4
		add_child(l)
		_light_pool.append(l)


func _update_light_pool(night: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or night <= 0.01:
		for l in _light_pool:
			l.visible = false
		return
	var cp := cam.global_position
	var forward := -cam.global_basis.z
	var best: Array = []
	for lp in lamp_positions:
		var d := cp.distance_squared_to(lp)
		if d > 3600.0:
			continue
		# Prefer lamps in front of the camera.
		if (lp - cp).dot(forward) < -8.0:
			d *= 3.0
		best.append([d, lp])
	best.sort_custom(func(x, y): return x[0] < y[0])
	for k in _light_pool.size():
		var l: OmniLight3D = _light_pool[k]
		if k < best.size():
			l.visible = true
			l.global_position = best[k][1] - Vector3(0, 0.4, 0)
			l.light_energy = night * 2.2
		else:
			l.visible = false
