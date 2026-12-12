class_name Person
extends CharacterBody2D
## Anyone on foot, seen from above: Mick and every NPC. Draws itself
## (shoulders, arms, head, hair, beard), walks, punches, gets knocked down.

signal knocked_down

const REACH := 1.35

var look := {}
var display_name := ""
var max_health := 40.0
var health := 40.0
var down := false
var dead := false
var facing := 0.0               # radians, 0 = east
var weapon := "fists"
var one_punch := false
var swimming := false
var _phase := 0.0
var _punch_t := 0.0             # >0 while the punch animation plays
var _cool := 0.0
var _down_t := 0.0
var _flash := 0.0


func _ready() -> void:
	add_to_group("people")
	collision_layer = 4
	collision_mask = 1 | 2
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var cs := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = 0.3
	cs.shape = c
	add_child(cs)
	z_index = 2
	# Drawn bigger than life so folk read on a phone screen (like the old top-down games).
	scale = Vector2(1.8, 1.8)


func col(key: String, def: Color) -> Color:
	var v = look.get(key, def)
	return v if v is Color else def


func move_toward_dir(dir: Vector2, speed: float, dt: float) -> void:
	if down:
		velocity = velocity.move_toward(Vector2.ZERO, 20.0 * dt)
	else:
		var sp := speed * (0.45 if swimming else 1.0)
		velocity = velocity.move_toward(dir * sp, 30.0 * dt)
		if dir.length() > 0.1:
			facing = lerp_angle(facing, dir.angle(), clampf(12.0 * dt, 0.0, 1.0))
	move_and_slide()
	_phase += velocity.length() * dt * 2.4
	if Game.map:
		swimming = Game.map.is_water(global_position)


func _process(dt: float) -> void:
	_punch_t = maxf(0.0, _punch_t - dt)
	_cool = maxf(0.0, _cool - dt)
	_flash = maxf(0.0, _flash - dt)
	if down and not dead:
		_down_t -= dt
		if _down_t <= 0.0:
			get_up()
	queue_redraw()


## Swing at whoever is in front. Returns the person hit, if any.
func punch() -> Person:
	if _cool > 0.0 or down:
		return null
	_cool = 0.45
	_punch_t = 0.22
	var fwd := Vector2.from_angle(facing)
	var best: Person = null
	var bd := REACH + (0.6 if weapon in ["bat", "knife"] else 0.0)
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as Person
		if p == self or p.down or p.dead:
			continue
		var to := p.global_position - global_position
		var d := to.length()
		if d < bd and (d < 0.6 or to.normalized().dot(fwd) > 0.2):
			best = p
			bd = d
	if best:
		var dmg := 14.0
		if weapon == "bat":
			dmg = 24.0
		elif weapon == "knife":
			dmg = 30.0
		best.take_hit(dmg, self)
		if Game.main:
			Game.main.sfx("punch")
	elif Game.main:
		Game.main.sfx("swing")
	return best


func take_hit(dmg: float, from: Node) -> void:
	if dead:
		return
	health -= 999.0 if one_punch else dmg
	_flash = 0.15
	if from is Node2D:
		velocity += ((global_position - (from as Node2D).global_position).normalized()) * 5.0
	if health <= 0.0 and not down:
		knock_down()
	_on_hit(from)


func _on_hit(_from: Node) -> void:
	pass


func knock_down(secs := 6.0) -> void:
	down = true
	_down_t = secs
	velocity *= 0.5
	knocked_down.emit()


func get_up() -> void:
	down = false
	health = max_health * 0.5


func die() -> void:
	dead = true
	down = true


