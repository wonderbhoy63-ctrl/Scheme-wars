class_name Landmarks
extends RefCounted
## Hand-built landmarks placed at their real positions on the map:
## the Titan crane at Clydebank, the Finnieston crane, and the Duke of
## Wellington outside the Gallery of Modern Art, cone and all.
## (The buildings themselves - Kelvingrove, the Armadillo, the Hydro, the
## City Chambers - come from the real map data.)

static var duke_cone: Node3D = null
static var chip_boat_pos := Vector3.ZERO
## Materials that light up after dark (the streamer sets their glow each frame).
static var night_mats: Array = []
## Map buildings replaced by a proper model here: [centre x, centre z, radius].
const CLEAR_ZONES := [[760.9, 703.8, 8.0], [922.7, 648.5, 8.0]]


static func build(city: CityStreamer) -> void:
	var root := Node3D.new()
	root.name = "Landmarks"
	city.add_child(root)
	# Titan: grey hammerhead crane, jib running along the fitting-out basin.
	_crane(root, city.landmark("titan_crane"), 46.0, deg_to_rad(28.0), Color(0.52, 0.55, 0.58), "TITAN")
	# Finnieston: the black one on the quay by the SEC.
	_crane(root, city.landmark("finnieston_crane"), 44.0, deg_to_rad(-12.0), Color(0.1, 0.11, 0.11), "")
	_duke(root, city.landmark("duke_statue"))
	_george_square(root, city.landmark("george_square"))
	# McMoanagle's: a fictional fish-and-chip boat moored on the Forth and
	# Clyde Canal by the Clydebank shopping centre. Canal runs about 20 deg
	# north of east here.
	_runway_markings(root, city.index.get("runways", []))
	_armadillo(root, Vector3(760.9, 0, 703.8), deg_to_rad(21.1))
	_hydro(root, Vector3(922.7, 0, 648.5))
	_clyde_arc(root, Vector3(1148, 0, 906), Vector3(1000, 0, 1041))
	_uni_tower(root, Vector3(709, 0, -553))
	chip_boat_pos = city.geo(-4.4015, 55.90258)
	_chip_boat(root, chip_boat_pos, deg_to_rad(20.0))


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
	if a.distance_to(b) < 0.02:
		return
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
	# The cone. Of course. (Mission "Keep the Heid" knocks it off and puts it back.)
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


