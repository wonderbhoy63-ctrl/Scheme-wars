class_name CharacterModel
extends Node3D
## Placeholder humanoid built from rounded primitives, animated in code (walk,
## run, idle, jump, punch, aim, cower, phone, fall). Swap for a rigged Mixamo
## character later: callers only use set_motion(), set_pose(), punch(),
## set_weapon(), set_scarf(), recolor() and apply_look().
##
## A "look" is a Dictionary; anything left out uses Mick's defaults:
##   skin, jacket, trousers, shoes, hair (Color)
##   hair_style: "short" | "long" | "bald" | "mohawk" | "bun"
##   hat: "" | "cap" | "beanie" | "hood" | "police" | "tammy"
##   beard: bool, female: bool, build: float (0.9 thin .. 1.15 big)
##   scarf: "" | "clovers" | "sevco"
##   vest: "" | "hivis" | "purple" | "police"
##   kilt: Color or null, glasses: bool
##   stripes: Color or null (tracksuit stripes down arms and legs)
##   coat: Color or null (long coat to the knees), long_scarf: bool (the
##   Fourth Gallifreyan), hat "fedora" / "tin" (ARP warden helmet)

var skin := Color(0.93, 0.76, 0.66)
var jacket := Color(0.12, 0.16, 0.22)
var trousers := Color(0.15, 0.15, 0.18)
var shoes := Color(0.9, 0.9, 0.9)
var hair := Color(0.28, 0.18, 0.1)
var beard := Color(0.3, 0.19, 0.11)
var look := {}

var _phase := 0.0
var _speed := 0.0
var _airborne := false
var _pose := ""          # "" | "aim" | "cower" | "phone" | "down" | "hands_up"
var _l_leg: Node3D
var _r_leg: Node3D
var _l_arm: Node3D
var _r_arm: Node3D
var _torso: Node3D
var _head: Node3D
var _mats := {}
var _scarf: Node3D
var _l_shin: Node3D
var _r_shin: Node3D
var _l_fore: Node3D
var _r_fore: Node3D
var _hand_r: Node3D
var _weapon_node: Node3D = null
var _weapon_id := ""
var _punch_t := 0.0
var _swing_t := 0.0
var _recoil := 0.0
var _built := false


func _ready() -> void:
	_build()


## Set the look before the model enters the tree (or call rebuild()).
func apply_look(l: Dictionary) -> void:
	look = l
	skin = l.get("skin", skin)
	jacket = l.get("jacket", jacket)
	trousers = l.get("trousers", trousers)
	shoes = l.get("shoes", shoes)
	hair = l.get("hair", hair)
	beard = l.get("beard_col", hair.darkened(0.1))
	if _built:
		for c in get_children():
			c.queue_free()
		_built = false
		_weapon_node = null
		call_deferred("_build")


