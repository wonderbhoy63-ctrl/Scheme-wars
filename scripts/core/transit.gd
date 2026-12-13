class_name Transit
extends Node
## Getting aboot Glesga without nicking a motor: Scot Trail trains between
## the real stations, purple buses between stops, and flights from the
## airport and the City Heliport. Also keeps the list of named places the
## phone and the map use.

const NAMES := {
	"glasgow_airport": "Glesga Airport",
	"armadillo": "The Armadillo",
	"barrowland": "The Barras",
	"byres_road": "Byres Road",
	"cathedral": "The Cathedral",
	"central_station": "Central Station",
	"city_chambers": "City Chambers",
	"clyde_arc": "Squinty Bridge",
	"clydebank_station": "Clydebank",
	"dalmuir": "Dalmuir",
	"duke_statue": "The Duke (GoMA)",
	"finnieston_crane": "Finnieston Crane",
	"george_square": "George Square",
	"hydro": "The Hydro",
	"kelvingrove": "Kelvingrove",
	"peoples_palace": "Glesga Green",
	"queen_street": "Queen Street",
	"riverside_museum": "Riverside Museum",
	"titan_crane": "Titan Crane",
	"university": "The Uni",
	"clovers_park": "Clovers Park",
	"sevco_park": "Sevco Stadium",
	"hampden": "Hampden",
	"paisley_abbey": "Paisley Abbey",
	"pollok_park": "Pollok Park",
	"braehead": "Braehead",
	"tollcross_park": "Tollcross Park",
	"erskine_bridge": "Erskine Bridge",
	"shawlands": "Shawlands",
	"knightswood": "Knightswood",
	"drumchapel": "The Drum",
	"shettleston": "Shettleston",
}
const TRAIN_FARE := 3
const BUS_STOP_R := 9.0
const STATION_R := 22.0
const FLY_R := 40.0
const FLIGHTS := {
	"airport": [["Heli tae the City Heliport", "heli_city", 80], ["Sky tour o' Glesga (plane)", "tour", 50]],
	"heliport": [["Heli tae Glesga Airport", "heli_airport", 80], ["Heli sky tour", "heli_tour", 40]],
}

var stations: Array = []        # [name, platform pos]
var stops: Array = []           # [name, kerb pos]
var airport := Vector2.INF      # terminal
var heliport := Vector2.INF
var ride: Ride = null
var _ride_to := Vector2.INF
var _ride_name := ""
var _ride_kind := ""


func setup() -> void:
	var map: Map2D = Game.map
	RailNet.load_net()
	RoadNet.load_net()
	for st in map.index.get("stations", []):
		var p := Vector2(float(st[1]), float(st[2]))
		var n := RailNet.nearest(p, 90.0)
		if n < 0:
			continue
		stations.append([String(st[0]).replace(" (Rail)", "").replace(" (Glasgow)", ""), RailNet.nodes[n]])
	for k in NAMES:
		if not map.has_landmark(k):
			continue
		var hit := RoadNet.nearest(map.landmark(k), 160.0)
		if hit.is_empty():
			continue
		stops.append([NAMES[k], RoadNet.pavement_point(hit[0], hit[1], 1)])
	var home: Vector2 = Game.main.home_pos
	var hh := RoadNet.nearest(home, 160.0)
	if not hh.is_empty():
		stops.append(["Hame (Dalmuir)", RoadNet.pavement_point(hh[0], hh[1], 1)])
	if map.has_landmark("glasgow_airport"):
		airport = map.find_open_spot(map.landmark("airport_drop_off") if map.has_landmark("airport_drop_off") else map.landmark("glasgow_airport"), 1.0, 60.0)
	# Glasgow City Heliport, on the quay by the Hydro.
	heliport = map.find_open_spot(map.geo(-4.2879, 55.8606), 1.0, 120.0)


## Named places for the sat nav and taxis: [label, pos].
func places() -> Array:
	var out: Array = []
	var nav: SatNav = Game.main.satnav
	if Game.hud and not Game.hud._mission_marks.is_empty():
		out.append(["Next mission", Game.hud._mission_marks[0][0]])
	elif Game.main.markers.size() > 0 and Game.player:
		var best: Array = []
		var bd := INF
		for mk in Game.main.markers:
			var d: float = (mk[1] as Vector2).distance_to(Game.player.global_position)
			if d < bd:
				bd = d
				best = mk
		out.append(["Nearest mission box", best[1]])
	out.append(["Hame", Game.main.home_pos])
	var named: Array = []
	for k in NAMES:
		if Game.map.has_landmark(k):
			named.append([NAMES[k], Game.map.landmark(k)])
	named.append(["City Heliport", heliport])
	for st in stations:
		if st[0] in ["Paisley Gilmour Street", "Partick", "Glasgow Central", "Glasgow Queen Street", "Anniesland", "Shawlands"]:
			named.append([st[0], st[1]])
	named.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	out.append_array(named)
	if nav and nav.waypoint != Vector2.INF:
		out.append(["(clear the pin)", Vector2.INF])
	return out


