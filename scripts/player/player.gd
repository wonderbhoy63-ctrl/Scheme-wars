class_name Player
extends CharacterBody3D
## Mick Reid: on-foot movement, jumping and vaulting low walls, entering and
## driving vehicles, health and armour, respawning.

const WALK_SPEED := 2.8
const RUN_SPEED := 6.8
const JUMP_VELOCITY := 5.2
const GRAVITY := 18.0
const ENTER_RANGE := 4.5

var model: CharacterModel
var vehicle: Vehicle = null
## The vehicle Mick is a passenger in (taxi), or null.
var riding: Vehicle = null
var nearby_vehicle: Vehicle = null
## Somebody close enough to TALK to.
var nearby_npc: NPC = null
## A shop front close enough to go in: [door pos, kind id, name] or [].
var nearby_shop: Array = []
var at_home := false
var health := 100.0
var armour := 0.0
var max_health := 100.0
var dead := false
## Weapons Mick owns: id -> rounds (guns) or 1 (melee). Fists always.
var weapons := {"fists": 1}
var weapon := "fists"
var _aim_t := 0.0

var _shape: CollisionShape3D
var _interact_cd := 0.0
var _punch_cd := 0.0
var _scan_timer := 0.0
var _last_district := ""
## In the water (the Clyde, the canal, the docks).
var swimming := false
## A chippy/takeaway window Mick has pulled up at (in a motor), or [].
var drive_thru: Array = []
var _swim_told := false


func _ready() -> void:
	add_to_group("player")
	Game.player = self
	collision_layer = 4
	collision_mask = 1 | 2
	floor_snap_length = 0.3
	var cap := CapsuleShape3D.new()
	cap.radius = 0.33
	cap.height = 1.8
	_shape = CollisionShape3D.new()
	_shape.shape = cap
	_shape.position.y = 0.9
	add_child(_shape)
	model = CharacterModel.new()
	model.apply_look(Wardrobe.look_for(Game.outfit))
	add_child(model)


func _physics_process(dt: float) -> void:
	_interact_cd -= dt
	if dead:
		return
	if vehicle == null and riding == null and Game.city and not Game.city.solid_at(global_position):
		velocity = Vector3.ZERO
		return   # ground still loading after a teleport
	_stuck_check -= dt
	if _stuck_check <= 0.0:
		_stuck_check = 1.0
		_watch_stuck()
	if Game.in_cutscene:
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y = maxf(velocity.y - GRAVITY * dt, -45.0)
		move_and_slide()
		model.set_motion(0.0, false)
		return
	if riding:
		if not is_instance_valid(riding):
			stop_riding()
			return
		global_position = riding.global_position
		return
	if vehicle:
		_drive(dt)
	elif Game.phone_open or Game.choice_up:
		# Phone up: stand still and look at it.
		velocity.x = move_toward(velocity.x, 0.0, dt * 20.0)
		velocity.z = move_toward(velocity.z, 0.0, dt * 20.0)
		if not is_on_floor():
			velocity.y = maxf(velocity.y - GRAVITY * dt, -45.0)
		move_and_slide()
		model.set_motion(0.0, false)
	else:
		_on_foot(dt)
	_scan_timer -= dt
	if _scan_timer <= 0.0:
		_scan_timer = 0.25
		_update_district()
		model.set_scarf(Game.scarf_on())
		if vehicle == null:
			_find_nearby_vehicle()
			_find_nearby_npc()
		else:
			_find_drive_thru()