func _mat(key: String, c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	_mats[key] = m
	return m


func _part(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mesh(parent, bm, pos, m)


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, m: Material, scale_ := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.position = pos
	mi.scale = scale_
	# Wee details (eyes, brows, ears, buttons) only matter up close: skipping
	# them further away saves phones hundreds of draw calls in a crowd.
	var big: float = (mesh.get_aabb().size * scale_).abs()[(mesh.get_aabb().size * scale_).abs().max_axis_index()]
	if big < 0.09:
		mi.visibility_range_end = 16.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif big < 0.22:
		mi.visibility_range_end = 45.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		mi.visibility_range_end = 140.0
	parent.add_child(mi)
	return mi


func _cap(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, scale_ := Vector3.ONE) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(height, radius * 2.0)
	c.radial_segments = 10
	c.rings = 3
	return _mesh(parent, c, pos, m, scale_)


func _sph(parent: Node3D, radius: float, pos: Vector3, m: Material, scale_ := Vector3.ONE) -> MeshInstance3D:
	var sp := SphereMesh.new()
	sp.radius = radius
	sp.height = radius * 2.0
	# Smoother for head-sized bits, cheap for the wee ones.
	sp.radial_segments = 18 if radius > 0.06 else 10
	sp.rings = 9 if radius > 0.06 else 5
	return _mesh(parent, sp, pos, m, scale_)


## Football scarf on or off (Mick: match days only, see Game.scarf_on()).
func set_scarf(on: bool) -> void:
	if _scarf:
		_scarf.visible = on


## A brolly for the Glasgow weather (pedestrians in the rain).
var _brolly: Node3D = null
func set_umbrella(on: bool, col := Color(0.1, 0.1, 0.12)) -> void:
	if not on:
		if _brolly:
			_brolly.queue_free()
			_brolly = null
		return
	if _brolly:
		return
	_brolly = Node3D.new()
	_brolly.position = Vector3(0.16, 0.0, -0.05)
	var canopy := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.58
	cm.height = 0.26
	cm.radial_segments = 8
	cm.rings = 1
	cm.cap_bottom = false
	canopy.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	canopy.material_override = mat
	canopy.position.y = 2.08
	canopy.visibility_range_end = 70.0
	_brolly.add_child(canopy)
	var shaft := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.012
	sm.bottom_radius = 0.012
	sm.height = 0.95
	sm.radial_segments = 4
	shaft.mesh = sm
	shaft.material_override = _mat("brolly_shaft", Color(0.15, 0.15, 0.15))
	shaft.position.y = 1.55
	shaft.visibility_range_end = 40.0
	_brolly.add_child(shaft)
	add_child(_brolly)


func recolor(p_jacket: Color, p_trousers: Color) -> void:
	jacket = p_jacket
	trousers = p_trousers
	if _mats.has("jacket"):
		_mats.jacket.albedo_color = jacket
		_mats.trousers.albedo_color = trousers


func _build() -> void:
	if _built:
		return
	_built = true
	var female: bool = look.get("female", false)
	var build: float = look.get("build", 1.0)
	var m_skin := _mat("skin", skin)
	m_skin.roughness = 0.6
	m_skin.rim_enabled = true
	m_skin.rim = 0.35
	m_skin.rim_tint = 0.6
	var m_jacket := _mat("jacket", jacket)
	m_jacket.roughness = 0.7
	m_jacket.rim_enabled = true
	m_jacket.rim = 0.25
	m_jacket.rim_tint = 0.4
	var m_trousers := _mat("trousers", trousers)
	var m_shoes := _mat("shoes", shoes)
	var m_hair := _mat("hair", hair)
	var m_dark := _mat("dark", Color(0.06, 0.06, 0.07))
	var sw := (0.9 if female else 1.0) * build    # shoulder width factor
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.95, 0)
	add_child(_torso)
	# Torso: padded jacket, wider at the shoulders, zip and hem.
	_cap(_torso, 0.2, 0.62, Vector3(0, 0.33, 0), m_jacket, Vector3(1.08 * sw, 1.0, 0.62 * build))
	_sph(_torso, 0.14, Vector3(-0.155 * sw, 0.56, 0), m_jacket, Vector3(1.0, 0.62, 0.8) * build)
	_sph(_torso, 0.14, Vector3(0.155 * sw, 0.56, 0), m_jacket, Vector3(1.0, 0.62, 0.8) * build)
	if female:
		_sph(_torso, 0.09, Vector3(-0.075, 0.43, -0.09 * build), m_jacket, Vector3(1.0, 0.85, 0.8))
		_sph(_torso, 0.09, Vector3(0.075, 0.43, -0.09 * build), m_jacket, Vector3(1.0, 0.85, 0.8))
		_sph(_torso, 0.2, Vector3(0, 0.0, 0), m_trousers, Vector3(1.12, 0.55, 0.78) * build)
	# Collar and pockets.
	var collar := TorusMesh.new()
	collar.inner_radius = 0.06
	collar.outer_radius = 0.1
	collar.rings = 10
	collar.ring_segments = 6
	_mesh(_torso, collar, Vector3(0, 0.66, 0.0), m_jacket, Vector3(1.0, 0.7, 1.0))
	for px in [-0.11, 0.11]:
		_part(_torso, Vector3(0.1, 0.012, 0.02), Vector3(px, 0.18, -0.122 * build), m_dark)
	_part(_torso, Vector3(0.015, 0.5, 0.02), Vector3(0, 0.3, -0.142 * build), m_dark)
	_cap(_torso, 0.2, 0.2, Vector3(0, 0.05, 0), m_trousers, Vector3(1.08 * build, 0.5, 0.7 * build))
	_cap(_torso, 0.06, 0.12, Vector3(0, 0.7, 0), m_skin)
	# Vests over the jacket.
	var vest: String = look.get("vest", "")
	if vest != "":
		var vc: Color = {"hivis": Color(0.95, 0.88, 0.05), "purple": Color(0.45, 0.12, 0.62), "police": Color(0.85, 0.9, 0.1)}[vest]
		var m_vest := _mat("vest", vc)
		_cap(_torso, 0.205, 0.5, Vector3(0, 0.36, 0), m_vest, Vector3(1.17 * sw, 0.9, 0.7 * build))
		if vest == "hivis" or vest == "police":
			var m_band := _mat("band", Color(0.75, 0.75, 0.78))
			m_band.metallic = 0.6
			m_band.roughness = 0.2
			_cap(_torso, 0.207, 0.22, Vector3(0, 0.22, 0), m_band, Vector3(1.18 * sw, 0.25, 0.71 * build))
		if vest == "police":
			var tag := Label3D.new()
			tag.text = "POLIS"
			tag.font_size = 32
			tag.pixel_size = 0.004
			tag.modulate = Color(0.05, 0.05, 0.1)
			tag.position = Vector3(0, 0.5, 0.15 * build)
			tag.rotation.y = PI
			_torso.add_child(tag)
	# Kilt instead of trousers on the thighs.
	var kilt = look.get("kilt", null)
	if kilt != null:
		var m_kilt := _mat("kilt", kilt)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.2 * build
		cone.bottom_radius = 0.28 * build
		cone.height = 0.42
		cone.radial_segments = 12
		_mesh(self, cone, Vector3(0, 0.78, 0), m_kilt)
		_part(_torso, Vector3(0.1, 0.12, 0.05), Vector3(0, -0.12, -0.16 * build), _mat("sporran", Color(0.3, 0.2, 0.12)))
	# Long coat to the knees.
	if look.get("coat", null) != null:
		var m_coat := _mat("coat", look.coat)
		_cap(_torso, 0.215, 0.66, Vector3(0, 0.32, 0), m_coat, Vector3(1.18 * sw, 1.0, 0.72 * build))
		var skirt := CylinderMesh.new()
		skirt.top_radius = 0.22 * build
		skirt.bottom_radius = 0.3 * build
		skirt.height = 0.5
		skirt.radial_segments = 12
		_mesh(self, skirt, Vector3(0, 0.72, 0), m_coat)
	# A daft long stripy scarf that hangs to the knees.
	if look.get("long_scarf", false):
		var cols := [Color(0.55, 0.25, 0.15), Color(0.85, 0.65, 0.3), Color(0.35, 0.4, 0.2), Color(0.7, 0.55, 0.45), Color(0.45, 0.2, 0.3)]
		for k in 14:
			var mk := _mat("ls%d" % (k % 5), cols[k % 5])
			_part(_torso, Vector3(0.11, 0.08, 0.03), Vector3(0.1, 0.62 - k * 0.075, -0.17 * build), mk)
			_part(_torso, Vector3(0.11, 0.08, 0.03), Vector3(-0.12, 0.6 - k * 0.07, 0.15 * build), mk)
		for k in 5:
			var ring2 := TorusMesh.new()
			ring2.inner_radius = 0.06
			ring2.outer_radius = 0.12
			_mesh(_torso, ring2, Vector3(0, 0.6 + k * 0.025, 0), _mat("ls%d" % k, cols[k]), Vector3(1, 0.5, 1))
	# Team scarf.
	var team: String = look.get("scarf", "clovers")
	_scarf = Node3D.new()
	_torso.add_child(_scarf)
	var c1 := Color(0.05, 0.5, 0.22) if team != "sevco" else Color(0.08, 0.22, 0.65)
	var c2 := Color(0.92, 0.92, 0.9) if team != "sevco" else Color(0.75, 0.08, 0.1)
	var s1 := _mat("scarf_1", c1)
	var s2 := _mat("scarf_2", c2)
	for k in 4:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.055
		ring.outer_radius = 0.115
		ring.rings = 10
		ring.ring_segments = 6
		_mesh(_scarf, ring, Vector3(0, 0.62 + k * 0.03, 0), s1 if k % 2 == 0 else s2, Vector3(1.0, 0.5, 0.95))
	for k in 6:
		_part(_scarf, Vector3(0.1, 0.06, 0.03), Vector3(-0.08, 0.55 - k * 0.06, -0.15), s1 if k % 2 == 0 else s2)
	_scarf.visible = team != "" and look.has("scarf")
	# Head.
	_head = Node3D.new()
	_head.position = Vector3(0, 0.86, 0)
	_head.scale = Vector3.ONE * 0.98
	_torso.add_child(_head)
	var head := _head
	_sph(head, 0.125, Vector3.ZERO, m_skin, Vector3(0.9, 1.1, 1.0))
	_sph(head, 0.08, Vector3(0, -0.07, -0.03), m_skin, Vector3(1.05, 0.8, 1.0))   # jaw
	var style: String = look.get("hair_style", "short")
	match style:
		"short":
			_sph(head, 0.128, Vector3(0, 0.035, 0.012), m_hair, Vector3(0.95, 0.85, 1.0))
		"long":
			_sph(head, 0.13, Vector3(0, 0.03, 0.015), m_hair, Vector3(0.98, 0.92, 1.02))
			_cap(head, 0.1, 0.36, Vector3(0, -0.12, 0.06), m_hair, Vector3(1.15, 1.0, 0.6))
		"bun":
			_sph(head, 0.128, Vector3(0, 0.035, 0.012), m_hair, Vector3(0.95, 0.85, 1.0))
			_sph(head, 0.06, Vector3(0, 0.12, 0.08), m_hair)
		"pony":
			_sph(head, 0.13, Vector3(0, 0.03, 0.015), m_hair, Vector3(0.98, 0.9, 1.02))
			_cap(head, 0.045, 0.26, Vector3(0, -0.03, 0.15), m_hair).rotation.x = -0.35
		"fringe":
			_sph(head, 0.13, Vector3(0, 0.03, 0.015), m_hair, Vector3(0.98, 0.9, 1.02))
			_part(head, Vector3(0.2, 0.06, 0.03), Vector3(0, 0.07, -0.11), m_hair)
			_cap(head, 0.1, 0.3, Vector3(0, -0.1, 0.05), m_hair, Vector3(1.15, 1.0, 0.6))
		"mohawk":
			_part(head, Vector3(0.03, 0.09, 0.22), Vector3(0, 0.13, 0.01), m_hair)
		"bald":
			pass
	# Ears, cheekbones and a proper nose (bridge, tip and nostrils).
	var m_skin_dk := _mat("skin_dk", skin.darkened(0.12))
	for sx in [-1.0, 1.0]:
		_sph(head, 0.03, Vector3(0.113 * sx, -0.002, 0.005), m_skin, Vector3(0.45, 1.05, 0.75))
		_sph(head, 0.014, Vector3(0.118 * sx, -0.002, 0.0), m_skin_dk, Vector3(0.4, 0.8, 0.6))
		_sph(head, 0.04, Vector3(0.06 * sx, -0.02, -0.085), m_skin, Vector3(1.0, 0.8, 0.7))
	_sph(head, 0.016, Vector3(0, 0.005, -0.122), m_skin, Vector3(0.8, 1.9, 1.0))
	_sph(head, 0.02, Vector3(0, -0.022, -0.132), m_skin, Vector3(1.0, 0.9, 0.95))
	for nx in [-0.011, 0.011]:
		_sph(head, 0.008, Vector3(nx, -0.03, -0.13), m_skin_dk)
	if look.get("beard", true) and not female:
		var m_beard := _mat("beard", beard)
		_sph(head, 0.112, Vector3(0, -0.078, -0.022), m_beard, Vector3(0.95, 0.58, 0.95))
		_part(head, Vector3(0.09, 0.018, 0.03), Vector3(0, -0.038, -0.116), m_beard)
	var m_eye := _mat("eye", Color(0.08, 0.08, 0.08))
	var m_white := _mat("eyewhite", Color(0.92, 0.9, 0.86))
	var iris_col: Color = look.get("eyes", [Color(0.25, 0.4, 0.6), Color(0.3, 0.2, 0.1), Color(0.3, 0.45, 0.3)][int(absf(skin.r * 1000.0 + hair.g * 100.0)) % 3])
	var m_iris := _mat("iris", iris_col)
	for ex in [-0.042, 0.042]:
		# Eye socket shadow, white, iris, pupil, and a lid on top.
		_sph(head, 0.026, Vector3(ex, 0.02, -0.1), m_skin_dk, Vector3(1.25, 0.85, 0.6))
		_sph(head, 0.016, Vector3(ex, 0.02, -0.108), m_white, Vector3(1.3, 0.75, 0.65))
		_sph(head, 0.009, Vector3(ex, 0.02, -0.117), m_iris)
		_sph(head, 0.005, Vector3(ex, 0.02, -0.1225), m_eye)
		_sph(head, 0.021, Vector3(ex, 0.031, -0.106), m_skin, Vector3(1.25, 0.45, 0.7))
	var mouth := _part(head, Vector3(0.05, 0.009, 0.012), Vector3(0, -0.058, -0.118), _mat("mouth", skin.darkened(0.45)))
	mouth.visibility_range_end = 30.0
	# Brows: thick, angled, a wee bit grumpy.
	for bx in [-1.0, 1.0]:
		var br := _part(head, Vector3(0.05, 0.013, 0.022), Vector3(0.044 * bx, 0.052, -0.113), m_hair)
		br.rotation.z = -0.15 * bx
	if female:
		_part(head, Vector3(0.05, 0.012, 0.02), Vector3(0, -0.065, -0.115), _mat("lips", Color(0.65, 0.2, 0.25)))
	if look.get("glasses", false):
		var m_gl := _mat("glasses", Color(0.05, 0.05, 0.05))
		_part(head, Vector3(0.2, 0.012, 0.01), Vector3(0, 0.03, -0.128), m_gl)
	# Hats.
	match str(look.get("hat", "")):
		"cap":
			var m_cap := _mat("cap", look.get("hat_col", Color(0.1, 0.1, 0.1)))
			_sph(head, 0.132, Vector3(0, 0.05, 0.01), m_cap, Vector3(0.97, 0.75, 1.0))
			_part(head, Vector3(0.17, 0.015, 0.11), Vector3(0, 0.06, -0.15), m_cap)
		"beanie":
			_sph(head, 0.135, Vector3(0, 0.06, 0.01), _mat("cap", look.get("hat_col", Color(0.2, 0.2, 0.22))), Vector3(0.97, 0.9, 1.0))
		"hood":
			_sph(head, 0.155, Vector3(0, 0.03, 0.03), m_jacket, Vector3(1.0, 1.08, 1.05))
		"tammy":
			_sph(head, 0.15, Vector3(0, 0.1, 0.0), _mat("cap", Color(0.1, 0.25, 0.15)), Vector3(1.1, 0.4, 1.1))
			_sph(head, 0.03, Vector3(0, 0.17, 0), _mat("pom", Color(0.8, 0.1, 0.1)))
		"fedora":
			var m_f := _mat("cap", look.get("hat_col", Color(0.3, 0.18, 0.12)))
			var brim := CylinderMesh.new()
			brim.top_radius = 0.24
			brim.bottom_radius = 0.24
			brim.height = 0.015
			_mesh(head, brim, Vector3(0, 0.1, 0), m_f)
			var crown := CylinderMesh.new()
			crown.top_radius = 0.11
			crown.bottom_radius = 0.135
			crown.height = 0.13
			_mesh(head, crown, Vector3(0, 0.17, 0), m_f)
		"tin":
			var m_t := _mat("cap", Color(0.2, 0.22, 0.18))
			var dome := SphereMesh.new()
			dome.radius = 0.16
			dome.height = 0.16
			dome.is_hemisphere = true
			_mesh(head, dome, Vector3(0, 0.08, 0), m_t)
			var brim2 := CylinderMesh.new()
			brim2.top_radius = 0.21
			brim2.bottom_radius = 0.21
			brim2.height = 0.012
			_mesh(head, brim2, Vector3(0, 0.08, 0), m_t)
		"police":
			var m_p := _mat("cap", Color(0.04, 0.05, 0.1))
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.14
			cyl.bottom_radius = 0.12
			cyl.height = 0.08
			_mesh(head, cyl, Vector3(0, 0.12, 0), m_p)
			_part(head, Vector3(0.24, 0.035, 0.02), Vector3(0, 0.1, -0.12), _mat("check", Color(0.9, 0.9, 0.9)))
			_part(head, Vector3(0.16, 0.012, 0.09), Vector3(0, 0.085, -0.15), m_dark)
	# Arms.
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(0.25 * side * sw, 0.58, 0)
		_torso.add_child(arm)
		_cap(arm, 0.068 * build, 0.34, Vector3(0, -0.15, 0), m_jacket)
		var fore := Node3D.new()
		fore.position = Vector3(0, -0.31, 0)
		arm.add_child(fore)
		_cap(fore, 0.06 * build, 0.3, Vector3(0, -0.13, 0), m_jacket)
		if look.get("stripes", null) != null:
			var m_st := _mat("stripes", look.stripes)
			_part(arm, Vector3(0.012, 0.3, 0.022), Vector3(0.062 * side * build, -0.15, 0), m_st)
			_part(fore, Vector3(0.011, 0.27, 0.02), Vector3(0.055 * side * build, -0.13, 0), m_st)
		_sph(fore, 0.05, Vector3(0, -0.31, -0.01), m_skin, Vector3(0.8, 1.15, 0.6))
		if side < 0:
			_l_arm = arm
			_l_fore = fore
		else:
			_r_arm = arm
			_r_fore = fore
			_hand_r = Node3D.new()
			_hand_r.position = Vector3(0, -0.32, -0.02)
			fore.add_child(_hand_r)
	# Legs.
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * side * build, 0.95, 0)
		add_child(leg)
		var m_leg := m_trousers if kilt == null else m_skin
		_cap(leg, 0.085 * build, 0.48, Vector3(0, -0.22, 0), m_leg)
		var shin := Node3D.new()
		shin.position = Vector3(0, -0.45, 0)
		leg.add_child(shin)
		_cap(shin, 0.072 * build, 0.44, Vector3(0, -0.2, 0), m_trousers if kilt == null else _mat("sock", Color(0.85, 0.85, 0.8)))
		if look.get("stripes", null) != null and kilt == null:
			var m_st2 := _mat("stripes", look.stripes)
			_part(leg, Vector3(0.013, 0.44, 0.024), Vector3(0.079 * side * build, -0.22, 0), m_st2)
			_part(shin, Vector3(0.012, 0.4, 0.022), Vector3(0.067 * side * build, -0.2, 0), m_st2)
		_cap(shin, 0.065, 0.24, Vector3(0, -0.43, -0.05), m_dark, Vector3(1.15, 0.55, 1.0)).rotation.x = PI * 0.5
		_part(shin, Vector3(0.12, 0.03, 0.26), Vector3(0, -0.475, -0.05), m_shoes)
		if side < 0:
			_l_leg = leg
			_l_shin = shin
		else:
			_r_leg = leg
			_r_shin = shin
	if _weapon_id != "":
		var w := _weapon_id
		_weapon_id = ""
		set_weapon(w)
	_cull_details(self)


