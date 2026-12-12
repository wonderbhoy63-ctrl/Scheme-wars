class_name NPC
extends Person
## A Glaswegian on foot. Walks the pavements of the real road network, and
## reacts: most flee when there's trouble, some phone the polis, neds and big
## lads fight back. Missions drive them with walk_to / attack / follow.

const KINDS := {
	"punter": {"jacket": [Color(0.25, 0.28, 0.35), Color(0.4, 0.3, 0.25), Color(0.2, 0.2, 0.22), Color(0.5, 0.15, 0.15)], "fight": 0.15},
	"ned": {"jacket": [Color(0.6, 0.6, 0.62), Color(0.1, 0.1, 0.12), Color(0.85, 0.85, 0.88)], "hat": "cap", "fight": 0.75},
	"goth": {"jacket": [Color(0.04, 0.04, 0.05)], "hair": Color(0.02, 0.02, 0.03), "hair_style": "long", "fight": 0.2},
	"worker": {"jacket": [Color(0.95, 0.6, 0.1), Color(0.9, 0.85, 0.15)], "fight": 0.45},
	"granny": {"jacket": [Color(0.55, 0.35, 0.5), Color(0.35, 0.45, 0.55)], "hair": Color(0.85, 0.85, 0.85), "fight": 0.05},
	"student": {"jacket": [Color(0.3, 0.45, 0.3), Color(0.55, 0.45, 0.3), Color(0.25, 0.35, 0.55)], "fight": 0.2},
	"fan": {"jacket": [Color(0.1, 0.5, 0.25)], "scarf": Color(0.1, 0.55, 0.25), "fight": 0.5},
	"amber": {"jacket": [Color(0.1, 0.1, 0.12)], "sash": Color(1.0, 0.6, 0.05), "fight": 0.1},
	"track_safe": {"jacket": [Color(0.5, 0.2, 0.7)], "fight": 0.3},
	"stag": {"jacket": [Color(0.95, 0.95, 0.95)], "kilt": Color(0.55, 0.1, 0.12), "fight": 0.6},
	"police": {"jacket": [Color(0.05, 0.06, 0.12)], "hat": "cap", "hat_col": Color(0.05, 0.05, 0.1), "fight": 1.0},
	"lady": {"jacket": [Color(0.95, 0.3, 0.6), Color(0.85, 0.1, 0.15), Color(0.55, 0.2, 0.75), Color(0.95, 0.75, 0.2)], "hair_style": "long", "fight": 0.3},
	"dealer": {"jacket": [Color(0.18, 0.18, 0.2), Color(0.08, 0.08, 0.09)], "hat": "cap", "hat_col": Color(0.05, 0.05, 0.05), "fight": 0.7},
}

const LINES := {
	"punter": ["Aye, nae bother.", "Whit you lookin' at?", "Gonnae no' dae that.", "Mon the Clovers."],
	"ned": ["Where ye fae?", "Haw, big man.", "Gie's a fag, mate.", "Whit team d'ye support?"],
	"goth": ["Hmm.", "The sun's oot. Horrible.", "Necropolis later?"],
	"worker": ["On ma break, pal.", "Cannae stop."],
	"granny": ["Ye're awfy thin, son.", "Ma hip's murder."],
	"student": ["Is this Byres Road?", "I'm doin' a PhD in Irn... Girder."],
	"fan": ["Hail hail!", "Wur gonnae win the league."],
	"amber": ["*parp*", "Ra ra ra!"],
	"track_safe": ["Mind the gap, Mick.", "Quiet shift the day."],
	"stag": ["WAHEY!", "Here we go, here we go!", "Whose round is it?", "Ah love youse, ah dae."],
	"police": ["Moving on, son.", "Ah've got ma eye on you.", "Nae loitering."],
	"lady": ["Lookin' for company, darlin'?", "It's Baltic oot here.", "Pull in, then."],
	"dealer": ["Psst. Big man. C'mere.", "Ye wantin' somethin'?", "Ah'm no' here."],
}

var kind := "punter"
var state := "walk"             # walk, stand, flee, fight, follow, cower
var target: Node2D = null       # who to fight
var walk_to = null              # Vector2 or null: head there and stand
var follow: Node2D = null
var speed := 1.4
var face: Node2D = null
var panic_centre := Vector2.ZERO
var hostile_to_player := false
var fight_back := 0.2
var _edge := -1
var _dir := 1
var _s := 0.0
var _side := 1
var _think := 0.0
var _gun_cool := 0.0
var burn_t := 0.0               # >0: on fire
var scored := false
var _grab := 0.0
var _rng := RandomNumberGenerator.new()


