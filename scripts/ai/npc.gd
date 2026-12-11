class_name NPC
extends CharacterBody3D
## A person on the street: pedestrians, neds, goths, football fans, grannies,
## the polis, the Track Safe team, mission characters.
##
## Brain (simple state machine):
##   walk   - stroll along the pavement (RoadNet), or to walk_to if set
##   idle   - stand about (faces `face` if set)
##   flee   - run away from flee_from
##   cower  - crouch with hands over head (grannies, when shots go off)
##   phone  - stand on the phone to the polis, then report the crime
##   fight  - chase `target` and attack it (fists/weapon), or shoot if armed
##   down   - knocked out; gets up after a while (or stays down if scripted)
##   dead   - dead; fades away after a while
## Reactions come from Events: gunshots and crimes nearby.

signal knocked_down
signal died

const RUN_SPEED := 5.0
const FLEE_SPEED := 5.6

var model: CharacterModel
var display_name := "PUNTER"
var kind := "punter"
var health := 100.0
var max_health := 100.0
var brave := false          # fights back instead of running
var weapon := "fists"
var hostile_to_player := false
var one_punch := false      # scripted: any hit knocks them down (missions)
var managed := false        # spawned by PedManager (it despawns us)

var state := "idle"
var walk_to: Vector3 = Vector3.INF
var face: Node3D = null
var down := false
var dead := false
var flee_from: Vector3 = Vector3.INF
var target: Node3D = null
var walk_speed := 1.4

# Pavement walking (RoadNet).
var ped_edge := -1
var ped_s := 0.0
var ped_dir := 1
var ped_side := 1

## Running about in a panic round this point (e.g. when on fire).
var panic_center: Vector3 = Vector3.INF
var _panic_t := 0.0
var _fire: Node3D = null
var _gravity := 18.0
var _state_t := 0.0
var _attack_cd := 0.0
var _gave_up_t := 0.0
var _reported := false
var _rng := RandomNumberGenerator.new()
var _think := 0.0
var _shape: CollisionShape3D


func setup(jacket: Color, trousers: Color, name_: String) -> void:
	display_name = name_
	model = CharacterModel.new()
	model.apply_look({"jacket": jacket, "trousers": trousers, "beard": false})
	add_child(model)


## A random person of the given kind (see CharacterModel.random_look).
func setup_kind(p_kind: String, rng: RandomNumberGenerator) -> void:
	kind = p_kind
	_rng.seed = rng.randi()
	model = CharacterModel.new()
	model.apply_look(CharacterModel.random_look(kind, _rng))
	add_child(model)
	match kind:
		"ned":
			brave = true
			health = 80.0
			display_name = "NED"
			weapon = ["fists", "fists", "bottle", "knife"][_rng.randi() % 4]
			walk_speed = 1.6
		"clovers", "sevco":
			brave = _rng.randf() < 0.6
			display_name = "FAN"
		"goth":
			display_name = "GOTH"
			walk_speed = 1.1
		"granny":
			display_name = "GRANNY"
			walk_speed = 0.9
			health = 60.0
		"police":
			brave = true
			health = 130.0
			display_name = "POLIS"
			weapon = "fists"
			walk_speed = 1.5
		"track_safe":
			brave = true
			display_name = "TRACK SAFE"
		"worker":
			brave = _rng.randf() < 0.4
			display_name = "WORKIE"
		"student":
			display_name = "STUDENT"
		"stag":
			brave = true
			display_name = "STAG"
		_:
			brave = _rng.randf() < 0.15
	max_health = health
	if model:
		model.set_weapon("")


func _ready() -> void:
	add_to_group("npc")
	if kind == "police":
		add_to_group("police")
	collision_layer = 4
	collision_mask = 1 | 2
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_shape = cs
	if model == null:
		model = CharacterModel.new()
		add_child(model)
	if not model.look.has("scarf"):
		model.set_scarf(false)
	Events.gunshot.connect(_on_gunshot)
	Events.crime.connect(_on_crime)
	if state == "idle" and ped_edge >= 0:
		state = "walk"