## George Square: the tall column in the middle with the writer on top,
## statues on plinths round about, rows of benches, red tarmac, flagpoles
## with Saltires. Nae real person is named; they're just "a statue".
static func _george_square(root: Node3D, p: Vector3) -> void:
	var s := Node3D.new()
	s.position = p
	root.add_child(s)
	var stone := _mat(Color(0.62, 0.6, 0.56))
	var dark := _mat(Color(0.5, 0.48, 0.45))
	var bronze := _mat(Color(0.16, 0.2, 0.18), 0.6, 0.45)
	var red := _mat(Color(0.5, 0.2, 0.17), 0.0, 0.9)
	_box(s, Vector3(0, 0.03, 0), Vector3(70, 0.06, 46), red)
	# Central column.
	_box(s, Vector3(0, 1.5, 0), Vector3(5.0, 3.0, 5.0), dark)
	_box(s, Vector3(0, 3.3, 0), Vector3(4.0, 0.6, 4.0), stone)
	var col := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 1.15
	cm.height = 19.0
	cm.radial_segments = 16
	col.mesh = cm
	col.material_override = stone
	col.position = Vector3(0, 13.1, 0)
	s.add_child(col)
	_box(s, Vector3(0, 22.9, 0), Vector3(2.6, 0.6, 2.6), stone)
	_statue_figure(s, Vector3(0, 23.2, 0), bronze, 1.5)
	_static_box(s, Vector3(0, 1.5, 0), Vector3(5.0, 3.0, 5.0))
	# Statues round the square.
	for sp in [Vector3(-26, 0, -15), Vector3(26, 0, -15), Vector3(-26, 0, 15), Vector3(26, 0, 15), Vector3(-12, 0, -18), Vector3(12, 0, 18)]:
		_box(s, sp + Vector3(0, 1.4, 0), Vector3(2.2, 2.8, 2.2), dark)
		_box(s, sp + Vector3(0, 2.9, 0), Vector3(2.5, 0.2, 2.5), stone)
		_statue_figure(s, sp + Vector3(0, 3.0, 0), bronze, 1.0)
		_static_box(s, sp + Vector3(0, 1.4, 0), Vector3(2.2, 2.8, 2.2))
	# Benches in rows facing the column.
	var wood := _mat(Color(0.32, 0.22, 0.14))
	var iron := _mat(Color(0.08, 0.08, 0.09), 0.5, 0.5)
	for bx in [-18.0, -9.0, 9.0, 18.0]:
		for bz in [-9.0, 9.0]:
			var b := Node3D.new()
			b.position = Vector3(bx, 0, bz)
			b.rotation.y = 0.0 if bz < 0 else PI
			s.add_child(b)
			_box(b, Vector3(0, 0.45, 0), Vector3(1.8, 0.06, 0.45), wood)
			_box(b, Vector3(0, 0.75, 0.22), Vector3(1.8, 0.4, 0.05), wood)
			for lx in [-0.8, 0.8]:
				_box(b, Vector3(lx, 0.22, 0), Vector3(0.06, 0.45, 0.45), iron)
	# Flagpoles with Saltires along the City Chambers side.
	var white := _mat(Color(0.95, 0.95, 0.95))
	var blue := _mat(Color(0.0, 0.37, 0.72))
	for fx in [-20.0, -7.0, 7.0, 20.0]:
		var pole := Vector3(fx, 0, -22.5)
		_box(s, pole + Vector3(0, 5.0, 0), Vector3(0.12, 10.0, 0.12), white)
		var flag := Node3D.new()
		flag.position = pole + Vector3(0.9, 9.2, 0)
		s.add_child(flag)
		_box(flag, Vector3.ZERO, Vector3(1.8, 1.1, 0.03), blue)
		_box(flag, Vector3.ZERO, Vector3(2.05, 0.16, 0.04), white, 0.0, 0.55)
		_box(flag, Vector3.ZERO, Vector3(2.05, 0.16, 0.04), white, 0.0, -0.55)
	# Planters with wee trees at the corners.
	var green := _mat(Color(0.18, 0.33, 0.14))
	for c in [Vector3(-32, 0, -20), Vector3(32, 0, -20), Vector3(-32, 0, 20), Vector3(32, 0, 20)]:
		_box(s, c + Vector3(0, 0.4, 0), Vector3(2.4, 0.8, 2.4), stone)
		var crown := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.4
		sm.height = 2.6
		crown.mesh = sm
		crown.material_override = green
		crown.position = c + Vector3(0, 2.4, 0)
		s.add_child(crown)


## A rough standing bronze figure (scale 1 = life size-ish on a plinth).
static func _statue_figure(parent: Node3D, base: Vector3, mat: Material, k: float) -> void:
	_box(parent, base + Vector3(0, 0.55, 0) * k, Vector3(0.55, 1.1, 0.4) * k, mat)     # legs and coat
	_box(parent, base + Vector3(0, 1.45, 0) * k, Vector3(0.7, 0.8, 0.45) * k, mat)     # chest
	_box(parent, base + Vector3(0.45, 1.35, 0.1) * k, Vector3(0.18, 0.8, 0.18) * k, mat, 0.0, 0.25)
	_box(parent, base + Vector3(-0.45, 1.35, 0) * k, Vector3(0.18, 0.8, 0.18) * k, mat, 0.0, -0.15)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.2 * k
	sp.height = 0.42 * k
	head.mesh = sp
	head.material_override = mat
	head.position = base + Vector3(0, 2.05, 0) * k
	parent.add_child(head)


