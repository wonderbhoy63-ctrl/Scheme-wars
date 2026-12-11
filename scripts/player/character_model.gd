class_name CharacterModel
extends Node3D
## Placeholder humanoid built from rounded primitives, animated in code (walk, run, idle, jump).
## Intended to be swapped for a rigged Mixamo character later; the player script
## only calls set_motion(), so the swap stays local to this file.

var skin := Color(0.93, 0.76, 0.66)
var jacket := Color(0.12, 0.16, 0.22)
var trousers := Color(0.15, 0.15, 0.18)
var shoes := Color(0.9, 0.9, 0.9)
var hair := Color(0.28, 0.18, 0.1)
var beard := Color(0.3, 0.19, 0.11)

var _phase := 0.0
var _speed := 0.0
var _airborne := false
var _l_leg: Node3D
var _r_leg: Node3D
var _l_arm: Node3D
var _r_arm: Node3D
var _torso: Node3D
var _mats := {}


func _ready() -> void:
	_build()


func _mat(key: String, c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	_mats[key] = m
	return m


func recolor(p_jacket: Color, p_trousers: Color) -> void:
	jacket = p_jacket
	trousers = p_trousers
	if _mats.has("jacket"):
		_mats.jacket.albedo_color = jacket
		_mats.trousers.albedo_color = trousers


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
	parent.add_child(mi)
	return mi


func _cap(parent: Node3D, radius: float, height: float, pos: Vector3, m: Material, scale_ := Vector3.ONE) -> MeshInstance3D:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = maxf(height, radius * 2.0)
	c.radial_segments = 12
	c.rings = 4
	return _mesh(parent, c, pos, m, scale_)


func _sph(parent: Node3D, radius: float, pos: Vector3, m: Material, scale_ := Vector3.ONE) -> MeshInstance3D:
	var sp := SphereMesh.new()
	sp.radius = radius
	sp.height = radius * 2.0
	sp.radial_segments = 14
	sp.rings = 8
	return _mesh(parent, sp, pos, m, scale_)


var _scarf: Node3D


## Football scarf on or off (match days only, see Football / Game.scarf_on()).
func set_scarf(on: bool) -> void:
	if _scarf:
		_scarf.visible = on


var _l_shin: Node3D
var _r_shin: Node3D
var _l_fore: Node3D
var _r_fore: Node3D


func _build() -> void:
	var m_skin := _mat("skin", skin)
	var m_jacket := _mat("jacket", jacket)
	m_jacket.roughness = 0.7
	var m_trousers := _mat("trousers", trousers)
	var m_shoes := _mat("shoes", shoes)
	var m_hair := _mat("hair", hair)
	var m_dark := _mat("dark", Color(0.06, 0.06, 0.07))
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.95, 0)
	add_child(_torso)
	# Torso: a padded jacket, wider at the shoulders, with a zip and hem.
	_cap(_torso, 0.2, 0.62, Vector3(0, 0.33, 0), m_jacket, Vector3(1.15, 1.0, 0.68))
	_sph(_torso, 0.17, Vector3(-0.17, 0.56, 0), m_jacket, Vector3(1.0, 0.75, 0.85))   # shoulders
	_sph(_torso, 0.17, Vector3(0.17, 0.56, 0), m_jacket, Vector3(1.0, 0.75, 0.85))
	_part(_torso, Vector3(0.015, 0.5, 0.02), Vector3(0, 0.3, -0.142), m_dark)          # zip
	_cap(_torso, 0.2, 0.2, Vector3(0, 0.05, 0), m_trousers, Vector3(1.08, 0.5, 0.7))  # hips / belt
	_cap(_torso, 0.06, 0.12, Vector3(0, 0.7, 0), m_skin)                                # neck
	# Glasgow Clovers scarf: green and white hoops round the neck, one end hanging down.
	_scarf = Node3D.new()
	_torso.add_child(_scarf)
	var green := _mat("scarf_green", Color(0.05, 0.5, 0.22))
	var white := _mat("scarf_white", Color(0.92, 0.92, 0.9))
	for k in 4:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.055
		ring.outer_radius = 0.115
		ring.rings = 12
		ring.ring_segments = 6
		_mesh(_scarf, ring, Vector3(0, 0.62 + k * 0.03, 0), green if k % 2 == 0 else white, Vector3(1.0, 0.5, 0.95))
	for k in 6:
		_part(_scarf, Vector3(0.1, 0.06, 0.03), Vector3(-0.08, 0.55 - k * 0.06, -0.15), green if k % 2 == 0 else white)
	# Head: rounded skull, ears, nose, short hair and Mick's beard.
	var head := Node3D.new()
	head.position = Vector3(0, 0.87, 0)
	_torso.add_child(head)
	_sph(head, 0.125, Vector3.ZERO, m_skin, Vector3(0.92, 1.08, 1.0))
	_sph(head, 0.128, Vector3(0, 0.035, 0.012), m_hair, Vector3(0.95, 0.85, 1.0))      # hair cap
	_sph(head, 0.03, Vector3(-0.115, 0.0, 0.0), m_skin, Vector3(0.5, 1.0, 0.8))        # ears
	_sph(head, 0.03, Vector3(0.115, 0.0, 0.0), m_skin, Vector3(0.5, 1.0, 0.8))
	_sph(head, 0.025, Vector3(0, -0.01, -0.125), m_skin, Vector3(0.8, 1.2, 1.0))       # nose
	var m_beard := _mat("beard", beard)
	_sph(head, 0.115, Vector3(0, -0.06, -0.025), m_beard, Vector3(0.95, 0.7, 0.95))    # beard
	_part(head, Vector3(0.1, 0.022, 0.03), Vector3(0, -0.04, -0.118), m_beard)          # moustache
	var m_eye := _mat("eye", Color(0.08, 0.08, 0.08))
	_sph(head, 0.016, Vector3(-0.045, 0.025, -0.112), m_eye)
	_sph(head, 0.016, Vector3(0.045, 0.025, -0.112), m_eye)
	_part(head, Vector3(0.05, 0.012, 0.02), Vector3(-0.045, 0.05, -0.116), m_hair)      # brows
	_part(head, Vector3(0.05, 0.012, 0.02), Vector3(0.045, 0.05, -0.116), m_hair)
	# Arms: upper arm and forearm with an elbow, hands.
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(0.27 * side, 0.58, 0)
		_torso.add_child(arm)
		_cap(arm, 0.068, 0.34, Vector3(0, -0.15, 0), m_jacket)
		var fore := Node3D.new()
		fore.position = Vector3(0, -0.31, 0)
		arm.add_child(fore)
		_cap(fore, 0.06, 0.3, Vector3(0, -0.13, 0), m_jacket)
		_sph(fore, 0.05, Vector3(0, -0.31, -0.01), m_skin, Vector3(0.8, 1.15, 0.6))     # hand
		if side < 0:
			_l_arm = arm
			_l_fore = fore
		else:
			_r_arm = arm
			_r_fore = fore
	# Legs: thigh and shin with a knee, trainers with white soles.
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(0.1 * side, 0.95, 0)
		add_child(leg)
		_cap(leg, 0.085, 0.48, Vector3(0, -0.22, 0), m_trousers)
		var shin := Node3D.new()
		shin.position = Vector3(0, -0.45, 0)
		leg.add_child(shin)
		_cap(shin, 0.072, 0.44, Vector3(0, -0.2, 0), m_trousers)
		_cap(shin, 0.065, 0.24, Vector3(0, -0.43, -0.05), m_dark, Vector3(1.15, 0.55, 1.0)).rotation.x = PI * 0.5
		_part(shin, Vector3(0.12, 0.03, 0.26), Vector3(0, -0.475, -0.05), m_shoes)       # sole
		if side < 0:
			_l_leg = leg
			_l_shin = shin
		else:
			_r_leg = leg
			_r_shin = shin


