class_name HasteYeBack
extends Node
## Mission "Haste Ye Back": the Clovers are away in Amsterdam. Mick has to get
## to Glasgow Airport before the flight leaves, get past a stag-do eejit who's
## set his own kilt on fire with a flaming sambuca, and make the gate.
## Storyboard: docs/STORY.md.

const TIME_LIMIT := 300.0   # seconds of real time to reach the airport

var main: Node
var hud: HUD
var city: CityStreamer
var _time_left := TIME_LIMIT
var _stage := ""
var _blip: Dictionary = {}
var _drop: Vector3
var _door: Vector3
var _man: NPC = null


static func start(p_main: Node) -> HasteYeBack:
	var m := HasteYeBack.new()
	m.main = p_main
	m.hud = Game.hud
	m.city = Game.city
	p_main.add_child(m)
	m._run()
	return m


func _process(dt: float) -> void:
	if _stage != "drive":
		return
	_time_left -= dt
	var secs := maxi(0, int(ceil(_time_left)))
	Events.objective_changed.emit("Get to Glasgow Airport before the flight: %d:%02d" % [secs / 60, secs % 60])
	if Vector2(Game.player.global_position.x - _drop.x, Game.player.global_position.z - _drop.z).length() < 18.0:
		_stage = "arrived"
		_arrived()
	elif _time_left <= 0.0:
		_stage = "failed"
		_fail("Ye missed the flight. The boys are in Amsterdam. You're in Clydebank.")


func _set_blip(pos: Vector3, label: String) -> void:
	_clear_blip()
	_blip = {"pos": pos, "color": Color(1.0, 0.85, 0.1), "label": label}
	hud.minimap.blips.append(_blip)


func _clear_blip() -> void:
	if not _blip.is_empty():
		hud.minimap.blips.erase(_blip)
		_blip = {}


func _run() -> void:
	_drop = city.find_open_spot(city.landmark("airport_drop_off"), 1.0, 60.0)
	_door = city.find_open_spot(city.landmark("glasgow_airport"), 1.0, 60.0)
	hud.notify("HASTE YE BACK", 3.5)
	var mick: Vector3 = Game.player.global_position
	var f: Vector3 = -Game.player.model.global_basis.z
	var up := Vector3.UP
	await Cutscene.play(main, [
		{"from": mick + f * 2.2 + up * 1.7, "to": mick + f * 1.8 + up * 1.65, "look": mick + up * 1.6, "dur": 4.0, "fov": 45.0,
		 "lines": [["TEXT – STEVIE", "AMSTERDAM. CLOVERS AWAY. FLIGHT'S AT SIX. WHERE ARE YE"], ["MICK", "Six? It's... aw naw."]]},
		{"from": mick + f * 2.0 + up * 1.7, "to": mick + f * 1.6 + up * 1.7, "look": mick + up * 1.6, "dur": 4.0, "fov": 45.0,
		 "lines": [["TEXT – JOLENE", "Passport's in the bread bin. Bring me back cheese. NOT the smelly one."], ["MICK", "Bread bin. Course it is."]]},
	])
	_set_blip(_drop, "A")
	hud.say("MICK", "Paisley. Airport. Five minutes. Easy. Ish.", 3.5)
	_stage = "drive"


