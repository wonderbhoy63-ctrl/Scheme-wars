class_name CameraRig
extends Node3D
## Third-person camera. Orbits the player on foot, swings in behind the car when
## driving, and uses a SpringArm3D so buildings never block the view.

var yaw := 0.0
var pitch := -0.22
var arm: SpringArm3D
var cam: Camera3D

var _since_look := 10.0


func _ready() -> void:
	Game.camera_rig = self
	arm = SpringArm3D.new()
	arm.spring_length = 4.2
	arm.collision_mask = 1
	arm.margin = 0.3
	var s := SphereShape3D.new()
	s.radius = 0.25
	arm.shape = s
	add_child(arm)
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.1
	cam.current = true
	arm.add_child(cam)
	Events.settings_changed.connect(_apply_quality)
	_apply_quality()


func _apply_quality() -> void:
	match int(Game.settings.graphics):
		0:
			cam.far = 600.0
		1:
			cam.far = 850.0
		_:
			cam.far = 1300.0


func snap_behind(target_yaw: float) -> void:
	yaw = target_yaw
	pitch = -0.22


func _physics_process(dt: float) -> void:
	var p := Game.player as Player
	if p == null:
		return
	var sens: float = Game.settings.look_sensitivity
	var look := Game.look_delta * 0.006 * sens
	Game.look_delta = Vector2.ZERO
	var pad := Vector2(Input.get_axis("camera_left", "camera_right"), Input.get_axis("camera_up", "camera_down")) * 2.6 * dt
	if look.length() > 0.0001 or pad.length() > 0.001:
		_since_look = 0.0
	_since_look += dt
	yaw -= look.x + pad.x
	pitch = clampf(pitch - look.y - pad.y, -1.25, 0.45)

	var target_pos: Vector3
	var length := 4.2
	var fov := 68.0
	var v := p.vehicle if p.vehicle else p.riding
	if v:
		var size: Vector3 = v.def.size
		target_pos = v.global_position + Vector3(0, size.y + 0.4, 0)
		length = 4.0 + size.z * 0.75 + absf(v.speed) * 0.04
		if _since_look > 1.5 and absf(v.speed) > 2.0:
			var car_yaw := v.global_rotation.y
			if v.speed < -1.0:
				car_yaw += PI
			yaw = lerp_angle(yaw, car_yaw, clampf(dt * 2.5, 0.0, 1.0))
			pitch = lerpf(pitch, -0.2, clampf(dt * 1.5, 0.0, 1.0))
		fov = 68.0 + clampf(absf(v.speed) * 0.35, 0.0, 16.0)
	else:
		target_pos = p.global_position + Vector3(0, 1.55, 0)
	global_position = global_position.lerp(target_pos, clampf(dt * 14.0, 0.0, 1.0))
	if global_position.distance_to(target_pos) > 30.0:
		global_position = target_pos
	rotation = Vector3(pitch, yaw, 0.0)
	arm.spring_length = lerpf(arm.spring_length, length, clampf(dt * 4.0, 0.0, 1.0))
	cam.fov = lerpf(cam.fov, fov, clampf(dt * 3.0, 0.0, 1.0))
	# Shoulder offset on foot.
	arm.position.x = lerpf(arm.position.x, 0.0 if v else 0.45, clampf(dt * 5.0, 0.0, 1.0))
