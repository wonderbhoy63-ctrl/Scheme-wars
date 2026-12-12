class_name OddJob
extends Node
## Runs one side job from SideJobs (rung through a yellow phone box, or picked
## on Mick's phone). Each kind plays a wee bit differently; see SideJobs.
## Passing one pays out, ups the multiplier and ticks it off the list.

signal done(passed: bool)

var id := "odd_job"
var job := {}
var kind := ""
var actors := {}
var marks: Array = []
var time_left := 0.0
var reward := 300
var host: Node = null
var _goal := Vector2.ZERO
var _from := Vector2.INF        # deliver: where the cargo's collected
var _stops: Array = []          # rounds
var _stop_i := 0
var _want := ""
var _over := false
var _live := false
var _tick := 0.0
var _hold := 0.0                # heat: seconds held so far
var _cargo_car: Car = null      # deliver: the motor the cargo's in
var _cargo_hp := 0.0
var _rider_in := false          # fare: passenger aboard
var _board_t := 0.0
var _gone_t := 0.0              # chase: how long the motor's been too far ahead
var _rng := RandomNumberGenerator.new()


static func start(host_: Node, at: Vector2, job_id := "") -> OddJob:
	var j := OddJob.new()
	j.host = host_
	host_.add_child(j)
	Game.mission = j
	j._begin(at, job_id)
	return j


func _begin(at: Vector2, job_id: String) -> void:
	_rng.randomize()
	job = SideJobs.by_id(job_id) if job_id != "" else SideJobs.pick(_rng)
	if job.is_empty():
		job = SideJobs.pick(_rng)
	id = "side_" + str(job.id)
	kind = job.kind
	reward = int(job.get("reward", 300))
	Game.main.sfx("ring")
	Game.player_died.connect(_lost.bind("Ye're deid. Naebody's payin' a deid man."))
	Game.player_busted.connect(_lost.bind("Lifted. Job's a bogey."))
	Game.hud.pager("%s: Ring ring. Pick up." % _giver())
	Game.hud.notify("SIDE JOB: " + str(job.title), 3.5)
	var p: Vector2 = Game.player.global_position
	match kind:
		"steal":
			_want = job.want
			_goal = _place(job.get("to", "pick"), at, 160.0, 380.0)
			time_left = 300.0
		"hit":
			var spot := _place(job.get("at", "pick"), at, 110.0, 260.0)
			var n := _person("ned", spot)
			n.display_name = str(job.who)
			n.look["jacket"] = Color(0.95, 0.95, 0.2)
			n.max_health = 70.0
			n.health = 70.0
			actors["target"] = n
			time_left = 240.0
		"dash":
			_goal = _place(job.get("to", "pick"), at, 250.0, 520.0)
			time_left = p.distance_to(_goal) / 10.0 + 35.0
		"torch":
			var p2 := _place(job.get("at", "pick"), at, 150.0, 320.0)
			var hit := RoadNet.nearest(p2, 40.0)
			var spot2 := RoadNet.lane_point(hit[0], hit[1], 1) if not hit.is_empty() else p2
			var c: Car = Game.main.spawn_car("saloon", spot2, 0.0, Color(0.85, 0.7, 0.2))
			c.ai = "parked"
			actors["target_car"] = c
			time_left = 240.0
			Game.player.weapons["rocket"] = int(Game.player.weapons.get("rocket", 0)) + 2
		"deliver":
			if job.has("from"):
				_from = _place(job.from, at, 150.0, 300.0)
			_goal = _place(job.get("to", "pick"), _from if _from != Vector2.INF else at, 250.0, 500.0)
			var leg: float = p.distance_to(_from) if _from != Vector2.INF else 0.0
			time_left = (leg + (_from if _from != Vector2.INF else p).distance_to(_goal)) / 9.0 + 75.0
		"chase":
			var s := _place("ahead", at, 25.0, 40.0)
			var v: Car = Game.main.spawn_car(str(job.get("car", "hatchback")), s, Game.player.facing)
			v.ai = "chase"
			v.cruise = 16.0
			v.plan_to(_place("pick", s, 600.0, 900.0))
			actors["runner"] = v
			time_left = 180.0
		"rounds":
			var from := at
			for st in job.stops:
				var q := _place(st, from, 130.0, 280.0)
				_stops.append(q)
				from = q
			var tot := 0.0
			var last: Vector2 = p
			for q2 in _stops:
				tot += last.distance_to(q2)
				last = q2
			time_left = tot / 9.0 + 60.0
		"fare":
			var spot3 := _place(job.get("at", "pick"), at, 70.0, 160.0)
			var look: String = job.get("look", "punter")
			var n2 := _person("stag" if look == "groom" else ("granny" if look == "granny" else "punter"), spot3)
			if look == "thomas":
				for k in StoryData.THOMAS:
					n2.look[k] = StoryData.THOMAS[k]
			n2.display_name = str(job.who)
			actors["rider"] = n2
			_goal = _place(job.get("to", "pick"), spot3, 300.0, 600.0)
			time_left = p.distance_to(spot3) / 8.0 + spot3.distance_to(_goal) / 9.0 + 90.0
		"heat":
			time_left = 150.0 + float(job.get("hold", 45.0))
		"rammy":
			var c0 := _place(job.get("at", "pick"), at, 90.0, 200.0)
			for i in int(job.get("count", 5)):
				var a := TAU * i / float(job.get("count", 5))
				var n3 := _person(str(job.get("people", "ned")), Game.map.find_open_spot(c0 + Vector2(cos(a), sin(a)) * 3.5, 0.4, 8.0))
				actors["r%d" % i] = n3
			time_left = 180.0
	for ln in job.get("intro", []):
		await _say(str(ln[0]), str(ln[1]))
	if _over:
		return
	_live = true
	_update_marks()


