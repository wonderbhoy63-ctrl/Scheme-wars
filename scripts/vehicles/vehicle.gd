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
## 1 = drive, -1 = reverse. In reverse the GAS pedal drives backwards and the
## BRAKE pedal stops you. (Holding BRAKE at a standstill in drive still
## creeps backwards too, as before.)
var gear := 1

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
	_brake_mat = _model.get_meta("brake_mat") if _model.has_meta("brake_mat") else null
	_siren_lights = _model.get_meta("siren", [])
	_make_smoke()


func display_name() -> String:
	return def.name


func is_bike() -> bool:
	return type_id == "motorbike"


## "road", "boat", "train" or "plane".
func kind() -> String:
	return def.get("kind", "road")


## Planes: true once the wheels are off the ground.
func is_airborne() -> bool:
	return kind() == "plane" and global_position.y > 1.5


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


func toggle_gear() -> void:
	gear = -gear
	if Game.audio:
		Game.audio.play("click", -4.0, 0.7)


func horn() -> void:
	if _horn_time <= 0.0 and Game.audio:
		Game.audio.play_at("horn", global_position, 2.0, 0.8 if float(def.size.z) > 8.0 else 1.0)
	_horn_time = 0.4


var _crash_cd := 0.0


var _beep_t := 0.0


func _physics_process(dt: float) -> void:
	_crash_cd -= dt
	if _asleep:
		return
	if global_position.y < -20.0:
		_fell_out()
		return
	# No ground loaded under us (Mick is far away, or just teleported): freeze.
	if Game.city and kind() != "boat" and not Game.city.solid_at(global_position):
		velocity = Vector3.ZERO
		return
	if gear < 0 and kind() != "plane" and kind() != "train":
		# Reverse gear: swap the pedals.
		var t := throttle
		throttle = brake
		brake = t
		# Vans and buses beep when backing up.
		if speed < -0.5 and float(def.size.z) > 5.0 and Game.audio:
			_beep_t -= dt
			if _beep_t <= 0.0:
				_beep_t = 0.9
				Game.audio.play_at("beep", global_position, -4.0)
	match kind():
		"boat":
			_boat_physics(dt)
			return
		"train":
			_train_physics(dt)
			return
		"plane":
			_plane_physics(dt)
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
		velocity.y = maxf(velocity.y - 22.0 * dt, -45.0)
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

	if abs_speed > 2.5:
		_run_over(fwd, abs_speed)

	# Fell in the Clyde.
	if global_position.y < CityData.WATER_Y - 1.0:
		health = 0.0
		speed *= 0.9

	# Parked and settled: stop processing until something happens.
	if driver == null and _vel_h.length() < 0.05 and _push.length() < 0.05 and is_on_floor():
		_asleep = true
	_update_visuals(dt, turn_rate)


## Folk in the way get knocked flying (and Mick, if a car hits him on foot).
var _hit_cd := {}
func _run_over(fwd: Vector3, abs_speed: float) -> void:
	var half_w: float = float(def.size.x) * 0.5 + 0.35
	var half_l: float = float(def.size.z) * 0.5 + 0.5
	var right := Vector3(-fwd.z, 0, fwd.x)
	var pos := global_position
	var people: Array = get_tree().get_nodes_in_group("npc")
	if Game.player and Game.player.vehicle == null and Game.player.riding == null:
		people.append(Game.player)
	for n in people:
		if n == driver:
			continue
		var who: Node3D = n
		var rel := who.global_position - pos
		if absf(rel.y) > 2.0:
			continue
		var along := rel.dot(fwd) * signf(speed)
		if along < half_l * 0.2 or along > half_l:
			continue
		if absf(rel.dot(right)) > half_w:
			continue
		var id := who.get_instance_id()
		var now := Time.get_ticks_msec()
		if _hit_cd.get(id, 0) > now:
			continue
		_hit_cd[id] = now + 1200
		var dmg := abs_speed * abs_speed * 0.35 + abs_speed * 1.5
		if Game.audio:
			Game.audio.play_at("thud", who.global_position, 4.0)
		if who is NPC:
			var npc: NPC = who
			if npc.dead:
				continue
			npc.velocity += fwd * signf(speed) * abs_speed * 0.6 + Vector3(0, abs_speed * 0.25, 0)
			npc.take_hit(dmg, pos, driver if driver else self, "car")
		elif who.has_method("take_hit"):
			who.take_hit(dmg * 0.5, pos, self, "car")
			(who as CharacterBody3D).velocity += fwd * signf(speed) * abs_speed * 0.5 + Vector3(0, 4.0, 0)
		speed *= 0.85