# =============================================================================
# Movement
# =============================================================================
func _physics_process(dt: float) -> void:
	if Game.city and not Game.city.solid_at(global_position):
		velocity = Vector3.ZERO
		return   # no ground loaded here yet
	if global_position.y < -20.0 and Game.city:
		# Fell out of the world: back up onto the street.
		global_position = Game.city.find_open_spot(Vector3(global_position.x, 0.0, global_position.z), 0.6, 80.0) + Vector3(0, 0.3, 0)
		velocity = Vector3.ZERO
		return
	_state_t += dt
	_attack_cd -= dt
	if dead:
		return
	var far: bool = Game.player != null and global_position.distance_squared_to(Game.player.global_position) > 90.0 * 90.0
	var hv := Vector3.ZERO
	if not down:
		_think -= dt
		if _think <= 0.0:
			_think = 0.25
			_update_brain()
		hv = _desired_velocity(dt)
	if far:
		# Cheap update far away: no collisions.
		global_position += hv * dt
		global_position.y = 0.0
	else:
		velocity.x = hv.x
		velocity.z = hv.z
		if not is_on_floor():
			velocity.y = maxf(velocity.y - _gravity * dt, -40.0)
		else:
			velocity.y = -0.5
		move_and_slide()
	if down:
		return
	if hv.length() > 0.1:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(-hv.x, -hv.z), dt * 8.0)
	else:
		var look_at_node: Node3D = target if state == "fight" and target else face
		if look_at_node and is_instance_valid(look_at_node):
			var d := look_at_node.global_position - global_position
			model.rotation.y = lerp_angle(model.rotation.y, atan2(-d.x, -d.z), dt * 6.0)
	model.set_motion(hv.length(), false)


func _desired_velocity(dt: float) -> Vector3:
	var pos := global_position
	if panic_center != Vector3.INF:
		_panic_t -= dt
		if _panic_t <= 0.0 or walk_to == Vector3.INF or _flat(pos, walk_to) < 0.8:
			_panic_t = randf_range(0.6, 1.4)
			walk_to = panic_center + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
		return _toward(walk_to, 4.2)
	match state:
		"flee":
			if flee_from == Vector3.INF:
				return Vector3.ZERO
			var away := pos - flee_from
			away.y = 0.0
			if away.length() < 0.1:
				away = Vector3(randf() - 0.5, 0, randf() - 0.5)
			# Follow the pavement direction that leads away if there is one.
			return away.normalized() * FLEE_SPEED
		"fight":
			if target == null or not is_instance_valid(target):
				return Vector3.ZERO
			var d := _flat(pos, target.global_position)
			if WeaponData.is_gun(weapon):
				# Keep a distance and shoot.
				if d > 14.0:
					return _toward(target.global_position, RUN_SPEED)
				if d < 5.0:
					return (pos - target.global_position).normalized() * 2.0 * Vector3(1, 0, 1)
				return Vector3.ZERO
			if d > 1.3:
				return _toward(target.global_position, RUN_SPEED)
			return Vector3.ZERO
		"walk":
			if walk_to != Vector3.INF:
				if _flat(pos, walk_to) > 0.3:
					return _toward(walk_to, walk_speed)
				return Vector3.ZERO
			return _pavement_walk(dt)
		"idle", "phone", "cower":
			if walk_to != Vector3.INF and _flat(pos, walk_to) > 0.3:
				return _toward(walk_to, walk_speed)
			return Vector3.ZERO
	return Vector3.ZERO


func _pavement_walk(dt: float) -> Vector3:
	if ped_edge < 0 or not RoadNet.loaded:
		return Vector3.ZERO
	ped_s += walk_speed * dt * float(ped_dir)
	var len := RoadNet.length(ped_edge)
	if ped_s < 0.0 or ped_s > len:
		var node := RoadNet.end_node(ped_edge, ped_dir)
		var nxt := RoadNet.next_edge(node, ped_edge, Vector2.INF, _rng, true)
		if nxt.is_empty():
			ped_dir = -ped_dir
			ped_s = clampf(ped_s, 0.0, len)
		else:
			var old_side := ped_side
			ped_edge = nxt[0]
			ped_dir = nxt[1]
			ped_s = 0.0 if ped_dir > 0 else RoadNet.length(ped_edge)
			ped_side = old_side * (1 if ped_dir > 0 else -1) if _rng.randf() < 0.8 else -old_side
	var tgt := RoadNet.pavement_point(ped_edge, ped_s + float(ped_dir) * 1.5, ped_side)
	return _toward(tgt, walk_speed)


func _toward(p: Vector3, speed: float) -> Vector3:
	var to := p - global_position
	to.y = 0.0
	if to.length() < 0.05:
		return Vector3.ZERO
	return to.normalized() * speed


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# =============================================================================
# Brain
# =============================================================================
func _update_brain() -> void:
	match state:
		"flee":
			if flee_from == Vector3.INF or _flat(global_position, flee_from) > 60.0 or _state_t > 14.0:
				_set_state("walk")
				flee_from = Vector3.INF
		"cower":
			if _state_t > 6.0:
				_set_state("flee")
		"phone":
			model.set_pose("phone")
			if _state_t > 5.0:
				if not _reported and Game.wanted:
					_reported = true
					Game.wanted.report(_pending_crime, global_position)
				model.set_pose("")
				_set_state("flee")
		"fight":
			_fight_think()