## Where a place word lands. "pick" is a road spot dmin..dmax from `from`.
func _place(word, from: Vector2, dmin: float, dmax: float) -> Vector2:
	var s := str(word)
	if s == "pick":
		return _road_spot(from, dmin, dmax)
	if s == "ahead":
		var f := Vector2.from_angle(Game.player.facing)
		var hit := RoadNet.nearest(Game.player.global_position + f * dmin, 60.0)
		if not hit.is_empty():
			return RoadNet.lane_point(hit[0], hit[1], 1)
		return _road_spot(from, dmin, dmax)
	if s.begins_with("near:mick"):
		var hit2 := RoadNet.nearest(Game.player.global_position + Vector2(8, 6), 40.0, false)
		if not hit2.is_empty():
			return RoadNet.pavement_point(hit2[0], hit2[1], 1)
	return StoryMission.place(s)


func _road_spot(from: Vector2, dmin: float, dmax: float) -> Vector2:
	for i in 30:
		var a := _rng.randf() * TAU
		var p := from + Vector2(cos(a), sin(a)) * _rng.randf_range(dmin, dmax)
		var hit := RoadNet.nearest(p, 40.0)
		if hit.is_empty():
			continue
		var q := RoadNet.lane_point(hit[0], hit[1], 1)
		if not Game.map.is_water(q) and not Game.map.in_building(q):
			return q
	return from + Vector2(dmin, 0)


func _person(kind_: String, at: Vector2) -> NPC:
	var n := NPC.new()
	n.setup(kind_)
	var hit := RoadNet.nearest(at, 40.0, false)
	var spot := RoadNet.pavement_point(hit[0], hit[1], 1) if not hit.is_empty() else at
	if Game.map.is_water(spot) or Game.map.in_building(spot):
		spot = Game.map.find_open_spot(at, 0.4, 20.0)
	Game.main.add_actor(n, spot)
	n.state = "stand"
	return n


func _giver() -> String:
	return str(job.get("giver", "BIG TAM"))


## Thomas says "Michael" until Mick's saved him fae the Young Team.
func _name_fix(t: String) -> String:
	return t.replace("%NAME%", "Mick" if Game.flags.get("done_thomas", false) else "Michael")


func _say(who: String, line: String) -> void:
	await Game.hud.say_wait(who, Game.clean(_name_fix(line)))


func _update_marks() -> void:
	marks.clear()
	var gold := Color(0.95, 0.75, 0.1)
	var red := Color(1, 0.2, 0.2)
	match kind:
		"steal":
			marks.append([_goal, gold, "LOCK-UP"])
		"dash":
			marks.append([_goal, gold, "!"])
		"hit":
			_mark_actor("target", red, "X")
		"torch":
			_mark_actor("target_car", red, "X")
		"chase":
			_mark_actor("runner", red, "!")
		"deliver":
			if _from != Vector2.INF and _cargo_car == null:
				marks.append([_from, gold, "PICK UP"])
			else:
				marks.append([_goal, gold, "DROP"])
		"rounds":
			if _stop_i < _stops.size():
				marks.append([_stops[_stop_i], gold, "%d/%d" % [_stop_i + 1, _stops.size()]])
		"fare":
			if _rider_in:
				marks.append([_goal, gold, "DROP"])
			else:
				_mark_actor("rider", Color(0.3, 0.8, 1.0), "PICK UP")
		"rammy":
			for k in actors:
				var a = actors[k]
				if a and is_instance_valid(a) and not (a as NPC).down:
					marks.append([(a as Node2D).global_position, red, "X"])
	Game.hud.set_mission_marks(marks)


func _mark_actor(key: String, col: Color, label: String) -> void:
	var a = actors.get(key)
	if a and is_instance_valid(a):
		marks.append([(a as Node2D).global_position, col, label])