## Fell through the world (shoved under by a bad overlap): put the player's
## motor back on a road, quietly bin anyone else's.
func _fell_out() -> void:
	if Game.city == null:
		return
	var p: Vector3 = Game.city.find_open_spot(Vector3(global_position.x, 0.0, global_position.z), 2.0, 120.0)
	global_position = p + Vector3(0, 0.6, 0)
	velocity = Vector3.ZERO
	_vel_h = Vector3.ZERO
	speed = 0.0
	if driver != null and driver == Game.player:
		Events.notify.emit("The motor fell through the road. Glasgow Council, eh?", 2.5)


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



# ==============================================================================
# Boats, trains and planes
# ==============================================================================

## Throttle/brake into speed, shared by the special vehicles.
func _engine(dt: float, max_fwd: float, max_rev: float) -> void:
	if health <= 0.0:
		throttle = 0.0
	if throttle > 0.05:
		if speed < -0.5:
			speed += def.brake * throttle * dt
		else:
			speed += def.accel * throttle * dt * (1.0 - clampf(speed / max_fwd, 0.0, 1.0) * 0.6)
	if brake > 0.05:
		if speed > 0.5:
			speed -= def.brake * brake * dt
		else:
			speed -= def.accel * 0.5 * brake * dt
	if throttle <= 0.05 and brake <= 0.05:
		speed = move_toward(speed, 0.0, def.coast * dt)
	speed = clampf(speed, -max_rev, max_fwd)


func _hit_things_ahead(fwd: Vector3, reach: float) -> void:
	# Big heavy things (trains) shove cars and people out the way.
	if absf(speed) < 1.0:
		return
	var front := global_position + fwd * signf(speed) * reach
	for n in get_tree().get_nodes_in_group("vehicles"):
		var o: Vehicle = n
		if o == self or o.kind() != "road":
			continue
		if o.global_position.distance_to(front) < 4.0:
			o.apply_push(fwd * speed * 1.4 + Vector3(0, 0, 0))
			o.take_damage(absf(speed) * 4.0)
			if Game.audio and _crash_cd <= 0.0:
				_crash_cd = 0.5
				Game.audio.play_at("crash", o.global_position, 6.0)
	for n in get_tree().get_nodes_in_group("npc"):
		var npc: NPC = n
		if npc.global_position.distance_to(front) < 3.0:
			npc.hit(global_position)


# --- Boat: floats on the river, slides about, can't climb out onto land. ------
var _bob_t := 0.0

