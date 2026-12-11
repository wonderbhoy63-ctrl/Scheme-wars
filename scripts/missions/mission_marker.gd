class_name MissionMarker
extends Node3D
## A glowing column that starts a mission when Mick walks (or drives) into it.

signal entered

var title := ""
var radius := 3.0
var _done := false
var _t := 0.0
var _ring: MeshInstance3D


static func make(parent: Node, pos: Vector3, p_title: String, color := Color(0.2, 0.9, 0.4)) -> MissionMarker:
	var m := MissionMarker.new()
	m.title = p_title
	parent.add_child(m)
	m.global_position = pos
	m._build(color)
	return m


func _build(color: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.3)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 1.4
	cyl.cap_top = false
	cyl.cap_bottom = false
	_ring = MeshInstance3D.new()
	_ring.mesh = cyl
	_ring.material_override = mat
	_ring.position.y = 0.7
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	# A thin beam so it can be spotted down the street.
	var beam_mat := mat.duplicate() as StandardMaterial3D
	beam_mat.albedo_color = Color(color.r, color.g, color.b, 0.16)
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.25
	beam_mesh.bottom_radius = 0.4
	beam_mesh.height = 40.0
	beam_mesh.cap_top = false
	beam_mesh.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.mesh = beam_mesh
	beam.material_override = beam_mat
	beam.position.y = 20.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	var l3 := Label3D.new()
	l3.text = title
	l3.font_size = 64
	l3.pixel_size = 0.01
	l3.outline_size = 12
	l3.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l3.no_depth_test = true
	l3.position.y = 6.8
	l3.visibility_range_end = 160.0
	l3.visibility_range_begin = 25.0
	add_child(l3)
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 1.5
	light.omni_range = 7.0
	light.position.y = 1.0
	add_child(light)


func _process(dt: float) -> void:
	_t += dt
	_ring.rotation.y = _t * 0.6
	_ring.scale = Vector3.ONE * (1.0 + sin(_t * 3.0) * 0.04)
	if _done or Game.player == null or Game.in_cutscene:
		return
	var p: Vector3 = Game.player.global_position
	if Vector2(p.x - global_position.x, p.z - global_position.z).length() < radius:
		_done = true
		entered.emit()