func _process(dt: float) -> void:
	if _over or not _live or get_tree().paused:
		return
	time_left -= dt
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_update_marks()
		Game.objective_changed.emit(_objective() + "   TIME %d:%02d" % [int(maxf(time_left, 0.0)) / 60, int(maxf(time_left, 0.0)) % 60])
	if time_left <= 0.0:
		_finish(false, str(job.get("fail", "Too slow.")))
		return
	var m = Game.player
	match kind:
		"steal":
			if m.car and m.car.kind == _want and not m.car.wrecked and m.car.global_position.distance_to(_goal) < 7.0 and absf(m.car.speed) < 7.0:
				var c: Car = m.car
				m.exit_car(true)
				c.queue_free()
				_win()
		"dash":
			if m.global_position.distance_to(_goal) < 6.0:
				_win()
		"hit":
			var t = actors.get("target")
			if t == null or not is_instance_valid(t):
				_finish(false, str(job.get("fail", "Lost him.")))
			elif (t as NPC).down:
				_win()
			elif (t as NPC).state == "stand" and (t as Node2D).global_position.distance_to(m.global_position) < 14.0:
				(t as NPC).state = "flee"
				Game.main.bark(t, ["Aw naw!", "No' the day, pal!", "It wisnae me!"][_rng.randi() % 3])
		"torch":
			var c2 = actors.get("target_car")
			if c2 == null or not is_instance_valid(c2):
				_finish(false, str(job.get("fail", "The motor's gone.")))
			elif (c2 as Car).exploded:
				_win()
		"chase":
			_chase(dt)
		"deliver":
			_deliver()
		"rounds":
			if _stop_i < _stops.size():
				var q: Vector2 = _stops[_stop_i]
				if m.global_position.distance_to(q) < (9.0 if m.car else 5.0):
					_stop_i += 1
					Game.main.sfx("pickup")
					if _stop_i >= _stops.size():
						_win()
					else:
						Game.hud.popup(q, "%d/%d" % [_stop_i, _stops.size()], Color(1, 0.9, 0.3))
						_update_marks()
		"fare":
			_fare(dt)
		"heat":
			var need := int(job.get("stars", 2))
			if Game.wanted_level >= need:
				_hold += dt
				if _hold >= float(job.get("hold", 45.0)):
					_win()
		"rammy":
			var left := 0
			for k in actors:
				var a = actors[k]
				if a and is_instance_valid(a) and not (a as NPC).down:
					left += 1
					var n := a as NPC
					if n.state == "stand" and n.global_position.distance_to(m.global_position) < 10.0:
						n.attack(m)
			if left == 0:
				_win()


func _chase(dt: float) -> void:
	var v = actors.get("runner")
	if v == null or not is_instance_valid(v):
		_finish(false, str(job.get("fail", "They got away.")))
		return
	var car := v as Car
	if car.wrecked or car.exploded or car.player_inside:
		_win()
		return
	if car.arrived or car.route.is_empty():
		car.plan_to(_road_spot(car.global_position, 500.0, 800.0))
	if car.global_position.distance_to(Game.player.global_position) > 230.0:
		_gone_t += dt
		if _gone_t > 6.0:
			_finish(false, str(job.get("fail", "They got away.")))
	else:
		_gone_t = 0.0


func _deliver() -> void:
	var m = Game.player
	if _cargo_car == null:
		if m.car and not m.car.wrecked and (_from == Vector2.INF or m.car.global_position.distance_to(_from) < 9.0):
			_cargo_car = m.car
			_cargo_hp = m.car.health
			Game.main.sfx("pickup")
			Game.hud.notify("Loaded: %s. Drive gentle." % job.get("cargo", "the goods"), 3.0)
			_update_marks()
		return
	if not is_instance_valid(_cargo_car) or _cargo_car.wrecked:
		_finish(false, _name_fix(str(job.get("fail", "It's ruined."))))
		return
	var hurt := _cargo_hp - _cargo_car.health
	if hurt > float(job.get("fragile", 999.0)):
		_finish(false, _name_fix(str(job.get("fail", "It's ruined."))))
		return
	if m.car == _cargo_car and _cargo_car.global_position.distance_to(_goal) < 9.0 and absf(_cargo_car.speed) < 4.0:
		_win()