func setup(kind_: String, seed_ := 0) -> void:
	kind = kind_ if KINDS.has(kind_) else "punter"
	_rng.seed = seed_ if seed_ != 0 else randi()
	var k: Dictionary = KINDS[kind]
	var jl: Array = k.jacket
	look = {
		"jacket": jl[_rng.randi() % jl.size()],
		"trousers": [Color(0.15, 0.17, 0.25), Color(0.12, 0.12, 0.13), Color(0.35, 0.33, 0.3)][_rng.randi() % 3],
		"skin": [Color(0.95, 0.8, 0.7), Color(0.9, 0.72, 0.6), Color(0.75, 0.55, 0.42), Color(0.45, 0.32, 0.25)][_rng.randi() % 4],
		"hair": [Color(0.2, 0.13, 0.08), Color(0.08, 0.06, 0.05), Color(0.7, 0.5, 0.25), Color(0.6, 0.25, 0.1)][_rng.randi() % 4],
		"hair_style": ["short", "short", "long", "bald"][_rng.randi() % 4],
		"build": _rng.randf_range(0.9, 1.12),
	}
	for key in ["hat", "hat_col", "hair", "hair_style", "scarf", "sash", "kilt"]:
		if k.has(key):
			look[key] = k[key]
	if kind == "amber":
		look["instrument"] = ["drum", "flute", "flute"][_rng.randi() % 3]
	fight_back = float(k.fight)
	speed = _rng.randf_range(1.1, 1.6)
	if kind == "granny":
		speed = 0.8
	if kind == "lady":
		look["female"] = true
		look["hair"] = [Color(0.95, 0.85, 0.45), Color(0.6, 0.1, 0.1), Color(0.08, 0.06, 0.05)][_rng.randi() % 3]
		look["trousers"] = Color(0.08, 0.08, 0.08)
	if kind == "police":
		add_to_group("cops")
		max_health = 60.0
		health = 60.0


func say_line() -> String:
	var l: Array = LINES.get(kind, LINES.punter)
	return l[_rng.randi() % l.size()]


func attack(who: Node2D) -> void:
	target = who
	state = "fight"
	if who == Game.player:
		hostile_to_player = true


func _physics_process(dt: float) -> void:
	_gun_cool = maxf(0.0, _gun_cool - dt)
	if burn_t > 0.0 and not dead:
		burn_t -= dt
		health -= dt * 14.0
		if health <= 0.0 or burn_t <= 0.0:
			look.erase("fire")
			if health <= 0.0:
				die()
				_score(Game.player)
				Game.main.scorch(global_position, 0.8)
			elif state == "panic":
				state = "flee"
	if dead:
		return
	if down:
		move_toward_dir(Vector2.ZERO, 0.0, dt)
		return
	var dir := Vector2.ZERO
	var sp := speed
	_dodge_t -= dt
	if _dodge_t <= 0.0:
		_dodge_t = 0.25
		_check_dodge()
	if _dive > 0.0:
		_dive -= dt
		move_toward_dir(_dive_dir, 6.5, dt)
		return
	match state:
		"fight":
			if target == null or not is_instance_valid(target) or (target is Person and (target as Person).down):
				state = "walk"
			else:
				var to := target.global_position - global_position
				var d := to.length()
				facing = to.angle()
				if weapon in ["pistol", "smg", "shotgun"] and d < 16.0:
					if _gun_cool <= 0.0 and Game.main:
						_gun_cool = 1.3
						Game.main.shoot(self, to.normalized(), 9.0)
					if d > 6.0:
						dir = to / d
						sp = 3.0
				elif d > 1.0:
					dir = to / d
					sp = 4.2
				elif d <= 1.2:
					var hit := punch()
					if hit:
						_cool = 0.9
		"flee":
			if Game.player:
				var away: Vector2 = global_position - Game.player.global_position
				if away.length() > 45.0:
					state = "walk"
				dir = away.normalized()
				sp = 4.5
		"follow":
			if follow and is_instance_valid(follow):
				var to2 := follow.global_position - global_position
				if to2.length() > 2.2:
					dir = to2.normalized()
					sp = 3.6 if to2.length() > 5.0 else 2.2
		"cower":
			pass
		"arrest":
			# The polis on foot: run at Mick and lift him.
			var m = Game.player
			if m == null or Game.wanted_level == 0:
				state = "walk"
			else:
				var tgt: Node2D = m.car if m.car else m
				var to4: Vector2 = tgt.global_position - global_position
				var d4 := to4.length()
				facing = to4.angle()
				if weapon == "pistol" and d4 < 15.0 and d4 > 3.0 and m.car == null:
					if _gun_cool <= 0.0:
						_gun_cool = 1.6
						Game.main.shoot(self, to4.normalized().rotated(_rng.randf_range(-0.12, 0.12)), 8.0)
				var reach := 1.2 if m.car == null else 2.8
				if d4 > reach:
					dir = to4 / d4
					sp = 4.6
					_grab = maxf(0.0, _grab - dt)
				else:
					var slow: bool = m.car == null or absf(m.car.speed) < 2.0
					if slow:
						_grab += dt
						if _grab > (0.7 if m.car == null else 1.4):
							_grab = 0.0
							Game.player_busted.emit()
		"panic":
			# Running about in circles (the burning stag).
			var t := Time.get_ticks_msec() * 0.0012 + float(get_instance_id() % 7)
			var goal := panic_centre + Vector2(cos(t), sin(t * 1.3)) * 4.0
			dir = (goal - global_position).normalized()
			sp = 3.4
		_:
			if walk_to != null:
				var to3: Vector2 = walk_to - global_position
				if to3.length() > 0.6:
					dir = to3.normalized()
					sp = maxf(speed, 1.6)
				else:
					walk_to = null
					state = "stand"
			elif state == "walk":
				dir = _pavement_dir(dt)
			if face and is_instance_valid(face) and state == "stand":
				facing = (face.global_position - global_position).angle()
	move_toward_dir(dir, sp, dt)