func nearest(list: Array, p: Vector2) -> Array:
	var best: Array = []
	var bd := INF
	for e in list:
		var d: float = (e[1] as Vector2).distance_to(p)
		if d < bd:
			bd = d
			best = e
	return best


## What can Mick catch where he's standing? "train", "bus", "fly" or "".
func here() -> String:
	var m = Game.player
	if m == null or m.car or m.riding or m.dead:
		return ""
	var p: Vector2 = m.global_position
	var st := nearest(stations, p)
	if not st.is_empty() and p.distance_to(st[1]) < STATION_R:
		return "train"
	var bs := nearest(stops, p)
	if not bs.is_empty() and p.distance_to(bs[1]) < BUS_STOP_R:
		return "bus"
	if p.distance_to(airport) < FLY_R or p.distance_to(heliport) < FLY_R:
		return "fly"
	return ""


func riding() -> bool:
	return ride != null and is_instance_valid(ride)


## The context button at a station / stop / airport.
func use_here() -> void:
	match here():
		"train":
			await _train_menu()
		"bus":
			await _bus_menu()
		"fly":
			await _fly_menu()


func _check_polis() -> bool:
	if Game.wanted_level > 0:
		Game.notify.emit("Wi' the polis on yer tail? The Track Safe team'll no' let ye on.", 2.5)
		return false
	return true


func _paged_pick(title: String, list: Array) -> Array:
	var labels: Array = []
	for e in list:
		labels.append(e[0])
	var i: int = await Game.hud.menu(title, labels)
	if i < 0:
		return []
	return list[i]


func _train_menu() -> void:
	if not _check_polis():
		return
	var p: Vector2 = Game.player.global_position
	var here_st := nearest(stations, p)
	var list: Array = []
	for st in stations:
		if st[0] != here_st[0]:
			list.append(st)
	list.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	var pick := await _paged_pick("SCOT TRAIL  ·  %s\nWhere tae? (£%d)" % [here_st[0], TRAIN_FARE], list)
	if pick.is_empty():
		return
	var track := RailNet.plan(here_st[1], pick[1])
	if track.size() < 2:
		Game.notify.emit("Nae trains run there fae here the day. Replacement bus service, probably.", 3.0)
		return
	if Game.cash < TRAIN_FARE:
		Game.hud.say("TRACK SAFE", "Nae ticket, nae train, pal. Ah'm no' gonnae tell ye again. Well. Ah might.", 3.0)
		return
	Game.add_cash(-TRAIN_FARE)
	Game.hud.say("TRACK SAFE", ["On ye go, pal. Mind the gap.", "Ticket's fine. Nae swearin' at the guard.", "Aye, sit doon an' behave yersel'."][Game.rng.randi() % 3], 3.0)
	_start_ride("train", track, pick[1], pick[0])


func _bus_menu() -> void:
	if not _check_polis():
		return
	var p: Vector2 = Game.player.global_position
	var here_stop := nearest(stops, p)
	var list: Array = []
	for bs in stops:
		if bs[0] != here_stop[0]:
			list.append(bs)
	list.sort_custom(func(a, b): return String(a[0]) < String(b[0]))
	var pick := await _paged_pick("PURPLE BUS  ·  %s\nWhere tae? (£2)" % here_stop[0], list)
	if pick.is_empty():
		return
	Game.main.taxi.hail_bus(pick[1])


