class_name OddJob
extends Node
## Quick jobs from the yellow phone boxes: Big Tam rings wi' something dodgy.
## Nick a certain motor, sort somebody oot, torch a car, or get somewhere fast.
## Each one done ups the multiplier. Lose or run oot o' time and it's a fail.

signal done(passed: bool)

const STEAL := {
	"cab": ["a black hack", "Ma cousin's startin' a taxi firm. Dinnae ask."],
	"van": ["a van", "Big flitting the night. Ah need wheels wi' a back."],
	"sports": ["a Girder GT", "Somethin' flash. The yellow wans. Ah've a buyer in Bearsden."],
	"police": ["a polis motor", "Aye, a POLIS motor. Ah've got a pal that does stag dos."],
	"bus": ["a bus", "Wan o' the purple buses. Don't ask whit for. Seriously, don't."],
}
const TARGETS := ["Wee Shuggie", "Fat Boaby", "Mad Rab", "Specky Davie", "Shifty Senga"]

var id := "odd_job"
var kind := ""
var actors := {}
var marks: Array = []
var time_left := 0.0
var reward := 300
var host: Node = null
var _goal := Vector2.ZERO
var _want := ""
var _over := false
var _tick := 0.0
var _rng := RandomNumberGenerator.new()


static func start(host_: Node, at: Vector2) -> OddJob:
	var j := OddJob.new()
	j.host = host_
	host_.add_child(j)
	Game.mission = j
	j._begin(at)
	return j


func _begin(at: Vector2) -> void:
	_rng.randomize()
	Game.main.sfx("ring")
	kind = ["steal", "hit", "dash", "torch", "steal", "hit"][_rng.randi() % 6]
	Game.player_died.connect(_lost.bind("Ye're deid. Tam's no' payin' a deid man."))
	Game.player_busted.connect(_lost.bind("Lifted. Tam's pretendin' he's never heard o' ye."))
	Game.hud.pager("TAM: Ring ring. It's me. Pick up.")
	match kind:
		"steal":
			_want = STEAL.keys()[_rng.randi() % STEAL.size()]
			_goal = _road_spot(at, 160.0, 380.0)
			time_left = 300.0
			reward = 500 if _want in ["police", "bus", "sports"] else 350
			await _say("TAM", "Mick. Ah need %s. %s" % [STEAL[_want][0], STEAL[_want][1]])
			await _say("TAM", "Bring it tae the lock-up. Ah've marked it. Five minutes.")
		"hit":
			var who: String = TARGETS[_rng.randi() % TARGETS.size()]
			var p := _road_spot(at, 120.0, 300.0)
			var n := NPC.new()
			n.setup("ned")
			n.display_name = who.to_upper()
			n.look["jacket"] = Color(0.95, 0.95, 0.2)
			n.max_health = 70.0
			n.health = 70.0
			Game.main.add_actor(n, RoadNet.pavement_point(RoadNet.nearest(p, 40.0, false)[0], RoadNet.nearest(p, 40.0, false)[1], 1) if not RoadNet.nearest(p, 40.0, false).is_empty() else p)
			n.state = "stand"
			actors["target"] = n
			time_left = 240.0
			reward = 300
			await _say("TAM", "%s owes me two grand and he's been mouthin' aff aboot it." % who)
			await _say("TAM", "He's the wan in the yella jaicket. Put him on his arse. Four minutes.")
		"dash":
			_goal = _road_spot(at, 250.0, 520.0)
			time_left = at.distance_to(_goal) / 11.0 + 30.0
			reward = 250
			await _say("TAM", "There's a parcel needs collectin' and the guy leaves in %d seconds." % int(time_left))
			await _say("TAM", "Don't open it. Just GO.")
		"torch":
			var p2 := _road_spot(at, 150.0, 320.0)
			var hit := RoadNet.nearest(p2, 40.0)
			var spot := RoadNet.lane_point(hit[0], hit[1], 1) if not hit.is_empty() else p2
			var c: Car = Game.main.spawn_car("saloon", spot, 0.0, Color(0.85, 0.7, 0.2))
			c.ai = "parked"
			actors["target_car"] = c
			time_left = 240.0
			reward = 400
			Game.player.weapons["rocket"] = int(Game.player.weapons.get("rocket", 0)) + 2
			await _say("TAM", "Some fanny in a gold motor dinged ma Escort and drove aff.")
			await _say("TAM", "Ah've left ye a wee present: two rockets. Make that motor disappear. Four minutes.")
	_update_marks()


