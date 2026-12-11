class_name SpecialModels
extends RefCounted
## Placeholder models for the vehicles that aren't cars: a rib boat, an
## electric train carriage and a twin-turboprop airliner. Same layout as
## VehicleModel: a root "Model" with a "Body" child stored in meta "body".

const VIS := 600.0


static func _m(c: Color, metal := 0.0, rough := 0.6, emit := 0.0) -> StandardMaterial3D:
	return VehicleModel._m(c, metal, rough, emit)


static func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := VehicleModel._box(parent, size, pos, mat)
	mi.visibility_range_end = VIS
	return mi


## Cylinder lying along the Z axis.
static func _tube(parent: Node3D, r_front: float, r_back: float, length: float, pos: Vector3, mat: Material, sides := 16) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r_front
	cm.bottom_radius = r_back
	cm.height = length
	cm.radial_segments = sides
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.x = -PI * 0.5
	mi.visibility_range_end = VIS
	parent.add_child(mi)
	return mi


static func build(type_id: String, def: Dictionary, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	root.set_meta("body", body)
	root.set_meta("wheels", [])
	match type_id:
		"boat":
			_boat(root, body, def, color)
		"train":
			_train(root, body, def, color)
		"plane":
			_plane(root, body, def, color)
	return root


static func _boat(root: Node3D, body: Node3D, def: Dictionary, color: Color) -> void:
	var s: Vector3 = def.size
	var hull := _m(color, 0.1, 0.35)
	var tube := _m(Color(0.2, 0.2, 0.22), 0.0, 0.7)
	var dark := _m(Color(0.08, 0.08, 0.09), 0.2, 0.5)
	var glass := _m(Color(0.6, 0.7, 0.8, 0.5), 0.2, 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	VehicleModel._taper(body, Vector2(s.x * 0.8, s.z * 0.9), Vector2(s.x, s.z), 0.7, -0.1, Vector3(0, 0.15, 0), hull)
	# Inflatable tubes down each side and round the bow.
	for side in [-1.0, 1.0]:
		_tube(body, 0.3, 0.3, s.z * 0.85, Vector3(side * s.x * 0.5, 0.45, 0.15), tube, 10)
	_tube(body, 0.05, 0.6, 1.2, Vector3(0, 0.45, -s.z * 0.5 + 0.1), tube, 10)
	_box(body, Vector3(s.x * 0.9, 0.08, s.z * 0.8), Vector3(0, 0.52, 0.2), _m(Color(0.35, 0.33, 0.3)))
	# Console, windscreen, seat and outboard.
	_box(body, Vector3(0.9, 0.9, 0.8), Vector3(0, 0.95, 0.2), hull)
	_box(body, Vector3(0.9, 0.45, 0.05), Vector3(0, 1.6, -0.15), glass).rotation.x = 0.35
	_box(body, Vector3(1.0, 0.45, 0.6), Vector3(0, 0.8, 1.3), dark)
	_box(body, Vector3(0.55, 1.1, 0.5), Vector3(0, 0.85, s.z * 0.5 - 0.1), dark)
	_box(body, Vector3(0.3, 0.06, 0.12), Vector3(0, 1.3, s.z * 0.5 - 0.1), _m(Color(0.9, 0.9, 0.9)))
	var nav := _m(Color(1, 1, 1), 0.0, 0.3, 2.0)
	_box(body, Vector3(0.08, 0.8, 0.08), Vector3(0, 1.5, 1.0), dark)
	_box(body, Vector3(0.12, 0.12, 0.12), Vector3(0, 1.95, 1.0), nav)
	# Wake foam (shown at speed).
	var wake := _box(root, Vector3(s.x * 1.6, 0.02, 6.0), Vector3(0, 0.05, s.z * 0.5 + 3.0), _m(Color(0.95, 0.97, 1.0, 0.6), 0.0, 0.3))
	(wake.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake.visible = false
	root.set_meta("wake", wake)


static func _train(root: Node3D, body: Node3D, def: Dictionary, color: Color) -> void:
	var s: Vector3 = def.size
	var w := s.x
	var l := s.z
	var paint := _m(color, 0.4, 0.35)
	var white := _m(Color(0.9, 0.9, 0.92), 0.3, 0.4)
	var yellow := _m(Color(0.98, 0.8, 0.05), 0.0, 0.5)
	var glass := _m(Color(0.08, 0.1, 0.13), 0.3, 0.1)
	var grey := _m(Color(0.25, 0.25, 0.27), 0.6, 0.5)
	var lit := _m(Color(1.0, 0.95, 0.8), 0.0, 0.4, 1.2)
	var y0 := 1.0
	_box(body, Vector3(w, 2.6, l), Vector3(0, y0 + 1.3, 0), paint)
	_box(body, Vector3(w + 0.02, 0.5, l), Vector3(0, y0 + 0.4, 0), white)
	_box(body, Vector3(w - 0.3, 0.3, l - 0.4), Vector3(0, y0 + 2.75, 0), grey)
	# Scot Trail livery: navy body with white saltire swooshes down each side
	# and the company name.
	for side in [-1.0, 1.0]:
		var sx: float = side * (w * 0.5 + 0.015)
		for d in [-1.0, 1.0]:
			var stripe := _box(body, Vector3(0.03, 0.22, l * 0.42), Vector3(sx, y0 + 1.0, d * l * 0.14), white)
			stripe.rotation.x = d * 0.09
		var name_l := Label3D.new()
		name_l.text = "Scot Trail"
		name_l.font_size = 96
		name_l.pixel_size = 0.006
		name_l.modulate = Color(1, 1, 1)
		name_l.outline_size = 0
		name_l.position = Vector3(side * (w * 0.5 + 0.04), y0 + 0.55, l * 0.18)
		name_l.rotation.y = side * PI * 0.5
		body.add_child(name_l)
	# Window band and doors.
	_box(body, Vector3(w + 0.04, 0.85, l - 2.5), Vector3(0, y0 + 1.75, 0), glass)
	for dz in [-l * 0.3, l * 0.3]:
		for side in [-1.0, 1.0]:
			_box(body, Vector3(0.06, 2.0, 1.4), Vector3(side * (w * 0.5 + 0.02), y0 + 1.15, dz), white)
			_box(body, Vector3(0.07, 0.9, 0.5), Vector3(side * (w * 0.5 + 0.03), y0 + 1.6, dz), glass)
	# Both cab ends: yellow warning panel, windscreen, lights.
	for e in [-1.0, 1.0]:
		var ez: float = e * (l * 0.5 + 0.02)
		_box(body, Vector3(w - 0.1, 1.2, 0.06), Vector3(0, y0 + 0.9, ez), yellow)
		_box(body, Vector3(w - 0.4, 0.9, 0.07), Vector3(0, y0 + 2.0, ez), glass)
		for side in [-0.9, 0.9]:
			_box(body, Vector3(0.25, 0.15, 0.08), Vector3(side, y0 + 0.6, ez), lit if e < 0 else _m(Color(0.9, 0.05, 0.05), 0.0, 0.3, 1.5))
		_box(body, Vector3(0.6, 0.15, 0.07), Vector3(0, y0 + 2.6, ez), lit)
	# Pantograph and bogies.
	_box(body, Vector3(0.12, 0.8, 0.12), Vector3(0, y0 + 3.2, -l * 0.2), grey).rotation.x = 0.6
	_box(body, Vector3(1.6, 0.06, 0.2), Vector3(0, y0 + 3.55, -l * 0.35), grey)
	for bz in [-l * 0.36, l * 0.36]:
		_box(root, Vector3(w * 0.8, 0.6, 2.6), Vector3(0, 0.6, bz), _m(Color(0.1, 0.1, 0.1), 0.5, 0.6))
	# Interior light so it glows at night.
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.95, 0.85)
	light.light_energy = 0.8
	light.omni_range = 8.0
	light.position = Vector3(0, y0 + 2.0, 0)
	body.add_child(light)


static func _plane(root: Node3D, body: Node3D, def: Dictionary, color: Color) -> void:
	var l: float = def.size.z
	var paint := _m(color, 0.4, 0.3)
	paint.clearcoat_enabled = true
	paint.clearcoat = 0.6
	var blue := _m(Color(0.0, 0.37, 0.72), 0.3, 0.35)
	var grey := _m(Color(0.55, 0.57, 0.6), 0.7, 0.35)
	var dark := _m(Color(0.07, 0.08, 0.1), 0.3, 0.2)
	var r := 1.35
	var cy := 2.4
	# Fuselage with a tapered nose and tail cone.
	_tube(body, r, r, l * 0.62, Vector3(0, cy, -0.5), paint)
	_tube(body, 0.35, r, l * 0.16, Vector3(0, cy - 0.1, -l * 0.5 + l * 0.08 - 0.1), paint)
	_tube(body, r, 0.35, l * 0.24, Vector3(0, cy + 0.25, l * 0.31 + l * 0.12 - 0.5), paint)
	# Saltire-blue cheatline and belly.
	for side in [-1.0, 1.0]:
		_box(body, Vector3(0.04, 0.35, l * 0.6), Vector3(side * (r + 0.01), cy - 0.2, -0.5), blue)
		_box(body, Vector3(0.04, 0.22, l * 0.55), Vector3(side * (r + 0.015), cy + 0.45, -0.5), dark)  # windows
	_box(body, Vector3(1.6, 0.4, 0.5), Vector3(0, cy + 0.55, -l * 0.5 + 2.4), dark).rotation.x = 0.4  # cockpit
	# High wings (turboprop style) with engines and props.
	var span := 27.0
	_box(body, Vector3(span, 0.35, 2.8), Vector3(0, cy + 1.25, -1.5), paint)
	_box(body, Vector3(span, 0.06, 0.5), Vector3(0, cy + 1.25, -0.3), blue)
	var props: Array = []
	for side in [-1.0, 1.0]:
		var ex: float = side * 4.6
		_tube(body, 0.6, 0.55, 4.0, Vector3(ex, cy + 0.85, -2.5), grey, 12)
		_tube(body, 0.12, 0.6, 0.8, Vector3(ex, cy + 0.85, -4.9), dark, 12)
		var prop := Node3D.new()
		prop.position = Vector3(ex, cy + 0.85, -5.35)
		body.add_child(prop)
		for k in 6:
			var blade := _box(prop, Vector3(0.22, 1.9, 0.05), Vector3(0, 0.95, 0), dark)
			var pivot := Node3D.new()
			pivot.rotation.z = k * TAU / 6.0
			prop.add_child(pivot)
			blade.reparent(pivot, false)
		props.append(prop)
		# Wing tip light.
		_box(body, Vector3(0.2, 0.2, 0.3), Vector3(side * span * 0.5, cy + 1.25, -1.5), _m(Color(0.1, 1, 0.2) if side > 0 else Color(1, 0.1, 0.1), 0.0, 0.3, 3.0))
	root.set_meta("props", props)
	# Tail fin with a saltire, and tailplane.
	var fin := _box(body, Vector3(0.3, 4.2, 3.6), Vector3(0, cy + 2.9, l * 0.5 - 2.6), paint)
	fin.rotation.x = -0.35
	for side in [-1.0, 1.0]:
		var flag := _box(body, Vector3(0.05, 2.6, 2.6), Vector3(side * 0.18, cy + 3.0, l * 0.5 - 2.4), blue)
		flag.rotation.x = -0.35
		for d in [-1.0, 1.0]:
			var bar := _box(body, Vector3(0.06, 0.32, 3.4), Vector3(side * 0.2, cy + 3.0, l * 0.5 - 2.4), _m(Color(1, 1, 1)))
			bar.rotation = Vector3(-0.35 + d * 0.78, 0, 0)
	_box(body, Vector3(9.0, 0.25, 2.0), Vector3(0, cy + 4.8, l * 0.5 - 1.4), paint)
	# Landing gear.
	var gear := Node3D.new()
	body.add_child(gear)
	for p in [Vector3(0, 0, -l * 0.5 + 3.0), Vector3(-2.2, 0, 0.5), Vector3(2.2, 0, 0.5)]:
		var pp: Vector3 = p
		_box(gear, Vector3(0.18, cy - 0.6, 0.18), Vector3(pp.x, (cy - 0.6) * 0.5 + 0.5, pp.z), grey)
		var wheel := _tube(gear, 0.5, 0.5, 0.35, Vector3(pp.x, 0.5, pp.z), dark, 12)
		wheel.rotation = Vector3(0, 0, PI * 0.5)
	root.set_meta("gear", gear)
	# Beacon.
	_box(body, Vector3(0.2, 0.15, 0.2), Vector3(0, cy + r + 0.05, 0), _m(Color(1, 0.1, 0.05), 0.0, 0.3, 4.0))