func _arrived() -> void:
	# The burning man: a stag-do lad who set his own kilt alight with a flaming sambuca.
	var centre := _drop.lerp(_door, 0.5)
	_man = NPC.new()
	_man.setup(Color(0.2, 0.35, 0.2), Color(0.55, 0.15, 0.12), "STAG")
	main.add_child(_man)
	_man.global_position = centre
	_man.panic_center = centre
	_man.set_on_fire(true)
	_man.one_punch = true
	if Game.player.vehicle:
		Game.player.vehicle.speed = 0.0
	var up := Vector3.UP
	await Cutscene.play(main, [
		{"from": centre + Vector3(9, 3, 9), "to": centre + Vector3(6, 2.2, 6), "look": centre + up, "dur": 4.5,
		 "caption": "GLASGOW AIRPORT",
		 "lines": [["STAG", "AAAAAAAAH! MA KILT! MA GOOD KILT!"]]},
		{"from": centre + Vector3(-4, 1.7, 5), "to": centre + Vector3(-3, 1.6, 4), "look": centre + up, "dur": 4.0,
		 "lines": [["BEST MAN", "He tried tae drink a flamin' sambuca wi' his eyes shut!"], ["STAG", "IT WIS A DARE!"]]},
		{"from": centre + Vector3(2, 1.6, -5), "to": centre + Vector3(1.5, 1.6, -4), "look": centre + up * 1.2, "dur": 4.0,
		 "lines": [["MICK", "He's runnin' aboot in front o' the doors. I'm no' missin' this flight for a man on fire."]]},
	])
	if Game.player.vehicle:
		Game.player.exit_vehicle()
	_clear_blip()
	var pad: bool = Game.using_gamepad
	Events.objective_changed.emit("Punch the burning man to put him on the deck (%s)" % ("RB" if pad else "the PUNCH button"))
	_stage = "punch"
	await _man.knocked_down
	_man.set_on_fire(false)
	_man.panic_center = Vector3.INF
	Game.audio.play("thud")
	await get_tree().create_timer(0.8).timeout
	hud.say("MICK", "Stop, drop an' roll, big man. Mainly drop.", 3.0)
	await get_tree().create_timer(3.2).timeout
	hud.say("STAG", "...Cheers, pal. Ye've saved ma life. An' ma sporran.", 3.0)
	await get_tree().create_timer(3.2).timeout
	Game.add_cash(-20)
	hud.notify("-£20\nHe charged ye for the sambuca", 2.5)
	_set_blip(_door, "A")
	Events.objective_changed.emit("Get through the departures doors")
	_stage = "door"
	var door_marker := MissionMarker.make(main, _door, "DEPARTURES", Color(0.3, 0.7, 1.0))
	await door_marker.entered
	door_marker.queue_free()
	_clear_blip()
	_finale()


func _finale() -> void:
	_stage = "finale"
	var runways: Array = city.index.get("runways", [])
	var a := _door + Vector3(200, 0, 0)
	var b := a + Vector3(800, 0, -400)
	if not runways.is_empty():
		var r: Array = runways[0]
		a = Vector3(float(r[0]), 0, float(r[1]))
		b = Vector3(float(r[2]), 0, float(r[3]))
	var dir := (b - a).normalized()
	var mid := a.lerp(b, 0.5)
	var side := dir.cross(Vector3.UP)
	# Mick's flight taking off: a plane that rolls down the runway and climbs.
	var plane := Vehicle.new()
	plane.setup("plane")
	main.add_child(plane)
	plane.global_position = a + dir * 300.0
	plane.rotation.y = atan2(-dir.x, -dir.z)
	plane.throttle = 1.0
	plane.speed = 30.0
	plane.pitch_input = 1.0
	plane.set_physics_process(true)
	var up := Vector3.UP
	await Cutscene.play(main, [
		{"from": mid + side * 120.0 + up * 6.0, "to": mid + side * 110.0 + dir * 80.0 + up * 8.0,
		 "look": mid, "dur": 6.0, "caption": "FLIGHT SA 1888 TO AMSTERDAM",
		 "lines": [["MICK", "Made it. Window seat. Wee bottle o' wine. This is the life, Mick."]]},
		{"from": mid + side * 60.0 + dir * 300.0 + up * 40.0, "to": mid + side * 40.0 + dir * 400.0 + up * 80.0,
		 "look": mid + dir * 500.0 + up * 80.0, "dur": 6.0,
		 "lines": [["CAPTAIN", "Ladies and gentlemen, due to fog in Amsterdam we'll be diverting to... Prestwick."]]},
		{"from": mid + side * 60.0 + dir * 300.0 + up * 40.0, "to": mid + side * 60.0 + dir * 300.0 + up * 42.0,
		 "look": mid + dir * 700.0 + up * 150.0, "dur": 4.0,
		 "lines": [["MICK", "...Prestwick."], ["TEXT – STEVIE", "where are ye. we've got a canal boat. its on fire"]]},
	])
	plane.queue_free()
	Game.add_cash(200)
	Game.flags["done_haste_ye_back"] = true
	SaveGame.save()
	hud.notify("MISSION PASSED\nHASTE YE BACK\n+£200 (the boys paid ye back for the flight)", 5.0)
	Events.objective_changed.emit("Free roam. Boats, trains and planes can all be nicked now.")
	queue_free()


func _fail(why: String) -> void:
	_clear_blip()
	hud.notify("MISSION FAILED\n" + why, 5.0)
	Events.objective_changed.emit("Free roam. Walk into the green marker to try 'Haste Ye Back' again.")
	if is_instance_valid(_man):
		_man.queue_free()
	if main.has_method("offer_haste_ye_back"):
		main.offer_haste_ye_back()
	queue_free()