func _road_spot(from: Vector2, dmin: float, dmax: float) -> Vector2:
	for i in 30:
		var a := _rng.randf() * TAU
		var p := from + Vector2(cos(a), sin(a)) * _rng.randf_range(dmin, dmax)
		var hit := RoadNet.nearest(p, 40.0)
		if hit.is_empty():
			continue
		var q := RoadNet.lane_point(hit[0], hit[1], 1)
		if not Game.map.is_water(q):
			return q
	return from + Vector2(dmin, 0)


func _say(who: String, line: String) -> void:
	await Game.hud.say_wait(who, Game.clean(line))


func _update_marks() -> void:
	marks.clear()
	match kind:
		"steal":
			marks.append([_goal, Color(0.95, 0.75, 0.1), "LOCK-UP"])
		"dash":
			marks.append([_goal, Color(0.95, 0.75, 0.1), "!"])
		"hit":
			var t = actors.get("target")
			if t and is_instance_valid(t):
				marks.append([(t as Node2D).global_position, Color(1, 0.2, 0.2), "X"])
		"torch":
			var c = actors.get("target_car")
			if c and is_instance_valid(c):
				marks.append([(c as Node2D).global_position, Color(1, 0.2, 0.2), "X"])
	Game.hud.set_mission_marks(marks)
	if not _paged:
		_paged = true
		Game.hud.pager("TAM: " + _objective(), 7.0)


var _paged := false


func _process(dt: float) -> void:
	if _over or time_left <= 0.0 and kind == "":
		return
	if get_tree().paused:
		return
	time_left -= dt
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_update_marks()
		Game.objective_changed.emit(_objective() + "   TIME %d:%02d" % [int(maxf(time_left, 0.0)) / 60, int(maxf(time_left, 0.0)) % 60])
	if time_left <= 0.0:
		_finish(false, "Too slow, Mick. Tam's no' happy.")
		return
	var m = Game.player
	match kind:
		"steal":
			if m.car and m.car.kind == _want and not m.car.wrecked and m.car.global_position.distance_to(_goal) < 7.0 and absf(m.car.speed) < 7.0:
				var c: Car = m.car
				m.exit_car(true)
				c.queue_free()
				_finish(true, "Lovely motor. Tam's boys'll have it in bits by dinner.")
		"dash":
			if m.global_position.distance_to(_goal) < 6.0:
				_finish(true, "Parcel collected. It's tickin'. Probably fine.")
		"hit":
			var t = actors.get("target")
			if t == null or not is_instance_valid(t):
				_finish(false, "He's done a runner. Lost him.")
			elif (t as NPC).down:
				_finish(true, "Message delivered. Tam says ta.")
			elif (t as NPC).state == "stand" and (t as Node2D).global_position.distance_to(m.global_position) < 14.0:
				(t as NPC).state = "flee"
				Game.main.bark(t, "Aw naw, it's Tam's boy!")
		"torch":
			var c2 = actors.get("target_car")
			if c2 == null or not is_instance_valid(c2):
				_finish(false, "The motor's gone.")
			elif (c2 as Car).exploded:
				_finish(true, "Ha! That'll learn him tae ding an Escort.")


func _objective() -> String:
	match kind:
		"steal":
			return "Nick %s and drive it tae the lock-up." % STEAL[_want][0]
		"hit":
			return "Knock doon the guy in the yella jaicket."
		"dash":
			return "Get tae the marker before the time runs oot."
		"torch":
			return "Blow up the gold motor."
	return ""


func _lost(msg: String) -> void:
	_finish(false, msg)


func _finish(passed: bool, msg: String) -> void:
	if _over:
		return
	_over = true
	if passed:
		Game.award(reward, Game.player.global_position, "JOB DONE")
		Game.bump_multiplier()
		Game.hud.big("JOB DONE!", Color(0.3, 1.0, 0.4))
	else:
		Game.hud.big("JOB FAILED", Color(1, 0.3, 0.2))
	Game.hud.notify(Game.clean(msg), 3.5)
	for k in actors:
		var a = actors[k]
		if a and is_instance_valid(a) and a is NPC:
			(a as NPC).state = "walk"
	actors.clear()
	marks.clear()
	Game.hud.set_mission_marks([])
	Game.objective_changed.emit("Free roam. Red phone boxes: the story. Yellow: Tam's odd jobs. Crates: goodies.")
	done.emit(passed)
	queue_free()
