class_name VehicleModel
extends RefCounted
## Builds a low-poly vehicle model from boxes and cylinders (placeholder art).
## Replace with real models later: keep the same node layout (a "body" node that
## leans, and wheel pivots stored in the "wheels" meta) and Vehicle keeps working.

const VIS_RANGE := 260.0


## Materials are shared between vehicles (same colour and finish = same
## material), so the phone can batch them. Use _m_unique for one you change at
## runtime (brake lights).
static var _mat_cache := {}


static func _m(color: Color, metallic := 0.0, rough := 0.8, emission := 0.0) -> StandardMaterial3D:
	var key := "%s|%.2f|%.2f|%.2f" % [color.to_html(), metallic, rough, emission]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := _m_unique(color, metallic, rough, emission)
	_mat_cache[key] = m
	return m


static func _m_unique(color: Color, metallic := 0.0, rough := 0.8, emission := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = VIS_RANGE
	parent.add_child(mi)
	return mi


## A box whose top face is smaller than its bottom (and can slide forward/back):
## gives cars a raked windscreen and rounded-looking shoulders.
static func _taper(parent: Node3D, bottom: Vector2, top: Vector2, height: float, top_shift_z: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bx := bottom.x * 0.5
	var bz := bottom.y * 0.5
	var tx := top.x * 0.5
	var tz := top.y * 0.5
	var y0 := -height * 0.5
	var y1 := height * 0.5
	var v := [
		Vector3(-bx, y0, -bz), Vector3(bx, y0, -bz), Vector3(bx, y0, bz), Vector3(-bx, y0, bz),
		Vector3(-tx, y1, -tz + top_shift_z), Vector3(tx, y1, -tz + top_shift_z), Vector3(tx, y1, tz + top_shift_z), Vector3(-tx, y1, tz + top_shift_z),
	]
	var faces := [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7], [4, 5, 6, 7], [3, 2, 1, 0]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for f in faces:
		var a: Vector3 = v[f[0]]
		var b: Vector3 = v[f[1]]
		var c: Vector3 = v[f[2]]
		var d: Vector3 = v[f[3]]
		# Outward normal: from the box centre through the face centre.
		var centre := (a + b + c + d) * 0.25
		var n := (b - a).cross(c - a).normalized()
		if n.dot(centre) < 0.0:
			n = -n
		# Godot treats clockwise (seen from outside) as the front face, which means
		# the triangle's cross product points inward.
		var tris := [[a, b, c], [a, c, d]]
		for tri in tris:
			var t0: Vector3 = tri[0]
			var t1: Vector3 = tri[1]
			var t2: Vector3 = tri[2]
			if (t1 - t0).cross(t2 - t0).dot(n) > 0.0:
				var tmp := t1
				t1 = t2
				t2 = tmp
			for q in [t0, t1, t2]:
				st.set_normal(n)
				st.add_vertex(q)
	var mi := MeshInstance3D.new()
	mi.mesh = _array_mesh([st.commit_to_arrays()])
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = VIS_RANGE
	parent.add_child(mi)
	return mi


## Extrudes a side profile (points are (z, y), any winding) across the car into
## a solid with bevelled, smooth-shaded edges and sides that lean in towards the
## top ("tumblehome"). Faces are sorted into three materials: sides, the top
## run of the profile (roof / bonnet) plus the bevels, and the rest ("glass").
static func _profile(parent: Node3D, prof: PackedVector2Array, hw: float, tuck: float, bevel: float, side_mat: Material, top_mat: Material, glass_mat: Material) -> MeshInstance3D:
	var n := prof.size()
	var area := 0.0
	for i in n:
		var a := prof[i]
		var b := prof[(i + 1) % n]
		area += a.x * b.y - b.x * a.y
	if area < 0.0:
		prof.reverse()
	var ymin := INF
	var ymax := -INF
	for p in prof:
		ymin = minf(ymin, p.y)
		ymax = maxf(ymax, p.y)
	# Outward normals for each edge and each vertex (CCW in (z, y)).
	var en: Array[Vector2] = []
	for i in n:
		var d := (prof[(i + 1) % n] - prof[i]).normalized()
		en.append(Vector2(d.y, -d.x))
	var vn: Array[Vector2] = []
	for i in n:
		vn.append((en[i] + en[(i - 1 + n) % n]).normalized())
	var inner := PackedVector2Array()
	for i in n:
		inner.append(prof[i] - vn[i] * bevel)
	var groups := {}
	var add := func(mat: Material, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
		if not groups.has(mat):
			var st0 := SurfaceTool.new()
			st0.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[mat] = st0
		var st: SurfaceTool = groups[mat]
		# Godot's front face is clockwise: the cross product points inward.
		if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
			var t := b
			b = c
			c = t
			var tn := nb
			nb = nc
			nc = tn
		st.set_normal(na)
		st.add_vertex(a)
		st.set_normal(nb)
		st.add_vertex(b)
		st.set_normal(nc)
		st.add_vertex(c)
	var span := maxf(ymax - ymin, 0.01)
	var xw := func(y: float) -> float:
		return hw - tuck * clampf((y - ymin) / span, 0.0, 1.0)
	var v3 := func(x: float, p: Vector2) -> Vector3:
		return Vector3(x, p.y, p.x)
	var tri := Geometry2D.triangulate_polygon(inner)
	for sx in [-1.0, 1.0]:
		var sn := Vector3(sx, 0, 0)
		for k in range(0, tri.size(), 3):
			var q0 := inner[tri[k]]
			var q1 := inner[tri[k + 1]]
			var q2 := inner[tri[k + 2]]
			add.call(side_mat, v3.call(sx * xw.call(q0.y), q0), v3.call(sx * xw.call(q1.y), q1), v3.call(sx * xw.call(q2.y), q2), sn, sn, sn)
	for i in n:
		var j := (i + 1) % n
		var pi := prof[i]
		var pj := prof[j]
		var ni := Vector3(0, vn[i].y, vn[i].x)
		var nj := Vector3(0, vn[j].y, vn[j].x)
		var mat: Material = top_mat if en[i].y > 0.75 or en[i].y < -0.75 else glass_mat
		var ai: Vector3 = v3.call(-(xw.call(pi.y) - bevel), pi)
		var bi: Vector3 = v3.call(xw.call(pi.y) - bevel, pi)
		var aj: Vector3 = v3.call(-(xw.call(pj.y) - bevel), pj)
		var bj: Vector3 = v3.call(xw.call(pj.y) - bevel, pj)
		add.call(mat, ai, bi, bj, ni, ni, nj)
		add.call(mat, ai, bj, aj, ni, nj, nj)
		# Bevels on both sides.
		for sx in [-1.0, 1.0]:
			var qi := inner[i]
			var qj := inner[j]
			var bni := (Vector3(sx, 0, 0) + ni).normalized()
			var bnj := (Vector3(sx, 0, 0) + nj).normalized()
			var o_i: Vector3 = v3.call(sx * (xw.call(pi.y) - bevel), pi)
			var o_j: Vector3 = v3.call(sx * (xw.call(pj.y) - bevel), pj)
			var s_i: Vector3 = v3.call(sx * xw.call(qi.y), qi)
			var s_j: Vector3 = v3.call(sx * xw.call(qj.y), qj)
			add.call(top_mat, o_i, s_i, s_j, bni, bni, bnj)
			add.call(top_mat, o_i, s_j, o_j, bni, bnj, bnj)
	var surfs: Array = []
	var mats: Array = []
	for mat in groups:
		surfs.append((groups[mat] as SurfaceTool).commit_to_arrays())
		mats.append(mat)
	var mesh := _array_mesh(surfs, mats)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.visibility_range_end = VIS_RANGE
	parent.add_child(mi)
	return mi


## Joining a car's pieces into one mesh crashed the user's Samsung phone
## every time (v0.13 to v0.21), so on Android each piece stays its own mesh,
## as in v0.12, which ran fine. Desktop builds still merge.
static func can_merge() -> bool:
	return not OS.has_feature("android") or bool(Game.settings.get("merge_cars", false))


## Builds an ArrayMesh and keeps a copy of its data on the CPU side.
## Reading mesh data back off the graphics chip (surface_get_arrays) crashed
## some phones (Samsung Exynos, both Vulkan and OpenGL), so merging only ever
## uses these copies or the shapes' own generated arrays.
static func _array_mesh(surfs: Array, mats: Array = []) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for i in surfs.size():
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfs[i])
		if i < mats.size():
			mesh.surface_set_material(i, mats[i])
	mesh.set_meta("cpu", surfs)
	return mesh


## A surface's vertex arrays without touching the graphics chip. Empty if
## there is no CPU copy (the piece is then left as it is, unmerged).
static func _arrays_of(m: Mesh, si: int) -> Array:
	if m is PrimitiveMesh:
		return (m as PrimitiveMesh).get_mesh_arrays() if si == 0 else []
	if m.has_meta("cpu"):
		var c: Array = m.get_meta("cpu")
		if si < c.size():
			return c[si]
	return []


## Merges the plain mesh children of a node into one mesh (one surface per
## material). Dozens of little boxes become a handful of draw calls per car.
static func merge_meshes(node: Node3D, skip: Array = [], vis_range := VIS_RANGE) -> void:
	var groups := {}   # material -> [verts, normals, indices]
	var done: Array = []
	for c in node.get_children():
		if not (c is MeshInstance3D) or c in skip or c.get_child_count() > 0 or not c.visible:
			continue
		var mi := c as MeshInstance3D
		if mi.mesh == null:
			continue
		var all_cpu := true
		for si in mi.mesh.get_surface_count():
			if _arrays_of(mi.mesh, si).is_empty():
				all_cpu = false
		if not all_cpu:
			continue
		var xf := mi.transform
		var nb := xf.basis.inverse().transposed()
		for si in mi.mesh.get_surface_count():
			var mat: Material = mi.material_override if mi.material_override else mi.mesh.surface_get_material(si)
			if mat == null:
				continue
			var arr := _arrays_of(mi.mesh, si)
			if arr.is_empty():
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if not groups.has(mat):
				groups[mat] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
			var g: Array = groups[mat]
			var gv: PackedVector3Array = g[0]
			var gn: PackedVector3Array = g[1]
			var gi: PackedInt32Array = g[2]
			var base := gv.size()
			for k in verts.size():
				gv.append(xf * verts[k])
				gn.append((nb * (norms[k] if k < norms.size() else Vector3.UP)).normalized())
			if idx.is_empty():
				for k in verts.size():
					gi.append(base + k)
			else:
				for k in idx:
					gi.append(base + k)
			g[0] = gv
			g[1] = gn
			g[2] = gi
		done.append(mi)
	if done.size() < 2:
		return
	var surfs: Array = []
	var mats: Array = []
	for mat in groups:
		var g: Array = groups[mat]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g[0]
		arrays[Mesh.ARRAY_NORMAL] = g[1]
		arrays[Mesh.ARRAY_INDEX] = g[2]
		surfs.append(arrays)
		mats.append(mat)
	var mesh := _array_mesh(surfs, mats)
	for mi in done:
		node.remove_child(mi)
		mi.free()
	var out := MeshInstance3D.new()
	out.name = "Merged"
	out.mesh = mesh
	out.visibility_range_end = vis_range
	node.add_child(out)


## Plain cars are built once per type and colour, then reused: building and
## merging dozens of boxes costs a few milliseconds each time.
const CACHED_TYPES := ["hatchback", "saloon", "cab", "van"]
static var _built := {}   # "type|colour" -> {body: ArrayMesh, wheel: ArrayMesh, wheels: [[pos, front]], brake: Material}


static func build(_vehicle: Node, type_id: String, def: Dictionary, color: Color) -> Node3D:
	if def.get("kind", "road") != "road":
		return SpecialModels.build(type_id, def, color)
	var ckey := "%s|%s" % [type_id, color.to_html()]
	if type_id in CACHED_TYPES and _built.has(ckey):
		return _from_cache(_built[ckey])
	var root := Node3D.new()
	root.name = "Model"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var size: Vector3 = def.size
	var w := size.x
	var h := size.y
	var l := size.z
	var wr: float = def.wheel_r
	var paint := _m(color, 0.3, 0.32)
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.8
	paint.clearcoat_roughness = 0.1
	var glass := _m(Color(0.1, 0.13, 0.16), 0.6, 0.05)
	var trim := _m(Color(0.08, 0.08, 0.08), 0.0, 0.7)
	var head := _m(Color(1.0, 0.97, 0.85), 0.0, 0.3, 2.0)
	var tail := _m_unique(Color(0.9, 0.05, 0.05), 0.0, 0.3, 0.6)
	var clearance := wr * 0.55
	var wheels: Array = []

	# Safe mode (after failed starts): plain box cars, none of the shaped,
	# merged bodies that came in with v0.13.
	if int(Game.settings.get("safe_level", 0)) >= 2 and type_id != "motorbike":
		if not Game.playing:
			Game.step("building a plain %s" % type_id)
		var lh := h * 0.45
		_box(body, Vector3(w, lh, l), Vector3(0, clearance + lh * 0.5, 0), paint)
		var ch := h - lh - clearance
		var cl := l * (0.9 if type_id in ["bus", "van"] else float(def.get("cabin", 0.5)))
		_box(body, Vector3(w * 0.92, ch * 0.92, cl), Vector3(0, clearance + lh + ch * 0.46, 0.0), glass)
		_box(body, Vector3(w * 0.94, 0.08, cl * 1.02), Vector3(0, clearance + lh + ch * 0.95, 0.0), paint)
		_box(body, Vector3(w * 0.8, 0.12, 0.04), Vector3(0, clearance + lh * 0.7, -l * 0.5 - 0.01), head)
		_box(body, Vector3(w * 0.8, 0.12, 0.04), Vector3(0, clearance + lh * 0.7, l * 0.5 + 0.01), tail)
		wheels.append_array(_four_wheels(root, w, l, wr))
		root.set_meta("body", body)
		root.set_meta("wheels", wheels)
		root.set_meta("brake_mat", tail)
		return root

	if not Game.playing:
		Game.step("building a %s (new car shape)" % type_id)
	match type_id:
		"motorbike":
			_box(body, Vector3(0.25, 0.35, 1.3), Vector3(0, wr + 0.2, 0), paint)
			_box(body, Vector3(0.35, 0.22, 0.5), Vector3(0, wr + 0.5, -0.2), paint)          # tank
			_box(body, Vector3(0.3, 0.12, 0.6), Vector3(0, wr + 0.5, 0.35), trim)            # seat
			_box(body, Vector3(0.7, 0.06, 0.06), Vector3(0, wr + 0.75, -0.6), trim)          # bars
			_box(body, Vector3(0.18, 0.18, 0.08), Vector3(0, wr + 0.55, -0.8), head)
			_box(body, Vector3(0.16, 0.08, 0.05), Vector3(0, wr + 0.45, 0.68), tail)
			# Rider (shown only while ridden).
			var rider := Node3D.new()
			rider.name = "Rider"
			rider.visible = false
			body.add_child(rider)
			var jacket := _m(Color(0.15, 0.2, 0.3))
			_box(rider, Vector3(0.42, 0.6, 0.26), Vector3(0, wr + 1.05, 0.2), jacket).rotation.x = -0.35
			_box(rider, Vector3(0.26, 0.28, 0.28), Vector3(0, wr + 1.5, 0.0), _m(Color(0.1, 0.1, 0.12), 0.3, 0.2))
			_box(rider, Vector3(0.5, 0.18, 0.5), Vector3(0, wr + 0.6, 0.3), _m(Color(0.12, 0.13, 0.2)))
			root.set_meta("rider", rider)
			wheels.append(_wheel(root, Vector3(0, wr, -0.75), wr, 0.12, true))
			wheels.append(_wheel(root, Vector3(0, wr, 0.75), wr, 0.14, false))
		"bus":
			# Double-decker: purple and pink with a white roof, Clyde Coaches.
			var total := h - clearance
			var deck := total * 0.5
			var pink := _m(Color(0.9, 0.25, 0.55), 0.2, 0.35)
			var white := _m(Color(0.92, 0.92, 0.9), 0.1, 0.4)
			var dark := _m(Color(0.06, 0.06, 0.07), 0.0, 0.6)
			# Body: a tall slab with rounded roof edges front and back.
			var hb := l * 0.5
			var bus_prof := PackedVector2Array([
				Vector2(-hb, clearance + 0.05), Vector2(-hb, clearance + total - 0.4),
				Vector2(-hb + 0.12, clearance + total - 0.12), Vector2(-hb + 0.4, clearance + total),
				Vector2(hb - 0.35, clearance + total), Vector2(hb - 0.1, clearance + total - 0.12),
				Vector2(hb, clearance + total - 0.35), Vector2(hb, clearance + 0.05)])
			_profile(body, bus_prof, w * 0.5, 0.05, 0.12, paint, paint, paint)
			# Window bands on both decks, both sides, front and back.
			_box(body, Vector3(w + 0.04, deck * 0.46, l * 0.8), Vector3(0, clearance + deck * 0.62, 0.55), glass)
			_box(body, Vector3(w + 0.04, deck * 0.48, l * 0.93), Vector3(0, clearance + deck * 1.55, 0.1), glass)
			_box(body, Vector3(w * 0.92, deck * 0.62, 0.06), Vector3(0, clearance + deck * 0.6, -l * 0.5 - 0.01), glass)
			_box(body, Vector3(w * 0.92, deck * 0.5, 0.06), Vector3(0, clearance + deck * 1.55, -l * 0.5 - 0.01), glass)
			_box(body, Vector3(w * 0.8, deck * 0.4, 0.06), Vector3(0, clearance + deck * 1.55, l * 0.5 + 0.01), glass)
			# Pink swoosh along the sides, white roof and skirt.
			_box(body, Vector3(w + 0.03, deck * 0.16, l * 0.98), Vector3(0, clearance + deck * 1.12, 0), pink)
			_box(body, Vector3(w + 0.02, deck * 0.12, l * 0.98), Vector3(0, clearance + deck * 0.18, 0), pink)
			_box(body, Vector3(w + 0.01, 0.12, l + 0.01), Vector3(0, h - 0.06, 0), white)
			# Doors on the kerb side (left), at the front.
			_box(body, Vector3(0.05, deck * 0.85, 1.1), Vector3(-w * 0.5 - 0.02, clearance + deck * 0.45, -l * 0.5 + 1.5), dark)
			_box(body, Vector3(0.06, deck * 0.7, 0.03), Vector3(-w * 0.5 - 0.03, clearance + deck * 0.5, -l * 0.5 + 1.5), _m(Color(0.7, 0.7, 0.72), 0.6, 0.3))
			# Destination blind, lit orange, plus bumper and mirrors.
			_box(body, Vector3(w * 0.72, 0.32, 0.05), Vector3(0, clearance + deck * 0.98, -l * 0.5 - 0.03), _m(Color(1, 0.6, 0.1), 0, 0.5, 2.2))
			_box(body, Vector3(w + 0.06, 0.3, 0.2), Vector3(0, clearance + 0.12, -l * 0.5 - 0.05), dark)
			_box(body, Vector3(w + 0.06, 0.3, 0.2), Vector3(0, clearance + 0.12, l * 0.5 + 0.05), dark)
			for sx in [-1.0, 1.0]:
				_box(body, Vector3(0.1, 0.35, 0.12), Vector3(sx * (w * 0.5 + 0.18), clearance + deck * 0.85, -l * 0.5 + 0.2), dark)
			var dest := Label3D.new()
			dest.text = "62 FAIFLEY"
			dest.font_size = 48
			dest.pixel_size = 0.006
			dest.modulate = Color(0.1, 0.05, 0.0)
			dest.outline_size = 0
			dest.position = Vector3(0, clearance + deck * 0.98, -l * 0.5 - 0.06)
			dest.rotation.y = PI
			dest.visibility_range_end = 60.0
			body.add_child(dest)
			_lights(body, w, clearance + 0.5, l, head, tail)
			for z in [-l * 0.33, l * 0.3]:
				wheels.append(_wheel(root, Vector3(-w * 0.5 + 0.1, wr, z), wr, 0.35, z < 0))
				wheels.append(_wheel(root, Vector3(w * 0.5 - 0.1, wr, z), wr, 0.35, z < 0))
		"van":
			var lower2 := h - clearance
			var hv := l * 0.5
			var y0v := clearance
			# One-piece body: short bonnet, raked windscreen, tall load box.
			var van_prof := PackedVector2Array([
				Vector2(-hv + 0.05, y0v + 0.03), Vector2(-hv, y0v + lower2 * 0.33),
				Vector2(-hv + 0.2, y0v + lower2 * 0.48), Vector2(-hv + 0.75, y0v + lower2 * 0.55),
				Vector2(-hv + 1.3, y0v + lower2 * 0.95), Vector2(-hv + 1.55, y0v + lower2),
				Vector2(hv - 0.08, y0v + lower2), Vector2(hv, y0v + lower2 * 0.95),
				Vector2(hv, y0v + 0.05)])
			_profile(body, van_prof, w * 0.5, 0.06, 0.09, paint, paint, paint)
			# Windscreen glass laid along the slope, side windows in the cab doors.
			var ws_a := Vector2(-hv + 0.78, y0v + lower2 * 0.57)
			var ws_b := Vector2(-hv + 1.27, y0v + lower2 * 0.93)
			var ws_mid := (ws_a + ws_b) * 0.5
			var ws_len := ws_a.distance_to(ws_b)
			var ws := _box(body, Vector3(w * 0.84, 0.03, ws_len), Vector3(0, ws_mid.y + 0.03, ws_mid.x - 0.02), glass)
			ws.rotation.x = atan2(ws_b.y - ws_a.y, ws_b.x - ws_a.x)
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.02, lower2 * 0.3, 0.75), Vector3(side * (w * 0.5 - 0.035), y0v + lower2 * 0.75, -hv + 1.45), glass)
				_box(body, Vector3(0.015, lower2 * 0.62, 0.02), Vector3(side * (w * 0.5 - 0.02), y0v + lower2 * 0.5, -hv + 1.9), trim)   # door seam
				_box(body, Vector3(0.012, lower2 * 0.75, 0.02), Vector3(side * (w * 0.5 - 0.02), y0v + lower2 * 0.45, 0.3), trim)    # sliding door
				_box(body, Vector3(0.16, 0.12, 0.1), Vector3(side * (w * 0.5 + 0.07), y0v + lower2 * 0.62, -hv + 1.05), trim)   # mirror
			_box(body, Vector3(w + 0.04, 0.18, 0.16), Vector3(0, y0v + 0.12, -hv - 0.02), trim)   # bumpers
			_box(body, Vector3(w + 0.04, 0.18, 0.16), Vector3(0, y0v + 0.12, hv + 0.02), trim)
			_box(body, Vector3(w * 0.5, lower2 * 0.12, 0.03), Vector3(0, y0v + lower2 * 0.3, -hv - 0.005), trim)   # grille
			_box(body, Vector3(0.012, lower2 * 0.8, 0.02), Vector3(0, y0v + lower2 * 0.47, hv + 0.005), trim)        # rear doors
			_box(body, Vector3(w - 0.05, 0.45, l * 0.5), Vector3(0, clearance + lower2 * 0.55, l * 0.15), _m(Color(0.85, 0.4, 0.1)))
			_lights(body, w, clearance + 0.45, l, head, tail)
			wheels.append_array(_four_wheels(root, w, l, wr))
		_:
			# Cars: shaped lower body, raked glass cabin, roof, detailing.
			var lower_h := h * 0.42
			var cab_frac: float = def.cabin
			var cab_h := h - lower_h - clearance
			var cab_z := l * 0.06 if type_id != "cab" else l * 0.02
			var cab_l := l * cab_frac
			var rake := 0.62 if type_id != "cab" else 0.85
			var y0 := clearance
			var yt := clearance + lower_h
			var hl := l * 0.5
			var cf := cab_z - cab_l * 0.5
			var cr := cab_z + cab_l * 0.5
			var hatch := type_id == "hatchback"
			# Lower body: rounded nose, sloping bonnet, boot (or a stubby hatch).
			var low := PackedVector2Array([
				Vector2(-hl + 0.04, y0 + 0.02), Vector2(-hl, y0 + lower_h * 0.5),
				Vector2(-hl + 0.12, y0 + lower_h * 0.82), Vector2(-hl + 0.4, y0 + lower_h * 0.94),
				Vector2(cf - 0.05, yt), Vector2(cr + 0.05, yt),
				Vector2(hl - (0.08 if hatch else 0.3), yt - 0.02), Vector2(hl - 0.02, y0 + lower_h * 0.78),
				Vector2(hl, y0 + lower_h * 0.4), Vector2(hl - 0.05, y0 + 0.02)])
			_profile(body, low, w * 0.5, 0.05, 0.09, paint, paint, paint)
			# Cabin: glass sides and screens, painted roof and pillars.
			var ch := cab_h * 0.9
			var yb := yt - 0.03
			var rf := cf + cab_l * (1.0 - rake) * 0.8
			var rr := cr - cab_l * (1.0 - rake) * (0.1 if hatch else 0.2)
			var cabin := PackedVector2Array([
				Vector2(cf, yb), Vector2(rf - 0.06, yb + ch * 0.94), Vector2(rf + 0.1, yb + ch),
				Vector2(rr - 0.1, yb + ch), Vector2(rr + 0.03, yb + ch * 0.94), Vector2(cr, yb)])
			_profile(body, cabin, w * 0.45, w * 0.07, 0.06, glass, paint, glass)
			# B-pillars between the side windows.
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.05, ch * 0.9, 0.1), Vector3(side * w * 0.418, yb + ch * 0.46, cab_z + 0.05), paint).rotation.z = side * 0.07
			_box(body, Vector3(w + 0.02, 0.12, l + 0.04), Vector3(0, clearance + 0.1, 0), trim)        # skirt and bumpers
			_box(body, Vector3(w * 0.55, lower_h * 0.35, 0.04), Vector3(0, clearance + lower_h * 0.45, -l * 0.5 - 0.01), trim)  # grille
			# Number plates: white at the front, yellow at the back.
			_box(body, Vector3(0.52, 0.11, 0.02), Vector3(0, clearance + 0.25, -l * 0.5 - 0.03), _m(Color(0.95, 0.95, 0.95), 0, 0.4))
			_box(body, Vector3(0.52, 0.11, 0.02), Vector3(0, clearance + lower_h * 0.45, l * 0.5 + 0.02), _m(Color(0.98, 0.82, 0.1), 0, 0.4))
			# Door seams and handles.
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.01, lower_h * 0.75, 0.02), Vector3(side * (w * 0.5 + 0.003), clearance + lower_h * 0.55, cab_z - 0.1), trim)
				_box(body, Vector3(0.02, 0.04, 0.16), Vector3(side * (w * 0.5 + 0.01), clearance + lower_h * 0.8, cab_z + 0.2), trim)
				# Wing mirrors.
				_box(body, Vector3(0.16, 0.1, 0.12), Vector3(side * (w * 0.5 + 0.08), clearance + lower_h + 0.08, cab_z - cab_l * 0.42), paint)
				# Wheel arches.
				for z in [-l * 0.32, l * 0.32]:
					_box(body, Vector3(0.04, wr * 0.35, wr * 2.3), Vector3(side * (w * 0.5 + 0.005), clearance + wr * 0.55, z), trim)
			# Head and tail lights, indicators, a chrome waistline.
			var chrome := _m(Color(0.75, 0.76, 0.78), 0.9, 0.18)
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.34, 0.13, 0.05), Vector3(side * (w * 0.5 - 0.26), clearance + lower_h * 0.7, -l * 0.5 + 0.01), head)
				_box(body, Vector3(0.1, 0.07, 0.04), Vector3(side * (w * 0.5 - 0.05), clearance + lower_h * 0.7, -l * 0.5 + 0.02), _m(Color(1.0, 0.55, 0.05), 0, 0.3, 0.6))
				_box(body, Vector3(0.3, 0.16, 0.05), Vector3(side * (w * 0.5 - 0.24), clearance + lower_h * 0.72, l * 0.5 - 0.01), tail)
				_box(body, Vector3(0.012, 0.025, l * 0.9), Vector3(side * (w * 0.5 + 0.004), clearance + lower_h * 0.97, 0), chrome)
				_box(body, Vector3(0.012, 0.02, cab_l * 0.9), Vector3(side * (w * 0.45 + 0.004), clearance + lower_h + 0.02, cab_z), chrome)
			_box(body, Vector3(w * 0.5, 0.03, 0.03), Vector3(0, clearance + lower_h * 0.62, -l * 0.5 - 0.02), chrome)
			if type_id == "cab":
				_box(body, Vector3(0.55, 0.16, 0.22), Vector3(0, clearance + lower_h + cab_h * 0.95, cab_z - 0.4), _m(Color(1.0, 0.65, 0.1), 0, 0.5, 2.5))
			if type_id == "police":
				var blue := _m(Color(0.05, 0.15, 0.6))
				var yellow := _m(Color(0.9, 0.85, 0.05))
				for k in 8:
					var z := -l * 0.45 + k * l * 0.9 / 7.0
					var m: Material = blue if k % 2 == 0 else yellow
					_box(body, Vector3(w + 0.03, 0.28, l * 0.9 / 8.0), Vector3(0, clearance + lower_h * 0.5, z), m)
				var red_l := _box(body, Vector3(0.45, 0.14, 0.22), Vector3(-0.28, clearance + lower_h + cab_h * 0.95, cab_z), _m(Color(1, 0.1, 0.1), 0, 0.5, 4.0))
				var blue_l := _box(body, Vector3(0.45, 0.14, 0.22), Vector3(0.28, clearance + lower_h + cab_h * 0.95, cab_z), _m(Color(0.1, 0.3, 1), 0, 0.5, 4.0))
				root.set_meta("siren", [red_l, blue_l])
			wheels.append_array(_four_wheels(root, w, l, wr))
	# One mesh per material instead of dozens of boxes (siren lamps stay
	# separate because they flash).
	if can_merge():
		if not Game.playing:
			Game.step("joining up the %s's parts" % type_id)
		merge_meshes(body, root.get_meta("siren", []))
		for wd in wheels:
			merge_meshes(wd["node"], [], VIS_RANGE * 0.6)
	root.set_meta("body", body)
	root.set_meta("wheels", wheels)
	root.set_meta("brake_mat", tail)
	if type_id in CACHED_TYPES and body.get_child_count() == 1 and body.get_child(0) is MeshInstance3D:
		var wl: Array = []
		var wmesh: Mesh = null
		for wd in wheels:
			var spin: Node3D = wd["node"]
			if spin.get_child_count() > 0:
				wmesh = (spin.get_child(0) as MeshInstance3D).mesh
			wl.append([(wd["pivot"] as Node3D).position, wd["front"]])
		if _built.size() > 200:
			_built.clear()
		_built[ckey] = {"body": (body.get_child(0) as MeshInstance3D).mesh, "wheel": wmesh, "wheels": wl, "brake": tail}
	return root