# --- Drawing -----------------------------------------------------------------------
func _draw() -> void:
	var skin := col("skin", Color(0.93, 0.76, 0.64))
	var jacket := col("jacket", Color(0.3, 0.3, 0.32))
	var trousers := col("trousers", Color(0.15, 0.15, 0.18))
	var hair := col("hair", Color(0.25, 0.17, 0.1))
	var build: float = float(look.get("build", 1.0))
	if _flash > 0.0:
		jacket = jacket.lerp(Color.WHITE, 0.6)
	# Shadow (thrown away fae the sun) and a soft contact shadow underfoot.
	draw_set_transform(Vector2(0.2, 0.27), 0, Vector2(1.15, 0.85))
	draw_circle(Vector2.ZERO, 0.34 * build, Color(0, 0, 0, 0.22))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	draw_circle(Vector2.ZERO, 0.3 * build, Color(0, 0, 0, 0.15))
	draw_set_transform(Vector2.ZERO, facing, Vector2.ONE)
	if swimming:
		draw_arc(Vector2.ZERO, 0.55, 0, TAU, 16, Color(0.7, 0.85, 1.0, 0.6), 0.08)
	if down:
		# Lying flat: a long body with the head off to one side.
		draw_rect(Rect2(-0.75, -0.2 * build, 1.2, 0.4 * build), jacket)
		draw_rect(Rect2(-0.95, -0.12, 0.35, 0.24), trousers)
		draw_circle(Vector2(0.62, 0), 0.14, skin)
		draw_circle(Vector2(0.66, 0), 0.1, hair)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		return
	var swing := sin(_phase) * 0.22 if velocity.length() > 0.3 else 0.0
	# Legs (only seen when walking).
	if absf(swing) > 0.02 and not swimming:
		draw_rect(Rect2(swing * 1.4 - 0.08, -0.16, 0.2, 0.11), trousers)
		draw_rect(Rect2(-swing * 1.4 - 0.08, 0.05, 0.2, 0.11), trousers)
	# Arms: at the ends of the shoulders, swinging; the punching one shoots forward.
	var reach := 0.0
	if _punch_t > 0.0:
		reach = sin((1.0 - _punch_t / 0.22) * PI) * 0.45
	var sw := 0.3 * build
	draw_circle(Vector2(-swing + reach, -sw), 0.1, jacket.darkened(0.15))
	draw_circle(Vector2(swing, sw), 0.1, jacket.darkened(0.15))
	draw_circle(Vector2(-swing + reach + 0.1, -sw), 0.065, skin)
	if weapon != "fists" and weapon != "":
		var wc := Color(0.1, 0.1, 0.1) if weapon in ["pistol", "shotgun", "smg"] else (Color(0.55, 0.38, 0.2) if weapon == "bat" else Color(0.8, 0.8, 0.85))
		var wl := 0.6 if weapon == "bat" else 0.32
		draw_line(Vector2(swing + 0.05, sw), Vector2(swing + 0.05 + wl, sw), wc, 0.07)
	# A kilt, swishin' aboot.
	if look.has("kilt"):
		var kc: Color = look.kilt
		draw_set_transform(Vector2.ZERO, facing, Vector2(0.75, 1.05) * build)
		draw_circle(Vector2(-0.05, 0), 0.34, kc)
		draw_line(Vector2(-0.3, -0.12), Vector2(0.2, -0.12), kc.darkened(0.4), 0.04)
		draw_line(Vector2(-0.3, 0.12), Vector2(0.2, 0.12), kc.darkened(0.4), 0.04)
		draw_line(Vector2(-0.12, -0.3), Vector2(-0.12, 0.3), Color(0.9, 0.85, 0.3, 0.6), 0.03)
	# Shoulders / body, wi' a dark rim so folk stand oot fae the ground.
	draw_set_transform(Vector2.ZERO, facing, Vector2(0.62, 1.0) * build)
	draw_circle(Vector2.ZERO, 0.34, Color(0.03, 0.03, 0.04, 0.8))
	draw_circle(Vector2.ZERO, 0.3, jacket)
	draw_circle(Vector2(-0.06, -0.08), 0.17, jacket.lightened(0.12))
	if look.has("sash"):
		draw_line(Vector2(-0.2, -0.25), Vector2(0.2, 0.25), look.sash, 0.12)
	if look.has("scarf"):
		draw_circle(Vector2(0.05, 0), 0.14, look.scarf)
	draw_set_transform(Vector2.ZERO, facing, Vector2.ONE)
	# Head, hair, beard, hat.
	draw_circle(Vector2(0.03, 0), 0.18, Color(0.03, 0.03, 0.04, 0.8))
	draw_circle(Vector2(0.03, 0), 0.15, skin)
	var style: String = str(look.get("hair_style", "short"))
	if look.has("hat"):
		draw_circle(Vector2(-0.01, 0), 0.155, col("hat_col", Color(0.1, 0.1, 0.1)))
		if look.hat == "cap":
			draw_rect(Rect2(0.08, -0.1, 0.13, 0.2), col("hat_col", Color(0.1, 0.1, 0.1)).darkened(0.2))
	elif style != "bald":
		draw_circle(Vector2(-0.03, 0), 0.13 if style == "short" else 0.15, hair)
		if style in ["long", "fringe"] or look.get("female", false):
			draw_rect(Rect2(-0.2, -0.13, 0.17, 0.26), hair)
	if look.get("veil", false):
		draw_rect(Rect2(-0.42, -0.2, 0.42, 0.4), Color(1, 1, 1, 0.85))
		draw_circle(Vector2(-0.02, 0), 0.12, Color(1, 0.75, 0.85))
	if look.get("beard", false):
		draw_arc(Vector2(0.03, 0), 0.12, -1.1, 1.1, 8, col("beard_col", Color(0.32, 0.2, 0.12)), 0.08)
	if look.get("glasses", false):
		draw_line(Vector2(0.15, -0.07), Vector2(0.15, 0.07), Color(0.1, 0.1, 0.1), 0.03)
	if look.get("instrument", "") == "drum":
		draw_circle(Vector2(0.32, 0), 0.18, Color(0.85, 0.85, 0.8))
		draw_arc(Vector2(0.32, 0), 0.18, 0, TAU, 12, Color(0.6, 0.1, 0.1), 0.04)
	elif look.get("instrument", "") == "flute":
		draw_line(Vector2(0.15, -0.05), Vector2(0.5, -0.12), Color(0.85, 0.85, 0.85), 0.03)
	if look.get("fire", false) and not down:
		var t := Time.get_ticks_msec() * 0.012
		for k in 7:
			var a := t + k * 0.9
			var r := 0.18 + 0.12 * sin(a * 1.7)
			draw_circle(Vector2(cos(a) * 0.25, sin(a * 1.3) * 0.25), r, Color(1.0, 0.45 + 0.3 * sin(a), 0.05, 0.75))
		queue_redraw()
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
