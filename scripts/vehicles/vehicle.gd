class_name Vehicle
extends CharacterBody3D
## Arcade vehicle. A kinematic body (not a physics simulation) so handling is
## predictable on touch screens and cheap on mobile CPUs.
## The driver (player or AI) sets throttle, brake, steer_input and handbrake;
## this script turns them into movement, collisions and damage.

signal destroyed

var type_id := "hatchback"
var def: Dictionary
var body_color := Color.RED

# Inputs (set by the driver every frame).
var throttle := 0.0
var brake := 0.0
var steer_input := 0.0
var handbrake := false

var driver: Node = null
var speed := 0.0          # signed forward speed, m/s
var health := 100.0
var locked := false       # needs hotwiring
var is_player_owned := false

var _steer := 0.0
var _vel_h := Vector3.ZERO
var _push := Vector3.ZERO
var _asleep := false
var _model: Node3D
var _wheels: Array = []         # [{node, front}]
var _smoke: GPUParticles3D
var _head_light: SpotLight3D
var _brake_mat: StandardMaterial3D
var _siren_lights: Array = []
var _horn_time := 0.0
var siren_on := false


func setup(p_type: String, color = null) -> void:
	type_id = p_type
	def = VehicleData.TYPES[type_id]
	health = def.health
	if color == null:
		var cols: Array = def.colors
		body_color = cols[randi() % cols.size()]
	else:
		body_color = color


func _ready() -> void:
	if def.is_empty():
		setup(type_id)
	add_to_group("vehicles")
	collision_layer = 2
	collision_mask = 1 | 2
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50)
	safe_margin = 0.04
	var size: Vector3 = def.size
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, size.y * 0.75, size.z)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = size.y * 0.375 + 0.02
	add_child(cs)
	_model = VehicleModel.build(self, type_id, def, body_color)
	add_child(_model)
	_wheels = _model.get_meta("wheels", [])
	_brake_mat = _model.get_meta("brake_mat", null)
	_siren_lights = _model.get_meta("siren", [])
	_make_smoke()


func display_name() -> String:
	return def.name


func is_bike() -> bool:
	return type_id == "motorbike"


func wake() -> void:
	_asleep = false


func apply_push(v: Vector3) -> void:
	_push += v
	_asleep = false


func set_driver(d: Node) -> void:
	driver = d
	_asleep = false
	if d == null:
		throttle = 0.0
		brake = 0.0
		steer_input = 0.0
		handbrake = true
	_update_headlight()


func horn() -> void:
	if _horn_time <= 0.0 and Game.audio:
		Game.audio.play_at("horn", global_position, 2.0, 0.85 if def.mass > 2000.0 else 1.0)
	_horn_time = 0.4


var _crash_cd := 0.0


func _physics_process(dt: float) -> void:
	_crash_cd -= dt
	if _asleep:
		return
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var max_fwd: float = def.max_speed
	var max_rev := max_fwd * 0.3
	var dead := health <= 0.0

	# --- Engine and brakes ----------------------------------------------------
	if dead:
		throttle = 0.0
	if throttle > 0.05:
		if speed < -0.5:
			speed += def.brake * throttle * dt
		else:
			speed += def.accel * throttle * dt * (1.0 - clampf(speed / max_fwd, 0.0, 1.0) * 0.7)
	if brake > 0.05:
		if speed > 0.5:
			speed -= def.brake * brake * dt
		else:
			speed -= def.accel * 0.6 * brake * dt
	if throttle <= 0.05 and brake <= 0.05:
		speed = move_toward(speed, 0.0, def.coast * dt)
	if handbrake:
		speed = move_toward(speed, 0.0, def.brake * 0.45 * dt)
	speed = clampf(speed, -max_rev, max_fwd)

	# --- Steering ------------------------------------------------------------
	_steer = move_toward(_steer, steer_input, dt * 4.0)
	var abs_speed := absf(speed)
	var low := clampf(abs_speed / 5.0, 0.0, 1.0)
	var high := 1.0 - clampf(abs_speed / max_fwd, 0.0, 1.0) * 0.45
	var turn_rate: float = _steer * def.turn * low * high * signf(speed)
	if handbrake:
		turn_rate *= 1.6
	if not is_on_floor():
		turn_rate *= 0.15
	rotate_y(-turn_rate * dt)

	# --- Grip: sideways velocity is pulled back towards the heading ------------
	fwd = -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var grip: float = def.grip * (0.22 if handbrake else 1.0)
	_vel_h = _vel_h.lerp(fwd * speed, clampf(grip * dt, 0.0, 1.0))
	velocity.x = _vel_h.x + _push.x
	velocity.z = _vel_h.z + _push.z
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= 22.0 * dt
	move_and_slide()
	_push = _push.move_toward(Vector3.ZERO, 14.0 * dt)

	# --- Collisions and damage -----------------------------------------------
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		if absf(n.y) > 0.7:
			continue
		var impact := -_vel_h.dot(n)
		if impact > 1.5:
			take_damage(impact * 1.6)
			if Game.audio and _crash_cd <= 0.0:
				_crash_cd = 0.35
				Game.audio.play_at("crash" if impact > 7.0 else "thud", global_position, minf(6.0, impact - 6.0))
				if driver and driver == Game.player:
					Game.rumble(clampf(impact / 15.0, 0.2, 1.0), clampf(impact / 25.0, 0.0, 1.0), 0.25)
			var other = c.get_collider()
			if other is Vehicle and other != self:
				(other as Vehicle).apply_push(-n * impact * 0.6)
				(other as Vehicle).take_damage(impact)
			_vel_h = _vel_h.slide(n) * 0.75
			speed = _vel_h.dot(fwd)
	var real_fwd := get_real_velocity().dot(fwd)
	if absf(real_fwd) + 0.5 < absf(speed):
		speed = lerpf(speed, real_fwd, 0.5)

	# Fell in the Clyde.
	if global_position.y < CityData.WATER_Y - 1.0:
		health = 0.0
		speed *= 0.9

	# Parked and settled: stop processing until something happens.
	if driver == null and _vel_h.length() < 0.05 and _push.length() < 0.05 and is_on_floor():
		_asleep = true
	_update_visuals(dt, turn_rate)


