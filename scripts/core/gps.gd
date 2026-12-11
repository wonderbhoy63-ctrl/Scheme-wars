class_name GPS
extends Node
## Sat-nav: plans a route on the real roads to a pin or place, draws it on the
## minimap and big map, and reads out turns ("In 100 metres, turn left").
## Replans if you go off the route; tells you when you've arrived.

var target: Vector3 = Vector3.INF
var target_name := ""
var instruction := ""
var _replan_t := 0.0
var _said := ""
var _idx := 0


func _ready() -> void:
	Game.gps = self


func set_target(p: Vector3, label: String) -> bool:
	target = p
	target_name = label
	_said = ""
	_idx = 0
	return _replan()


func clear() -> void:
	target = Vector3.INF
	instruction = ""
	if Game.taxi == null or Game.taxi.state != "riding":
		Game.gps_path = PackedVector3Array()


func active() -> bool:
	return target != Vector3.INF


func _from() -> Vector3:
	var pl = Game.player
	return pl.vehicle.global_position if pl.vehicle else pl.global_position


func _replan() -> bool:
	var path := Route.plan(_from(), target)
	if path.size() < 2:
		# Off-road destination: just draw a straight line.
		path = PackedVector3Array([_from(), target])
	else:
		path.append(target)
	Game.gps_path = path
	_idx = 0
	return true


func _process(dt: float) -> void:
	if not active() or Game.player == null:
		return
	if Game.taxi and Game.taxi.state == "riding":
		instruction = ""
		return
	var p := _from()
	var path := Game.gps_path
	if Vector2(target.x - p.x, target.z - p.z).length() < 25.0:
		Events.notify.emit("GPS: You have arrived at %s." % target_name, 3.0)
		if Game.audio:
			Game.audio.play("pickup", -6.0)
		clear()
		return
	# Nearest point ahead on the route.
	var best := _idx
	var bd := INF
	for i in range(_idx, mini(path.size(), _idx + 40)):
		var d := Vector2(path[i].x - p.x, path[i].z - p.z).length()
		if d < bd:
			bd = d
			best = i
	_idx = best
	_replan_t -= dt
	if bd > 45.0 and _replan_t <= 0.0:
		_replan_t = 3.0
		_replan()
		Events.notify.emit("GPS: Recalculating...", 1.5)
		return
	# Find the next real turn ahead.
	var dist := bd
	var turn := ""
	var i2 := _idx
	while i2 + 2 < path.size() and dist < 600.0:
		var a := Vector2(path[i2 + 1].x - path[i2].x, path[i2 + 1].z - path[i2].z)
		var j := i2 + 2
		while j < path.size() - 1 and Vector2(path[j].x - path[i2 + 1].x, path[j].z - path[i2 + 1].z).length() < 14.0:
			j += 1
		var b := Vector2(path[j].x - path[i2 + 1].x, path[j].z - path[i2 + 1].z)
		dist += a.length()
		if a.length() > 0.1 and b.length() > 0.1:
			var ang := a.angle_to(b)
			if absf(ang) > 0.6:
				turn = "right" if ang > 0.0 else "left"
				if absf(ang) > 2.2:
					turn = "U-turn"
				break
		i2 += 1
	var total := Route.length_of(path.slice(_idx)) + bd
	if turn == "":
		instruction = "Follow the road  -  %s  (%s)" % [target_name, _fmt(total)]
		return
	var rounded := int(round(dist / 10.0)) * 10
	if turn == "U-turn":
		instruction = "In %d m, make a U-turn  (%s)" % [rounded, _fmt(total)]
	else:
		instruction = "In %d m, turn %s  (%s)" % [rounded, turn, _fmt(total)]
	# Speak it once when it gets close.
	var key := "%d:%s" % [i2, turn]
	if dist < 110.0 and _said != key:
		_said = key
		var line := "Turn %s now." % turn if dist < 35.0 else "In %d metres, turn %s." % [rounded, turn]
		if turn == "U-turn":
			line = "Make a U-turn when possible."
		if Game.voice and Game.settings.get("voices", true):
			Game.voice.say("SATNAV", line)


func _fmt(m: float) -> String:
	if m >= 1000.0:
		return "%.1f km" % (m / 1000.0)
	return "%d m" % int(m)