var _pending_crime := ""
var _provoked := false

func _set_state(s: String) -> void:
	state = s
	_state_t = 0.0
	if s != "phone" and s != "cower" and model:
		model.set_pose("aim" if s == "fight" and WeaponData.is_gun(weapon) else "")
	if s == "cower":
		model.set_pose("cower")


func _fight_think() -> void:
	if target == null or not is_instance_valid(target) or target.get("dead") == true:
		target = null
		hostile_to_player = false
		_set_state("walk")
		return
	var d := _flat(global_position, target.global_position)
	# Give up if they get away.
	if d > 70.0:
		_gave_up_t += 0.25
		if _gave_up_t > 4.0:
			target = null
			hostile_to_player = false
			_set_state("walk")
			return
	else:
		_gave_up_t = 0.0
	# A player in a car: back off unless armed.
	if target == Game.player and Game.player.vehicle and not WeaponData.is_gun(weapon):
		if d < 6.0:
			flee_from = target.global_position
			_set_state("flee")
		return
	if _attack_cd > 0.0:
		return
	# The polis try to lift you at low stars rather than batter you.
	if kind == "police" and weapon == "fists" and target == Game.player and Game.wanted_level <= 2 and not _provoked:
		return
	var w: Dictionary = WeaponData.TYPES[weapon]
	if WeaponData.is_gun(weapon):
		if d < float(w.range) * 0.8 and _can_see(target):
			_attack_cd = float(w.rate) * (2.5 if kind == "police" else 3.0) + randf() * 0.4
			model.recoil()
			var muzzle := global_position + Vector3(0, 1.45, 0) + _fwd() * 0.6
			var aim := (target.global_position + Vector3(0, 1.1, 0) - muzzle).normalized()
			# NPCs are worse shots than Mick.
			aim = (aim + Vector3(randf_range(-0.06, 0.06), randf_range(-0.03, 0.03), randf_range(-0.06, 0.06))).normalized()
			Combat.fire(self, muzzle, aim, weapon, [get_rid()])
	elif d < float(w.range):
		_attack_cd = float(w.rate) * 1.8 + randf() * 0.3
		if weapon == "fists":
			model.punch()
		else:
			model.swing()
		var dmg: float = float(w.damage) * (0.6 if target == Game.player else 1.0)
		var to := target.global_position - global_position
		model.rotation.y = atan2(-to.x, -to.z)
		Combat.melee(self, to.normalized(), float(w.range) + 0.2, dmg, "punch" if weapon == "fists" else "melee")
		if Game.audio:
			Game.audio.play_at("hit" if randf() < 0.7 else "swing", global_position, 0.0, randf_range(0.9, 1.1))


func _fwd() -> Vector3:
	return -model.global_basis.z


func _can_see(n: Node3D) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 1.6, 0), n.global_position + Vector3(0, 1.3, 0), 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Make this person go for someone.
func attack(who: Node3D) -> void:
	if dead or down:
		return
	target = who
	if who == Game.player:
		hostile_to_player = true
	_gave_up_t = 0.0
	walk_to = Vector3.INF
	_set_state("fight")


func flee(from: Vector3) -> void:
	if dead or down or state == "fight":
		return
	flee_from = from
	walk_to = Vector3.INF
	_set_state("flee")


# =============================================================================
# Reactions
# =============================================================================
func _on_gunshot(pos: Vector3, shooter: Node) -> void:
	if dead or down or shooter == self or state == "fight":
		return
	var d := _flat(global_position, pos)
	if d > 45.0:
		return
	if kind == "police":
		if shooter == Game.player:
			attack(Game.player)
		return
	if kind == "granny" and d < 20.0:
		_set_state("cower")
		return
	if brave and d < 12.0 and shooter is Node3D and not WeaponData.is_gun(weapon):
		flee(pos)
		return
	if not _reported and _rng.randf() < 0.25 and d > 15.0:
		_pending_crime = "gunfire"
		_set_state("phone")
		return
	flee(pos)


func _on_crime(kind_: String, pos: Vector3, offender: Node, victim: Node) -> void:
	if dead or down or offender == self or victim == self:
		return
	var d := _flat(global_position, pos)
	if d > 30.0:
		return
	if kind == "police":
		if offender == Game.player and _can_see(Game.player):
			Game.wanted.report(kind_, pos, true)
			attack(Game.player)
		return
	if state == "fight" or state == "phone":
		return
	# Mates of the victim, and some of the hard cases, wade in.
	if brave and offender is Node3D and d < 12.0 and _rng.randf() < 0.5:
		attack(offender)
		return
	if not _reported and _rng.randf() < 0.35:
		_pending_crime = kind_
		_set_state("phone")
		return
	flee(pos)


