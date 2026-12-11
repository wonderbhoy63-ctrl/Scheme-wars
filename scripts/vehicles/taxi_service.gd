class_name TaxiService
extends Node
## ClydeCabs: book a black cab from the phone to anywhere on the map.
## The cab appears out of sight, drives to Mick on the real roads, he hops in
## the back, then it drives him to the pin. SKIP pays a bit extra to jump
## straight there (a quick fade, like the big games).

const BASE_FARE := 3.20
const PER_KM := 1.85
const SKIP_EXTRA := 0.25      # skipping costs a quarter more

var cab: Vehicle = null
var driver: AIDriver = null
var state := ""               # "" | coming | waiting | riding | leaving
var dest := Vector3.ZERO
var dest_name := ""
var fare := 0.0
var _ride_len := 1.0
var _ride_start := Vector3.ZERO
var _chat_t := 8.0
var _leave_t := 0.0
var _rng := RandomNumberGenerator.new()
var _blip: Dictionary = {}

const DRIVER_NAMES := ["Big Shuggie", "Wee Rab", "Senga", "Tam the Cab", "Archie", "Moira", "Fraser", "Gerry"]
const PATTER := [
	"Busy the night. Every cunt and their granny's oot.",
	"See they roadworks on the Dumbarton Road? Been there since nineteen-canteen.",
	"Had a boy in the back last week, sick in a Greggors bag. Tipped me a tenner, mind.",
	"Ah'd take the M8 but it's a car park at this time.",
	"You're no' gonnae boak, are ye? It's a fifty quid valet.",
	"Ma wee grandwean's started the school. Cannae believe it.",
	"Rain's on again. Shock o' the century.",
	"The polis pulled me last night for a broken brake light. In THIS economy.",
	"Clovers or Sevco? Naw, don't tell us. Ah'll only charge ye double.",
	"Ye see the price o' diesel? Daylight robbery.",
	"Ah used tae drive buses. Never again. Folk are animals.",
	"Here, did ye hear aboot McMoanagle's? Best chips in the West, so they are.",
	"Ah'm no' saying the satnav's at it, but it just tried tae send us intae the Clyde.",
]


func _ready() -> void:
	Game.taxi = self
	_rng.randomize()


func is_busy() -> bool:
	return state != ""


func estimate(to: Vector3) -> float:
	var p: Vector3 = Game.player.global_position
	var km := Vector2(to.x - p.x, to.z - p.z).length() * 1.3 / 1000.0
	return snappedf(BASE_FARE + km * PER_KM, 0.05)


## Book a cab. Returns "" on success, otherwise the reason it can't come.
func book(to: Vector3, label: String) -> String:
	if state != "":
		return "Ye've already got a cab on the way."
	if Game.wanted_level >= 2:
		return "Naw, pal. No' wi' the polis efter ye."
	var p: Vector3 = Game.player.global_position
	if Game.player.vehicle != null:
		return "Get oot yer motor first."
	if Vector2(to.x - p.x, to.z - p.z).length() < 60.0:
		return "That's a two-minute walk, ya lazy sod."
	if Bank.total() < estimate(to):
		return "Ye've no' got enough money for that."
	var spawn: Array = []
	var path := PackedVector3Array()
	for attempt in 8:
		spawn = _find_spawn(p)
		if spawn.is_empty():
			continue
		path = Route.plan(spawn[0], p)
		if path.size() >= 2 and Route.length_of(path) < 900.0:
			break
		path = PackedVector3Array()
	if path.size() < 2:
		return "Nae cabs can get tae ye here. Try nearer a road."
	dest = to
	dest_name = label
	var yaw: float = spawn[1]
	cab = Game.main.spawner.spawn("cab", spawn[0] + Vector3(0, 0.4, 0), yaw)
	cab.set_meta("taxi", true)
	driver = AIDriver.new()
	driver.name = "CabDriver"
	add_child(driver)
	driver.cruise = 14.0
	driver.start(cab, path)
	driver.arrived.connect(_on_arrived_pickup)
	state = "coming"
	_blip = {"pos": cab.global_position, "color": Color(1.0, 0.85, 0.1), "label": "T"}
	Game.hud.minimap.blips.append(_blip)
	var eta := int(ceil(Route.length_of(path) / 9.0 / 60.0))
	Events.notify.emit("ClydeCabs: %s is on the way (%d min). Black cab, yellow light." % [DRIVER_NAMES[_rng.randi() % DRIVER_NAMES.size()], max(1, eta)], 4.0)
	return ""


func _find_spawn(p: Vector3) -> Array:
	RoadNet.load_net()
	for i in 16:
		var ang := _rng.randf() * TAU
		var r := _rng.randf_range(110.0, 170.0)
		var q := Vector2(p.x + cos(ang) * r, p.z + sin(ang) * r)
		var hit := RoadNet.nearest(q, 60.0)
		if hit.is_empty():
			continue
		var e: int = hit[0]
		if RoadNet.e_cls[e] == 0:
			continue   # no' on the motorway
		var dir := 1 if _rng.randf() < 0.5 else -1
		var lp := RoadNet.lane_point(e, hit[1], dir)
		var t: Vector2 = RoadNet.sample(e, hit[1])[1] * float(dir)
		if Vector2(lp.x - p.x, lp.z - p.z).length() < 70.0:
			continue
		return [lp, atan2(-t.x, -t.y)]
	return []


