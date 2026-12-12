extends Node
## Global game state and service registry (autoload "Game").
## Holds references to the main systems once the world scene has built them,
## the in-game clock, the player's money and the user settings.

const SETTINGS_PATH := "user://settings.json"

# --- Service references (filled in by scenes/main.gd) -----------------------
var player = null
var city = null
var hud = null
var touch = null
var camera_rig = null
var weather = null
var day_night = null
var audio = null
var radio = null
var wanted: WantedSystem = null
var voice = null
var main = null
var taxi = null
var phone = null
var behaviour = null
var gps = null

## True while a cutscene is playing (player input is ignored).
var in_cutscene := false

## True while the player is using a gamepad; the touch buttons hide themselves.
var using_gamepad := false

# --- State -------------------------------------------------------------------
var cash: int = 250
## Money in Mick's Brassic Bank account (safe if he dies or gets lifted).
var bank: float = 420.0
var bank_log: Array = []
## True while the phone is up: Mick stands still and the touch buttons hide.
var phone_open := false
## True while a question (HUD.ask) is on screen.
var choice_up := false
## What Mick's wearing, and what's in the wardrobe (see Wardrobe).
var outfit := "trackie"
var owned_outfits: Array = ["trackie", "track_safe"]
## Story and world flags (missions done, unlocks), saved with the game.
var flags := {}
## The GPS route being shown on the minimap (lane points), if any.
var gps_path := PackedVector3Array()
## Map pin dropped on the phone map (Vector3.INF when none).
var map_pin: Vector3 = Vector3.INF
## 0-5 police stars. Driven by the wanted system (later module).
var wanted_level: int = 0
## Hours, 0-24. The game starts on a long summer evening.
var time_of_day: float = 18.0
## Days since the start of the game. Day 0 is a Saturday: derby day (see Football).
var day: int = 0
## Game minutes that pass per real second. 0.5 gives a 48-minute day.
var minutes_per_second: float = 0.5
## Camera look input gathered from touch drags this frame (pixels).
var look_delta: Vector2 = Vector2.ZERO

var settings := {
	"graphics": 1,            # 0 Low, 1 Medium, 2 High
	"safe_level": 0,          # 1 = trimmed after a failed start, 2 = also the simpler OpenGL renderer
	"fps60": false,
	"steer_mode": "stick",    # stick, arrows, tilt
	"left_handed": false,
	"button_scale": 1.0,
	"button_opacity": 0.55,
	"look_sensitivity": 1.0,
	"reduced_violence": false,
	"subtitles": true,
	"aim_assist": true,
	"music_volume": 0.8,
	"sfx_volume": 1.0,
	"voices": true,           # spoken dialogue (text-to-speech placeholder)
	"streamer_mode": false,   # behaviour bar reads Sound / Roaster
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_fresh_start_check()
	_setup_input_map()
	load_settings()
	_boot_check()
	Input.joy_connection_changed.connect(_on_joy_changed)
	if not Input.get_connected_joypads().is_empty():
		using_gamepad = true


func _on_joy_changed(device: int, connected: bool) -> void:
	var pad_name := Input.get_joy_name(device)
	if connected:
		Events.notify.emit("Controller connected: %s" % pad_name)
		set_gamepad_mode(true)
	else:
		Events.notify.emit("Controller disconnected")
		set_gamepad_mode(false)


func set_gamepad_mode(on: bool) -> void:
	if on == using_gamepad:
		return
	using_gamepad = on
	if touch:
		touch.queue_redraw()


const _SWEARS := {"fuckin'": "flippin'", "fucking": "flipping", "fuck": "flip", "shite": "sh—", "shit": "sh—",
	"bastard": "b—", "bawbag": "bawheid", "arse": "erse", "pish": "pish", "wanker": "w—", "dick": "d—"}

## Dialogue filter for the "Reduced violence & swearing" setting.
func clean_text(t: String) -> String:
	if not settings.reduced_violence:
		return t
	for w in _SWEARS.keys():
		t = t.replacen(w, _SWEARS[w])
	return t


## Controller vibration (does nothing without a pad that supports it).
func rumble(weak: float, strong: float, seconds: float) -> void:
	for d in Input.get_connected_joypads():
		Input.start_joy_vibration(d, weak, strong, seconds)


func _input(event: InputEvent) -> void:
	# Switch between touch and controller layouts on whichever was used last.
	if event is InputEventJoypadButton and event.pressed:
		set_gamepad_mode(true)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.5:
		set_gamepad_mode(true)
	elif event is InputEventScreenTouch and event.pressed:
		set_gamepad_mode(false)


func _process(delta: float) -> void:
	_record_tick(delta)
	if not get_tree().paused:
		var t := time_of_day + delta * minutes_per_second / 60.0
		if t >= 24.0:
			day += 1
			_on_new_day()
		time_of_day = fmod(t, 24.0)
	if Input.is_action_just_pressed("pause"):
		toggle_pause()


const WEEKDAYS := ["Saturday", "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]


func weekday_name() -> String:
	return Football.weekday_name(day)


## Mick wears his Clovers scarf from morning till late on match days only.
func scarf_on() -> bool:
	return Football.is_match_day(day) and time_of_day >= 8.0


func _on_new_day() -> void:
	var f := Football.fixture_on(day)
	if not f.is_empty():
		Events.notify.emit("MATCH DAY: %s" % Football.describe(f), 5.0)


func toggle_pause() -> void:
	if hud and hud.has_method("toggle_pause_menu"):
		hud.toggle_pause_menu()


func add_cash(amount: int) -> void:
	cash = max(0, cash + amount)
	Events.cash_changed.emit(cash)


func clock_text() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%s %02d:%02d" % [weekday_name().substr(0, 3), h, m]


func skip_hours(hours: float) -> void:
	var t := time_of_day + hours
	while t >= 24.0:
		t -= 24.0
		day += 1
		_on_new_day()
	time_of_day = t


## Darkness factor 0 (day) to 1 (night), used by lights and windows.
func night_factor() -> float:
	var t := time_of_day
	# Long Scottish summer evenings: fully light 05:30-21:00, dark 23:00-04:00.
	if t >= 5.5 and t <= 21.0:
		return 0.0
	if t > 21.0 and t < 23.0:
		return (t - 21.0) / 2.0
	if t >= 4.0 and t < 5.5:
		return 1.0 - (t - 4.0) / 1.5
	return 1.0


# --- Settings ----------------------------------------------------------------
func save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(settings, "\t"))
	Events.settings_changed.emit()


func load_settings() -> void:
	if FileAccess.file_exists(SETTINGS_PATH):
		var data = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS_PATH))
		if data is Dictionary:
			for k in data.keys():
				if settings.has(k):
					settings[k] = data[k]
	apply_settings()