## Walk along the pavement of the nearest road, turning at junctions.
func _pavement_dir(_dt: float) -> Vector2:
	if not RoadNet.loaded or RoadNet.edge_count() == 0:
		return Vector2.ZERO
	if _edge < 0:
		var hit := RoadNet.nearest(global_position, 30.0, false)
		if hit.is_empty():
			return Vector2.ZERO
		_edge = hit[0]
		_s = hit[1]
		_dir = 1 if _rng.randf() < 0.5 else -1
		_side = 1 if _rng.randf() < 0.5 else -1
	var target_p := RoadNet.pavement_point(_edge, _s + _dir * 2.5, _side)
	if global_position.distance_to(target_p) < 2.6:
		_s += _dir * 2.0
	var ln := RoadNet.length(_edge)
	if _s > ln or _s < 0.0:
		var node := RoadNet.end_node(_edge, _dir)
		var nx := RoadNet.next_edge(node, _edge, Vector2.INF, _rng, true)
		if nx.is_empty():
			_dir = -_dir
			_s = clampf(_s, 0.0, ln)
		else:
			_edge = nx[0]
			_dir = nx[1]
			_s = 0.0 if _dir > 0 else RoadNet.length(_edge)
	return (target_p - global_position).normalized()


var _dodge_t := 0.0
var _dive := 0.0
var _dive_dir := Vector2.ZERO


## A motor (Mick's) bearin' doon: some folk dive oot the way.
func _check_dodge() -> void:
	var m = Game.player
	if m == null or m.car == null or Game.mission_actor(self) != "" or state in ["fight", "arrest"]:
		return
	var c: Car = m.car
	if absf(c.speed) < 9.0:
		return
	var fwd := Vector2.from_angle(c.rotation) * signf(c.speed)
	var to := global_position - c.global_position
	var ahead := to.dot(fwd)
	var side := to.dot(fwd.orthogonal())
	if ahead > 0.0 and ahead < absf(c.speed) * 0.9 and absf(side) < 2.4 and _rng.randf() < 0.45:
		_dive = 0.45
		_dive_dir = fwd.orthogonal() * (1.0 if side >= 0.0 else -1.0)
		state = "flee"
		Game.main.bark(self, ["Ya mad bastard!", "Watch it!", "AYYYY!"][_rng.randi() % 3])


## Mick knocked this one doon: cash, and it counts for a RAMMY.
func _score(from: Node) -> void:
	if scored or from != Game.player or Game.mission_actor(self) != "":
		return
	scored = true
	Game.award(50 if kind == "police" else 10, global_position)
	if kind == "police":
		Game.add_heat(1.0)
	if Game.frenzy_t > 0.0:
		Game.frenzy_count += 1


## Set alight (the flamethrower, or a big bang nearby).
func ignite(from: Node) -> void:
	if dead:
		return
	burn_t = 4.0
	look["fire"] = true
	if Game.mission_actor(self) == "":
		state = "panic"
		panic_centre = global_position
	if from == Game.player:
		_last_hit_by_mick = true


var _last_hit_by_mick := false


func _on_hit(from: Node) -> void:
	if down and (from == Game.player or (from is Car and (from as Car).blamed)):
		_score(Game.player)
	if from == Game.player:
		Game.add_behaviour(-1.0)
		if Game.mission_actor(self) == "" and not hostile_to_player:
			Game.main.witness_crime(global_position, 1.0)
	if down:
		return
	if kind == "police" and from == Game.player and Game.mission_actor(self) == "":
		Game.add_heat(1.5)
		state = "arrest"
		return
	if from is Node2D and state != "fight" and Game.mission_actor(self) == "":
		if _rng.randf() < fight_back:
			attack(from)
			Game.main.bark(self, ["Ya wee prick!", "Right, you're gettin' it!", "Mon then!"][_rng.randi() % 3])
		else:
			state = "flee"
			Game.main.bark(self, ["Polis! POLIS!", "Get aff me!", "Ah'm phonin' the polis!"][_rng.randi() % 3])


## Run over by a car.
func hit_by_car(car: Node) -> void:
	take_hit(60.0, car)
	knock_down(10.0)


## People nearby run when there's shooting or a fight.
func scare() -> void:
	if kind == "police":
		return
	if state in ["walk", "stand"] and not hostile_to_player and Game.mission_actor(self) == "":
		state = "flee"