## Damage from anything. kind: punch, melee, bullet, car, fall.
func take_hit(amount: float, from: Vector3, attacker: Node, kind_: String) -> void:
	if dead:
		return
	if Game.settings.get("reduced_violence", false) and kind_ == "bullet":
		amount *= 1.0
	health -= amount
	if Game.audio and kind_ != "bullet":
		Game.audio.play_at("hit", global_position, 0.0, randf_range(0.85, 1.1))
	# Report the crime (the wanted system decides who saw it).
	if attacker == Game.player:
		_provoked = true
		var crime := "assault" if kind_ == "punch" else "assault_weapon"
		if kind == "police":
			crime = "cop_assault"
		if health <= 0.0 and kind_ != "punch":
			crime = "cop_murder" if kind == "police" else "murder"
		Events.crime.emit(crime, global_position, attacker, self)
	if one_punch:
		health = maxf(health, 1.0)
		_knock_down(from)
		return
	if health <= 0.0:
		if kind_ == "punch" and not dead:
			_knock_down(from, 10.0)
		else:
			_die(from, attacker)
		return
	# Hurt but standing: fight back or run.
	if attacker is Node3D and attacker != self:
		if brave or kind == "police":
			attack(attacker)
		elif kind == "granny":
			_set_state("cower")
		else:
			flee(from)
	if kind_ == "car" and amount > 15.0:
		_knock_down(from, 4.0)


## Old API: knocked over by a punch from direction `from`.
func hit(from: Vector3) -> void:
	take_hit(15.0, from, Game.player, "punch")


func _knock_down(from: Vector3, get_up_after := -1.0) -> void:
	if down:
		return
	down = true
	var away := global_position - from
	away.y = 0
	var tw := create_tween().set_parallel()
	model.rotation.y = atan2(away.x, away.z)
	tw.tween_property(model, "rotation:x", -PI * 0.47, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(self, "global_position", global_position + away.normalized() * 1.2, 0.35)
	model.set_pose("down")
	Game.rumble(0.6, 0.4, 0.2)
	knocked_down.emit()
	if get_up_after > 0.0:
		await get_tree().create_timer(get_up_after).timeout
		if is_instance_valid(self) and not dead:
			health = max_health * 0.4
			await _get_up()
			flee(Game.player.global_position if Game.player else global_position)


func _get_up() -> void:
	var tw := create_tween()
	tw.tween_property(model, "rotation:x", 0.0, 0.5)
	await tw.finished
	down = false
	model.set_pose("")


## Get back up and leg it, then vanish (scripted scenes).
func get_up_and_flee(from: Vector3) -> void:
	await _get_up()
	flee(from)
	await get_tree().create_timer(8.0).timeout
	if is_instance_valid(self) and not managed:
		queue_free()


func _die(from: Vector3, killer: Node) -> void:
	if dead:
		return
	dead = true
	down = true
	health = 0.0
	remove_from_group("npc")
	remove_from_group("police")
	collision_layer = 0
	var away := global_position - from
	away.y = 0
	model.rotation.y = atan2(away.x, away.z)
	model.set_pose("down")
	model.set_weapon("")
	var tw := create_tween().set_parallel()
	tw.tween_property(model, "rotation:x", -PI * 0.5, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(model, "position:y", 0.12, 0.4)
	if not Game.settings.get("reduced_violence", false):
		_blood_pool()
	died.emit()
	Events.npc_died.emit(self, killer)
	# Drop some cash (and the polis drop their gun).
	if killer == Game.player:
		var cash := _rng.randi_range(5, 60)
		Pickup.spawn(get_parent(), global_position + Vector3(0.6, 0, 0.3), "cash", cash)
		if kind == "police" and weapon == "pistol":
			Pickup.spawn(get_parent(), global_position + Vector3(-0.5, 0, 0.2), "pistol", 12)
	await get_tree().create_timer(25.0).timeout
	if is_instance_valid(self):
		queue_free()


func _blood_pool() -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.6
	cm.bottom_radius = 0.6
	cm.height = 0.01
	cm.radial_segments = 12
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.3, 0.0, 0.0)
	m.roughness = 0.1
	mi.material_override = m
	mi.position = Vector3(0, 0.03, 0)
	mi.scale = Vector3(0.2, 1, 0.2)
	add_child(mi)
	create_tween().tween_property(mi, "scale", Vector3(1.4, 1, 1.0), 4.0)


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