func apply_settings() -> void:
	Engine.max_fps = 60 if settings.fps60 else 30
	var vp := get_viewport()
	match int(settings.graphics):
		0:
			vp.scaling_3d_scale = 0.6
		1:
			vp.scaling_3d_scale = 0.75
		_:
			vp.scaling_3d_scale = 0.9
	Events.settings_changed.emit()


# --- Input map -----------------------------------------------------------------
## Creates every input action in code so the project file stays readable.
## Touch buttons press these same actions (see scripts/ui/touch_controls.gd),
## so gameplay code only ever reads Input actions.
func _setup_input_map() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"interact": [KEY_F, KEY_E],
		"accelerate": [],
		"brake": [],
		"handbrake": [KEY_SPACE],
		"horn": [KEY_H],
		"camera_left": [KEY_J],
		"camera_right": [KEY_L],
		"camera_up": [KEY_I],
		"camera_down": [KEY_K],
		"pause": [KEY_ESCAPE, KEY_P],
		"attack": [KEY_Q],
		"aim": [KEY_R],
		"roll": [KEY_C],
		"cover": [KEY_V],
		"phone": [KEY_TAB],
		"gear": [KEY_G],
		"talk": [KEY_T],
		"skip": [KEY_ENTER],
		"weapon_next": [KEY_X],
		"radio": [KEY_N],
	}
	var pad_buttons := {
		"jump": JOY_BUTTON_A,
		"interact": JOY_BUTTON_Y,
		"handbrake": JOY_BUTTON_B,
		"sprint": JOY_BUTTON_LEFT_STICK,
		"horn": JOY_BUTTON_RIGHT_STICK,
		"pause": JOY_BUTTON_START,
		"attack": JOY_BUTTON_RIGHT_SHOULDER,
		"aim": JOY_BUTTON_LEFT_SHOULDER,
		"roll": JOY_BUTTON_B,
		"cover": JOY_BUTTON_X,
		"phone": JOY_BUTTON_BACK,
	}
	# Driving uses the triggers (RT gas, LT brake/reverse). D-pad down is a second horn.
	var pad_axes := {
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0],
		"move_back": [JOY_AXIS_LEFT_Y, 1.0],
		"move_left": [JOY_AXIS_LEFT_X, -1.0],
		"move_right": [JOY_AXIS_LEFT_X, 1.0],
		"camera_left": [JOY_AXIS_RIGHT_X, -1.0],
		"camera_right": [JOY_AXIS_RIGHT_X, 1.0],
		"camera_up": [JOY_AXIS_RIGHT_Y, -1.0],
		"camera_down": [JOY_AXIS_RIGHT_Y, 1.0],
		"accelerate": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
		"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
	}
	for action in keys.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in pad_buttons.keys():
		var jb := InputEventJoypadButton.new()
		jb.button_index = pad_buttons[action]
		InputMap.action_add_event(action, jb)
	# Pads with digital triggers, or players who prefer buttons: A = gas, X = brake
	# when driving (A is jump and X is cover on foot; the contexts never overlap).
	for pair in [["accelerate", JOY_BUTTON_A], ["brake", JOY_BUTTON_X]]:
		var alt := InputEventJoypadButton.new()
		alt.button_index = pair[1]
		InputMap.action_add_event(pair[0], alt)
	for pair2 in [["weapon_next", JOY_BUTTON_DPAD_DOWN], ["gear", JOY_BUTTON_DPAD_UP], ["skip", JOY_BUTTON_DPAD_RIGHT], ["talk", JOY_BUTTON_DPAD_LEFT], ["radio", JOY_BUTTON_DPAD_RIGHT]]:
		var gb := InputEventJoypadButton.new()
		gb.button_index = pair2[1]
		InputMap.action_add_event(pair2[0], gb)
	var dpad := InputEventJoypadButton.new()
	dpad.button_index = JOY_BUTTON_DPAD_DOWN
	InputMap.action_add_event("horn", dpad)
	for action in pad_axes.keys():
		var jm := InputEventJoypadMotion.new()
		jm.axis = pad_axes[action][0]
		jm.axis_value = pad_axes[action][1]
		InputMap.action_add_event(action, jm)