var _punch_t := 0.0


## Throw a right hook (animation only; Player does the hit test).
func punch() -> void:
	_punch_t = 0.32


## speed: horizontal m/s. airborne: jumping or falling.
func set_motion(speed: float, airborne: bool) -> void:
	_speed = speed
	_airborne = airborne


func _process(delta: float) -> void:
	if _l_leg == null:
		return
	var swing := 0.0
	var arm_swing := 0.0
	if _airborne:
		_l_leg.rotation.x = lerpf(_l_leg.rotation.x, 0.5, delta * 10.0)
		_r_leg.rotation.x = lerpf(_r_leg.rotation.x, -0.3, delta * 10.0)
		_l_arm.rotation.x = lerpf(_l_arm.rotation.x, -1.2, delta * 10.0)
		_r_arm.rotation.x = lerpf(_r_arm.rotation.x, -1.2, delta * 10.0)
		return
	if _speed > 0.2:
		_phase += delta * (4.0 + _speed * 1.3)
		var amp := clampf(_speed / 6.5, 0.25, 1.0)
		swing = sin(_phase) * 0.7 * amp
		arm_swing = sin(_phase) * 0.6 * amp
		_torso.rotation.x = lerpf(_torso.rotation.x, -0.15 * amp, delta * 6.0)
		_torso.position.y = 0.95 + absf(sin(_phase)) * 0.05 * amp
	else:
		# Idle: gentle breathing.
		_phase += delta * 1.5
		_torso.rotation.x = lerpf(_torso.rotation.x, 0.0, delta * 6.0)
		_torso.position.y = 0.95 + sin(_phase) * 0.008
	_l_leg.rotation.x = lerpf(_l_leg.rotation.x, swing, delta * 15.0)
	_r_leg.rotation.x = lerpf(_r_leg.rotation.x, -swing, delta * 15.0)
	# Knees bend on the back-swing, elbows stay a little bent.
	var knee := clampf(_speed / 5.0, 0.2, 1.0)
	_l_shin.rotation.x = lerpf(_l_shin.rotation.x, -(maxf(0.0, -swing) * 1.3 * knee + 0.05), delta * 15.0)
	_r_shin.rotation.x = lerpf(_r_shin.rotation.x, -(maxf(0.0, swing) * 1.3 * knee + 0.05), delta * 15.0)
	_l_fore.rotation.x = lerpf(_l_fore.rotation.x, 0.25 + knee * 0.5, delta * 10.0)
	_r_fore.rotation.x = lerpf(_r_fore.rotation.x, 0.25 + knee * 0.5, delta * 10.0)
	if _punch_t > 0.0:
		_punch_t -= delta
		# Wind up, then the arm shoots forward at shoulder height.
		var k := 1.0 - _punch_t / 0.32
		_r_arm.rotation.x = 1.55 if k > 0.25 else -0.3
		_r_fore.rotation.x = 0.1 if k > 0.25 else 1.4
		_torso.rotation.y = -0.35 if k > 0.25 else 0.25
	else:
		_torso.rotation.y = lerpf(_torso.rotation.y, 0.0, delta * 10.0)
	_l_arm.rotation.x = lerpf(_l_arm.rotation.x, -arm_swing, delta * 15.0)
	_r_arm.rotation.x = lerpf(_r_arm.rotation.x, arm_swing, delta * 15.0)
