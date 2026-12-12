class_name Mick
extends Person
## Mick Reid: bearded, Dalmuir, Clovers daft. Moves with the stick, punches,
## shoots, nicks motors.

const GUNS := ["pistol", "smg", "shotgun", "rocket", "flamer"]
const GUN_NAMES := {"fists": "Fists", "pistol": "Pistol", "smg": "Uzi", "shotgun": "Shotgun", "rocket": "Rocket launcher", "flamer": "Flamethrower"}
const COOL := {"pistol": 0.32, "smg": 0.08, "shotgun": 0.75, "rocket": 1.1, "flamer": 0.07}

var car: Car = null
var riding: Node2D = null       # in a taxi, bus, train or plane
var weapons := {"fists": 1}     # weapon -> ammo (fists: 1)
var armour := 0.0
var jump_t := 0.0               # >0 while in the air
const JUMP_TIME := 0.6
var _was_high := false
var _high_talk := 0.0
var _regen := 0.0


func _ready() -> void:
	super._ready()
	display_name = "MICK"
	max_health = 100.0
	health = 100.0
	look = {
		"jacket": Color(0.12, 0.42, 0.22), "trousers": Color(0.14, 0.15, 0.2),
		"skin": Color(0.95, 0.78, 0.66), "hair": Color(0.3, 0.19, 0.11), "beard": true,
		"hair_style": "short", "build": 1.05,
	}
	z_index = 9     # always on top of trees and cranes so ye can see him


func input_dir() -> Vector2:
	return Input.get_vector("left", "right", "up", "down")


func _physics_process(dt: float) -> void:
	if riding:
		if is_instance_valid(riding):
			global_position = riding.global_position
		if Input.is_action_just_pressed("enter"):
			Game.main.ride_out()
		elif Input.is_action_just_pressed("taxi"):
			Game.main.ride_skip()
		return
	if car:
		global_position = car.global_position
		if Input.is_action_just_pressed("enter"):
			exit_car()
		elif Input.is_action_just_pressed("radio") and Game.main.radio:
			Game.main.radio.next()
		return
	if dead:
		return
	var dir := input_dir()
	if Game.high_t > 0.0:
		_fly(dir, dt)
		return
	elif _was_high:
		_come_down()
	var running := Input.is_action_pressed("run") or Game.run_on or dir.length() > 0.8
	if jump_t > 0.0:
		# In the air: keep the run-up, a wee bit of steering.
		jump_t -= dt
		velocity = velocity.lerp(dir * velocity.length(), clampf(dt * 2.0, 0.0, 1.0)) if dir.length() > 0.1 else velocity
		move_and_slide()
		_phase += dt * 4.0
		if jump_t <= 0.0:
			jump_t = 0.0
			collision_mask = 1 | 2
			Game.main.dust(global_position)
		return
	if Input.is_action_just_pressed("jump") and not down and not swimming:
		jump_t = JUMP_TIME
		velocity = (velocity if velocity.length() > 0.5 else Vector2.from_angle(facing) * 2.0) * 1.25
		collision_mask = 1          # clear o' cars and folk while airborne
		Game.main.sfx("swing")
		return
	move_toward_dir(dir, 7.4 if running else 3.0, dt)
	if running and velocity.length() > 5.0 and Engine.get_physics_frames() % 9 == 0:
		Game.main.dust(global_position - velocity.normalized() * 0.4)
	if Input.is_action_just_pressed("punch"):
		if weapon in GUNS:
			shoot()
		else:
			punch()
	if Input.is_action_pressed("shoot") or (Input.is_action_pressed("punch") and weapon in ["smg", "flamer"]):
		shoot()
	if Input.is_action_just_pressed("weapon"):
		next_weapon()
	if Input.is_action_just_pressed("enter"):
		try_enter()
	if Input.is_action_just_pressed("taxi"):
		if Game.main.night_life.dealer_near():
			Game.main.night_life.buy()
		elif Game.main.transit.here() != "":
			Game.main.transit.use_here()
		else:
			Game.main.taxi.hail()
	if Input.is_action_just_pressed("phone"):
		Game.main.phone.open()
	_regen += dt
	if _regen > 1.0:
		_regen = 0.0
		if health < max_health * 0.6 and not down:
			health += 1.0


## Away wi' it on the Space Dust: float over the rooftops.
func _fly(dir: Vector2, dt: float) -> void:
	if not _was_high:
		_was_high = true
		collision_mask = 0
		_high_talk = 2.0
	velocity = velocity.move_toward(dir * 17.0, 40.0 * dt)
	if dir.length() > 0.1:
		facing = lerp_angle(facing, dir.angle(), clampf(8.0 * dt, 0.0, 1.0))
	global_position += velocity * dt
	_phase += velocity.length() * dt
	swimming = false
	_high_talk -= dt
	if _high_talk <= 0.0:
		_high_talk = randf_range(6.0, 10.0)
		Game.hud.say("MICK", ["Ah can see ma hoose fae here!", "Ah'm a burd! A big hairy Dalmuir burd!", "The Clyde's sparklin', man. SPARKLIN'.", "Hullo, pigeons. Ah'm wan o' youse noo.", "Is that the Titan? It's wavin' at me."][randi() % 5], 3.0)


