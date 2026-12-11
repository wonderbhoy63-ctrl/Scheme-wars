class_name Encounter
extends Node
## Street encounters and chatting to anybody:
## - A ned or a fan walks up: "Where ye fae?" or "Whit team d'ye support?"
##   Give the wrong answer (or ignore them) and they and their pals set about ye.
## - TALK to anyone on the street: greet, banter, ask for directions, bung
##   them a fiver, rob them, or take a selfie wi' them.

var npc: NPC
var peds: PedManager
var _rng := RandomNumberGenerator.new()
var _question := ""
var _team := ""


func begin(n: NPC, mgr: PedManager) -> void:
	npc = n
	peds = mgr
	_rng.randomize()
	Game.main.add_child(self)
	npc.walk_to = Game.player.global_position
	npc.face = Game.player
	_approach()


func _approach() -> void:
	# Let them walk up to Mick.
	for i in 40:
		await get_tree().create_timer(0.2).timeout
		if not _valid():
			queue_free()
			return
		var d := npc.global_position.distance_to(Game.player.global_position)
		npc.walk_to = Game.player.global_position
		if d < 2.4:
			break
		if d > 45.0 or Game.player.vehicle:
			_give_up()
			return
	npc.walk_to = Vector3.INF
	npc.face = Game.player
	if npc.kind == "clovers" or npc.kind == "sevco":
		_team = npc.kind
	else:
		_team = "clovers" if _rng.randf() < 0.5 else "sevco"
	if npc.kind != "ned" or _rng.randf() < 0.5:
		_ask_team()
	else:
		_ask_where()


func _valid() -> bool:
	return is_instance_valid(npc) and not npc.down and not npc.dead and Game.player and not Game.player.dead


func _give_up() -> void:
	if is_instance_valid(npc):
		npc.face = null
		npc.walk_to = Vector3.INF
		npc.state = "walk"
	queue_free()


func _ask_where() -> void:
	_question = "where"
	var here: String = Game.city.district_at(Game.player.global_position)
	if here == "":
		here = "roon here"
	Game.hud.say(npc.display_name, "Here, you. Where ye fae?", 2.5)
	var opts := ["%s, same as you" % here, "Dalmuir", "Ah'm fae the moon, pal", "(Walk away)"]
	Game.hud.ask("Where ye fae?", opts, _answer_where.bind(here), 9.0)


func _answer_where(i: int, here: String) -> void:
	if not _valid():
		queue_free()
		return
	var home_turf := here in ["Dalmuir", "Clydebank", "Yoker"]
	match i:
		0:
			_pass(["Sound. Ye got a fag?", "Aye, thought ah knew yer face.", "Nae bother, big man. On ye go."])
		1:
			if home_turf:
				_pass(["Dalmuir? Sound. Say hello tae yer maw.", "Ah know yer cousin. Nae bother."])
			else:
				_fail(["DALMUIR? Ye're a long way fae hame. Get him!", "Bankies roon here? Naw. Naw naw naw."])
		2:
			if _rng.randf() < 0.5:
				_pass(["Hahaha, the moon. Ye're a character, you. On ye go."])
			else:
				_fail(["Smart arse, eh? Ah'll send ye back there!"])
		_:
			_walk_off()


func _ask_team() -> void:
	_question = "team"
	Game.hud.say(npc.display_name, "Whit team d'ye support?", 2.5)
	var opts := ["The Clovers", "Sevco", "Ah'm Partick Thistle, me", "(Walk away)"]
	Game.hud.ask("Whit team d'ye support?", opts, _answer_team, 9.0)


func _answer_team(i: int) -> void:
	if not _valid():
		queue_free()
		return
	var scarf: bool = Game.scarf_on()
	match i:
		0:
			if _team == "clovers":
				_pass(["Hail hail! Good man yersel.", "Get in! Ye comin' tae the game?"])
			else:
				_fail(["A Clovers fan? In MA street? Right, lads!", "Wrong answer, pal."])
		1:
			if scarf:
				_fail(["Sevco? Wi' a Clovers scarf on? Ya lyin' bawbag!"])
			elif _team == "sevco":
				_pass(["Good answer, big man. On ye go."])
			else:
				_fail(["SEVCO? Oh, ye've done it noo.", "Wrong answer, pal."])
		2:
			_pass(["Thistle? Aw, ye poor soul. Here, have a crisp.", "Partick Thistle? Nae bother. Ye've suffered enough."])
		_:
			_walk_off()