func cancel(msg := "") -> void:
	if driver:
		driver.release()
		driver.queue_free()
	driver = null
	if cab and is_instance_valid(cab) and state != "riding":
		_send_away()
	state = "" if state != "leaving" else state
	if Game.hud and Game.hud.minimap.blips.has(_blip):
		Game.hud.minimap.blips.erase(_blip)
	if msg != "":
		Events.notify.emit(msg, 3.0)


func _process(dt: float) -> void:
	if state == "":
		return
	if cab == null or not is_instance_valid(cab) or cab.health <= 0.0:
		if state == "riding":
			Game.player.stop_riding()
		state = ""
		cab = null
		Events.objective_changed.emit("")
		cancel("Yer cab's been wrecked. Nae refunds.")
		state = ""
		return
	_blip.pos = cab.global_position
	var p: Vector3 = Game.player.global_position
	match state:
		"waiting":
			if Game.player.riding == null and Game.player.vehicle == null:
				var d := p.distance_to(cab.global_position)
				if d < 5.5 and Input.is_action_just_pressed("interact"):
					_board()
		"riding":
			_chat_t -= dt
			if _chat_t <= 0.0:
				_chat_t = _rng.randf_range(16.0, 28.0)
				Game.hud.say("CABBIE", PATTER[_rng.randi() % PATTER.size()], 4.0)
			var left := Route.length_of(driver.path.slice(driver.idx)) if driver else 0.0
			var done_frac := clampf(1.0 - left / maxf(1.0, _ride_len), 0.0, 1.0)
			var so_far := lerpf(BASE_FARE, fare, done_frac)
			Events.objective_changed.emit("ClydeCabs to %s   £%.2f   (SKIP: £%.2f)" % [dest_name, so_far, fare * (1.0 + SKIP_EXTRA)])
			if Input.is_action_just_pressed("skip"):
				skip()
			elif Input.is_action_just_pressed("interact"):
				_drop_off(so_far, "Hop oot here? Nae bother. That's £%.2f." % so_far)
		"leaving":
			_leave_t -= dt
			if _leave_t <= 0.0 or cab.global_position.distance_to(p) > 200.0:
				cab.queue_free()
				cab = null
				state = ""


func _on_arrived_pickup() -> void:
	if state != "coming":
		return
	state = "waiting"
	cab.horn()
	Events.notify.emit("Yer cab's here. Get in the back (ENTER).", 4.0)
	Game.hud.say("CABBIE", "ClydeCabs for Mick? In ye get, pal.", 3.0)


func _board() -> void:
	state = "riding"
	Game.player.ride(cab)
	var path := Route.plan(cab.global_position, dest)
	if path.size() < 2:
		_drop_off(0.0, "Ah cannae get there fae here, pal. Sorry.")
		return
	_ride_len = Route.length_of(path)
	_ride_start = cab.global_position
	fare = snappedf(BASE_FARE + _ride_len / 1000.0 * PER_KM, 0.05)
	driver.arrived.disconnect(_on_arrived_pickup)
	driver.arrived.connect(_on_arrived_dest)
	driver.cruise = 15.0
	driver.start(cab, path)
	if Game.hud.minimap.blips.has(_blip):
		Game.hud.minimap.blips.erase(_blip)
	Game.gps_path = path
	Game.hud.say("CABBIE", "%s? Right ye are. Sit back and enjoy the scenery." % dest_name, 3.5)
	_chat_t = 9.0


func skip() -> void:
	if state != "riding":
		return
	var cost := fare * (1.0 + SKIP_EXTRA)
	Game.hud.fade(0.4)
	await get_tree().create_timer(0.45).timeout
	if driver and driver.path.size() > 1:
		var path := driver.path
		var end := path[path.size() - 1]
		var before := path[maxi(0, path.size() - 2)]
		cab.global_position = Vector3(end.x, 0.4, end.z)
		if Vector2(before.x - end.x, before.z - end.z).length() > 0.5:
			cab.look_at(Vector3(end.x, 0.4, end.z) * 2.0 - Vector3(before.x, 0.4, before.z), Vector3.UP)
		cab.speed = 0.0
		Game.player.global_position = cab.global_position
		Game.city.load_around(cab.global_position)
	_drop_off(cost, "Here we are, pal. £%.2f wi' the express charge." % cost)


func _on_arrived_dest() -> void:
	if state == "riding":
		_drop_off(fare, "That's us, pal. £%.2f." % fare)


func _drop_off(cost: float, line: String) -> void:
	if driver:
		driver.release()
	Game.gps_path = PackedVector3Array()
	Events.objective_changed.emit("")
	Game.player.stop_riding()
	if cost > 0.0:
		Bank.pay(cost, "ClydeCabs: " + dest_name)
		Events.notify.emit("Paid ClydeCabs £%.2f" % cost, 3.0)
		if Game.audio:
			Game.audio.play("cash", -6.0)
		if Game.behaviour:
			Game.behaviour.add(1.5, "")
	Game.hud.say("CABBIE", line, 3.0)
	_send_away()


func _send_away() -> void:
	state = "leaving"
	_leave_t = 25.0
	if driver == null or not is_instance_valid(driver):
		driver = AIDriver.new()
		add_child(driver)
	# Drive off anywhere a few hundred metres away, then vanish.
	var p := cab.global_position
	var away := p + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized() * 400.0
	var path := Route.plan(p, away)
	if path.size() > 1:
		driver.start(cab, path)