# --- On foot -------------------------------------------------------------------
func _on_foot(dt: float) -> void:
	if global_position.y < CityData.WATER_Y + 0.45 and not is_on_floor():
		_swim(dt)
		return
	if swimming:
		_stop_swimming()
	var input := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var yaw := 0.0
	if Game.camera_rig:
		yaw = Game.camera_rig.yaw
	var cam_fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var cam_right := Vector3(cos(yaw), 0, -sin(yaw))
	var dir := cam_right * input.x + cam_fwd * input.y
	var strength := minf(1.0, input.length())
	var sprint := Input.is_action_pressed("sprint")
	# On a stick, a light push walks and a full push jogs; sprint runs flat out.
	var target_speed := lerpf(WALK_SPEED, 4.6, clampf((strength - 0.6) / 0.4, 0.0, 1.0)) * strength
	if sprint:
		target_speed = RUN_SPEED * strength
	var hv := Vector3(velocity.x, 0, velocity.z)
	var desired := dir.normalized() * target_speed
	var accel := 12.0 if is_on_floor() else 2.5
	hv = hv.lerp(desired, clampf(accel * dt, 0.0, 1.0))
	velocity.x = hv.x
	velocity.z = hv.z
	if is_on_floor():
		if Input.is_action_just_pressed("jump"):
			velocity.y = JUMP_VELOCITY
			if _low_wall_ahead(hv):
				# Vault: extra lift and a push forward.
				velocity.y = 6.4
				velocity += hv.normalized() * 1.5
	else:
		velocity.y = maxf(velocity.y - GRAVITY * dt, -45.0)
	move_and_slide()
	if hv.length() > 0.3:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hv.x, -hv.z), clampf(dt * 10.0, 0.0, 1.0))
	model.set_motion(hv.length(), not is_on_floor())

	if Input.is_action_just_pressed("interact") and nearby_vehicle and _interact_cd <= 0.0:
		enter_vehicle(nearby_vehicle)
	if Input.is_action_just_pressed("talk") and not Game.hud.choice_open():
		if nearby_npc and is_instance_valid(nearby_npc):
			Encounter.talk(nearby_npc)
		elif at_home:
			home_menu()
		elif not nearby_shop.is_empty():
			Shops.open(nearby_shop)
	_punch_cd -= dt
	_aim_t -= dt
	if _aim_t <= 0.0 and WeaponData.is_gun(weapon):
		model.set_pose("")
	if Input.is_action_just_pressed("weapon_next"):
		cycle_weapon()
	var auto: bool = weapon == "smg" and Input.is_action_pressed("attack")
	if (Input.is_action_just_pressed("attack") or auto) and _punch_cd <= 0.0:
		_attack()
	if global_position.y < CityData.WATER_Y - 6.0:
		_fished_out()


func _find_drive_thru() -> void:
	drive_thru = []
	if vehicle == null or vehicle.kind() != "road" or absf(vehicle.speed) > 4.0 or Game.city == null:
		return
	var best_d := 9.0
	for sh in Game.city.shops_within(global_position, 9.0):
		if int(sh[1]) in [1, 2, 3, 4]:
			var d: float = (sh[0] as Vector3).distance_to(global_position)
			if d < best_d:
				best_d = d
				drive_thru = sh


# --- Swimming ---------------------------------------------------------------------
## Breaststroke-ish crawl along the surface. JUMP at the side climbs out.
func _swim(dt: float) -> void:
	if not swimming:
		swimming = true
		model.set_pose("swim")
		if Game.audio:
			Game.audio.play_at("splash", global_position)
		if not _swim_told:
			_swim_told = true
			Events.notify.emit("In the Clyde! Ye'll glow in the dark.\nSwim tae the side and press JUMP tae climb oot.", 4.0)
		if Game.wanted and Game.wanted.level > 0:
			Game.wanted.change_clothes()   # soakin', nae description fits
	var input := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	var yaw: float = Game.camera_rig.yaw if Game.camera_rig else 0.0
	var dir := Vector3(cos(yaw), 0, -sin(yaw)) * input.x + Vector3(-sin(yaw), 0, -cos(yaw)) * input.y
	var spd := 3.4 if Input.is_action_pressed("sprint") else 2.2
	var hv := Vector3(velocity.x, 0, velocity.z).lerp(dir.normalized() * spd * minf(1.0, input.length()), clampf(dt * 3.0, 0.0, 1.0))
	velocity.x = hv.x
	velocity.z = hv.z
	# Float with the head just above the surface, bobbing.
	var surface := CityData.WATER_Y - 0.35 + sin(Time.get_ticks_msec() * 0.003) * 0.05
	velocity.y = (surface - global_position.y) * 5.0
	move_and_slide()
	if hv.length() > 0.2:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hv.x, -hv.z), clampf(dt * 5.0, 0.0, 1.0))
	model.rotation.x = lerpf(model.rotation.x, -1.25 if hv.length() > 0.3 else -0.4, clampf(dt * 4.0, 0.0, 1.0))
	model.position.y = 0.55
	model.set_motion(hv.length() + 0.3, false)
	if Input.is_action_just_pressed("jump"):
		_climb_out()