## A fresh node tree that shares the cached meshes. Brake lights share a
## material per type and colour, so parked twins glow together; fine.
static func _from_cache(c: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = c.body
	mi.visibility_range_end = VIS_RANGE
	body.add_child(mi)
	# Each car gets its own brake-light material so they don't all glow at once.
	var brake: StandardMaterial3D = c.brake
	var own_brake := brake
	for si in (c.body as Mesh).get_surface_count():
		if (c.body as Mesh).surface_get_material(si) == brake:
			own_brake = brake.duplicate()
			own_brake.emission_energy_multiplier = 0.6
			mi.set_surface_override_material(si, own_brake)
	var wheels: Array = []
	for w in c.wheels:
		var pivot := Node3D.new()
		pivot.position = w[0]
		root.add_child(pivot)
		var spin := Node3D.new()
		pivot.add_child(spin)
		if c.wheel:
			var wm := MeshInstance3D.new()
			wm.mesh = c.wheel
			wm.visibility_range_end = VIS_RANGE * 0.6
			spin.add_child(wm)
		wheels.append({"node": spin, "pivot": pivot, "front": w[1]})
	root.set_meta("body", body)
	root.set_meta("wheels", wheels)
	root.set_meta("brake_mat", own_brake)
	return root


## One mesh for a whole parked car (body and wheels), painted by the
## MultiMesh instance colour. Used for the cheap stand-ins on far parking spots.
static func ghost_mesh(type_id: String) -> ArrayMesh:
	var def: Dictionary = VehicleData.TYPES[type_id]
	var root := build(null, type_id, def, Color.WHITE)
	var white_paint := _m(Color.WHITE, 0.3, 0.32)
	var tint := StandardMaterial3D.new()
	tint.vertex_color_use_as_albedo = true
	tint.metallic = 0.3
	tint.roughness = 0.32
	tint.clearcoat_enabled = true
	tint.clearcoat = 0.8
	tint.clearcoat_roughness = 0.1
	var groups := {}
	var stack: Array = [[root, Transform3D()]]
	while not stack.is_empty():
		var it: Array = stack.pop_back()
		var n: Node3D = it[0]
		var xf: Transform3D = it[1]
		for ch in n.get_children():
			if not (ch is Node3D):
				continue
			var cxf: Transform3D = xf * (ch as Node3D).transform
			if ch is MeshInstance3D and (ch as MeshInstance3D).mesh:
				var m: Mesh = (ch as MeshInstance3D).mesh
				for si in m.get_surface_count():
					var mat: Material = (ch as MeshInstance3D).material_override if (ch as MeshInstance3D).material_override else m.surface_get_material(si)
					if mat == white_paint:
						mat = tint
					var arr := _arrays_of(m, si)
					if arr.is_empty():
						continue
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
					if not groups.has(mat):
						groups[mat] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
					var g: Array = groups[mat]
					var gv: PackedVector3Array = g[0]
					var gn: PackedVector3Array = g[1]
					var gi: PackedInt32Array = g[2]
					var base := gv.size()
					var nb := cxf.basis.inverse().transposed()
					for k in verts.size():
						gv.append(cxf * verts[k])
						gn.append((nb * (norms[k] if k < norms.size() else Vector3.UP)).normalized())
					if idx.is_empty():
						for k in verts.size():
							gi.append(base + k)
					else:
						for k in idx:
							gi.append(base + k)
					g[0] = gv
					g[1] = gn
					g[2] = gi
			stack.append([ch, cxf])
	root.free()
	var surfs: Array = []
	var mats: Array = []
	for mat in groups:
		var g: Array = groups[mat]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g[0]
		arrays[Mesh.ARRAY_NORMAL] = g[1]
		arrays[Mesh.ARRAY_INDEX] = g[2]
		surfs.append(arrays)
		mats.append(mat)
	var mesh := _array_mesh(surfs, mats)
	return mesh


static func _lights(body: Node3D, w: float, y: float, l: float, head: Material, tail: Material) -> void:
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.3, 0.14, 0.05), Vector3(side * (w * 0.5 - 0.25), y, -l * 0.5 - 0.01), head)
		_box(body, Vector3(0.28, 0.14, 0.05), Vector3(side * (w * 0.5 - 0.22), y, l * 0.5 + 0.01), tail)


