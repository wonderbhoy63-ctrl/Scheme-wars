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
		elif walk_to != Vector3.INF and Vector2(global_position.x - walk_to.x, global_position.z - walk_to.z).length() > 0.3:
			var to := walk_to - global_position
			to.y = 0
			hv = to.normalized() * 1.6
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