func _climb_out() -> void:
	if Game.city == null:
		return
	var fwd := -model.global_basis.z
	fwd.y = 0.0
	var probe := global_position + fwd.normalized() * 1.5
	var land: Vector3 = Game.city.find_open_spot(Vector3(probe.x, -5.0, probe.z), 0.5, 3.5)
	if land.y < -1.0:
		Events.notify.emit("Nae way up here. Find the side (or some steps).", 2.0)
		return
	global_position = land + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	_stop_swimming()
	Events.notify.emit("Oot the water. Mingin'.", 2.0)


func _stop_swimming() -> void:
	swimming = false
	model.rotation.x = 0.0
	model.position.y = 0.0
	model.set_pose("")


func _low_wall_ahead(hv: Vector3) -> bool:
	if hv.length() < 0.5:
		return false
	var space := get_world_3d().direct_space_state
	var f := hv.normalized()
	var low := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.6, 0), global_position + Vector3(0, 0.6, 0) + f * 1.0, 1 | 2)
	var high := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.7, 0), global_position + Vector3(0, 1.7, 0) + f * 1.2, 1 | 2)
	return not space.intersect_ray(low).is_empty() and space.intersect_ray(high).is_empty()


func _find_nearby_npc() -> void:
	at_home = Game.main != null and global_position.distance_to(Game.main.home_pos) < 5.0
	nearby_shop = Game.city.shop_near(global_position, 3.2) if Game.city and not at_home else []
	nearby_npc = null
	var best_d := 2.8
	for n in get_tree().get_nodes_in_group("npc"):
		var npc: NPC = n
		if npc.down or npc.dead or npc.state == "fight" or npc.state == "flee" or npc.kind == "amber":
			continue
		var d := npc.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			nearby_npc = npc


func _find_nearby_vehicle() -> void:
	var best: Vehicle = null
	var best_d := ENTER_RANGE
	for vv in get_tree().get_nodes_in_group("vehicles"):
		var v: Vehicle = vv
		# Distance to the vehicle's centre line, so long things (buses,
		# trains, planes) can be entered from anywhere along their side.
		var half: float = maxf(0.0, float(v.def.size.z) * 0.5 - float(v.def.size.x) * 0.5)
		var axis := -v.global_basis.z
		var rel := global_position - v.global_position
		var along := clampf(rel.dot(axis), -half, half)
		var closest := v.global_position + axis * along
		var dh := Vector2(global_position.x - closest.x, global_position.z - closest.z).length()
		var d := dh + absf(global_position.y - closest.y) * 0.3
		if d < best_d:
			best_d = d
			best = v
	nearby_vehicle = best


# --- Vehicles -----------------------------------------------------------------
func enter_vehicle(v: Vehicle) -> void:
	if v.health <= 0.0:
		Events.notify.emit("That motor's knackered.", 2.0)
		return
	if v.driver != null:
		if v.driver is AIDriver and not v.has_meta("taxi"):
			_carjack(v)
		else:
			return
	if v.locked:
		if Game.hud and Game.hud.has_method("start_hotwire"):
			Game.hud.start_hotwire(v)
		return
	vehicle = v
	nearby_vehicle = null
	v.set_driver(self)
	_shape.disabled = true
	model.visible = false
	velocity = Vector3.ZERO
	if v.is_bike() and v.get_node("Model").has_meta("rider"):
		(v.get_node("Model").get_meta("rider") as Node3D).visible = true
	_interact_cd = 0.5
	Events.player_entered_vehicle.emit(v)


