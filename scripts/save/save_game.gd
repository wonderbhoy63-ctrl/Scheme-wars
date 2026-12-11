class_name SaveGame
extends RefCounted
## One JSON save in user://save.json. Saved at home (Deepest Darkest Dalmuir),
## when you sleep, and after missions. Loaded automatically on start.
## to_dict()/from_dict() are pure so tests can check the round trip.

const PATH := "user://save.json"
const VERSION := 1


static func to_dict() -> Dictionary:
	var p = Game.player
	var pos: Vector3 = p.global_position if p else Vector3.ZERO
	return {
		"version": VERSION,
		"cash": Game.cash,
		"bank": Game.bank,
		"day": Game.day,
		"time": Game.time_of_day,
		"outfit": Game.outfit,
		"owned_outfits": Game.owned_outfits.duplicate(),
		"flags": Game.flags.duplicate(true),
		"behaviour": Game.behaviour.value if Game.behaviour else 0.0,
		"weapons": p.weapons.duplicate() if p else {"fists": 1},
		"weapon": p.weapon if p else "fists",
		"max_health": p.max_health if p else 100.0,
		"armour": p.armour if p else 0.0,
		"pos": [pos.x, pos.y, pos.z],
	}


static func from_dict(d: Dictionary) -> void:
	Game.cash = int(d.get("cash", Game.cash))
	Game.bank = float(d.get("bank", Game.bank))
	Game.day = int(d.get("day", Game.day))
	Game.time_of_day = float(d.get("time", Game.time_of_day))
	Game.outfit = str(d.get("outfit", "trackie"))
	Game.owned_outfits = Array(d.get("owned_outfits", Game.owned_outfits))
	Game.flags = Dictionary(d.get("flags", {}))
	if Game.behaviour:
		Game.behaviour.value = float(d.get("behaviour", 0.0))
	var p = Game.player
	if p:
		p.weapons = {}
		var w: Dictionary = d.get("weapons", {"fists": 1})
		for k in w.keys():
			if WeaponData.TYPES.has(k):
				p.weapons[k] = int(w[k])
		p.weapons["fists"] = 1
		p.max_health = float(d.get("max_health", 100.0))
		p.health = p.max_health
		p.armour = float(d.get("armour", 0.0))
		var wid: String = str(d.get("weapon", "fists"))
		p.set_weapon(wid if p.weapons.has(wid) else "fists")
	Events.cash_changed.emit(Game.cash)


static func save() -> bool:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		Events.notify.emit("Couldnae save the game!", 3.0)
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	return true


static func has_save() -> bool:
	return FileAccess.file_exists(PATH)


static func load_game() -> bool:
	if not has_save():
		return false
	var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(d) != TYPE_DICTIONARY:
		return false
	from_dict(d)
	Wardrobe.wear(Game.outfit)
	return true