## Wee bits (eyes, brows, pockets, stripes) stop drawing beyond 30 m and the
## rest beyond 110 m: keeps draw calls down with crowds on phones.
func _cull_details(n: Node) -> void:
	for c in n.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var ext := mi.get_aabb().size * mi.scale
			var big := maxf(ext.x, maxf(ext.y, ext.z))
			mi.visibility_range_end = 30.0 if big < 0.13 else 110.0
		_cull_details(c)


## Throw a right hook (animation only; the attacker does the hit test).
func punch() -> void:
	_punch_t = 0.32


## Overhead swing for bats, bottles and knives.
func swing() -> void:
	_swing_t = 0.38


func recoil(amount := 1.0) -> void:
	_recoil = 0.12 * amount


func set_pose(p: String) -> void:
	_pose = p
	if p == "smoke" and _ember == null and _hand_r:
		_ember = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.012
		sm.height = 0.024
		_ember.mesh = sm
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = Color(1.0, 0.45, 0.1)
		_ember.material_override = em
		_ember.position = Vector3(0, -0.12, -0.06)
		_hand_r.add_child(_ember)
	elif p != "smoke" and _ember:
		_ember.queue_free()
		_ember = null


var _ember: MeshInstance3D = null


## Speed: horizontal m/s. airborne: jumping or falling.
func set_motion(speed: float, airborne: bool) -> void:
	_speed = speed
	_airborne = airborne


