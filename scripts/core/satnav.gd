class_name SatNav
extends Node
## Sat nav: plans a road route to wherever Mick's meant tae be going (the
## current mission mark, the nearest red phone box, or a pin dropped on the
## big map), draws it on the streets and the minimap, and calls out turns.

const LOOK_TURN := 260.0        # how far ahead to look for the next turn
const OFF_ROUTE := 28.0         # this far off the line and it recalculates

var target := Vector2.INF       # where we're going
var label := ""                 # what it is ("Mission", "Waypoint"...)
var waypoint := Vector2.INF     # pin dropped on the big map
var waypoint_label := "Waypoint"
var route := PackedVector2Array()
var idx := 0                    # first route point still ahead of Mick
var text := ""                  # "Turn left in 120 m"
var turn := 0                   # -1 left, 1 right, 0 straight, 2 arrived
var dist_left := 0.0            # metres to go along the route
var _think := 0.0
var _replan := 0.0
var _planned_to := Vector2.INF
var _last_turn_said := ""
var _off_count := 0


func set_waypoint(p: Vector2, lbl := "Waypoint") -> void:
	waypoint = p
	waypoint_label = lbl
	_replan = 0.0
	_think = 0.0
	Game.notify.emit("Waypoint set. Follow the blue line.", 2.0)


func clear_waypoint() -> void:
	waypoint = Vector2.INF
	_think = 0.0
	Game.notify.emit("Waypoint cleared.", 1.5)


func _pick_target() -> void:
	var m = Game.player
	label = ""
	target = Vector2.INF
	if waypoint != Vector2.INF:
		if m.global_position.distance_to(waypoint) < 15.0:
			waypoint = Vector2.INF
			Game.notify.emit("Ye've arrived. Nae bother.", 2.0)
		else:
			target = waypoint
			label = waypoint_label
			return
	var marks: Array = Game.hud._mission_marks
	if not marks.is_empty():
		target = marks[0][0]
		label = "Mission"
		return
	if Game.mission == null and Game.main:
		var bd := INF
		for mk in Game.main.markers:
			var d: float = (mk[1] as Vector2).distance_to(m.global_position)
			if d < bd:
				bd = d
				target = mk[1]
				label = "Phone box"


func _process(dt: float) -> void:
	var m = Game.player
	if m == null or Game.main == null or Game.hud == null:
		return
	_think -= dt
	_replan -= dt
	if _think <= 0.0:
		_think = 1.0
		_pick_target()
	if target == Vector2.INF:
		route = PackedVector2Array()
		text = ""
		return
	var pos: Vector2 = m.global_position
	if pos.distance_to(target) < 12.0:
		route = PackedVector2Array()
		text = "Ye're here"
		turn = 2
		dist_left = 0.0
		return
	var need := route.is_empty() or _planned_to.distance_to(target) > 15.0
	# Off the line? Recalculate (with a wee bit of cheek).
	if not need and _off_route(pos) and _replan <= 0.0:
		need = true
		_off_count += 1
		if _off_count % 3 == 0:
			Game.hud.say("SAT NAV", ["Recalculatin'. Ye missed it, ya numpty.", "Recalculatin'. Ah said LEFT.", "Recalculatin'. Dae ye want tae get there or no?"][Game.rng.randi() % 3], 2.5)
	if need and _replan <= 0.0:
		_replan = 2.0
		_planned_to = target
		route = Route.plan(pos, target)
		idx = 0
	_advance(pos)
	_directions(pos)


func _off_route(pos: Vector2) -> bool:
	if route.size() < 2:
		return true
	var best := INF
	for i in range(maxi(0, idx - 2), mini(route.size(), idx + 8)):
		best = minf(best, route[i].distance_to(pos))
	return best > OFF_ROUTE


func _advance(pos: Vector2) -> void:
	# Move idx along to the closest point in the next stretch of route.
	var best := INF
	var bi := idx
	for i in range(idx, mini(route.size(), idx + 14)):
		var d := route[i].distance_to(pos)
		if d < best:
			best = d
			bi = i
	idx = bi


func _directions(pos: Vector2) -> void:
	if route.size() < 2:
		text = "Head %s, %s" % [_compass(target - pos), _metres(pos.distance_to(target))]
		turn = 0
		dist_left = pos.distance_to(target)
		return
	dist_left = Route.length_of(route.slice(idx)) + pos.distance_to(route[idx])
	# Walk along looking for a bend of more than ~35 degrees.
	var acc := pos.distance_to(route[idx])
	var found := 0
	var at := 0.0
	var i := idx
	while i < route.size() - 2 and acc < LOOK_TURN:
		var a := route[i]
		var b := route[i + 1]
		# Compare the heading over ~14 m before and after b.
		var j := i + 1
		var after := b
		var span := 0.0
		while j < route.size() - 1 and span < 14.0:
			span += route[j].distance_to(route[j + 1])
			j += 1
			after = route[j]
		var h1 := (b - a).angle()
		var h2 := (after - b).angle()
		var dh := wrapf(h2 - h1, -PI, PI)
		acc += a.distance_to(b)
		if absf(dh) > 0.6 and b.distance_to(a) > 0.5:
			found = 1 if dh > 0.0 else -1    # y is down: clockwise = right
			at = acc
			break
		i += 1
	if found == 0:
		if dist_left < LOOK_TURN:
			text = "Arrive in %s" % _metres(dist_left)
			turn = 2
		else:
			text = "Straight on for %s" % _metres(minf(acc, dist_left))
			turn = 0
		return
	turn = found
	var side := "right" if found > 0 else "left"
	if at < 25.0:
		text = "Turn %s now" % side
	else:
		text = "Turn %s in %s" % [side, _metres(at)]
	# Call out the turn once when it's close.
	var key := "%s@%d" % [side, int(route[i + 1].x) * 7 + int(route[i + 1].y)]
	if at < 60.0 and key != _last_turn_said:
		_last_turn_said = key
		if Game.main.has_method("sfx"):
			Game.main.sfx("pickup")


static func _metres(m: float) -> String:
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % int(roundf(m / 10.0) * 10.0)


static func _compass(v: Vector2) -> String:
	var names := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	var a := posmod(int(roundf(v.angle() / (PI / 4.0))), 8)
	return names[a]