## Drag the driver out of a car that's being driven. They run or fight.
func _carjack(v: Vehicle) -> void:
	var d: AIDriver = v.driver
	d.release()
	d.queue_free()
	var side := v.global_basis.x
	var at := v.global_position - side * (float(v.def.size.x) * 0.5 + 1.0)
	var npc := NPC.new()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	npc.setup_kind(["worker", "punter", "granny", "ned", "student"][rng.randi() % 5], rng)
	get_tree().current_scene.add_child(npc)
	npc.global_position = Vector3(at.x, 0.3, at.z)
	npc.managed = true
	Events.crime.emit("carjack", v.global_position, self, npc)
	if npc.brave:
		npc.attack(self)
		Game.hud.say(npc.display_name, ["Ma motor! Ah'll batter ye!", "Gonnae no' dae that! Right, square go!"][rng.randi() % 2], 2.5)
	else:
		npc.flee(v.global_position)
		Game.hud.say(npc.display_name, ["Take it! Take it! It's no' even paid aff!", "Ah'm phonin' the polis!"][rng.randi() % 2], 2.5)
	v.speed = 0.0


## Sit in the back of a vehicle someone else is driving (taxis).
func ride(v: Vehicle) -> void:
	riding = v
	nearby_vehicle = null
	_shape.disabled = true
	model.visible = false
	velocity = Vector3.ZERO
	if Game.audio:
		Game.audio.play_at("door", v.global_position)
	if Game.touch:
		Game.touch._set_mode("ride")


func stop_riding() -> void:
	if riding == null:
		return
	var v := riding
	riding = null
	var side := v.global_basis.x
	var at := v.global_position - side * (float(v.def.size.x) * 0.5 + 0.9)
	if Game.city:
		at = Game.city.find_open_spot(at, 0.5, 12.0)
	global_position = Vector3(at.x, maxf(at.y, 0.0) + 0.2, at.z)
	_shape.disabled = false
	model.visible = true
	_interact_cd = 0.6
	if Game.audio:
		Game.audio.play_at("door", global_position)
	if Game.touch:
		Game.touch._set_mode("foot")


func exit_vehicle() -> void:
	if vehicle == null:
		return
	var v := vehicle
	if v.is_airborne() and v.health > 0.0:
		Events.notify.emit("Ye're up in the clouds, Mick. Land it first.", 2.5)
		return
	if v.kind() == "boat":
		# Step off onto the nearest bit of quay, if there's one close enough.
		# (find_open_spot hands back the point we gave it, y = -5, when it finds nothing.)
		var land: Vector3 = Game.city.find_open_spot(Vector3(v.global_position.x, -5.0, v.global_position.z), 0.6, 14.0) if Game.city else Vector3(0, -5, 0)
		if land.y < -1.0:
			Events.notify.emit("Get tae the side first. Ye cannae swim.", 2.5)
			return
		v.set_driver(null)
		v.speed = 0.0
		vehicle = null
		global_position = land + Vector3(0, 0.3, 0)
		_shape.disabled = false
		model.visible = true
		_interact_cd = 0.5
		Events.player_exited_vehicle.emit(v)
		return
	var size: Vector3 = v.def.size
	# UK cars: the driver sits on the right, so get out on the right if there's room.
	var spots := [v.global_basis.x * (size.x * 0.5 + 0.7), -v.global_basis.x * (size.x * 0.5 + 0.7), v.global_basis.z * (size.z * 0.5 + 1.0)]
	var exit_pos: Vector3 = v.global_position + spots[0]
	var space := get_world_3d().direct_space_state
	for s in spots:
		var q := PhysicsRayQueryParameters3D.create(v.global_position + Vector3(0, 1.0, 0), v.global_position + Vector3(0, 1.0, 0) + s, 1 | 2, [v.get_rid()])
		if space.intersect_ray(q).is_empty():
			exit_pos = v.global_position + s
			break
	if v.is_bike() and v.get_node("Model").has_meta("rider"):
		(v.get_node("Model").get_meta("rider") as Node3D).visible = false
	v.set_driver(null)
	vehicle = null
	global_position = Vector3(exit_pos.x, maxf(exit_pos.y, v.global_position.y) + 0.1, exit_pos.z)
	model.rotation.y = v.global_rotation.y
	_shape.disabled = false
	model.visible = true
	_interact_cd = 0.5
	Events.player_exited_vehicle.emit(v)