static func _four_wheels(root: Node3D, w: float, l: float, wr: float) -> Array:
	var out: Array = []
	for z in [-l * 0.32, l * 0.32]:
		for side in [-1.0, 1.0]:
			out.append(_wheel(root, Vector3(side * (w * 0.5 - 0.12), wr, z), wr, 0.24, z < 0))
	return out


static func _wheel(root: Node3D, pos: Vector3, r: float, width: float, front: bool) -> Dictionary:
	var pivot := Node3D.new()
	pivot.position = pos
	root.add_child(pivot)
	var spin := Node3D.new()
	pivot.add_child(spin)
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r
	cyl.height = width
	cyl.radial_segments = 16
	cyl.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.rotation.z = PI * 0.5
	mi.material_override = _m(Color(0.07, 0.07, 0.07), 0.0, 0.9)
	mi.visibility_range_end = VIS_RANGE * 0.6
	spin.add_child(mi)
	# Alloy rim with spokes so wheel spin is visible.
	var alloy := _m(Color(0.62, 0.63, 0.66), 0.8, 0.3)
	var rim := CylinderMesh.new()
	rim.top_radius = r * 0.62
	rim.bottom_radius = r * 0.62
	rim.height = width + 0.02
	rim.radial_segments = 14
	rim.rings = 1
	var rmi := MeshInstance3D.new()
	rmi.mesh = rim
	rmi.rotation.z = PI * 0.5
	rmi.material_override = _m(Color(0.12, 0.12, 0.13), 0.5, 0.5)
	rmi.visibility_range_end = VIS_RANGE * 0.4
	spin.add_child(rmi)
	for k in 3:
		var spoke := BoxMesh.new()
		spoke.size = Vector3(width + 0.04, r * 1.15, r * 0.14)
		var smi := MeshInstance3D.new()
		smi.mesh = spoke
		smi.rotation.x = k * PI / 3.0
		smi.material_override = alloy
		smi.visibility_range_end = VIS_RANGE * 0.4
		spin.add_child(smi)
	return {"node": spin, "pivot": pivot, "front": front}