func _pass(lines: Array) -> void:
	Game.hud.say(npc.display_name, lines[_rng.randi() % lines.size()], 3.0)
	if Game.behaviour:
		Game.behaviour.add(0.5, "")
	await get_tree().create_timer(2.0).timeout
	_give_up()


func _fail(lines: Array) -> void:
	Game.hud.say(npc.display_name, lines[_rng.randi() % lines.size()], 2.5)
	npc.attack(Game.player)
	for pal in peds.pals_of(npc):
		if pal.kind == npc.kind or pal.kind == "ned":
			pal.attack(Game.player)
	Events.notify.emit("They're settin' aboot ye! Fight back or leg it!", 3.0)
	queue_free()


func _walk_off() -> void:
	if npc.brave and _rng.randf() < 0.6:
		_fail(["Ah'm talkin' tae you! Don't you walk away fae me!"])
	else:
		Game.hud.say(npc.display_name, "Aye, keep walkin', ya fanny.", 2.5)
		_give_up()


# --- TALK to anyone ------------------------------------------------------------
const GREET := [
	["MICK", "Awright?"], ["MICK", "How's it gaun?"], ["MICK", "Fine day for it, eh?"],
]
const GREET_BACK := ["No' bad, yersel?", "Aye, surviving.", "Who are you?", "Aye, awright son.", "Cannae complain. Well, ah can, but naebody listens."]
const BANTER := [
	["Here, is that yer face or are ye just glad tae see me?", "Ya cheeky wee..."],
	["Ye look like ye've been dragged through a hedge backwards.", "Ah huv. It's been a day."],
	["Nice jaicket. Did ye nick it aff a scarecrow?", "Better than yours, ya clown."],
	["Is it aye this windy or is that just you?", "Haha, get it up ye."],
	["Whit's the story, Jackanory?", "Nae story. Just skint."],
]
## Replies to "hiya" by who you're talking to.
const GREET_KIND := {
	"ned": ["Whit you lookin' at?", "Gie's a fag an' ah'll tell ye.", "Mon the Bankie Young Team, ya dancer."],
	"goth": ["Hi. The sun's oot. Ah'm no' happy aboot it.", "Darkness and that. Ye know how it is.", "Ah'm only here 'cause ma eyeliner's dried oot."],
	"granny": ["Oh hello son. Ye've got a lovely beard. Ma Jimmy had a beard.", "Mind yer manners an' ah'll mind mine.", "Ye'll have had yer tea?"],
	"clovers": ["Hail hail! Ye goin' the gemme?", "Awright big man. Whit a season, eh?"],
	"sevco": ["Ye're no' wan o' them, are ye?", "Awright. Mind, it's a match day."],
	"police": ["Movin' along, sir. Nothin' tae see here.", "Evenin'. Behave yersel', mind.", "Ah've got ma eye on you, Reid."],
	"track_safe": ["Awright Mick! Ye on shift the day?", "Here, Mick, mind the 17:42's runnin' late again.", "Big man! Station's been mental the day."],
	"worker": ["Cannae stop, ah'm on ma break.", "Ah'm meant tae be fixin' that road. It can wait.", "Ye no' workin' the day? Lucky bastard."],
	"student": ["Hiya! Sorry, ah'm English Lit. Ah've got a seminar.", "Is it aye this wet?", "Know anywhere cheap for a pint?"],
	"stag": ["WAHEY! Big man! Ye comin' wi' us?", "Ah'm gettin' married on Saturday an' ah cannae feel ma face!"],
	"piper": ["Ah know four tunes. This is aw four at once.", "Tourists love it. Locals want me deid.", "Requests? Aye. Ah'll play it anyway."],
	"big_issue": ["Big Ishoo! Big Ishoo! ...Awright, pal. Want wan?", "Three quid an' ye get a crossword ye'll never finish.", "Ah've sold four the day. One wis tae a dug."],
	"ice_cream": ["A 99 wi' raspberry? Ye're a man o' culture.", "Ah've been parked here since 1987. The van's no' moved either.", "Oyster? Slider? Mars bar wafer? Ah'll see whit ah've got."],
}
const BANTER_ANGRY := ["Ye want a square go? Eh?", "Say that again. Go on.", "Right. That's it."]
const THANKS := ["Aw, cheers big man! Ye're a gent.", "A fiver? Ah'll get masel a sausage roll. Ta!", "Ye're too good tae me. Ah'll no' forget this."]
const ROB_GIVE := ["Awright! Awright! Take it!", "Please, it's aw ah've got!", "Ye're a disgrace, so ye are!"]
const ROB_FIGHT := ["Rob me? ME? Come ahead then!", "Ha! You and whose army?"]


