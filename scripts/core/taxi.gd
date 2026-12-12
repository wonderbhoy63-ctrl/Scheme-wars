class_name TaxiService
extends Node
## Hail a black hack from anywhere: it drives up, Mick hops in the back, and
## the cabbie takes him wherever the sat nav's pointing. Pay the meter, or pay
## a bit more to skip the journey.

const FLAG := 3                 # £ for getting in
const PER_100M := 1             # £ per 100 m
const PATTER := [
	"Busy the day, eh? Every road in Glesga's dug up.",
	"Ah had that Rod Stewart in the back once. Well. A boy that looked like him.",
	"See that M8? Ah'd rather walk.",
	"Ye no' got a motor yersel'? Naw? Fair enough, nae questions.",
	"Ma wife says Ah talk too much. Ah says, Ah'm a cabbie, hen, it's in the job description.",
	"Ah'll no' go by the Squinty Bridge, it gies me the boak.",
	"That's the third Greggors on this street. Third!",
	"Rain's comin'. Ye can always tell. It's Glesga.",
]

const BUS_PATTER := [
	"Exact change only. Ah'm no' a bank.",
	"Sit doon, ye're makin' the place look untidy.",
	"Naw, this disnae go tae Edinburgh. Naethin' goes tae Edinburgh if Ah can help it.",
	"Ding the bell if ye want aff. Wance. WANCE.",
	"See the boy at the back? Been on since Faifley. Two days.",
]

var mode := "taxi"              # "taxi" or "bus"
var cab: Car = null
var state := ""                 # "", "coming", "waiting", "riding"
var dest := Vector2.INF
var meter := 0.0                # £ so far
var _last_pos := Vector2.ZERO
var _t := 0.0
var _patter_t := 0.0
var _wait_t := 0.0
var _skipping := false
var _best_d := INF
var _best_t := 0.0


func busy() -> bool:
	return state != ""


func riding() -> bool:
	return state == "riding"


func _who() -> String:
	return "BUS DRIVER" if mode == "bus" else "CABBIE"


## A bus from the stop Mick's standing at, to another stop.
func hail_bus(to: Vector2) -> void:
	if state != "":
		cancel()
	_hail("bus", to)


## The TAXI button (or the phone app). to: where; INF = the sat nav target.
func hail(to := Vector2.INF) -> void:
	if (state == "coming" or state == "waiting") and to == Vector2.INF:
		cancel("Taxi cancelled.")
		return
	_hail("taxi", to)


func _hail(mode_: String, to: Vector2) -> void:
	var m: Mick = Game.player
	if m == null or m.dead or m.car:
		return
	if Game.main.riding_anything():
		return
	if state != "":
		cancel()
	if Game.wanted_level > 0:
		Game.notify.emit("Nae driver'll stop for ye wi' the polis on yer tail.", 2.5)
		return
	mode = mode_
	var nav: SatNav = Game.main.satnav
	dest = to
	if dest == Vector2.INF:
		dest = nav.target if nav.target != Vector2.INF else Game.main.home_pos
	if dest.distance_to(m.global_position) < 40.0:
		Game.notify.emit("It's just there, ya lazy sod. Walk it.", 2.0)
		return
	# Find a road a wee bit away for the cab to come from.
	var pp: Vector2 = m.global_position
	var at := Vector2.INF
	var yaw := 0.0
	for tries in 12:
		var a := Game.rng.randf() * TAU
		var hit := RoadNet.nearest(pp + Vector2(cos(a), sin(a)) * Game.rng.randf_range(45.0, 75.0), 40.0)
		if hit.is_empty() or RoadNet.e_cls[hit[0]] > 6:
			continue
		var p := RoadNet.lane_point(hit[0], hit[1], 1)
		if p.distance_to(pp) < 25.0 or Game.main._car_near(p, 6.0):
			continue
		at = p
		yaw = (RoadNet.sample(hit[0], hit[1])[1] as Vector2).angle()
		break
	if at == Vector2.INF:
		Game.notify.emit("Nae taxis about here. Get tae a main road.", 2.0)
		return
	cab = Game.main.spawn_car("bus" if mode == "bus" else "cab", at, yaw)
	cab.ai = "taxi"
	cab.cruise = 13.0
	cab.plan_to(pp)
	state = "coming"
	_t = 0.0
	_best_d = INF
	_best_t = 0.0
	Game.notify.emit("Bus is on its way. Stay at the stop." if mode == "bus" else "Taxi's on its way. Stay put.", 2.0)
	Game.main.sfx("ring")