## Put a weapon model in the right hand ("" or "fists" for none).
func set_weapon(id: String) -> void:
	if id == _weapon_id:
		return
	_weapon_id = id
	if _weapon_node:
		_weapon_node.queue_free()
		_weapon_node = null
	if _hand_r == null or id == "" or id == "fists":
		return
	_weapon_node = WeaponData.build_model(id)
	_hand_r.add_child(_weapon_node)


func _process(delta: float) -> void:
	if _l_leg == null:
		return
	var swing_leg := 0.0
	var arm_swing := 0.0
	if _pose == "down":
		return
	if _airborne:
		_l_leg.rotation.x = lerpf(_l_leg.rotation.x, 0.5, delta * 10.0)
		_r_leg.rotation.x = lerpf(_r_leg.rotation.x, -0.3, delta * 10.0)
		_l_arm.rotation.x = lerpf(_l_arm.rotation.x, -1.2, delta * 10.0)
		_r_arm.rotation.x = lerpf(_r_arm.rotation.x, -1.2, delta * 10.0)
		return
	if _speed > 0.2:
		_phase += delta * (4.0 + _speed * 1.3)
		var amp := clampf(_speed / 6.5, 0.25, 1.0)
		swing_leg = sin(_phase) * 0.7 * amp
		arm_swing = sin(_phase) * 0.6 * amp
		_torso.rotation.x = lerpf(_torso.rotation.x, -0.15 * amp, delta * 6.0)
		_torso.position.y = 0.95 + absf(sin(_phase)) * 0.05 * amp
	else:
		_phase += delta * 1.5
		var crouch := 0.35 if _pose == "cower" else 0.0
		_torso.rotation.x = lerpf(_torso.rotation.x, crouch, delta * 6.0)
		_torso.position.y = 0.95 + sin(_phase) * 0.008 - crouch * 0.4
	_l_leg.rotation.x = lerpf(_l_leg.rotation.x, swing_leg, delta * 15.0)
	_r_leg.rotation.x = lerpf(_r_leg.rotation.x, -swing_leg, delta * 15.0)
	var knee := clampf(_speed / 5.0, 0.2, 1.0)
	_l_shin.rotation.x = lerpf(_l_shin.rotation.x, -(maxf(0.0, -swing_leg) * 1.3 * knee + 0.05), delta * 15.0)
	_r_shin.rotation.x = lerpf(_r_shin.rotation.x, -(maxf(0.0, swing_leg) * 1.3 * knee + 0.05), delta * 15.0)
	# Arms: pose first, then attack animations on top.
	var la := -arm_swing
	var ra := arm_swing
	var lf := 0.25 + knee * 0.5
	var rf := lf
	match _pose:
		"aim":
			ra = 1.5 + _recoil * 2.0
			rf = 0.05
			la = 1.35
			lf = 0.35
		"cower":
			ra = 2.6
			la = 2.6
			rf = 1.8
			lf = 1.8
		"phone":
			ra = 0.4
			rf = 2.3
		"swim":
			ra = 1.6 + sin(_phase * 0.8) * 1.4
			la = 1.6 - sin(_phase * 0.8) * 1.4
			rf = 0.3
			lf = 0.3
		"smoke":
			# Draw on the fag every few seconds, otherwise hold it at the hip.
			var drag := sin(_phase * 0.55) > 0.75
			ra = 0.7 if drag else 0.25
			rf = 2.4 if drag else 1.2
			la = 0.15
			lf = 1.4
		"chat":
			# Talking with the hands.
			ra = 0.35 + sin(_phase * 2.3) * 0.25
			rf = 1.2 + sin(_phase * 3.1) * 0.3
			la = 0.15
			lf = 0.4
		"pockets":
			ra = -0.15
			la = -0.15
			rf = 0.9
			lf = 0.9
		"hands_up":
			ra = 3.0
			la = 3.0
			rf = 0.2
			lf = 0.2
	if _weapon_id != "" and _weapon_id != "fists" and _pose == "" and WeaponData.is_gun(_weapon_id):
		rf = 0.9
	if _punch_t > 0.0:
		_punch_t -= delta
		var k := 1.0 - _punch_t / 0.32
		ra = 1.55 if k > 0.25 else -0.3
		rf = 0.1 if k > 0.25 else 1.4
		_torso.rotation.y = -0.35 if k > 0.25 else 0.25
		_r_arm.rotation.x = ra
		_r_fore.rotation.x = rf
	elif _swing_t > 0.0:
		_swing_t -= delta
		var k2 := 1.0 - _swing_t / 0.38
		ra = 2.8 if k2 < 0.35 else 0.9
		rf = 0.6 if k2 < 0.35 else 0.1
		_torso.rotation.y = 0.3 if k2 < 0.35 else -0.4
		_r_arm.rotation.x = ra
		_r_fore.rotation.x = rf
	else:
		_torso.rotation.y = lerpf(_torso.rotation.y, 0.0, delta * 10.0)
	_recoil = maxf(0.0, _recoil - delta)
	_l_arm.rotation.x = lerpf(_l_arm.rotation.x, la, delta * 15.0)
	_r_arm.rotation.x = lerpf(_r_arm.rotation.x, ra, delta * 15.0)
	_l_fore.rotation.x = lerpf(_l_fore.rotation.x, lf, delta * 10.0)
	_r_fore.rotation.x = lerpf(_r_fore.rotation.x, rf, delta * 10.0)