func _drive(_dt: float) -> void:
	var v := vehicle
	global_position = v.global_position
	var steer := Input.get_axis("move_left", "move_right")
	if Game.settings.steer_mode == "tilt" and OS.has_feature("mobile"):
		steer = clampf(Input.get_accelerometer().y / 5.0, -1.0, 1.0)
	v.steer_input = steer
	if v.kind() == "plane":
		# Stick back pulls up, stick forward dives; pedals/triggers are the throttle.
		v.pitch_input = Input.get_axis("move_forward", "move_back")
		v.throttle = Input.get_action_strength("accelerate")
		v.brake = Input.get_action_strength("brake")
	elif Game.using_gamepad:
		# Controller: triggers (or A/X on pads without analogue triggers) only,
		# so steering with the stick never revs the engine by accident.
		v.throttle = Input.get_action_strength("accelerate")
		v.brake = Input.get_action_strength("brake")
	else:
		v.throttle = maxf(Input.get_action_strength("accelerate"), Input.get_action_strength("move_forward"))
		v.brake = maxf(Input.get_action_strength("brake"), Input.get_action_strength("move_back"))
	v.handbrake = Input.is_action_pressed("handbrake")
	if Input.is_action_just_pressed("horn"):
		v.horn()
	if Input.is_action_just_pressed("gear"):
		v.toggle_gear()
		Events.notify.emit("Reverse" if v.gear < 0 else "Drive", 1.0)
	if Input.is_action_just_pressed("radio") and Game.radio:
		Game.radio.cycle()
	if Input.is_action_just_pressed("interact") and _interact_cd <= 0.0:
		exit_vehicle()
		return
	if Input.is_action_just_pressed("talk") and not drive_thru.is_empty() and not Game.hud.choice_open():
		v.brake = 1.0
		Shops.drive_thru(drive_thru)
	if v.global_position.y < CityData.WATER_Y - 0.5 and v.kind() != "boat":
		exit_vehicle()
		_fished_out()


var _stuck_check := 1.0
var _inside_count := 0


## Safety net: if Mick ends up inside a building's walls (or a walled-in back
## court), shove him back out to the nearest bit of street.
func _watch_stuck() -> void:
	if Game.city == null or vehicle != null or riding or Game.in_cutscene:
		_inside_count = 0
		return
	if global_position.y < -8.0 or (global_position.y < -0.6 and _under_ground()):
		# Pushed down through the pavement (it happens): straight back up.
		unstick(false)
		return
	if global_position.y < 3.0 and Game.city.inside_building(global_position):
		_inside_count += 1
		if _inside_count >= 2:
			unstick(false)
	else:
		_inside_count = 0


## Is there solid ground right above Mick's head (so he's under the street, not in the river)?
func _under_ground() -> bool:
	var p := global_position
	var ray := PhysicsRayQueryParameters3D.create(p, Vector3(p.x, 0.6, p.z), 1)
	ray.hit_back_faces = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return not hit.is_empty() and absf(float(hit.position.y)) < 0.35


func unstick(from_menu: bool) -> void:
	if vehicle != null:
		exit_vehicle()
		if vehicle != null:
			return
	var p: Vector3 = Game.city.find_open_spot(global_position, 0.6, 80.0)
	if p.distance_to(global_position) < 0.3 and from_menu:
		# Already somewhere open: nudge along the nearest road instead.
		p = Game.city.find_open_spot(global_position + global_basis.z * 6.0, 0.6, 80.0)
	global_position = p + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	swimming = false
	_inside_count = 0
	Events.notify.emit("Ye were stuck. Shoved ye back oot ontae the street." if not from_menu else "Right, ye're oot.", 2.5)


## Mick's close in Deepest Darkest Dalmuir: the close door. Save, change, kip.
func home_menu() -> void:
	Game.hud.ask("Deepest Darkest Dalmuir", ["Change clothes", "Save the game", "Get yer heid doon (sleep 8 hours)", "Leave"], _on_home_choice, 60.0)