func _boat_physics(dt: float) -> void:
	_engine(dt, def.max_speed, def.max_speed * 0.35)
	_steer = move_toward(_steer, steer_input, dt * 3.0)
	var turn: float = _steer * def.turn * clampf(absf(speed) / 4.0, 0.25, 1.0) * (signf(speed) if absf(speed) > 0.3 else 1.0)
	rotate_y(-turn * dt)
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_vel_h = _vel_h.lerp(fwd * speed, clampf(def.grip * dt, 0.0, 1.0))
	_bob_t += dt
	var surface := CityData.WATER_Y + 0.05 + sin(_bob_t * 1.7) * 0.06
	velocity = Vector3(_vel_h.x + _push.x, (surface - global_position.y) * 6.0, _vel_h.z + _push.z)
	move_and_slide()
	_push = _push.move_toward(Vector3.ZERO, 6.0 * dt)
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		n.y = 0.0
		if n.length() < 0.1:
			continue
		n = n.normalized()
		var impact := -_vel_h.dot(n)
		if impact > 2.0:
			take_damage(impact * 1.2)
			if Game.audio and _crash_cd <= 0.0:
				_crash_cd = 0.4
				Game.audio.play_at("thud", global_position, 2.0, 0.7)
			_vel_h = _vel_h.bounce(n) * 0.4
			speed = _vel_h.dot(fwd)
	if driver == null and absf(speed) < 0.05 and _push.length() < 0.05:
		speed = 0.0
	var body: Node3D = _model.get_meta("body")
	body.rotation.x = lerpf(body.rotation.x, clampf(speed / def.max_speed, 0.0, 1.0) * 0.12 + sin(_bob_t * 1.3) * 0.02, dt * 3.0)
	body.rotation.z = lerpf(body.rotation.z, clampf(turn * speed * 0.02, -0.2, 0.2) + sin(_bob_t * 1.1) * 0.03, dt * 3.0)
	var wk: Node3D = _model.get_meta("wake") if _model.has_meta("wake") else null
	if wk:
		wk.visible = speed > 4.0


# --- Train: follows the real railway lines. ----------------------------------
var rail_line := -1
var rail_s := 0.0
var rail_dir := 1      # +1 = facing along the line's point order, -1 = against

## Put the train on the nearest track to its position. Returns false if none.
func snap_to_rails() -> bool:
	RailNet.load_net()
	var n := RailNet.nearest(Vector2(global_position.x, global_position.z), 60.0)
	if n.is_empty():
		return false
	rail_line = n[0]
	rail_s = n[1]
	var smp := RailNet.sample(rail_line, rail_s)
	var t: Vector2 = smp[1]
	var f := -global_basis.z
	rail_dir = 1 if Vector2(f.x, f.z).dot(t) >= 0.0 else -1
	_place_on_rails()
	return true


func _place_on_rails() -> void:
	var smp := RailNet.sample(rail_line, rail_s)
	var p: Vector2 = smp[0]
	var t: Vector2 = smp[1] * float(rail_dir)
	global_position = Vector3(p.x, 0.0, p.y)
	rotation = Vector3(0, atan2(-t.x, -t.y), 0)


func _train_physics(dt: float) -> void:
	if rail_line < 0:
		if not snap_to_rails():
			return
	_engine(dt, def.max_speed, def.max_speed * 0.5)
	if absf(speed) < 0.001 and driver == null:
		return
	rail_s += speed * float(rail_dir) * dt
	var len := RailNet.length_of(rail_line)
	if rail_s < 0.0 or rail_s > len:
		var at_end := 1 if rail_s > len else 0
		var smp := RailNet.sample(rail_line, clampf(rail_s, 0.0, len))
		var heading: Vector2 = smp[1] * (1.0 if at_end == 1 else -1.0)
		var nxt := RailNet.next_line(rail_line, at_end, heading, steer_input * signf(speed))
		if nxt.is_empty():
			# Buffer stop.
			rail_s = clampf(rail_s, 0.0, len)
			if absf(speed) > 4.0:
				take_damage(absf(speed) * 3.0)
				if Game.audio:
					Game.audio.play_at("crash", global_position, 6.0)
			speed = 0.0
		else:
			var over := absf(rail_s - (len if at_end == 1 else 0.0))
			var travel_sign := 1 if speed >= 0.0 else -1
			rail_line = nxt[0]
			# Direction the train is now moving along the new line.
			var move_dir: int = nxt[2]
			rail_dir = move_dir * travel_sign
			rail_s = float(nxt[1]) + over * float(move_dir)
	_place_on_rails()
	var fwd := -global_basis.z
	_hit_things_ahead(Vector3(fwd.x, 0, fwd.z).normalized(), def.size.z * 0.5 + 1.0)