## Random look for a type of pedestrian.
static func random_look(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var skins := [Color(0.95, 0.8, 0.7), Color(0.93, 0.76, 0.66), Color(0.85, 0.65, 0.5), Color(0.62, 0.45, 0.32), Color(0.42, 0.29, 0.2), Color(0.98, 0.85, 0.78)]
	var hairs := [Color(0.1, 0.08, 0.06), Color(0.28, 0.18, 0.1), Color(0.55, 0.35, 0.15), Color(0.75, 0.6, 0.35), Color(0.6, 0.25, 0.1), Color(0.6, 0.6, 0.6)]
	var l := {
		"skin": skins[rng.randi() % skins.size()],
		"hair": hairs[rng.randi() % hairs.size()],
		"female": rng.randf() < 0.5,
		"build": rng.randf_range(0.92, 1.12),
		"beard": rng.randf() < 0.25,
		"glasses": rng.randf() < 0.12,
	}
	if l.female:
		l.hair_style = ["long", "long", "pony", "pony", "bun", "fringe"][rng.randi() % 6]
	else:
		l.hair_style = ["short", "short", "short", "bald", "fringe"][rng.randi() % 5]
	# Puffer jackets, cagoules, the odd stripy trackie.
	if rng.randf() < 0.15:
		l.stripes = Color(0.95, 0.95, 0.95)
	var jackets := [Color(0.1, 0.1, 0.12), Color(0.25, 0.3, 0.4), Color(0.45, 0.2, 0.15), Color(0.2, 0.35, 0.25), Color(0.55, 0.5, 0.42), Color(0.6, 0.15, 0.2), Color(0.15, 0.2, 0.45)]
	l.jacket = jackets[rng.randi() % jackets.size()]
	l.trousers = [Color(0.12, 0.13, 0.2), Color(0.15, 0.15, 0.16), Color(0.3, 0.28, 0.25), Color(0.2, 0.25, 0.4)][rng.randi() % 4]
	l.shoes = [Color(0.9, 0.9, 0.9), Color(0.1, 0.1, 0.1), Color(0.35, 0.22, 0.12)][rng.randi() % 3]
	match kind:
		"ned":
			l.female = rng.randf() < 0.2
			l.hair_style = "pony" if l.female else "short"
			l.hat = ["cap", "hood", "cap", ""][rng.randi() % 4]
			l.stripes = Color(0.95, 0.95, 0.95) if rng.randf() < 0.6 else null
			l.hat_col = [Color(0.95, 0.95, 0.95), Color(0.1, 0.1, 0.1), Color(0.75, 0.7, 0.6)][rng.randi() % 3]
			l.jacket = [Color(0.1, 0.1, 0.12), Color(0.55, 0.55, 0.58), Color(0.12, 0.15, 0.35), Color(0.75, 0.75, 0.78)][rng.randi() % 4]
			l.trousers = [Color(0.1, 0.1, 0.12), Color(0.5, 0.5, 0.52), Color(0.12, 0.15, 0.35)][rng.randi() % 3]
			l.shoes = Color(0.95, 0.95, 0.95)
			l.build = rng.randf_range(0.88, 1.0)
		"goth":
			l.jacket = Color(0.04, 0.04, 0.05)
			l.trousers = Color(0.05, 0.05, 0.06)
			l.shoes = Color(0.03, 0.03, 0.03)
			l.hair = [Color(0.03, 0.03, 0.03), Color(0.35, 0.05, 0.35), Color(0.6, 0.05, 0.1)][rng.randi() % 3]
			l.hair_style = ["long", "fringe", "fringe", "mohawk"][rng.randi() % 4]
			l.coat = Color(0.04, 0.04, 0.05) if rng.randf() < 0.5 else null
			l.skin = Color(0.97, 0.92, 0.9)
		"clovers":
			l.scarf = "clovers"
			l.jacket = [Color(0.05, 0.45, 0.2), Color(0.1, 0.1, 0.12)][rng.randi() % 2]
		"sevco":
			l.scarf = "sevco"
			l.jacket = [Color(0.08, 0.2, 0.6), Color(0.1, 0.1, 0.12)][rng.randi() % 2]
		"granny":
			l.female = true
			l.hair = Color(0.85, 0.85, 0.88)
			l.hair_style = "bun"
			l.hat = "beanie" if rng.randf() < 0.3 else ""
			l.jacket = [Color(0.55, 0.3, 0.45), Color(0.4, 0.45, 0.6), Color(0.6, 0.55, 0.4)][rng.randi() % 3]
			l.build = 0.95
		"worker":
			l.vest = "hivis"
			l.hat = "beanie" if rng.randf() < 0.4 else ""
		"student":
			l.hat = "beanie" if rng.randf() < 0.3 else ""
			l.glasses = rng.randf() < 0.3
		"police":
			l.vest = "police"
			l.hat = "police"
			l.jacket = Color(0.05, 0.06, 0.1)
			l.trousers = Color(0.05, 0.06, 0.1)
			l.shoes = Color(0.03, 0.03, 0.03)
			l.female = rng.randf() < 0.3
			l.hair_style = "bun" if l.female else "short"
			l.stripes = null
		"track_safe":
			l.vest = "purple"
		"stag":
			l.female = false
			l.kilt = [Color(0.15, 0.35, 0.2), Color(0.55, 0.12, 0.12), Color(0.15, 0.2, 0.45)][rng.randi() % 3]
		"amber":
			l.jacket = Color(0.95, 0.6, 0.05)
			l.hat = "tammy"
	if l.get("female", false):
		l.beard = false
	return l