static func talk(n: NPC) -> void:
	var e := Encounter.new()
	Game.main.add_child(e)
	e.npc = n
	e._rng.randomize()
	n.face = Game.player
	n.walk_to = Vector3.INF
	var opts := ["Say hiya", "Banter", "Ask for directions", "Bung them a fiver", "Rob them", "Take a selfie wi' them", "(Leave)"]
	Game.hud.ask("Talk to the %s" % n.display_name.to_lower(), opts, e._talk_choice, 12.0)


func _talk_choice(i: int) -> void:
	if not _valid():
		queue_free()
		return
	var who := npc.display_name
	match i:
		0:
			var g: Array = GREET[_rng.randi() % GREET.size()]
			Game.hud.say(g[0], g[1], 2.0)
			var pool: Array = GREET_KIND.get(npc.kind, GREET_BACK)
			if _rng.randf() < 0.25:
				pool = GREET_BACK
			Game.hud.say(who, str(pool[_rng.randi() % pool.size()]), 2.5)
			if Game.behaviour:
				Game.behaviour.add(0.5, "")
		1:
			var b: Array = BANTER[_rng.randi() % BANTER.size()]
			Game.hud.say("MICK", b[0], 3.0)
			if npc.brave and _rng.randf() < 0.3:
				Game.hud.say(who, BANTER_ANGRY[_rng.randi() % BANTER_ANGRY.size()], 2.5)
				npc.attack(Game.player)
			else:
				Game.hud.say(who, b[1], 2.5)
		2:
			var keys: Array = Game.city.index.landmarks.keys()
			var key: String = keys[_rng.randi() % keys.size()]
			if key == "airport_drop_off":
				key = "george_square"
			var lp: Vector3 = Game.city.landmark(key)
			var nice := key.replace("_", " ").capitalize()
			var to := lp - npc.global_position
			var dirs := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
			var a := fposmod(atan2(to.x, -to.z), TAU)
			var compass: String = dirs[int(round(a / (TAU / 8.0))) % 8]
			Game.hud.say("MICK", "Here, how dae ah get tae the %s?" % nice, 2.5)
			Game.hud.say(who, "The %s? That's aboot %.1f k %s. Ah'll stick it on yer phone." % [nice, to.length() / 1000.0, compass], 3.5)
			if Game.gps:
				Game.gps.set_target(lp, nice)
		3:
			if Game.cash >= 5:
				Game.add_cash(-5)
				Game.hud.say(who, THANKS[_rng.randi() % THANKS.size()], 3.0)
				if Game.behaviour:
					Game.behaviour.add(3.0, "Bunged somebody a fiver")
			else:
				Game.hud.say("MICK", "Och, ah've no' even got a fiver.", 2.0)
		4:
			Game.hud.say("MICK", "Right. Empty yer pockets.", 2.0)
			Events.crime.emit("mugging", npc.global_position, Game.player, npc)
			if Game.behaviour:
				Game.behaviour.add(-6.0, "")
			if npc.brave and _rng.randf() < 0.6:
				Game.hud.say(who, ROB_FIGHT[_rng.randi() % ROB_FIGHT.size()], 2.5)
				npc.attack(Game.player)
			else:
				var amt := _rng.randi_range(5, 60)
				Game.add_cash(amt)
				Game.hud.say(who, ROB_GIVE[_rng.randi() % ROB_GIVE.size()], 2.5)
				Events.notify.emit("Robbed £%d. Ye're a right Cunt Cunt." % amt if not Game.settings.get("reduced_violence", false) else "Robbed £%d." % amt, 2.5)
				npc.flee(Game.player.global_position)
		5:
			Game.hud.say("MICK", "Here, gonnae take a selfie?", 2.0)
			Game.hud.say(who, ["Go on then. Get ma good side.", "Aye, nae bother. Say 'square sausage'!"][_rng.randi() % 2], 2.5)
			if Game.phone:
				Game.phone.post("@MickReid", "Me and a random %s. Glasgow's miles better." % who.to_lower())
			if Game.behaviour:
				Game.behaviour.add(1.0, "")
		_:
			pass
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(npc) and npc.state != "fight" and npc.state != "flee":
		npc.face = null
	queue_free()
