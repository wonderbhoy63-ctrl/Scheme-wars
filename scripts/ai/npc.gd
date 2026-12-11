class_name NPC
extends CharacterBody3D
## A simple pedestrian: walks toward a target or stands, can be punched over,
## gets back up and runs off. (The full pedestrian AI with schedules and
## reactions comes in the traffic and pedestrians module.)

signal knocked_down

var model: CharacterModel
var display_name := "PUNTER"
var walk_to: Vector3 = Vector3.INF
var face: Node3D = null
var down := false
var flee_from: Vector3 = Vector3.INF
var _gravity := 18.0
var walk_speed := 1.6
## Running about in a panic round this point (e.g. when on fire).
var panic_center: Vector3 = Vector3.INF
var _panic_t := 0.0
var _fire: Node3D = null


func setup(jacket: Color, trousers: Color, name_: String) -> void:
	display_name = name_
	model = CharacterModel.new()
	add_child(model)
	model.recolor(jacket, trousers)
	model.set_scarf(false)


func _ready() -> void:
	add_to_group("npc")
	collision_layer = 4
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	if model:
		model.set_scarf(false)


func _physics_process(dt: float) -> void:
	if not is_on_floor():
		velocity.y -= _gravity * dt
	else:
		velocity.y = 0.0
	var hv := Vector3.ZERO
	if not down:
		if flee_from != Vector3.INF:
			var away := global_position - flee_from
			away.y = 0
			hv = away.normalized() * 5.5
		elif panic_center != Vector3.INF:
			_panic_t -= dt
			if _panic_t <= 0.0 or walk_to == Vector3.INF or Vector2(global_position.x - walk_to.x, global_position.z - walk_to.z).length() < 0.8:
				_panic_t = randf_range(0.6, 1.4)
				walk_to = panic_center + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
			var tp := walk_to - global_position
			tp.y = 0
			hv = tp.normalized() * 4.2
		elif walk_to != Vector3.INF and Vector2(global_position.x - walk_to.x, global_position.z - walk_to.z).length() > 0.3:
			var to := walk_to - global_position
			to.y = 0
			hv = to.normalized() * walk_speed
	velocity.x = hv.x
	velocity.z = hv.z
	move_and_slide()
	if down:
		return
	if hv.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hv.x, -hv.z), dt * 8.0)
	elif face:
		var d := face.global_position - global_position
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), dt * 6.0)
	model.set_motion(hv.length(), false)


## Knocked over by a punch from direction `from`.
func hit(from: Vector3) -> void:
	if down:
		return
	down = true
	var away := global_position - from
	away.y = 0
	var tw := create_tween().set_parallel()
	model.rotation.y = atan2(away.x, away.z)
	tw.tween_property(model, "rotation:x", -PI * 0.47, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "global_position", global_position + away.normalized() * 1.2, 0.35)
	if Game.audio:
		Game.audio.play_at("thud", global_position, 2.0, 1.4)
	Game.rumble(0.6, 0.4, 0.2)
	knocked_down.emit()


## Get back up and leg it, then vanish.
func get_up_and_flee(from: Vector3) -> void:
	var tw := create_tween()
	tw.tween_property(model, "rotation:x", 0.0, 0.5)
	await tw.finished
	down = false
	flee_from = from
	await get_tree().create_timer(8.0).timeout
	queue_free()



## Flames (particles plus a flickering light). on = false puts them out.
func set_on_fire(on: bool) -> void:
	if not on:
		if _fire:
			var parts: GPUParticles3D = _fire.get_node("Flames")
			parts.emitting = false
			var smoke: GPUParticles3D = _fire.get_node("Smoke")
			smoke.amount = 12
			var f := _fire
			_fire = null
			get_tree().create_timer(4.0).timeout.connect(func(): if is_instance_valid(f): f.queue_free())
			var l: OmniLight3D = f.get_node("Light")
			l.visible = false
		return
	if _fire:
		return
	_fire = Node3D.new()
	add_child(_fire)
	_fire.add_child(_particles("Flames", Color(1.0, 0.55, 0.1), 60, 0.7, 2.6, 0.18, true))
	_fire.add_child(_particles("Smoke", Color(0.15, 0.15, 0.15, 0.6), 24, 2.0, 1.2, 0.35, false))
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 3.0
	light.omni_range = 7.0
	light.position.y = 1.2
	_fire.add_child(light)


func _particles(n: String, col: Color, amount: int, life: float, up: float, size: float, glow: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = n
	p.amount = amount
	p.lifetime = life
	p.position.y = 1.0
	p.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.25, 0.7, 0.2)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = up * 0.6
	pm.initial_velocity_max = up
	pm.gravity = Vector3(0, 0.5, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	var curve := CurveTexture.new()
	var c := Curve.new()
	c.add_point(Vector2(0, 1))
	c.add_point(Vector2(1, 0.1))
	curve.curve = c
	pm.scale_curve = curve
	pm.color = col
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size * 2.0, size * 2.0)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if glow:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	q.material = m
	p.draw_pass_1 = q
	return p