static func _static_box(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.position = center
	body.add_child(cs)
	parent.add_child(body)


## A wee canal boat turned chippy: white hull, red stripe, deck cabin with
## steamed-up glowing portholes, a fryer chimney, fairy lights and a sign.
static func _chip_boat(root: Node3D, p: Vector3, yaw: float) -> void:
	var b := Node3D.new()
	b.name = "ChipBoat"
	b.position = Vector3(p.x, -2.0, p.z)
	b.rotation.y = yaw
	root.add_child(b)
	var white := _mat(Color(0.92, 0.92, 0.88), 0.0, 0.5)
	var red := _mat(Color(0.7, 0.08, 0.07), 0.0, 0.5)
	var navy := _mat(Color(0.08, 0.12, 0.25), 0.0, 0.6)
	var wood := _mat(Color(0.42, 0.28, 0.16), 0.0, 0.9)
	var glow := _mat(Color(1.0, 0.78, 0.45), 0.0, 0.4, 2.2)
	var chrome := _mat(Color(0.75, 0.76, 0.78), 0.9, 0.25)
	var L := 22.0
	var W := 4.6
	# Hull (long axis = local X) with tapered bow.
	_box(b, Vector3(0, 0.4, 0), Vector3(L, 1.8, W), navy)
	_box(b, Vector3(0, 1.45, 0), Vector3(L, 0.3, W + 0.05), red)
	for i in 4:
		var t := float(i + 1) / 4.0
		_box(b, Vector3(L * 0.5 + t * 1.6 - 0.4, 0.5 + t * 0.35, 0), Vector3(1.6, 1.8 - t * 0.6, W * (1.0 - t * 0.22)), navy)
	_box(b, Vector3(0, 1.62, 0), Vector3(L + 0.2, 0.08, W + 0.2), wood)
	# Cabin: the chip shop.
	_box(b, Vector3(-1.0, 3.0, 0), Vector3(15.0, 2.7, W - 0.6), white)
	_box(b, Vector3(-1.0, 4.45, 0), Vector3(15.6, 0.25, W - 0.2), red)
	for i in 7:
		for sgn in [-1.0, 1.0]:
			var port := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.38
			cm.bottom_radius = 0.38
			cm.height = 0.1
			port.mesh = cm
			port.material_override = glow
			port.position = Vector3(-7.4 + i * 2.1, 3.2, sgn * (W - 0.6) * 0.5)
			port.rotation.x = PI * 0.5
			b.add_child(port)
	# Serving hatch on the towpath side, with a counter.
	_box(b, Vector3(1.5, 3.0, -(W - 0.6) * 0.5 - 0.02), Vector3(3.2, 1.3, 0.06), glow)
	_box(b, Vector3(1.5, 2.3, -(W - 0.6) * 0.5 - 0.3), Vector3(3.4, 0.1, 0.6), chrome)
	# Fryer chimney and a wheelhouse at the stern.
	_box(b, Vector3(3.5, 5.2, 0.8), Vector3(0.5, 1.4, 0.5), chrome)
	_box(b, Vector3(-9.5, 2.6, 0), Vector3(2.4, 2.0, W - 1.2), white)
	# Fairy lights along the cabin roof.
	for i in 16:
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.07
		sm.height = 0.14
		bulb.mesh = sm
		bulb.material_override = _mat([Color(1, 0.3, 0.3), Color(0.3, 1, 0.4), Color(1, 0.9, 0.3), Color(0.4, 0.6, 1)][i % 4], 0.0, 0.5, 4.0)
		bulb.position = Vector3(-8.2 + i * 1.08, 4.65 + 0.12 * sin(i * 1.3), -(W - 0.2) * 0.5)
		b.add_child(bulb)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.75, 0.45)
	lamp.light_energy = 2.0
	lamp.omni_range = 9.0
	lamp.position = Vector3(1.5, 3.2, -W)
	b.add_child(lamp)
	# Sign boards on both sides of the cabin roof.
	for sgn in [-1.0, 1.0]:
		var board := _box(b, Vector3(-1.0, 5.15, sgn * 0.2), Vector3(9.0, 1.1, 0.12), red)
		var l3 := Label3D.new()
		l3.text = "McMOANAGLE'S\nFish & Chip Boat"
		l3.font_size = 120
		l3.pixel_size = 0.006
		l3.outline_size = 10
		l3.modulate = Color(1, 0.95, 0.8)
		l3.position = Vector3(0, 0, sgn * 0.07)
		l3.rotation.y = 0.0 if sgn > 0.0 else PI
		board.add_child(l3)
	# Mooring gangplank to the towpath.
	_box(b, Vector3(1.5, 1.7, -W * 0.5 - 1.2), Vector3(1.2, 0.08, 2.4), wood)
	# Solid so you can't walk through it.
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(L + 2.0, 6.0, W)
	cs.shape = bs
	cs.position = Vector3(0.5, 2.5, 0)
	body.add_child(cs)
	b.add_child(body)