# --- Plane: arcade flight. Stick pitches and banks, pedals are the throttle. ---
var pitch_input := 0.0   # +1 = pull up
var _pitch := 0.0
var _roll := 0.0
var _vy := 0.0
const TAKEOFF_SPEED := 42.0
const CEILING := 900.0

func _plane_physics(dt: float) -> void:
	var dead := health <= 0.0
	_engine(dt, def.max_speed, 4.0)
	var airborne := global_position.y > 0.6
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_steer = move_toward(_steer, steer_input, dt * 2.0)
	if not airborne:
		# Taxiing: steer like a slow car, lift off once fast enough and pulling up.
		var turn: float = _steer * 0.8 * clampf(absf(speed) / 6.0, 0.0, 1.0) * (1.0 - clampf(speed / def.max_speed, 0.0, 0.8))
		rotate_y(-turn * dt)
		_roll = lerpf(_roll, 0.0, dt * 4.0)
		_pitch = lerpf(_pitch, 0.0, dt * 3.0)
		_vy = 0.0
		if speed > TAKEOFF_SPEED and pitch_input > 0.2 and not dead:
			_pitch = 0.12
			_vy = 3.0
	else:
		# Flying: bank to turn; below stall speed the nose drops.
		_roll = lerpf(_roll, _steer * 0.75, dt * 1.8)
		_pitch = clampf(_pitch + pitch_input * 0.7 * dt, -0.6, 0.45)
		_pitch = lerpf(_pitch, 0.0, dt * 0.25)
		rotate_y(-_roll * 0.55 * dt)
		var lift := clampf((speed - TAKEOFF_SPEED * 0.8) / 15.0, 0.0, 1.0)
		var want_vy := clampf(sin(_pitch) * speed * lift, -45.0, 20.0) - (1.0 - lift) * 14.0
		if dead:
			want_vy = -18.0
			_pitch = lerpf(_pitch, -0.5, dt)
		_vy = lerpf(_vy, want_vy, dt * 1.5)
		if global_position.y > CEILING and _vy > 0.0:
			_vy = 0.0
		speed -= sin(_pitch) * 9.8 * dt * 0.4   # climbing costs speed, diving gains it
	fwd = -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	_vel_h = fwd * speed
	velocity = Vector3(_vel_h.x, _vy, _vel_h.z)
	if not airborne and _vy <= 0.0:
		velocity.y = -2.0 if global_position.y > 0.05 else 0.0
	move_and_slide()
	# Touchdown, or a crash.
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var n := c.get_normal()
		var hard := velocity.length() > 12.0 and (n.y < 0.7 or _vy < -7.0 or absf(_roll) > 0.5)
		if hard and airborne:
			_plane_crash()
			return
		if n.y < 0.7 and absf(speed) > 3.0:
			take_damage(absf(speed) * 2.0)
			speed *= 0.3
	if global_position.y < 0.0 and (not is_on_floor() or not airborne):
		global_position.y = 0.0   # taxiing planes stay on the tarmac
	if global_position.y < CityData.WATER_Y + 0.2:
		_plane_crash()
		return
	var body: Node3D = _model.get_meta("body")
	body.rotation.x = lerpf(body.rotation.x, _pitch, dt * 6.0)
	body.rotation.z = lerpf(body.rotation.z, -_roll, dt * 6.0)
	for prop in _model.get_meta("props", []):
		(prop as Node3D).rotate_object_local(Vector3.FORWARD, dt * (8.0 + throttle * 40.0))
	var gear: Node3D = _model.get_meta("gear") if _model.has_meta("gear") else null
	if gear:
		gear.visible = global_position.y < 60.0


func _plane_crash() -> void:
	if health > 0.0:
		take_damage(health)
	speed = 0.0
	_vy = 0.0
	if Game.audio:
		Game.audio.play_at("crash", global_position, 10.0, 0.6)
	Game.rumble(1.0, 1.0, 0.8)
	if driver and driver == Game.player:
		Events.notify.emit("WASTED\nThat's no' how ye land.", 3.0)
		driver.call_deferred("exit_vehicle")