func _on_home_choice(i: int) -> void:
	match i:
		0:
			Wardrobe.open_home()
		1:
			if SaveGame.save():
				Events.notify.emit("Game saved.", 2.0)
		2:
			if Game.wanted_level > 0:
				Events.notify.emit("Ye cannae sleep wi' the polis at the door!", 2.5)
				return
			Game.hud.fade(2.0, Color.BLACK)
			Game.skip_hours(8.0)
			health = max_health
			SaveGame.save()
			Events.notify.emit("Slept like a wean. Game saved.", 3.0)


# --- Fighting ------------------------------------------------------------------
func _attack() -> void:
	if WeaponData.is_gun(weapon):
		_shoot()
	else:
		_punch()


func _punch() -> void:
	var w: Dictionary = WeaponData.TYPES[weapon]
	_punch_cd = float(w.rate)
	if weapon == "fists":
		model.punch()
	else:
		model.swing()
	# Turn to face the nearest person in reach, then hit them.
	var best: Node3D = null
	var best_d: float = float(w.range) + 0.4
	for n in get_tree().get_nodes_in_group("npc"):
		var d := global_position.distance_to((n as Node3D).global_position)
		if d < best_d and not n.dead:
			best = n
			best_d = d
	if best:
		var to := best.global_position - global_position
		model.rotation.y = atan2(-to.x, -to.z)
		await get_tree().create_timer(0.1).timeout
		if is_instance_valid(best):
			best.take_hit(float(w.damage) * (1.25 if weapon == "fists" else 1.0), global_position, self, "punch" if weapon == "fists" else "melee")
			if weapon == "bottle":
				# Girder bottles don't last.
				weapons["bottle"] = int(weapons.get("bottle", 1)) - 1
				if Game.audio:
					Game.audio.play_at("glass", best.global_position)
				if int(weapons.get("bottle", 0)) <= 0:
					weapons.erase("bottle")
					set_weapon("fists")
	elif Game.audio:
		Game.audio.play("swing", -8.0)


## Who to shoot: the best target in front of the camera (aim assist).
func aim_target(reach: float) -> Node3D:
	var yaw: float = Game.camera_rig.yaw if Game.camera_rig else model.rotation.y
	var cam_fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var best: Node3D = null
	var best_score := -INF
	var space := get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("npc"):
		var npc: NPC = n
		if npc.dead:
			continue
		var to := npc.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > reach or d < 0.3:
			continue
		var dot := to.normalized().dot(cam_fwd)
		if dot < 0.55:
			continue
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.5, 0), npc.global_position + Vector3(0, 1.2, 0), 1)
		if not space.intersect_ray(q).is_empty():
			continue
		var score := dot * 2.0 - d / reach
		if npc.hostile_to_player or npc.state == "fight":
			score += 1.5
		if npc.down:
			score -= 2.0
		if score > best_score:
			best_score = score
			best = npc
	return best


func _shoot() -> void:
	var w: Dictionary = WeaponData.TYPES[weapon]
	_punch_cd = float(w.rate)
	var ammo: int = int(weapons.get(weapon, 0))
	if ammo <= 0:
		if Game.audio:
			Game.audio.play("empty")
		Events.notify.emit("Oot o' ammo. Swap weapon (WPN).", 1.5)
		return
	weapons[weapon] = ammo - 1
	var yaw: float = Game.camera_rig.yaw if Game.camera_rig else model.rotation.y
	var aim_dir := Vector3(-sin(yaw), 0, -cos(yaw))
	var tgt := aim_target(float(w.range))
	var muzzle := global_position + Vector3(0, 1.4, 0)
	if tgt:
		var aim_at: Vector3 = tgt.global_position + Vector3(0, 0.35 if (tgt as NPC).down else 1.15, 0)
		aim_dir = (aim_at - muzzle).normalized()
	var flat := Vector3(aim_dir.x, 0, aim_dir.z)
	if flat.length() > 0.01:
		model.rotation.y = atan2(-flat.x, -flat.z)
	muzzle += flat.normalized() * 0.6
	model.set_pose("aim")
	model.recoil()
	_aim_t = 1.2
	Combat.fire(self, muzzle, aim_dir, weapon, [get_rid()])
	Events.crime.emit("gunfire", global_position, self, null)
	Game.rumble(0.3, 0.2 if weapon == "shotgun" else 0.05, 0.08)


