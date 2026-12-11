class_name BehaviourScale
extends Node
## The Guid Cunt <-> Cunt Cunt scale: +100 is a pillar of the community,
## -100 is a menace. Good deeds (paying fares, helping folk, saving people)
## push it up; crimes push it down. Streamer mode relabels it Sound / Roaster.

var value := 0.0


func _ready() -> void:
	Game.behaviour = self
	Events.crime.connect(_on_crime)


func add(amount: float, why: String) -> void:
	var before := value
	value = clampf(value + amount, -100.0, 100.0)
	if why != "" and absf(value - before) >= 0.5:
		Events.notify.emit("%s  (%s%d)" % [why, "+" if amount > 0 else "", int(round(amount))], 2.5)


func _on_crime(kind: String, _pos: Vector3, offender: Node, _victim: Node) -> void:
	if offender != Game.player:
		return
	var hit: float = {
		"assault": -2.0, "assault_weapon": -4.0, "murder": -12.0, "cop_assault": -6.0,
		"cop_murder": -15.0, "car_theft": -3.0, "carjack": -5.0, "gunfire": -2.0,
		"train_theft": -4.0, "plane_theft": -5.0, "robbery": -6.0, "mugging": -5.0,
	}.get(kind, -1.0)
	add(hit, "")


static func labels() -> Array:
	if Game.settings.get("streamer_mode", false) or Game.settings.get("reduced_violence", false):
		return ["SOUND", "ROASTER"]
	return ["GUID CUNT", "CUNT CUNT"]


func label() -> String:
	var l := labels()
	if value > 25.0:
		return l[0]
	if value < -25.0:
		return l[1]
	return "AWRIGHT"
