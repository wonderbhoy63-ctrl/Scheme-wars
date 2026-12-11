class_name WantedSystem
extends Node
## The polis's interest in Mick: heat points turn into 0-5 stars.
## Crimes add heat when the polis see them, or when a witness phones them in.
## Stay out of sight long enough and the stars go away.
## Pure logic (add_crime / tick) so it can be unit tested without a scene.

const THRESHOLDS := [0.0, 10.0, 30.0, 60.0, 100.0, 160.0]
const HEAT := {
	"assault": 10.0, "assault_weapon": 15.0, "murder": 30.0, "cop_assault": 25.0, "cop_murder": 60.0,
	"car_theft": 10.0, "carjack": 12.0, "gunfire": 12.0, "train_theft": 12.0, "plane_theft": 35.0,
	"reported": 10.0,
}
const MIN_STARS := {"murder": 2, "cop_assault": 2, "cop_murder": 3, "plane_theft": 2}

var heat := 0.0
var level := 0
var unseen_time := 0.0
var flashing := false
## True once the PoliceManager is running (it works out who can see Mick).
var external_tick := false
## After the stars go up, the polis need time to arrive: no evading until then.
var grace := 0.0


static func stars_for(h: float) -> int:
	var s := 0
	for i in THRESHOLDS.size():
		if h >= THRESHOLDS[i]:
			s = i
	return s


## Seconds out of sight needed to lose the polis at a given level.
static func evade_time(stars: int) -> float:
	return 8.0 + stars * 5.0


func add_crime(kind: String, seen: bool) -> void:
	if not seen and kind != "reported" and kind != "gunfire" and kind != "plane_theft":
		return
	heat += HEAT.get(kind, 10.0)
	var min_s: int = MIN_STARS.get(kind, 1)
	if stars_for(heat) < min_s:
		heat = THRESHOLDS[min_s]
	unseen_time = 0.0
	_set_level(stars_for(heat))


## Called by NPC witnesses and police.
func report(kind: String, _pos: Vector3, seen_by_police := false) -> void:
	add_crime(kind if seen_by_police else "reported", true)


## seen: does any polis unit have eyes on Mick right now?
func tick(dt: float, seen: bool) -> void:
	if level == 0:
		return
	if seen:
		unseen_time = 0.0
		flashing = false
		grace = 0.0
		return
	if grace > 0.0:
		grace -= dt
		flashing = false
		return
	unseen_time += dt
	flashing = true
	if unseen_time >= evade_time(level):
		clear()


func clear() -> void:
	heat = 0.0
	unseen_time = 0.0
	flashing = false
	_set_level(0)


func _set_level(l: int) -> void:
	l = clampi(l, 0, 5)
	if l == level:
		return
	if l > level:
		grace = 14.0 + 4.0 * l
	level = l
	if is_inside_tree():
		Game.wanted_level = level
		Events.wanted_changed.emit(level)


func _process(dt: float) -> void:
	if not external_tick:
		tick(dt, false)


## A change of clothes while out of sight: the polis lose the description.
func change_clothes() -> void:
	if level == 0:
		return
	if flashing or level <= 2:
		if level <= 2:
			clear()
		else:
			heat = THRESHOLDS[level - 1]
			_set_level(level - 1)