# --- Start-up recorder and safe mode ------------------------------------------
## Each start-up step is written to a wee file as it happens. If the phone
## kills the game, the next start knows where it got to, says so on screen,
## and starts in safe mode: Low graphics and no extra crowds; after a second
## failed start it also switches to the simpler OpenGL graphics.
const BOOT_PATH := "user://boot.txt"
const OVERRIDE_PATH := "user://override.cfg"
var safe_mode := false
var boot_report := ""
var boot_log := ""


var playing := false          # set once start-up is done: then the recorder notes what's going on
var _ctx_timer := 0.0
var _objective := ""
var play_crash := ""


## Bumped with every APK; see export_presets.cfg version/code.
const BUILD := 26


## First run of this build: clear out everything older builds left behind,
## including the graphics caches. A cache written by a build that crashed can
## crash every later start, whatever version is installed (the likeliest reason
## even the old v0.12 stopped working). The 2D game's save is left alone.
func _fresh_start_check() -> void:
	var marker := "user://build_%d.txt" % BUILD
	if FileAccess.file_exists(marker):
		return
	for fn in ["save.json", "settings.json", "override.cfg", "boot.txt", "trail.txt", "faults.txt", "build.txt"]:
		if FileAccess.file_exists("user://" + fn):
			DirAccess.remove_absolute("user://" + fn)
	for d in ["user://vulkan", "user://shader_cache", "user://logs"]:
		_remove_dir(d)
	var f := FileAccess.open(marker, FileAccess.WRITE)
	if f:
		f.store_string("fresh start done")


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for fn in dir.get_files():
		DirAccess.remove_absolute(path.path_join(fn))
	DirAccess.remove_absolute(path)


func _boot_check() -> void:
	var prev := ""
	var new_build := false
	if FileAccess.file_exists(BOOT_PATH):
		prev = FileAccess.get_file_as_string(BOOT_PATH).strip_edges()
	Events.objective_changed.connect(func(t: String) -> void: _objective = t.substr(0, 60).replace("\n", " "))
	if int(settings.get("build", 0)) != BUILD:
		# A new version: give it a fair start. Crashes from older builds
		# (and the safe mode they caused) don't count against it.
		settings.build = BUILD
		settings.safe_level = 0
		settings.graphics = 1
		save_settings()
		apply_settings()
		new_build = true
	if FileAccess.file_exists(TRAIL_PATH):
		crash_trail = FileAccess.get_file_as_string(TRAIL_PATH)
	if FileAccess.file_exists(FAULTS_PATH):
		faults_history = FileAccess.get_file_as_string(FAULTS_PATH)
	if prev.begins_with("playing|"):
		# It died mid-game while on screen (going to the background or quitting
		# writes "paused"). Say what was happening; no safe mode for this.
		play_crash = prev.substr(8)
		boot_log = _last_log_errors()
		_save_fault("CRASHED WHILE PLAYING", play_crash)
		prev = "running"
	if prev != "" and prev != "running" and prev != "paused":
		boot_report = prev
		boot_log = _last_log_errors()
		_save_fault("CRASHED WHILE STARTING", prev)
		# An older version's crash is still shown, but a new version always
		# gets one normal try first.
		if not new_build:
			settings.safe_level = mini(int(settings.safe_level) + 1, 3)
			settings.graphics = 0
		save_settings()
		apply_settings()
	safe_mode = int(settings.safe_level) >= 1
	crumb("starting up")


