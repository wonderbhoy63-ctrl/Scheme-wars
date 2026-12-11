class_name CharacterModel
extends Node3D
## Placeholder humanoid built from boxes, animated in code (walk, run, idle, jump).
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
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


func _build() -> void:
	var m_skin := _mat("skin", skin)
	var m_jacket := _mat("jacket", jacket)
	var m_trousers := _mat("trousers", trousers)
	var m_shoes := _mat("shoes", shoes)
	var m_hair := _mat("hair", hair)
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.95, 0)
	add_child(_torso)
	_part(_torso, Vector3(0.44, 0.62, 0.24), Vector3(0, 0.33, 0), m_jacket)
	_part(_torso, Vector3(0.12, 0.1, 0.12), Vector3(0, 0.68, 0), m_skin)          # neck
	# East End Rovers scarf: green and white hoops.
	var green := _mat("scarf_green", Color(0.05, 0.5, 0.22))
	var white := _mat("scarf_white", Color(0.92, 0.92, 0.9))
	for k in 4:
		_part(_torso, Vector3(0.3, 0.035, 0.29), Vector3(0, 0.62 + k * 0.035, 0), green if k % 2 == 0 else white)
	for k in 6:
		_part(_torso, Vector3(0.1, 0.06, 0.03), Vector3(-0.08, 0.55 - k * 0.06, -0.135), green if k % 2 == 0 else white)
	var head := Node3D.new()
	head.position = Vector3(0, 0.84, 0)
	_torso.add_child(head)
	_part(head, Vector3(0.24, 0.26, 0.25), Vector3.ZERO, m_skin)
	_part(head, Vector3(0.26, 0.08, 0.27), Vector3(0, 0.13, 0.01), m_hair)
	# Mick's beard: a full but tidy one, jaw, chin and moustache.
	var m_beard := _mat("beard", beard)
	_part(head, Vector3(0.25, 0.1, 0.1), Vector3(0, -0.09, -0.09), m_beard)      # chin and jaw front
	_part(head, Vector3(0.26, 0.14, 0.16), Vector3(0, -0.05, 0.0), m_beard)      # jaw sides
	_part(head, Vector3(0.11, 0.025, 0.02), Vector3(0, -0.025, -0.13), m_beard)  # moustache
	_part(head, Vector3(0.05, 0.03, 0.02), Vector3(-0.05, 0.03, -0.13), _mat("eye", Color(0.1, 0.1, 0.1)))
	_part(head, Vector3(0.05, 0.03, 0.02), Vector3(0.05, 0.03, -0.13), _mats.eye)
	_l_arm = Node3D.new()
	_l_arm.position = Vector3(-0.29, 0.6, 0)
	_torso.add_child(_l_arm)
	_part(_l_arm, Vector3(0.13, 0.6, 0.14), Vector3(0, -0.3, 0), m_jacket)
	_part(_l_arm, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.65, 0), m_skin)
	_r_arm = Node3D.new()
	_r_arm.position = Vector3(0.29, 0.6, 0)
	_torso.add_child(_r_arm)
	_part(_r_arm, Vector3(0.13, 0.6, 0.14), Vector3(0, -0.3, 0), m_jacket)
	_part(_r_arm, Vector3(0.1, 0.1, 0.1), Vector3(0, -0.65, 0), m_skin)
	_l_leg = Node3D.new()
	_l_leg.position = Vector3(-0.11, 0.95, 0)
	add_child(_l_leg)
	_part(_l_leg, Vector3(0.17, 0.88, 0.19), Vector3(0, -0.46, 0), m_trousers)
	_part(_l_leg, Vector3(0.17, 0.08, 0.28), Vector3(0, -0.9, -0.04), m_shoes)
	_r_leg = Node3D.new()
	_r_leg.position = Vector3(0.11, 0.95, 0)
	add_child(_r_leg)
	_part(_r_leg, Vector3(0.17, 0.88, 0.19), Vector3(0, -0.46, 0), m_trousers)
	_part(_r_leg, Vector3(0.17, 0.08, 0.28), Vector3(0, -0.9, -0.04), m_shoes)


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
	_l_arm.rotation.x = lerpf(_l_arm.rotation.x, -arm_swing, delta * 15.0)
	_r_arm.rotation.x = lerpf(_r_arm.rotation.x, arm_swing, delta * 15.0)