## Pop the cab onto the nearest road to Mick, just oot o' sight if possible.
func _bring_close(pp: Vector2) -> void:
	var hit := RoadNet.nearest(pp, 120.0)
	if hit.is_empty():
		return
	var e: int = hit[0]
	var ln := RoadNet.length(e)
	for off in [30.0, -30.0, 18.0, -18.0, 0.0]:
		var s_: float = clampf(float(hit[1]) + off, 0.0, ln)
		var p := RoadNet.lane_point(e, s_, 1)
		if Game.main._car_near(p, 5.0) and off != 0.0:
			continue
		cab.global_position = p
		cab.rotation = (RoadNet.sample(e, s_)[1] as Vector2).angle()
		cab.speed = 0.0
		cab.velocity = Vector2.ZERO
		cab.plan_to(pp)
		_best_d = p.distance_to(pp)
		_best_t = _t
		return


func cancel(msg := "") -> void:
	if cab and is_instance_valid(cab) and cab.ai == "taxi":
		cab.ai = "traffic"
		cab.route = PackedVector2Array()
	cab = null
	state = ""
	if msg != "":
		Game.notify.emit(msg, 2.0)


## Mick pressed MOTOR next to the cab.
func board() -> void:
	var m: Mick = Game.player
	state = "riding"
	m.riding = cab
	m.visible = false
	m.collision_layer = 0
	m.collision_mask = 0
	Game.main.sfx("door")
	meter = FLAG
	_last_pos = cab.global_position
	_patter_t = 4.0
	cab.cruise = 13.0 if mode == "bus" else 17.0
	cab.plan_to(dest)
	if cab.route.is_empty():
		Game.hud.say(_who(), "Where? Naw, Ah cannae get there. Oot ye get.", 3.0)
		get_out(false)
		return
	if mode == "bus":
		meter = 0.0
		var cost := mini(2, Game.cash)
		Game.add_cash(-cost)
		Game.hud.say(_who(), "Two quid. Ta. Sit doon. Or gie's £%d and Ah'll no' stop at every close." % skip_price(), 4.0)
		return
	var fare := FLAG + int(Route.length_of(cab.route) / 100.0) * PER_100M
	Game.hud.say("CABBIE", "Aye, nae bother. That'll be aboot £%d. Or gie's £%d and Ah'll take the shortcut." % [fare, skip_price()], 4.0)


func skip_price() -> int:
	if cab == null or not is_instance_valid(cab):
		return 0
	var left := Route.length_of(cab.route.slice(cab.route_i))
	if mode == "bus":
		return 5
	return maxi(10, int(meter) + int(left / 100.0 * PER_100M * 1.5) + 5)


## Pay extra and you're there.
func skip() -> void:
	if state != "riding":
		return
	var price := skip_price()
	if Game.cash < price:
		Game.notify.emit("Ye've no' got £%d. Enjoy the scenery." % price, 2.0)
		return
	Game.add_cash(-price)
	meter = 0.0
	_skipping = true
	Game.hud.fade(1.0)
	await get_tree().create_timer(0.6).timeout
	if cab == null or not is_instance_valid(cab):
		_skipping = false
		Game.hud.fade(0.0)
		return
	var r := cab.route
	var end := r[r.size() - 1] if r.size() > 0 else dest
	var before := r[r.size() - 2] if r.size() > 1 else cab.global_position
	cab.global_position = end
	cab.rotation = (end - before).angle()
	cab.speed = 0.0
	cab.velocity = Vector2.ZERO
	cab.route = PackedVector2Array()
	Game.map.load_around(end)
	Game.main.camera.global_position = end
	Game.main.camera.reset_smoothing()
	Game.player.global_position = end
	await get_tree().create_timer(0.3).timeout
	Game.hud.fade(0.0)
	Game.hud.say(_who(), "There ye go. Didnae even see the M8, did ye?", 2.5)
	_skipping = false
	get_out(false)


