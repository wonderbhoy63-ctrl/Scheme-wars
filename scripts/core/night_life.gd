class_name NightLife
extends Node
## The seedier side o' the toon, GTA style and kept off-screen:
## - ladies on the street corners at night: stop the motor beside one, she
##   gets in; park up somewhere quiet and the motor rocks. Costs cash, tops
##   up Mick's health. Nothing shown.
## - dealers on the street: BUY some Space Dust and Mick flies over the
##   rooftops for half a minute.

const DUST_PRICE := 40
const DUST_TIME := 30.0
const LADY_RATE := 10           # £ every couple o' seconds
const RED_LIGHT := ["City Centre", "Garnethill", "Calton", "Tradeston", "Merchant City", "Finnieston", "Govan"]

var passenger: NPC = null       # the lady in Mick's motor
var _near_t := 0.0
var _park_t := 0.0
var _tick := 0.0
var _talk_t := 0.0


func _physics_process(dt: float) -> void:
	if Game.high_t > 0.0:
		Game.high_t = maxf(0.0, Game.high_t - dt)
		if Game.high_t <= 0.0:
			Game.notify.emit("The Space Dust's wearin' aff...", 2.0)
	var m = Game.player
	if m == null or m.dead:
		return
	if passenger != null:
		_with_passenger(dt)
	elif m.car and not m.car.wrecked and Game.night() > 0.4:
		_look_for_lady(dt)


func _look_for_lady(dt: float) -> void:
	var c: Car = Game.player.car
	if absf(c.speed) > 1.5 or c.kind in ["bus", "police", "icecream"] or Game.mission != null:
		_near_t = 0.0
		return
	var best: NPC = null
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as NPC
		if p and p.kind == "lady" and not p.down and p.visible and p.global_position.distance_to(c.global_position) < 6.0:
			best = p
	if best == null:
		_near_t = 0.0
		return
	_near_t += dt
	if _near_t > 1.0:
		_near_t = 0.0
		passenger = best
		best.visible = false
		best.collision_layer = 0
		best.process_mode = Node.PROCESS_MODE_DISABLED
		_park_t = 0.0
		_talk_t = 0.0
		Game.main.sfx("door")
		Game.hud.say("LADY", ["Awright, darlin'. Find us somewhere quiet, eh?", "Ooh, nice motor. Did ye nick it? Don't answer that.", "Right, the lane roon the back. Nae polis."][randi() % 3], 3.5)
		Game.objective_changed.emit("Park up somewhere quiet. (Stop the motor.)")


func _with_passenger(dt: float) -> void:
	var m = Game.player
	if not is_instance_valid(passenger):
		passenger = null
		return
	if m.car == null or m.car.wrecked:
		_drop("Ah'm aff. See ye, darlin'.")
		return
	var c: Car = m.car
	passenger.global_position = c.global_position     # keep her wi' the motor
	if absf(c.speed) < 0.5:
		_park_t += dt
	else:
		if _park_t > 2.0:
			_drop("Oi! We wurnae finished!")
			return
		_park_t = 0.0
	if _park_t < 2.0:
		return
	# Parked: the motor rocks. Nothing to see here.
	c.rock_t = 0.5
	_tick -= dt
	if _tick > 0.0:
		return
	_tick = 2.0
	if Game.cash < LADY_RATE:
		_drop("Nae money? Ye're havin' a laugh. Oot ma road.")
		return
	Game.add_cash(-LADY_RATE)
	m.health = minf(m.max_health * 1.5, m.health + 10.0)
	m.max_health = maxf(m.max_health, 100.0)
	Game.hud.popup(c.global_position, "-£%d" % LADY_RATE, Color(1, 0.5, 0.7))
	_talk_t -= 2.0
	if _talk_t <= 0.0:
		_talk_t = 8.0
		Game.hud.radio_caption(["*the motor's suspension creaks*", "*the windaes steam up*", "*somebody's car alarm goes aff in sympathy*", "*a passin' granny tuts*"][randi() % 4])
	if m.health >= m.max_health * 1.5 - 0.5:
		_drop("That's you, darlin'. Mind an' tell yer pals.")


func _drop(line: String) -> void:
	var p := passenger
	passenger = null
	_park_t = 0.0
	Game.objective_changed.emit("")
	if p == null or not is_instance_valid(p):
		return
	var c: Car = Game.player.car
	var at: Vector2 = c.global_position if c else Game.player.global_position
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.global_position = Game.map.find_open_spot(at + Vector2(0, 3), 0.4, 10.0)
	p.visible = true
	p.collision_layer = 4
	p.state = "walk"
	Game.hud.say("LADY", line, 2.5)


## Is there a dealer within reach o' Mick (on foot)?
func dealer_near() -> NPC:
	var m = Game.player
	if m == null or m.car or m.riding or m.dead or Game.high_t > 0.0:
		return null
	for n in get_tree().get_nodes_in_group("people"):
		var p := n as NPC
		if p and p.kind == "dealer" and not p.down and p.global_position.distance_to(m.global_position) < 2.6:
			return p
	return null


func buy() -> void:
	var d := dealer_near()
	if d == null:
		return
	d.face = Game.player
	d.state = "stand"
	var i: int = await Game.hud.menu("WEE SANNY\n\"Whit ye after, big man?\"", ["Space Dust £%d (ye'll be flyin')" % DUST_PRICE, "Naw, ah'm awright"])
	if i != 0:
		Game.hud.say("WEE SANNY", "Suit yersel'. Ah wis never here.", 2.0)
		return
	if Game.cash < DUST_PRICE:
		Game.hud.say("WEE SANNY", "That's £%d. Come back when ye're no' skint." % DUST_PRICE, 2.5)
		return
	Game.add_cash(-DUST_PRICE)
	Game.add_behaviour(-3.0)
	for c in get_tree().get_nodes_in_group("cops"):
		if (c as Node2D).global_position.distance_to(d.global_position) < 35.0:
			Game.add_heat(2.0)
			Game.notify.emit("The polis saw that!", 2.0)
			break
	Game.hud.say("WEE SANNY", "Pleasure daein' business. Mind, ye didnae get it aff me.", 2.5)
	Game.high_t = DUST_TIME
	Game.notify.emit("Whoa...", 2.0)