func set_weapon(id: String) -> void:
	weapon = id
	model.set_weapon("" if id == "fists" else id)
	if not WeaponData.is_gun(id):
		model.set_pose("")


func cycle_weapon() -> void:
	var order: Array = WeaponData.ORDER
	var i := order.find(weapon)
	for k in range(1, order.size() + 1):
		var id: String = order[(i + k) % order.size()]
		if weapons.has(id):
			set_weapon(id)
			Events.notify.emit(weapon_label(), 1.0)
			if Game.audio:
				Game.audio.play("click", -6.0)
			return


func weapon_label() -> String:
	var w: Dictionary = WeaponData.TYPES[weapon]
	if WeaponData.is_gun(weapon):
		return "%s  %d" % [w.name, int(weapons.get(weapon, 0))]
	return str(w.name)


## Pickups, shops and missions hand weapons over here.
func give_weapon(id: String, amount := 0) -> void:
	if not WeaponData.TYPES.has(id):
		return
	var had := weapons.has(id)
	if WeaponData.is_gun(id):
		var add: int = amount if amount > 0 else int(WeaponData.TYPES[id].clip) * 3
		weapons[id] = int(weapons.get(id, 0)) + add
	else:
		weapons[id] = maxi(int(weapons.get(id, 0)), 3 if id == "bottle" else 1)
	if not had and (weapon == "fists" or WeaponData.ORDER.find(id) > WeaponData.ORDER.find(weapon)):
		set_weapon(id)
	Events.notify.emit("Got: " + weapon_label() if weapon == id else "Got: " + str(WeaponData.TYPES[id].name), 2.0)


## The polis take the guns off you when you're lifted. Returns what they took.
func confiscate_guns() -> String:
	var took: Array = []
	for id in weapons.keys():
		if WeaponData.is_gun(id) or id == "knife":
			took.append(str(WeaponData.TYPES[id].name).to_lower())
			weapons.erase(id)
	set_weapon("fists")
	return ", ".join(took)

func take_damage(amount: float) -> void:
	if dead:
		return
	var absorbed := minf(armour, amount * 0.7)
	armour -= absorbed
	health -= amount - absorbed
	if health <= 0.0:
		health = 0.0
		_die()


func heal(amount: float) -> void:
	health = minf(max_health, health + amount)


func _die() -> void:
	dead = true
	if vehicle:
		exit_vehicle()
	Events.player_died.emit()
	Events.notify.emit("WASTED... well, nearly. Patched up at the Royal Infirmary.", 4.0)
	await get_tree().create_timer(2.5).timeout
	# Glasgow Royal Infirmary, up by the cathedral.
	var at: Vector3 = Game.city.find_open_spot(Game.city.geo(-4.2338, 55.8652), 0.6, 80.0)
	respawn(at + Vector3(0, 0.3, 0))
	Game.add_cash(-min(Game.cash, 100))


func respawn(at: Vector3) -> void:
	dead = false
	health = max_health
	global_position = at
	velocity = Vector3.ZERO
	Events.player_respawned.emit()


func _fished_out() -> void:
	# Climb out at the nearest bit of dry quay.
	var spot: Vector3 = Game.city.find_open_spot(global_position, 0.6, 90.0) if Game.city else global_position
	global_position = spot + Vector3(0, 0.3, 0)
	velocity = Vector3.ZERO
	Events.notify.emit("Ye fell in the Clyde! Dragged yourself out, soakin'.", 3.0)


func _update_district() -> void:
	var p := global_position
	var dname := ""
	if p.y < CityData.WATER_Y + 0.5:
		dname = "River Clyde"
	elif Game.city:
		dname = Game.city.district_at(p)
	if dname != _last_district:
		_last_district = dname
		Events.district_changed.emit(dname)


## Damage from people and bullets (see Combat).
func take_hit(amount: float, _from: Vector3, _attacker: Node, _kind: String) -> void:
	if vehicle and _kind != "bullet":
		return
	take_damage(amount)
	Game.rumble(0.5, 0.3, 0.15)
