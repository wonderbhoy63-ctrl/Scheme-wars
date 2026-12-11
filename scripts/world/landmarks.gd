class_name Landmarks
extends RefCounted
## Hand-built landmarks placed at their real positions on the map:
## the Titan crane at Clydebank, the Finnieston crane, and the Duke of
## Wellington outside the Gallery of Modern Art, cone and all.
## (The buildings themselves - Kelvingrove, the Armadillo, the Hydro, the
## City Chambers - come from the real map data.)

static var duke_cone: Node3D = null


static func build(city: CityStreamer) -> void:
	var root := Node3D.new()
	root.name = "Landmarks"
	city.add_child(root)
	# Titan: grey hammerhead crane, jib running along the fitting-out basin.
	_crane(root, city.landmark("titan_crane"), 46.0, deg_to_rad(28.0), Color(0.52, 0.55, 0.58), "TITAN")
	# Finnieston: the black one on the quay by the SEC.
	_crane(root, city.landmark("finnieston_crane"), 44.0, deg_to_rad(-12.0), Color(0.1, 0.11, 0.11), "")
	_duke(root, city.landmark("duke_statue"))


static func _mat(c: Color, metal := 0.0, rough := 0.8, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


static func _box(parent: Node3D, center: Vector3, size: Vector3, mat: Material, yaw := 0.0, roll := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	mi.rotation = Vector3(0, yaw, roll)
	parent.add_child(mi)
	return mi


static func _beam(parent: Node3D, a: Vector3, b: Vector3, thick: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, thick, a.distance_to(b))
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)


static func _crane(root: Node3D, p: Vector3, h: float, yaw: float, col: Color, label: String) -> void:
	var c := Node3D.new()
	c.position = p
	c.rotation.y = yaw
	root.add_child(c)
	var m := _mat(col, 0.5, 0.55)
	var w := 9.0
	# Lattice tower: four legs, ring braces every 5 m, diagonals.
	var legs := [Vector3(-w / 2, 0, -w / 2), Vector3(w / 2, 0, -w / 2), Vector3(w / 2, 0, w / 2), Vector3(-w / 2, 0, w / 2)]
	for l in legs:
		_box(c, l + Vector3(0, h / 2, 0), Vector3(1.3, h, 1.3), m)
	var y := 0.0
	while y < h:
		for k in 4:
			var a: Vector3 = legs[k] + Vector3(0, y, 0)
			var b: Vector3 = legs[(k + 1) % 4] + Vector3(0, y, 0)
			_beam(c, a, b, 0.7, m)
			_beam(c, a, legs[(k + 1) % 4] + Vector3(0, minf(y + 4.0, h), 0), 0.5, m)
			_beam(c, legs[(k + 1) % 4] + Vector3(0, y, 0), legs[k] + Vector3(0, minf(y + 4.0, h), 0), 0.5, m)
		y += 4.0
	# Solid core so the tower reads at a distance.
	_box(c, Vector3(0, h / 2, 0), Vector3(w * 0.55, h, w * 0.55), _mat(col.darkened(0.35), 0.4, 0.6))
	# Cantilever jib (truss) with the long arm over the water and the counterweight behind.
	var jy := h + 2.0
	var front := 52.0
	var back := -26.0
	for side in [-2.2, 2.2]:
		_box(c, Vector3((front + back) / 2, jy, side), Vector3(front - back, 0.6, 0.6), m)
		_box(c, Vector3((front + back) / 2, jy + 5.0, side), Vector3(front - back, 0.6, 0.6), m)
		var x := back
		while x < front:
			_beam(c, Vector3(x, jy, side), Vector3(x + 4.0, jy + 5.0, side), 0.3, m)
			_box(c, Vector3(x, jy + 2.5, side), Vector3(0.3, 5.0, 0.3), m)
			x += 4.0
	_box(c, Vector3((front + back) / 2, jy + 5.0, 0), Vector3(front - back, 0.4, 4.4), m)
	# Machinery house, counterweight, trolley and hook.
	_box(c, Vector3(-4, jy + 8.0, 0), Vector3(10, 5, 6), _mat(col.lightened(0.15), 0.3, 0.6))
	_box(c, Vector3(back + 4, jy - 1.5, 0), Vector3(8, 5, 5.5), _mat(Color(0.2, 0.2, 0.2), 0.2, 0.7))
	_box(c, Vector3(32, jy - 0.8, 0), Vector3(4, 1.6, 4.6), m)
	_box(c, Vector3(32, jy - 12.0, 0), Vector3(0.1, 22.0, 0.1), _mat(Color(0.05, 0.05, 0.05)))
	_box(c, Vector3(32, jy - 23.0, 0), Vector3(0.9, 1.2, 0.9), _mat(Color(0.8, 0.6, 0.05), 0.4, 0.5))
	# Aircraft warning lights at night.
	_box(c, Vector3(front, jy + 5.6, 0), Vector3(0.5, 0.5, 0.5), _mat(Color(1, 0.1, 0.05), 0, 0.5, 4.0))
	if label != "":
		var l3 := Label3D.new()
		l3.text = label
		l3.font_size = 600
		l3.pixel_size = 0.01
		l3.modulate = Color(0.95, 0.95, 0.95)
		l3.position = Vector3(10, jy + 2.5, 2.6)
		l3.double_sided = false
		c.add_child(l3)
	# Collision for the tower base.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w + 0.7, h, w + 0.7)
	cs.shape = bs
	cs.position.y = h / 2
	body.add_child(cs)
	c.add_child(body)


static func _duke(root: Node3D, p: Vector3) -> void:
	var s := Node3D.new()
	s.position = p
	s.rotation.y = deg_to_rad(90.0)    # facing down Queen Street
	root.add_child(s)
	var stone := _mat(Color(0.6, 0.58, 0.54))
	var bronze := _mat(Color(0.16, 0.2, 0.18), 0.6, 0.45)
	_box(s, Vector3(0, 1.6, 0), Vector3(3.2, 3.2, 5.6), stone)
	_box(s, Vector3(0, 3.3, 0), Vector3(3.5, 0.3, 5.9), stone)
	_box(s, Vector3(0, 4.6, 0), Vector3(1.3, 1.4, 3.3), bronze)          # horse body
	for lx in [-0.45, 0.45]:
		for lz in [-1.25, 1.25]:
			_box(s, Vector3(lx, 3.9, lz), Vector3(0.28, 1.3, 0.28), bronze)
	_box(s, Vector3(0, 5.6, -1.85), Vector3(0.55, 1.5, 0.7), bronze)     # neck
	_box(s, Vector3(0, 6.2, -2.35), Vector3(0.45, 0.55, 1.0), bronze)    # head
	_box(s, Vector3(0, 6.05, 0.2), Vector3(0.9, 1.5, 0.6), bronze)       # the Duke
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.3
	sp.height = 0.6
	head.mesh = sp
	head.material_override = bronze
	head.position = Vector3(0, 7.1, 0.2)
	s.add_child(head)
	# The cone. Of course. (Mission "The Duke's Hat" knocks it off and puts it back.)
	var cone_node := Node3D.new()
	cone_node.position = Vector3(0, 7.35, 0.2)
	s.add_child(cone_node)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.04
	cm.bottom_radius = 0.3
	cm.height = 0.75
	cone.mesh = cm
	cone.material_override = _mat(Color(1.0, 0.42, 0.05), 0, 0.6)
	cone.position.y = 0.37
	cone_node.add_child(cone)
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.18
	bm.bottom_radius = 0.21
	bm.height = 0.1
	band.mesh = bm
	band.material_override = _mat(Color(0.95, 0.95, 0.95))
	band.position.y = 0.35
	cone_node.add_child(band)
	duke_cone = cone_node
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(3.2, 3.4, 5.6)
	cs.shape = bs
	cs.position.y = 1.7
	body.add_child(cs)
	s.add_child(body)
