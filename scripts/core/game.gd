extends Node
## Global game state (autoload "Game"): money, story flags, the clock, wanted
## level, settings, saving, the input map and the crash recorder.

signal objective_changed(text: String)
signal notify(text: String, secs: float)
signal cash_changed(amount: int)
signal wanted_changed(level: int)
signal player_died
signal player_busted
signal mission_passed(id: String)
signal mission_failed(id: String)

const BUILD := 37               # bump with every APK (export_presets.cfg version/code)
const SAVE_PATH := "user://save2d.json"
const SETTINGS_PATH := "user://settings2d.json"

var main = null                 # Main
var player = null               # Mick
var map: Map2D = null
var high_t := 0.0                # >0: Space Dust, Mick's flyin'
var run_on := false             # RUN toggled on (tap the button)
var hud = null
var mission = null              # running StoryMission, if any

var cash := 250
var flags := {}
var behaviour := 0.0            # -100 Cunt Cunt .. +100 Guid Cunt
var day := 0
var time_of_day := 18.0         # hours
var minutes_per_second := 1.0   # one game minute per real second
var wanted_level := 0
var heat := 0.0
var rng := RandomNumberGenerator.new()
# Arcade side: the multiplier goes up with jobs done, lives go doon when ye're wasted.
var multiplier := 1
var lives := 3
var frenzy_t := 0.0             # >0 while a RAMMY! is on
var frenzy_count := 0
var frenzy_goal := 0

var settings := {
	"profanity": true,          # false: bleeped swearing, Sound / Roaster labels
	"button_scale": 1.0,
	"left_handed": false,
	"music": true,
	"satnav": true,             # blue route line and turn directions
	"blood": true,              # false: nae blood splats
	"drive_stick": true,        # touch: the stick points where the motor goes
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	rng.randomize()
	_setup_input()
	_load_settings()
	_boot_check()


func _process(dt: float) -> void:
	_record_tick(dt)
	if get_tree().paused:
		return
	time_of_day += dt * minutes_per_second / 60.0
	if time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1


func clock_text() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]


## 0 at midday, 1 in the dead of night.
func night() -> float:
	var t := time_of_day
	if t >= 7.0 and t <= 20.0:
		return 0.0
	if t > 20.0:
		return clampf((t - 20.0) / 2.0, 0.0, 1.0)
	return clampf((7.0 - t) / 2.0, 0.0, 1.0)


func add_cash(n: int) -> void:
	cash = maxi(0, cash + n)
	cash_changed.emit(cash)


## Cash for mayhem, times the multiplier, with a wee "+£" floating up at `at`.
func award(amount: int, at: Vector2, why := "") -> void:
	var n := amount * multiplier
	add_cash(n)
	if hud:
		hud.popup(at, ("+£%d" % n) + ((" " + why) if why != "" else ""), Color(1, 0.9, 0.3))


func bump_multiplier() -> void:
	if multiplier < 5:
		multiplier += 1
		notify.emit("MULTIPLIER x%d" % multiplier, 2.0)


func add_behaviour(n: float) -> void:
	behaviour = clampf(behaviour + n, -100.0, 100.0)


## Swearing filter for the reduced-profanity setting.
func clean(t: String) -> String:
	if settings.profanity:
		return t
	for w in ["fuckin'", "fucking", "fuck", "cunt", "shite", "shit", "bastard", "bawbag", "pish"]:
		t = t.replace(w, "f***" if w.begins_with("f") else "****")
		t = t.replace(w.capitalize(), "F***" if w.begins_with("f") else "****")
	return t


func scale_labels() -> Array:
	return ["GUID CUNT", "CUNT CUNT"] if settings.profanity else ["SOUND", "ROASTER"]


# --- Wanted ----------------------------------------------------------------------
const STAR_HEAT := [0.0, 1.0, 3.0, 6.0, 10.0, 15.0]

func add_heat(amount: float) -> void:
	heat = clampf(heat + amount, 0.0, 18.0)
	_update_level()


func set_wanted(level: int) -> void:
	heat = STAR_HEAT[clampi(level, 0, 5)] + 0.5
	_update_level()


func clear_wanted() -> void:
	heat = 0.0
	_update_level()


func _update_level() -> void:
	var lvl := 0
	for i in range(5, 0, -1):
		if heat >= STAR_HEAT[i]:
			lvl = i
			break
	if lvl != wanted_level:
		wanted_level = lvl
		wanted_changed.emit(lvl)


# --- Saving ----------------------------------------------------------------------
func save_game() -> void:
	var d := {"cash": cash, "flags": flags, "behaviour": behaviour, "day": day, "time": time_of_day, "mult": multiplier, "lives": lives}
	if player:
		d["weapons"] = player.weapons
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH)) if has_save() else null
	if typeof(d) != TYPE_DICTIONARY:
		return
	cash = int(d.get("cash", cash))
	flags = d.get("flags", {})
	behaviour = float(d.get("behaviour", 0.0))
	day = int(d.get("day", 0))
	time_of_day = float(d.get("time", 18.0))
	multiplier = int(d.get("mult", 1))
	lives = maxi(1, int(d.get("lives", 3)))
	if player and d.has("weapons"):
		player.weapons = d.weapons
	cash_changed.emit(cash)


func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings))


func _load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if typeof(d) == TYPE_DICTIONARY:
			for k in d:
				settings[k] = d[k]