func _fly_menu() -> void:
	if not _check_polis():
		return
	var p: Vector2 = Game.player.global_position
	var at_airport := p.distance_to(airport) < p.distance_to(heliport)
	var list: Array = []
	for f in FLIGHTS["airport" if at_airport else "heliport"]:
		list.append([("%s  £%d" % [f[0], f[2]]), f])
	list.append(["Amsterdam (Clovers away day)", ["", "ams", 0]])
	var pick := await _paged_pick("CLYDESIDE AIR  ·  Departures", list)
	if pick.is_empty():
		return
	var f: Array = pick[1]
	if f[1] == "ams":
		Game.hud.say("CHECK-IN", "Amsterdam's no' on this map, son. Ye'd need a bigger phone.", 3.0)
		return
	if Game.cash < int(f[2]):
		Game.hud.say("CHECK-IN", "That's £%d. Ye've no' got it. Next!" % int(f[2]), 2.5)
		return
	Game.add_cash(-int(f[2]))
	var kind := "plane" if f[1] == "tour" else "heli"
	var start := airport if at_airport else heliport
	var path := PackedVector2Array()
	var end := Vector2.ZERO
	var name_ := ""
	match String(f[1]):
		"tour":
			var rw := _runway()
			var a: Vector2 = rw[0]
			var b: Vector2 = rw[1]
			var dir := (b - a).normalized()
			path.append(a)
			path.append(b)
			for k in ["riverside_museum", "university", "george_square", "barrowland", "hydro", "titan_crane"]:
				if Game.map.has_landmark(k):
					path.append(Game.map.landmark(k))
			path.append(a - dir * 2500.0)
			path.append(a - dir * 200.0)
			path.append(a + dir * 900.0)
			end = Game.map.find_open_spot(airport, 1.0, 60.0)
			name_ = "Glesga Airport"
		"heli_city":
			path = _heli_path(start, heliport)
			end = heliport
			name_ = "City Heliport"
		"heli_airport":
			path = _heli_path(start, airport)
			end = airport
			name_ = "Glesga Airport"
		"heli_tour":
			path = _heli_path(start, Game.map.landmark("george_square"))
			path.remove_at(path.size() - 1)
			for k in ["cathedral", "barrowland", "peoples_palace", "hydro"]:
				if Game.map.has_landmark(k):
					path.append(Game.map.landmark(k))
			path.append(heliport)
			end = heliport
			name_ = "City Heliport"
	Game.hud.say("PILOT", ["Belt on. Sick bags are under the seat. Use them.", "Right, hold on tae yer pieces.", "Lovely day for it. Well. It's no' rainin' much."][Game.rng.randi() % 3], 3.0)
	_start_ride(kind, path, end, name_)


func _runway() -> Array:
	var rws: Array = Game.map.index.get("runways", [])
	if rws.is_empty():
		return [airport, airport + Vector2(1500, 0)]
	var r: Array = rws[0]
	return [Vector2(float(r[0]), float(r[1])), Vector2(float(r[2]), float(r[3]))]


func _heli_path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var p := PackedVector2Array([a, a.lerp(b, 0.5), b])
	return p


func _start_ride(kind: String, path: PackedVector2Array, to: Vector2, name_: String) -> void:
	var m: Mick = Game.player
	ride = Ride.new()
	ride.setup(kind, path)
	Game.main.add_child(ride)
	ride.finished.connect(_arrive)
	_ride_to = to
	_ride_name = name_
	_ride_kind = kind
	m.riding = ride
	m.visible = false
	m.collision_layer = 0
	m.collision_mask = 0
	Game.notify.emit(("Next stop: %s" % name_) if kind == "train" else ("Flyin' tae %s" % name_), 2.5)


func skip() -> void:
	if not riding():
		return
	Game.hud.fade(1.0)
	await get_tree().create_timer(0.6).timeout
	if riding():
		ride.jump_to_end()
		ride.global_position = ride.path[ride.path.size() - 1]
		Game.player.global_position = ride.global_position
		Game.map.load_around(ride.global_position)
		Game.main.camera.global_position = ride.global_position
		Game.main.camera.reset_smoothing()
		_arrive()
	await get_tree().create_timer(0.3).timeout
	Game.hud.fade(0.0)


func _arrive() -> void:
	if not riding():
		return
	var m: Mick = Game.player
	var r := ride
	ride = null
	m.riding = null
	m.visible = true
	m.collision_layer = 4
	m.collision_mask = 1 | 2
	var p := _ride_to if _ride_to != Vector2.INF else r.global_position
	m.global_position = Game.map.find_open_spot(p + Vector2(0, 4), 0.5, 40.0)
	Game.map.load_around(m.global_position)
	match _ride_kind:
		"train":
			Game.hud.say("TRACK SAFE", "%s. Mind yer step, pal." % _ride_name, 2.5)
		_:
			Game.hud.say("PILOT", "Welcome tae %s. Local time: still Glesga." % _ride_name, 2.5)
	r.queue_free()


func _physics_process(_dt: float) -> void:
	if riding():
		var m: Mick = Game.player
		if m:
			m.global_position = ride.global_position
	# The wee "you can catch something here" hint.
	var h := here()
	if h != _last_here:
		_last_here = h
		match h:
			"train":
				Game.notify.emit("Scot Trail station. Press TRAIN tae get a ticket.", 2.0)
			"bus":
				Game.notify.emit("Bus stop. Press BUS tae catch one.", 2.0)
			"fly":
				Game.notify.emit("Departures. Press FLY.", 2.0)


var _last_here := ""