func take_damage(amount: float) -> void:
	if health <= 0.0:
		return
	health -= amount
	if health <= 0.0:
		health = 0.0
		destroyed.emit()
		Events.vehicle_destroyed.emit(self)


func _update_visuals(dt: float, turn_rate: float) -> void:
	if _model == null:
		return
	# Body lean and pitch for an arcade feel.
	var lean := clampf(turn_rate * speed * 0.012, -0.12, 0.12)
	if is_bike():
		lean = clampf(turn_rate * speed * 0.03, -0.5, 0.5)
	var body: Node3D = _model.get_meta("body")
	body.rotation.z = lerpf(body.rotation.z, lean, dt * 6.0)
	var pitch := clampf((brake - throttle) * 0.03, -0.04, 0.05) if absf(speed) > 1.0 else 0.0
	body.rotation.x = lerpf(body.rotation.x, pitch, dt * 5.0)
	for w in _wheels:
		var node: Node3D = w.node
		node.rotate_object_local(Vector3.RIGHT, -speed / def.wheel_r * dt)
		if w.front:
			var pivot: Node3D = w.pivot
			pivot.rotation.y = -_steer * 0.5
	if _brake_mat:
		_brake_mat.emission_energy_multiplier = 3.0 if brake > 0.1 else 0.6
	if _smoke:
		_smoke.emitting = health < def.health * 0.35
		if health <= 0.0:
			(_smoke.process_material as ParticleProcessMaterial).color = Color(0.08, 0.08, 0.08)
	if siren_on and _siren_lights.size() == 2:
		var t := Time.get_ticks_msec() / 1000.0
		var on := fmod(t * 3.0, 1.0) < 0.5
		(_siren_lights[0] as MeshInstance3D).visible = on
		(_siren_lights[1] as MeshInstance3D).visible = not on
	if _horn_time > 0.0:
		_horn_time -= dt


func _make_smoke() -> void:
	_smoke = GPUParticles3D.new()
	_smoke.amount = 24
	_smoke.lifetime = 1.6
	_smoke.emitting = false
	_smoke.position = Vector3(0, def.size.y * 0.7, -def.size.z * 0.38)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 1.0
	pm.initial_velocity_max = 2.0
	pm.gravity = Vector3(0, 0.6, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	pm.color = Color(0.6, 0.6, 0.6, 0.5)
	_smoke.process_material = pm
	var q := SphereMesh.new()
	q.radius = 0.35
	q.height = 0.7
	q.radial_segments = 6
	q.rings = 3
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	_smoke.draw_pass_1 = q
	add_child(_smoke)


## Only the player's car gets a real headlight (keeps the light count low on mobile).
func _update_headlight() -> void:
	var is_player: bool = driver != null and driver == Game.player
	if is_player and _head_light == null:
		_head_light = SpotLight3D.new()
		_head_light.spot_range = 40.0
		_head_light.spot_angle = 32.0
		_head_light.light_energy = 3.0
		_head_light.light_color = Color(1.0, 0.95, 0.85)
		_head_light.position = Vector3(0, def.size.y * 0.45, -def.size.z * 0.5 - 0.2)
		_head_light.rotation.x = deg_to_rad(-6)
		add_child(_head_light)
	if _head_light:
		_head_light.visible = is_player


func _process(_delta: float) -> void:
	if _head_light and _head_light.visible:
		_head_light.light_energy = 3.5 * clampf(Game.night_factor() * 1.5 + (Game.weather.fog if Game.weather else 0.0), 0.0, 1.0)