## White centre-line dashes, threshold piano keys and edge lines on each runway.
static func _runway_markings(root: Node3D, runways: Array) -> void:
	var white := _mat(Color(0.92, 0.92, 0.9), 0.0, 0.6)
	for r in runways:
		var a := Vector3(float(r[0]), 0.04, float(r[1]))
		var b := Vector3(float(r[2]), 0.04, float(r[3]))
		var dir := (b - a).normalized()
		var length := a.distance_to(b)
		var yaw := atan2(dir.x, dir.z)
		var side := dir.cross(Vector3.UP)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 0.02, 1)
		mm.mesh = bm
		var xf: Array = []
		var d := 60.0
		while d < length - 60.0:
			xf.append(Transform3D((Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.9, 1, 30))), a + dir * d))
			d += 50.0
		for e in [0.0, 1.0]:
			var end: Vector3 = a + dir * (8.0 if e == 0.0 else length - 8.0)
			for k in range(-6, 7):
				if k == 0:
					continue
				xf.append(Transform3D((Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(1.8, 1, 30))), end + dir * (15.0 if e == 0.0 else -15.0) + side * (k * 3.0)))
		for sgn in [-1.0, 1.0]:
			xf.append(Transform3D((Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(0.9, 1, length))), (a + b) * 0.5 + side * sgn * 21.5))
		mm.instance_count = xf.size()
		for i in xf.size():
			mm.set_instance_transform(i, xf[i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = white
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)


## Scale a sphere into a shell: half of it sits below the ground.
static func _shell(parent: Node3D, centre: Vector3, size: Vector3, mat: Material, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 32
	sm.rings = 12
	mi.mesh = sm
	mi.material_override = mat
	mi.position = centre
	mi.rotation.y = yaw
	mi.scale = size
	parent.add_child(mi)


## The SEC Armadillo: overlapping silver shells, rising to the tallest one
## at the river end, which is glazed.
static func _armadillo(root: Node3D, c: Vector3, ang: float) -> void:
	var b := Node3D.new()
	b.name = "Armadillo"
	root.add_child(b)
	var skin := _mat(Color(0.72, 0.74, 0.76), 0.85, 0.32)
	var dark := _mat(Color(0.18, 0.2, 0.22), 0.3, 0.4)
	var glass := _mat(Color(0.12, 0.16, 0.2), 0.6, 0.08)
	var dir := Vector3(cos(ang), 0, sin(ang))     # long axis
	var yaw := -ang
	var n := 8
	for i in n:
		var t := float(i) / float(n - 1)
		var along := lerpf(-48.0, 42.0, t)
		var h := lerpf(18.0, 36.0, pow(t, 1.3))
		var w := lerpf(46.0, 66.0, sqrt(t))
		var l := 22.0 + t * 6.0
		# Each shell sits a wee bit behind the next one; the dark band reads as the gap.
		_shell(b, c + dir * along, Vector3(l, h * 2.0, w), skin, yaw)
		_shell(b, c + dir * (along + l * 0.36), Vector3(2.0, h * 1.94, w * 0.97), dark, yaw)
	# Glass front under the last shell, facing the river.
	_shell(b, c + dir * 53.0, Vector3(16.0, 52.0, 52.0), glass, yaw)
	var col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(112, 30, 62)
	cs.shape = bs
	col.add_child(cs)
	col.position = c + Vector3(0, 15, 0)
	col.rotation.y = yaw
	b.add_child(col)


## The OVO-style Hydro arena: a big round drum of pale fins that glows in
## shifting colours after dark.
static func _hydro(root: Node3D, c: Vector3) -> void:
	var b := Node3D.new()
	b.name = "Hydro"
	root.add_child(b)
	var r := 58.0
	var h := 30.0
	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r - 1.5
	cm.bottom_radius = r - 1.5
	cm.height = h
	cm.radial_segments = 48
	cm.rings = 1
	core.mesh = cm
	var core_mat := _mat(Color(0.3, 0.32, 0.36), 0.2, 0.5)
	core.material_override = core_mat
	core.position = c + Vector3(0, h * 0.5, 0)
	b.add_child(core)
	# Roof: a shallow dome.
	var roof := MeshInstance3D.new()
	var rm := SphereMesh.new()
	rm.radius = 0.5
	rm.height = 1.0
	rm.radial_segments = 48
	rm.rings = 12
	roof.mesh = rm
	roof.material_override = _mat(Color(0.62, 0.63, 0.64), 0.6, 0.4)
	roof.scale = Vector3(r * 2.0 - 2.0, 10.0, r * 2.0 - 2.0)
	roof.position = c + Vector3(0, h, 0)
	b.add_child(roof)
	# The fins: vertical translucent panels round the drum, in a few colour groups.
	var hues := [Color(0.95, 0.25, 0.55), Color(0.3, 0.5, 1.0), Color(0.55, 0.25, 0.95), Color(0.2, 0.85, 0.75)]
	var fin_mats: Array = []
	for hcol in hues:
		var m := _mat(Color(0.86, 0.87, 0.88), 0.1, 0.35)
		m.emission_enabled = true
		m.emission = hcol
		m.emission_energy_multiplier = 0.0
		fin_mats.append(m)
		night_mats.append([m, 2.2])
	var fins := 72
	for i in fins:
		var a := TAU * float(i) / float(fins)
		var p := c + Vector3(cos(a), 0, sin(a)) * r
		var group := int(float(i) / float(fins) * 8.0) % 4
		_box(b, p + Vector3(0, h * 0.5 + 1.0, 0), Vector3(0.6, h + 2.0, 4.4), fin_mats[group], -a)
	# Entrance canopy on the river side.
	_box(b, c + Vector3(0, 4.0, r + 4.0), Vector3(30, 0.6, 8), _mat(Color(0.2, 0.2, 0.22), 0.5, 0.4))
	var col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r + 0.5
	cyl.height = h + 2.0
	cs.shape = cyl
	col.add_child(cs)
	col.position = c + Vector3(0, h * 0.5, 0)
	b.add_child(col)


## The Clyde Arc ("Squinty Bridge"): a white steel arch springing from the
## banks, skewed across the deck, with hangers down to the road.
static func _clyde_arc(root: Node3D, a: Vector3, z: Vector3) -> void:
	var b := Node3D.new()
	b.name = "ClydeArc"
	root.add_child(b)
	var white := _mat(Color(0.9, 0.9, 0.88), 0.3, 0.35)
	var mid := (a + z) * 0.5
	var span := a.distance_to(z) * 0.9
	var along := (z - a).normalized()
	# The arch is turned about 20 degrees off the line of the deck: that's the squint.
	var dir := along.rotated(Vector3.UP, deg_to_rad(20.0))
	var side := Vector3(-along.z, 0, along.x)
	var rise := 32.0
	var pts: Array = []
	var segs := 24
	for i in segs + 1:
		var t := float(i) / float(segs) * 2.0 - 1.0
		pts.append(mid + dir * (t * span * 0.5) + Vector3(0, rise * (1.0 - t * t) + 0.5, 0))
	for i in segs:
		_beam(b, pts[i], pts[i + 1], 1.6, white)
	# Hangers from the arch down to the centre of the deck.
	for i in range(2, segs - 1, 2):
		var top: Vector3 = pts[i]
		var off := (top - mid)
		var foot := mid + along * off.dot(along) + Vector3(0, 0.4, 0)
		var lateral := side * off.dot(side) * 0.15
		_beam(b, top, foot + lateral, 0.18, white)


## University of Glasgow: the Gilbert Scott tower with its open spire.
static func _uni_tower(root: Node3D, p: Vector3) -> void:
	var b := Node3D.new()
	b.name = "UniTower"
	root.add_child(b)
	var stone := _mat(Color(0.6, 0.58, 0.53), 0.0, 0.9)
	var dark := _mat(Color(0.12, 0.12, 0.13), 0.0, 0.9)
	_box(b, p + Vector3(0, 24, 0), Vector3(11, 48, 11), stone)
	# Belfry: tall dark openings on each face.
	for k in 4:
		var ang := k * PI * 0.5
		var n := Vector3(sin(ang), 0, cos(ang))
		for j in 2:
			var off := Vector3(cos(ang), 0, -sin(ang)) * (j * 4.0 - 2.0)
			_box(b, p + n * 5.55 + off + Vector3(0, 41, 0), Vector3(1.4, 7.0, 0.2), dark, ang)
	# Corner pinnacles and the openwork spire.
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var cp := p + Vector3(sx * 5.2, 0, sz * 5.2)
			_box(b, cp + Vector3(0, 51, 0), Vector3(1.2, 6, 1.2), stone)
			var pin := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.0
			pm.bottom_radius = 0.8
			pm.height = 4.0
			pm.radial_segments = 4
			pin.mesh = pm
			pin.material_override = stone
			pin.position = cp + Vector3(0, 56, 0)
			pin.rotation.y = PI * 0.25
			b.add_child(pin)
	_box(b, p + Vector3(0, 49, 0), Vector3(12, 1.2, 12), stone)
	var spire := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.15
	sm.bottom_radius = 4.8
	sm.height = 34.0
	sm.radial_segments = 8
	spire.mesh = sm
	spire.material_override = stone
	spire.position = p + Vector3(0, 49.5 + 17.0, 0)
	b.add_child(spire)
	_static_box(b, p + Vector3(0, 24, 0), Vector3(11, 48, 11))