func _fare(dt: float) -> void:
	var m = Game.player
	var r = actors.get("rider")
	if r == null or not is_instance_valid(r) or (r as NPC).down:
		_finish(false, "Ye've battered yer ain passenger. That's no' how taxis work.")
		return
	var rider := r as NPC
	if not _rider_in:
		if m.car and not m.car.wrecked and absf(m.car.speed) < 1.5 and m.car.global_position.distance_to(rider.global_position) < 7.0:
			_board_t += dt
			if _board_t > 0.6:
				_rider_in = true
				rider.visible = false
				rider.collision_layer = 0
				rider.process_mode = Node.PROCESS_MODE_DISABLED
				Game.main.sfx("door")
				Game.hud.say(str(job.who), ["Ta, son. Mind the speed bumps.", "Right, step on it.", "Is this motor nicked? Naw, don't tell me."][_rng.randi() % 3], 3.0)
				_update_marks()
		else:
			_board_t = 0.0
		return
	if m.car == null or m.car.wrecked:
		# Mick's got oot (or the motor's done): the passenger gets oot an' waits.
		_rider_in = false
		_board_t = 0.0
		rider.process_mode = Node.PROCESS_MODE_INHERIT
		rider.global_position = Game.map.find_open_spot(m.global_position + Vector2(0, 2.5), 0.4, 10.0)
		rider.visible = true
		rider.collision_layer = 4
		rider.state = "stand"
		Game.hud.say(str(job.who), "Ah'll just wait here then, will ah?", 2.5)
		_update_marks()
		return
	rider.global_position = m.car.global_position
	if m.car.global_position.distance_to(_goal) < 10.0 and absf(m.car.speed) < 4.0:
		rider.process_mode = Node.PROCESS_MODE_INHERIT
		rider.global_position = Game.map.find_open_spot(m.car.global_position + Vector2(0, 3), 0.4, 10.0)
		rider.visible = true
		rider.collision_layer = 4
		rider.state = "walk"
		_win()


func _objective() -> String:
	match kind:
		"steal":
			return "Nick a %s and drive it tae the lock-up." % {"cab": "black hack", "van": "van", "sports": "yella Girder GT", "police": "polis motor", "icecream": "ice cream van", "bus": "bus"}.get(_want, _want)
		"hit":
			return "Knock doon %s (yella jaicket)." % job.who
		"dash":
			return "Get tae the marker!"
		"torch":
			return "Blow up the gold motor."
		"chase":
			return "Wreck their motor afore they get away!"
		"deliver":
			if _cargo_car == null:
				return ("Pick up %s in a motor." if _from != Vector2.INF else "Get in a motor wi' %s.") % job.get("cargo", "the goods")
			var hurt := maxf(0.0, _cargo_hp - _cargo_car.health) if is_instance_valid(_cargo_car) else 0.0
			return "Deliver %s. Damage %d/%d" % [job.get("cargo", "the goods"), int(hurt), int(job.get("fragile", 999.0))]
		"rounds":
			return "Get tae stop %d of %d." % [mini(_stop_i + 1, _stops.size()), _stops.size()]
		"fare":
			return ("Drive %s tae the marker." if _rider_in else "Pick up %s in a motor (stop beside them).") % str(job.who).capitalize()
		"heat":
			return "Get %d stars an' keep them: %d/%ds" % [int(job.get("stars", 2)), int(_hold), int(job.get("hold", 45.0))]
		"rammy":
			return "Sort oot the %s." % ("stag do" if job.get("people", "") == "stag" else "Young Team")
	return ""


func _win() -> void:
	_finish(true, str(job.get("win", "Job done.")))


func _lost(msg: String) -> void:
	_finish(false, msg)


func _finish(passed: bool, msg: String) -> void:
	if _over:
		return
	_over = true
	if passed:
		var first := not SideJobs.is_done(str(job.id))
		Game.flags["side_" + str(job.id)] = true
		Game.award(reward, Game.player.global_position, "JOB DONE")
		Game.bump_multiplier()
		Game.add_behaviour(1.0)
		Game.hud.big("JOB DONE!", Color(0.3, 1.0, 0.4))
		if first:
			Game.hud.pager("SIDE JOBS: %d/%d done" % [SideJobs.done_count(), SideJobs.JOBS.size()], 5.0)
	else:
		Game.hud.big("JOB FAILED", Color(1, 0.3, 0.2))
	Game.hud.say(_giver(), Game.clean(_name_fix(msg)), 4.0)
	for k in actors:
		var a = actors[k]
		if a and is_instance_valid(a):
			if a is NPC:
				var n := a as NPC
				n.process_mode = Node.PROCESS_MODE_INHERIT
				n.visible = true
				n.collision_layer = 4
				if not n.down:
					n.state = "walk"
			elif a is Car and (a as Car).ai == "chase" and not (a as Car).player_inside:
				(a as Car).ai = "traffic"
	actors.clear()
	marks.clear()
	Game.hud.set_mission_marks([])
	Game.objective_changed.emit("Free roam. Red phone boxes: the story. Yellow: side jobs. Or check the Jobs app on yer phone.")
	done.emit(passed)
	queue_free()
