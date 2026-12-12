class_name Opening
extends RefCounted
## The start of the story at the Titan crane: Chapter 1 "Clyde Built", part 1.
## A good day (three-nil!) that lasts about eleven minutes, then the TV
## licence man, who teaches you the PUNCH button.

const DEF := {
	"title": "Clyde Built (part 1)", "reward": 50,
	"steps": [
		{"title": "SCHEME WARS"},
		{"say": [["MICK", "The Titan. My granda built ships under that. Now it's a tourist thing wi' a gift shop."],
			["TEXT – STEVIE", "CLOVERS 3 – 0 SEVCO. GET IT RIGHT UP THEM"],
			["MICK", "Three-nil. Three-nil. Ya dancer."],
			["TEXT – TAM MORAN", "Tomorrow. Nine sharp. Bring yer da's manners."],
			["MICK", "...Aw, for fuck's sake."],
			["MICK", "Eleven minutes. That's how long the good days last roond here."]]},
		{"title": "CHAPTER 1\nCLYDE BUILT"},
		{"spawn": "licence", "kind": "worker", "name": "TV LICENCE MAN", "look": {"jacket": Color(0.95, 0.85, 0.05), "trousers": Color(0.12, 0.12, 0.14)}, "at": "near:mick:5:2", "face_mick": true, "one_punch": true},
		{"say": [["TV LICENCE MAN", "Afternoon, sir. TV Licensing. Ye're due three hunner. Cash."],
			["MICK", "I've no' got a telly, pal."],
			["TV LICENCE MAN", "Then ye'll need a licence for no' havin' one. Three hunner or I'm takin' yer microwave."]]},
		{"knock": "licence", "obj": "Punch the TV licence man (PUNCH button)"},
		{"say": [["MICK", "Tell yer boss I've paid. In full."],
			["TV LICENCE MAN", "Ye've no' heard the last o' this! I've got a CLIPBOARD!"]]},
		{"flee": ["licence"]},
		{"title": "+£50\nHe dropped his float"},
		{"say": [["MICK", "Right. The motor's there. Let's see whit the city's got."]]},
		{"flag": "chapter1_done"},
	],
}


static func play(main: Node) -> void:
	var m := StoryMission.start(main, "clyde_built_1", DEF)
	await m.done
	if not Game.flags.get("chapter1_done", false):
		# Failed somehow (wasted?): don't leave the story stuck.
		Game.flags["chapter1_done"] = true
	Game.objective_changed.emit("Free roam. Follow the red arrow tae the ringin' phone box (Byres Road). Yellow phone boxes (and the Jobs app on yer phone) are side jobs.")
