class_name VehicleModel
extends RefCounted
## Builds a low-poly vehicle model from boxes and cylinders (placeholder art).
## Replace with real models later: keep the same node layout (a "body" node that
## leans, and wheel pivots stored in the "wheels" meta) and Vehicle keeps working.

const VIS_RANGE := 260.0


static func _m(color: Color, metallic := 0.0, rough := 0.8, emission := 0.0) -> StandardMaterial3D:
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
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = pos
	mi.visibility_range_end = VIS_RANGE
	parent.add_child(mi)
	return mi


static func build(_vehicle: Node, type_id: String, def: Dictionary, color: Color) -> Node3D:
	Game.step("building a %s" % type_id)
	if def.get("kind", "road") != "road":
		return SpecialModels.build(type_id, def, color)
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
	var glass := _m(Color(0.07, 0.09, 0.11), 0.2, 0.08)
	var trim := _m(Color(0.08, 0.08, 0.08), 0.0, 0.7)
	var head := _m(Color(1.0, 0.97, 0.85), 0.0, 0.3, 2.0)
	var tail := _m(Color(0.9, 0.05, 0.05), 0.0, 0.3, 0.6)
	var clearance := wr * 0.55
	var wheels: Array = []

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
			_box(body, Vector3(w, total, l), Vector3(0, clearance + total * 0.5, 0), paint)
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
			_box(body, Vector3(w, lower2, l * 0.78), Vector3(0, clearance + lower2 * 0.5, l * 0.11), paint)
			_box(body, Vector3(w, lower2 * 0.55, l * 0.22), Vector3(0, clearance + lower2 * 0.275, -l * 0.39), paint)
			_box(body, Vector3(w * 0.96, lower2 * 0.42, l * 0.2), Vector3(0, clearance + lower2 * 0.72, -l * 0.36), glass)
			_box(body, Vector3(w + 0.02, 0.5, l * 0.5), Vector3(0, clearance + lower2 * 0.55, l * 0.15), _m(Color(0.85, 0.4, 0.1)))
			_lights(body, w, clearance + 0.45, l, head, tail)
			wheels.append_array(_four_wheels(root, w, l, wr))
		_:
			# Cars: shaped lower body, raked glass cabin, roof, detailing.
			var lower_h := h * 0.42
			var cab_frac: float = def.cabin
			var cab_h := h - lower_h - clearance
			_taper(body, Vector2(w, l), Vector2(w * 0.96, l * 0.97), lower_h, 0.0, Vector3(0, clearance + lower_h * 0.5, 0), paint)
			var cab_z := l * 0.06 if type_id != "cab" else l * 0.02
			var cab_l := l * cab_frac
			var rake := 0.62 if type_id != "cab" else 0.85
			_taper(body, Vector2(w * 0.9, cab_l), Vector2(w * 0.78, cab_l * rake), cab_h * 0.86, cab_l * (1.0 - rake) * 0.15, Vector3(0, clearance + lower_h + cab_h * 0.43, cab_z), glass)
			_taper(body, Vector2(w * 0.8, cab_l * rake + 0.05), Vector2(w * 0.76, cab_l * rake * 0.95), 0.08, 0.0, Vector3(0, clearance + lower_h + cab_h * 0.88, cab_z + cab_l * (1.0 - rake) * 0.15), paint)
			# Pillars between the windows.
			for side in [-1.0, 1.0]:
				_box(body, Vector3(0.05, cab_h * 0.8, 0.12), Vector3(side * w * 0.42, clearance + lower_h + cab_h * 0.42, cab_z), paint)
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
	root.set_meta("body", body)
	root.set_meta("wheels", wheels)
	root.set_meta("brake_mat", tail)
	return root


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
	cyl.radial_segments = 10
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
	rim.radial_segments = 10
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