func _come_down() -> void:
	_was_high = false
	collision_mask = 1 | 2
	velocity = Vector2.ZERO
	if Game.map.in_building(global_position) or Game.map.is_water(global_position):
		global_position = Game.map.find_open_spot(global_position, 0.5, 120.0)
	take_hit(8.0, null)
	Game.notify.emit("Ye come doon wi' a bump.", 2.0)
	Game.hud.say("MICK", "Ma heid. Never again. ...Until Friday.", 3.0)


func _process(dt: float) -> void:
	super._process(dt)
	var sc := 1.8
	if jump_t > 0.0:
		sc *= 1.0 + 0.38 * sin((1.0 - jump_t / JUMP_TIME) * PI)
	elif Game.high_t > 0.0:
		sc *= 1.7 + sin(Time.get_ticks_msec() * 0.003) * 0.12
	scale = Vector2(sc, sc)


func next_weapon() -> void:
	var list: Array = weapons.keys()
	var i := list.find(weapon)
	weapon = list[(i + 1) % list.size()]
	Game.notify.emit(String(GUN_NAMES.get(weapon, weapon.capitalize())), 1.0)


func give_weapon(w: String, ammo: int) -> void:
	weapons[w] = int(weapons.get(w, 0)) + ammo
	weapon = w


func shoot() -> void:
	if not weapon in GUNS:
		var best_w := ""
		for w in GUNS:
			if int(weapons.get(w, 0)) > 0:
				best_w = w
				break
		if best_w == "":
			if Input.is_action_just_pressed("shoot") or Input.is_action_just_pressed("punch"):
				punch()
			return
		weapon = best_w
	if int(weapons.get(weapon, 0)) <= 0:
		weapons.erase(weapon)
		weapon = "fists"
		Game.notify.emit("Oot o' ammo! Fists it is.", 1.5)
		return
	if _cool > 0.0:
		return
	_cool = float(COOL.get(weapon, 0.35))
	weapons[weapon] = int(weapons[weapon]) - 1
	# Aim assist: the nearest hostile-ish person (or the polis) in front.
	var fwd := Vector2.from_angle(facing)
	var mv := input_dir()
	if mv.length() > 0.3:
		fwd = mv.normalized()
	var best: Node2D = null
	var bd := 24.0
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		if p == self or p.down:
			continue
		var to := p.global_position - global_position
		var d := to.length()
		var hostile: bool = p is NPC and ((p as NPC).hostile_to_player or (p as NPC).state in ["fight", "arrest"])
		if d < bd and to.normalized().dot(fwd) > (0.45 if hostile else 0.88):
			bd = d
			best = p
	var aim := fwd if best == null else (best.global_position - global_position).normalized()
	facing = aim.angle()
	match weapon:
		"shotgun":
			for k in 5:
				Game.main.shoot(self, aim.rotated((k - 2) * 0.07), 22.0, 18.0)
		"smg":
			Game.main.shoot(self, aim.rotated(randf_range(-0.05, 0.05)), 16.0)
		"rocket":
			Game.main.rocket(self, aim)
		"flamer":
			Game.main.flame(self, aim)
		_:
			Game.main.shoot(self, aim, 25.0)


func try_enter() -> void:
	if Game.high_t > 0.0:
		Game.notify.emit("Ye cannae drive like that. Ye cannae even stand.", 1.5)
		return
	var best: Car = null
	var bd := 3.4
	for c in get_tree().get_nodes_in_group("cars"):
		var cc := c as Car
		if cc.wrecked or cc.exploded:
			continue
		var d := cc.global_position.distance_to(global_position)
		if d < bd:
			bd = d
			best = cc
	if best:
		var tx: TaxiService = Game.main.taxi
		if best == tx.cab and tx.state != "riding":
			tx.board()
			return
		enter_car(best)


func enter_car(c: Car) -> void:
	if c.ai != "" and c.ai != "parked":
		# Carjacking: the driver's flung oot.
		var who := c.eject_driver()
		if c.kind == "police":
			Game.add_heat(3.0)
		elif who:
			Game.main.witness_crime(c.global_position, 1.0)
	car = c
	c.take_player()
	visible = false
	collision_layer = 0
	collision_mask = 0
	Game.main.sfx("door")
	if Game.main.radio:
		Game.main.radio.turn_on()


func exit_car(force := false) -> void:
	if car == null:
		return
	var c := car
	if absf(c.speed) > 6.0 and not c.in_water and not force and c.burning <= 0.0:
		Game.notify.emit("Slow doon first!", 1.0)
		return
	car = null
	c.release_player()
	if Game.main.radio:
		Game.main.radio.turn_off()
	var side := Vector2.from_angle(c.rotation + PI * 0.5) * 1.8
	global_position = Game.map.find_open_spot(c.global_position - side, 0.4, 8.0)
	visible = true
	collision_layer = 4
	collision_mask = 1 | 2
	Game.main.sfx("door")


func take_hit(dmg: float, from: Node) -> void:
	if car or dead:
		return
	if armour > 0.0:
		var a := minf(armour, dmg * 0.7)
		armour -= a
		dmg -= a
	health -= dmg
	_flash = 0.15
	if from is Node2D:
		velocity += ((global_position - (from as Node2D).global_position).normalized()) * 4.0
	if health <= 0.0:
		die()
		Game.player_died.emit()


func hit_by_car(c: Node) -> void:
	take_hit(35.0, c)
	if not dead:
		knock_down(1.5)