## Out the cab: pays the meter (unless already paid).
func get_out(pay := true) -> void:
	var m: Mick = Game.player
	if m == null:
		return
	if pay and meter > 0.0:
		var fare := int(ceilf(meter))
		if Game.cash >= fare:
			Game.add_cash(-fare)
			Game.notify.emit("Fare: £%d. Cheers, pal." % fare, 2.0)
		else:
			Game.add_cash(-Game.cash)
			Game.hud.say(_who(), "Ye're short? Ach, gie's whit ye've got. Tight git.", 2.5)
	m.riding = null
	m.visible = true
	m.collision_layer = 4
	m.collision_mask = 1 | 2
	if cab and is_instance_valid(cab):
		var side := Vector2.from_angle(cab.rotation + PI * 0.5) * 2.0
		m.global_position = Game.map.find_open_spot(cab.global_position - side, 0.4, 10.0)
		Game.main.sfx("door")
	cancel()


func _physics_process(dt: float) -> void:
	if state == "" or _skipping:
		return
	var m: Mick = Game.player
	if cab == null or not is_instance_valid(cab) or cab.wrecked or cab.ai != "taxi":
		if state == "riding":
			get_out(false)
			Game.notify.emit("That's yer taxi done for.", 2.0)
		else:
			cancel("Yer taxi's no' comin'.")
		return
	if m == null or m.dead:
		if state == "riding":
			m.riding = null
		cancel()
		return
	_t += dt
	match state:
		"coming":
			var d := cab.global_position.distance_to(m.global_position)
			if m.car:
				cancel("Got yer ain motor? Taxi cancelled.")
			elif d < 12.0 or (cab.arrived and d < 70.0):
				cab.route = PackedVector2Array()
				state = "waiting"
				_wait_t = 0.0
				cab.horn_t = 0.4
				Game.main.sfx("horn")
				Game.notify.emit(("Yer bus is here." if mode == "bus" else "Yer taxi's here.") + " Press MOTOR tae hop in.", 3.0)
			elif _t > 3.0 and fmod(_t, 3.0) < dt:
				cab.plan_to(m.global_position)
				# Stuck in traffic or lost? Bring it roond the corner.
				if d > _best_d - 3.0 and _t - _best_t > 12.0:
					_bring_close(m.global_position)
				elif d < _best_d - 3.0:
					_best_d = d
					_best_t = _t
			if _t > 60.0 and state == "coming":
				cancel("The taxi couldnae find ye. Try a main road.")
		"waiting":
			_wait_t += dt
			if cab.global_position.distance_to(m.global_position) > 60.0 or _wait_t > 45.0:
				cancel("Ye left the taxi waitin'. It's away.")
		"riding":
			meter += cab.global_position.distance_to(_last_pos) / 100.0 * PER_100M
			_last_pos = cab.global_position
			m.global_position = cab.global_position
			if Game.wanted_level > 0:
				Game.hud.say(_who(), "The polis? Naw, naw. OOT!", 2.5)
				get_out()
				return
			_patter_t -= dt
			if _patter_t <= 0.0:
				_patter_t = Game.rng.randf_range(14.0, 22.0)
				var lines: Array = BUS_PATTER if mode == "bus" else PATTER
				Game.hud.say(_who(), lines[Game.rng.randi() % lines.size()], 4.0)
			if cab.arrived or cab.route.is_empty():
				Game.hud.say(_who(), "Here we are, pal." if mode == "taxi" else "Yer stop. Mind the step.", 2.0)
				get_out()