# --- Input -----------------------------------------------------------------------
## Keyboard, gamepad and the on-screen buttons all press these actions.
func _setup_input() -> void:
	var keys := {
		"up": [KEY_W, KEY_UP], "down": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"enter": [KEY_F, KEY_E], "punch": [KEY_Q, KEY_CTRL], "shoot": [KEY_R], "run": [KEY_SHIFT],
		"gas": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN], "handbrake": [KEY_SPACE],
		"horn": [KEY_H], "radio": [KEY_N], "pause": [KEY_ESCAPE, KEY_P], "skip": [KEY_ENTER], "weapon": [KEY_X], "taxi": [KEY_T], "phone": [KEY_M], "jump": [KEY_SPACE, KEY_J],
	}
	var pads := {
		"enter": [JOY_BUTTON_Y], "punch": [JOY_BUTTON_X], "shoot": [JOY_BUTTON_RIGHT_SHOULDER], "run": [JOY_BUTTON_A],
		"handbrake": [JOY_BUTTON_B], "horn": [JOY_BUTTON_LEFT_STICK], "pause": [JOY_BUTTON_START],
		"skip": [JOY_BUTTON_A], "weapon": [JOY_BUTTON_DPAD_RIGHT], "radio": [JOY_BUTTON_DPAD_UP], "taxi": [JOY_BUTTON_DPAD_DOWN], "phone": [JOY_BUTTON_BACK], "jump": [JOY_BUTTON_B],
	}
	for a in keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a, 0.2)
		for k in keys[a]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(a, e)
	for a in pads:
		for b in pads[a]:
			var e := InputEventJoypadButton.new()
			e.button_index = b
			InputMap.action_add_event(a, e)
	for pair in [["left", JOY_AXIS_LEFT_X, -1.0], ["right", JOY_AXIS_LEFT_X, 1.0], ["up", JOY_AXIS_LEFT_Y, -1.0], ["down", JOY_AXIS_LEFT_Y, 1.0],
			["gas", JOY_AXIS_TRIGGER_RIGHT, 1.0], ["brake", JOY_AXIS_TRIGGER_LEFT, 1.0]]:
		var e := InputEventJoypadMotion.new()
		e.axis = pair[1]
		e.axis_value = pair[2]
		InputMap.action_add_event(pair[0], e)


# --- Crash recorder ----------------------------------------------------------------
## Writes what the game is doing to user:// as it goes, so after a crash the
## next start can show a fault report (see Main._fault_screen).
const BOOT_PATH := "user://boot2d.txt"
const TRAIL_PATH := "user://trail2d.txt"
var boot_report := ""
var play_crash := ""
var crash_trail := ""
var playing := false
var _trail: Array = []
var _last_tick := false
var _ctx := 0.0
var _frames := 0


func _boot_check() -> void:
	var prev := FileAccess.get_file_as_string(BOOT_PATH).strip_edges() if FileAccess.file_exists(BOOT_PATH) else ""
	if FileAccess.file_exists(TRAIL_PATH):
		crash_trail = FileAccess.get_file_as_string(TRAIL_PATH)
	if prev.begins_with("playing|"):
		play_crash = prev.substr(8)
	elif prev != "" and prev != "running" and prev != "paused":
		boot_report = prev
	crumb("starting up")


func crumb(stage: String) -> void:
	var f := FileAccess.open(BOOT_PATH, FileAccess.WRITE)
	if f:
		f.store_string(stage)
	trace(stage.replace("playing|", ""), stage.begins_with("playing|"))


func step(what: String) -> void:
	if playing:
		trace(what)
	else:
		crumb(what)


func trace(what: String, tick := false) -> void:
	var line := "%6.1fs  %s" % [Time.get_ticks_msec() / 1000.0, what.substr(0, 140)]
	if tick and _last_tick and not _trail.is_empty():
		_trail[-1] = line
	else:
		_trail.append(line)
		if _trail.size() > 30:
			_trail.pop_front()
	_last_tick = tick
	var f := FileAccess.open(TRAIL_PATH, FileAccess.WRITE)
	if f:
		f.store_string(device_info() + "\n" + "\n".join(_trail))


func device_info() -> String:
	return "Scheme Wars 2D v3.1 (build %d) | %s | %s %s | %s" % [BUILD, OS.get_model_name(), OS.get_name(), OS.get_version(), RenderingServer.get_video_adapter_name()]


func _record_tick(dt: float) -> void:
	if _frames < 900:
		_frames += 1
		if _frames % 30 == 0:
			trace("drew frame %d (%d fps)" % [_frames, Engine.get_frames_per_second()], true)
	if not playing:
		return
	_ctx -= dt
	if _ctx > 0.0:
		return
	_ctx = 1.0
	var bits: Array = []
	if player and is_instance_valid(player):
		var p: Vector2 = player.global_position
		bits.append("at %d,%d" % [int(p.x), int(p.y)])
		bits.append("driving" if player.car else "on foot")
	if mission:
		bits.append("mission " + str(mission.id))
	bits.append("%d fps" % Engine.get_frames_per_second())
	crumb("playing|" + ", ".join(bits))


func _notification(what: int) -> void:
	if not playing:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		crumb("paused")
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_ctx = 0.0


## The id a running mission knows this node by, or "" if it isn't in one.
func mission_actor(n: Node) -> String:
	if mission == null or not is_instance_valid(mission):
		return ""
	for k in mission.actors:
		if mission.actors[k] == n:
			return k
	return ""