func crumb(stage: String) -> void:
	var f := FileAccess.open(BOOT_PATH, FileAccess.WRITE)
	if f:
		f.store_string(stage)
	print("[start-up] ", stage)
	trace(stage.replace("playing|", ""), stage.begins_with("playing|"))


## Fault log: the last 30 things the game did, with seconds since opening,
## written to user://trail.txt every time so it survives a crash.
const TRAIL_PATH := "user://trail.txt"
const FAULTS_PATH := "user://faults.txt"
var _trail: Array = []
var _last_was_tick := false
var crash_trail := ""          # the trail left by a run that crashed
var faults_history := ""       # earlier fault reports (pause menu: Fault log)

## A step worth noting: during start-up it is also the start-up stage.
func step(what: String) -> void:
	if playing:
		trace(what)
	else:
		crumb(what)


var _frames_seen := 0

func trace(what: String, tick := false) -> void:
	var line := "%6.1fs  %s" % [Time.get_ticks_msec() / 1000.0, what.substr(0, 140)]
	if tick and _last_was_tick and not _trail.is_empty():
		_trail[-1] = line
	else:
		_trail.append(line)
		if _trail.size() > 30:
			_trail.pop_front()
	_last_was_tick = tick
	var f := FileAccess.open(TRAIL_PATH, FileAccess.WRITE)
	if f:
		f.store_string(device_info() + "\n" + "\n".join(_trail))


func device_info() -> String:
	return "Scheme Wars v0.%d | %s | %s | %s | %s %s | mem %d MB" % [
		BUILD, OS.get_model_name(), OS.get_name() + " " + OS.get_version(),
		str(ProjectSettings.get_setting("rendering/renderer/rendering_method.mobile", "?")) if OS.has_feature("mobile") else str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "?")),
		RenderingServer.get_video_adapter_vendor(), RenderingServer.get_video_adapter_name(),
		int(OS.get_static_memory_usage() / 1048576)]


func _save_fault(kind: String, where: String) -> void:
	var report := "=== %s: %s ===\n%s" % [kind, where, crash_trail]
	var old := FileAccess.get_file_as_string(FAULTS_PATH) if FileAccess.file_exists(FAULTS_PATH) else ""
	var parts: Array = Array(old.split("\n@@\n", false))
	parts.push_front(report)
	faults_history = "\n@@\n".join(parts.slice(0, 5))
	var f := FileAccess.open(FAULTS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(faults_history)


## Leave safe mode (picking a graphics level by hand does this).
func leave_safe_mode() -> void:
	settings.safe_level = 0
	safe_mode = false
	if FileAccess.file_exists(OVERRIDE_PATH):
		DirAccess.remove_absolute(OVERRIDE_PATH)


## Error lines from the previous run's log, if Godot kept one.
func _last_log_errors() -> String:
	var dir := DirAccess.open("user://logs")
	if dir == null:
		return ""
	var files := Array(dir.get_files())
	files.sort()
	files.reverse()
	for fn in files:
		if fn == "godot.log":
			continue
		var txt := FileAccess.get_file_as_string("user://logs/" + fn)
		var lines: Array = []
		for l in txt.split("\n"):
			if l.begins_with("ERROR") or l.begins_with("SCRIPT ERROR") or l.contains("crash") or l.contains("signal"):
				lines.append(l.substr(0, 110))
		return "\n".join(lines.slice(maxi(0, lines.size() - 3)))
	return ""


## Every few seconds of play, note what's happening, so a crash can be traced.
func _record_tick(dt: float) -> void:
	if _frames_seen < 900:
		_frames_seen += 1
		if _frames_seen % 30 == 0:
			trace("drew frame %d (%d fps)" % [_frames_seen, Engine.get_frames_per_second()], true)
	if not playing:
		return
	_ctx_timer -= dt
	if _ctx_timer > 0.0:
		return
	_ctx_timer = 1.0
	crumb("playing|" + _context())


func _context() -> String:
	var bits: Array = []
	if player and is_instance_valid(player):
		var pp: Vector3 = player.global_position
		if city:
			bits.append(city.district_at(pp))
		bits.append("at %d,%d" % [int(pp.x), int(pp.z)])
		if player.get("vehicle") != null and is_instance_valid(player.vehicle):
			bits.append("in a " + str(player.vehicle.kind()))
		else:
			bits.append("on foot")
	bits.append(clock_text())
	if weather:
		bits.append(str(weather.state))
	bits.append("gfx %d" % int(settings.graphics))
	bits.append("%d fps" % Engine.get_frames_per_second())
	if wanted and wanted.get("level") != null:
		bits.append("%d stars" % int(wanted.level))
	if _objective != "":
		bits.append("doing: " + _objective)
	return ", ".join(bits)


func _notification(what: int) -> void:
	if not playing:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		crumb("paused")
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_ctx_timer = 0.0
