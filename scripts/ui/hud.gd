class_name HUD
extends CanvasLayer
## Heads-up display: minimap, clock, cash, wanted stars, objective, subtitles,
## notifications, speedometer, pause/settings menu and the hotwire mini-game.

var minimap: Minimap
var _root: Control
var _clock: Label
var _cash: Label
var _weapon: Label
var _stars: Control
var _objective: Label
var _objective_panel: PanelContainer
var _subtitle: Label
var _notify: Label
var _district: Label
var _speed: Label
var _vehicle_name: Label
var _pause_panel: PanelContainer
var _pause_buttons := {}
var _hotwire_panel: PanelContainer
var _hotwire_seq: Array = []
var _hotwire_step := 0
var _hotwire_time := 0.0
var _hotwire_vehicle: Vehicle = null
var _hotwire_label: RichTextLabel
var _hotwire_bar: ProgressBar
var _loading: ColorRect
var _gps_label: Label
var _scale: BehaviourBar
var _fade: ColorRect
var _choice: PanelContainer
var _choice_box: VBoxContainer
var _choice_cb: Callable
var _choice_t := 0.0
var _choice_n := 0
var _choice_bar: ProgressBar
var _choice_total := 1.0

var _notify_time := 0.0
var _district_time := 0.0
var _vehicle_name_time := 0.0
var _subtitle_queue: Array = []
var _subtitle_time := 0.0
var _theme: Theme

## Controller face buttons share the wire colours (Xbox layout).
const PAD_WIRE := {JOY_BUTTON_A: "GREEN", JOY_BUTTON_B: "RED", JOY_BUTTON_X: "BLUE", JOY_BUTTON_Y: "YELLOW"}
const PAD_WIRE_LABEL := {"GREEN": "A", "RED": "B", "BLUE": "X", "YELLOW": "Y"}
const WIRES := {"RED": Color(0.9, 0.15, 0.1), "BLUE": Color(0.15, 0.35, 0.95), "YELLOW": Color(0.95, 0.85, 0.1), "GREEN": Color(0.15, 0.75, 0.25)}


func _ready() -> void:
	Game.hud = self
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_theme = Theme.new()
	_theme.default_font_size = 24
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = _theme
	add_child(_root)
	_fit_root()
	get_viewport().size_changed.connect(_fit_root)
	_build_status()
	_build_texts()
	_build_pause_menu()
	_build_hotwire()
	_build_loading()
	Events.notify.connect(notify)
	Events.objective_changed.connect(set_objective)
	Events.district_changed.connect(_on_district)
	Events.player_entered_vehicle.connect(_on_enter_vehicle)
	set_objective("")


func _ls(size: int, color := Color.WHITE, outline := 6) -> LabelSettings:
	var s := LabelSettings.new()
	s.font_size = size
	s.font_color = color
	s.outline_size = outline
	s.outline_color = Color(0, 0, 0, 0.9)
	s.shadow_size = 0
	return s


func _label(text: String, settings: LabelSettings, parent: Control = null) -> Label:
	var l := Label.new()
	l.text = text
	l.label_settings = settings
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(parent if parent else _root).add_child(l)
	return l


func _build_status() -> void:
	minimap = Minimap.new()
	minimap.position = Vector2(16, 16)
	minimap.size = Vector2(210, 232)
	_root.add_child(minimap)

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	box.position = Vector2(-300, 12)
	box.size = Vector2(220, 120)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 0)
	_root.add_child(box)
	_clock = _label("18:00", _ls(30), box)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cash = _label("£0", _ls(30, Color(0.55, 0.95, 0.55)), box)
	_cash.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weapon = _label("", _ls(20, Color(0.95, 0.85, 0.5), 5), box)
	_weapon.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_stars = WantedStars.new()
	_stars.custom_minimum_size = Vector2(220, 34)
	box.add_child(_stars)
	_scale = BehaviourBar.new()
	_scale.custom_minimum_size = Vector2(220, 34)
	box.add_child(_scale)


func _build_texts() -> void:
	_objective_panel = PanelContainer.new()
	_objective_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_objective_panel.position = Vector2(-330, 14)
	_objective_panel.size = Vector2(660, 40)
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_objective_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_objective_panel)
	_objective = _label("", _ls(24, Color(1, 0.92, 0.6), 4), _objective_panel)
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_subtitle = _label("", _ls(26, Color.WHITE, 8))
	_subtitle.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_subtitle.position = Vector2(-420, -190)
	_subtitle.size = Vector2(840, 90)
	_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_notify = _label("", _ls(26, Color(1, 1, 1), 8))
	_notify.set_anchors_preset(Control.PRESET_CENTER)
	_notify.position = Vector2(-380, -150)
	_notify.size = Vector2(760, 80)
	_notify.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notify.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_district = _label("", _ls(44, Color(1, 0.85, 0.45), 10))
	_district.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_district.position = Vector2(-620, -330)
	_district.size = Vector2(580, 60)
	_district.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_speed = _label("", _ls(34, Color.WHITE, 8))
	_speed.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_speed.position = Vector2(-100, -60)
	_speed.size = Vector2(200, 50)
	_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_gps_label = _label("", _ls(22, Color(0.55, 0.85, 1.0), 6))
	_gps_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_gps_label.position = Vector2(-330, 62)
	_gps_label.size = Vector2(660, 34)
	_gps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_vehicle_name = _label("", _ls(30, Color(0.8, 0.9, 1.0), 8))
	_vehicle_name.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_vehicle_name.position = Vector2(-620, -380)
	_vehicle_name.size = Vector2(580, 50)
	_vehicle_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## Hide the gameplay HUD (minimap, money, stars...) for cutscenes.
func set_hud_visible(on: bool) -> void:
	for c in _root.get_children():
		if c != _pause_panel and c != _hotwire_panel and c != _loading:
			(c as CanvasItem).visible = on
	if on:
		_objective_panel.visible = _objective.text != ""
		if _choice:
			_choice.visible = Game.choice_up


## Make the HUD root fill the screen (it was 0x0 in v0.1, piling the HUD into a corner).
func _fit_root() -> void:
	_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_root.position = Vector2.ZERO
	_root.size = get_viewport().get_visible_rect().size


func _build_loading() -> void:
	_loading = ColorRect.new()
	_loading.color = Color(0.07, 0.08, 0.09)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_loading)
	_loading.add_child(PosterBackdrop.new())
	var tls := _ls(92, Color(1.0, 0.82, 0.35), 12)
	tls.outline_color = Color(0.2, 0.05, 0.28)
	tls.shadow_size = 8
	tls.shadow_color = Color(0, 0, 0, 0.5)
	var title := _label("SCHEME WARS", tls, _loading)
	_wide(title, 0.0, 40.0, 150.0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var sls := _ls(30, Color(0.95, 0.88, 1.0), 6)
	sls.outline_color = Color(0.2, 0.05, 0.28)
	var sub := _label("GLASGOW  &  CLYDEBANK", sls, _loading)
	_wide(sub, 0.0, 150.0, 190.0)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var tips := [
		"Tip: Folk ask 'Where ye fae?'. Think before ye answer.",
		"Tip: Girder gets ye back on yer feet. It's no' a health drink. It's better.",
		"Tip: Change yer clothes and the polis lose yer description. Yer maw will still recognise ye.",
		"Tip: Scot Trail staff in purple vests keep the stations safe. Be nice tae them.",
		"Tip: Ye can steal a bus. Naebody will notice, it's still late.",
		"Tip: The cone on the Duke's heid is sacred. Act accordingly.",
		"Tip: Match days: green and white in the East End, mind yer scarf.",
		"Tip: Press TALK at yer close (Deepest Darkest Dalmuir) tae save and change.",
	]
	var tip := _label(tips[randi() % tips.size()], _ls(22, Color(1.0, 0.95, 0.85), 4), _loading)
	_wide(tip, 1.0, -84.0, -54.0)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var lbl := _label("Buildin' Glasgow...", _ls(22, Color(0.85, 0.8, 0.95), 4), _loading)
	_wide(lbl, 1.0, -46.0, -16.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## Stretch a label across the screen at a fixed height from the top (anchor 0)
## or bottom (anchor 1).
func _wide(c: Control, anchor: float, top: float, bottom: float) -> void:
	c.anchor_left = 0.0
	c.anchor_right = 1.0
	c.anchor_top = anchor
	c.anchor_bottom = anchor
	c.offset_left = 20.0
	c.offset_right = -20.0
	c.offset_top = top
	c.offset_bottom = bottom


## Ask the player a question with buttons (touch, mouse or controller).
## cb receives the chosen index; running out of time picks the last option.
func ask(question: String, options: Array, cb: Callable, seconds := 10.0) -> void:
	if _choice == null:
		_choice = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.04, 0.04, 0.06, 0.9)
		sb.set_corner_radius_all(12)
		sb.border_color = Color(0.55, 0.35, 0.8)
		sb.set_border_width_all(3)
		for side in ["left", "right", "top", "bottom"]:
			sb.set("content_margin_" + side, 14)
		_choice.add_theme_stylebox_override("panel", sb)
		_root.add_child(_choice)
		_choice_box = VBoxContainer.new()
		_choice_box.add_theme_constant_override("separation", 8)
		_choice.add_child(_choice_box)
	for c in _choice_box.get_children():
		c.queue_free()
	var q := _label(Game.clean_text(question), _ls(26, Color(0.95, 0.8, 0.45), 4), _choice_box)
	q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_choice_bar = ProgressBar.new()
	_choice_bar.show_percentage = false
	_choice_bar.custom_minimum_size = Vector2(0, 6)
	_choice_box.add_child(_choice_bar)
	var first: Button = null
	for i in options.size():
		var b := Button.new()
		b.text = Game.clean_text(options[i])
		b.custom_minimum_size = Vector2(0, 58)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(_choose.bind(i))
		_choice_box.add_child(b)
		if first == null:
			first = b
	var vp := get_viewport().get_visible_rect().size
	var w := minf(560.0, vp.x * 0.6)
	_choice.size = Vector2(w, 0)
	_choice.position = Vector2((vp.x - w) * 0.5, vp.y * 0.32)
	_choice.visible = true
	_choice_cb = cb
	_choice_n = options.size()
	_choice_t = seconds
	_choice_total = seconds
	Game.choice_up = true
	if Game.touch:
		Game.touch.set_enabled(false)
	first.call_deferred("grab_focus")


func choice_open() -> bool:
	return _choice != null and _choice.visible


func _choose(i: int) -> void:
	if not choice_open():
		return
	_choice.visible = false
	Game.choice_up = false
	if Game.touch and not Game.phone_open:
		Game.touch.set_enabled(true)
	if Game.audio:
		Game.audio.play("click", -6.0)
	if _choice_cb.is_valid():
		_choice_cb.call(i)


## Quick fade to a colour and back (taxi skips, camera flash).
func fade(seconds: float, col := Color.BLACK) -> void:
	if _fade == null:
		_fade = ColorRect.new()
		_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_fade)
	_fade.color = col
	_fade.modulate.a = 0.0
	_fade.visible = true
	var tw := create_tween()
	tw.tween_property(_fade, "modulate:a", 1.0, seconds)
	tw.tween_interval(0.25)
	tw.tween_property(_fade, "modulate:a", 0.0, seconds + 0.2)
	tw.tween_callback(_fade.hide)


func hide_loading() -> void:
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.8)
	tw.tween_callback(_loading.hide)


# --- Public API ----------------------------------------------------------------
func notify(text: String, seconds := 3.0) -> void:
	_notify.text = text
	_notify_time = seconds
	_notify.modulate.a = 1.0


func set_objective(text: String) -> void:
	_objective.text = text
	_objective_panel.visible = text != ""


## Queue a subtitle line: speaker name in caps, then the line.
func say(speaker: String, text: String, seconds := 3.5) -> void:
	if Game.voice:
		Game.voice.say(speaker, text)
	text = Game.clean_text(text)
	_subtitle_queue.append({"speaker": speaker, "text": text, "t": seconds})


func is_talking() -> bool:
	return _subtitle_time > 0.0 or not _subtitle_queue.is_empty()


func _on_district(name_: String) -> void:
	_district.text = name_
	_district_time = 3.5


func _on_enter_vehicle(v: Node) -> void:
	_vehicle_name.text = (v as Vehicle).display_name()
	_vehicle_name_time = 3.0


func _process(delta: float) -> void:
	_clock.text = Game.clock_text()
	_cash.text = "£%d" % Game.cash
	if Game.player:
		_weapon.text = "" if Game.player.weapon == "fists" else Game.player.weapon_label()
	_notify_time -= delta
	_notify.modulate.a = clampf(_notify_time, 0.0, 1.0)
	_district_time -= delta
	_district.modulate.a = clampf(_district_time, 0.0, 1.0)
	_vehicle_name_time -= delta
	_vehicle_name.modulate.a = clampf(_vehicle_name_time, 0.0, 1.0)
	_stars.queue_redraw()
	_scale.queue_redraw()
	if choice_open():
		_choice_t -= delta
		_choice_bar.value = 100.0 * _choice_t / _choice_total
		if _choice_t <= 0.0:
			_choose(_choice_n - 1)
	_gps_label.text = Game.gps.instruction if Game.gps else ""
	# Subtitles.
	_subtitle_time -= delta
	if _subtitle_time <= 0.0:
		if _subtitle_queue.is_empty():
			_subtitle.text = ""
		else:
			var line: Dictionary = _subtitle_queue.pop_front()
			_subtitle.text = ("%s: %s" % [line.speaker, line.text]) if line.speaker != "" else line.text
			_subtitle_time = line.t
	if not Game.settings.subtitles and _subtitle_time > 0.0:
		_subtitle.text = ""
	# Speedometer.
	var p = Game.player
	if p and p.vehicle:
		_speed.text = "%d mph  %s" % [int(absf(p.vehicle.speed) * 2.237), "R" if p.vehicle.gear < 0 else "D"]
	else:
		_speed.text = ""
	if _hotwire_panel.visible:
		_hotwire_tick(delta)


# --- Pause / settings menu -------------------------------------------------------
func _build_pause_menu() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel.process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.05, 0.86)
	_pause_panel.add_theme_stylebox_override("panel", sb)
	_pause_panel.visible = false
	_root.add_child(_pause_panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	_pause_panel.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)
	var title := _label("PAUSED", _ls(44, Color(0.95, 0.8, 0.45), 0), vb)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	var items := ["resume", "graphics", "fps", "steer", "hand", "bsize", "opacity", "profanity", "voices", "subs", "weather", "time", "stuck", "faults", "help", "quit"]
	for id in items:
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 64)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_on_menu.bind(id))
		grid.add_child(b)
		_pause_buttons[id] = b
	_refresh_menu()


func toggle_pause_menu() -> void:
	if _hotwire_panel.visible:
		return
	var paused := not get_tree().paused
	get_tree().paused = paused
	_pause_panel.visible = paused
	if Game.touch:
		Game.touch.set_enabled(not paused)
	_refresh_menu()
	if Game.audio:
		Game.audio.play("click", -6.0)
	if paused:
		# Lets a controller's D-pad and A button drive the menu straight away.
		_pause_buttons.resume.grab_focus()


func _refresh_menu() -> void:
	var s: Dictionary = Game.settings
	var gfx := ["Low", "Medium", "High"]
	var w = Game.weather
	_pause_buttons.resume.text = "Resume"
	_pause_buttons.graphics.text = "Graphics: %s" % gfx[int(s.graphics)]
	_pause_buttons.fps.text = "Frame rate: %s" % ("60 FPS" if s.fps60 else "30 FPS")
	_pause_buttons.steer.text = "Steering: %s" % str(s.steer_mode).capitalize()
	_pause_buttons.hand.text = "Left-handed: %s" % ("On" if s.left_handed else "Off")
	_pause_buttons.bsize.text = "Button size: %d%%" % int(round(float(s.button_scale) * 100))
	_pause_buttons.opacity.text = "Button opacity: %d%%" % int(round(float(s.button_opacity) * 100))
	_pause_buttons.profanity.text = "Reduced violence & swearing: %s" % ("On" if s.reduced_violence else "Off")
	_pause_buttons.voices.text = "Character voices: %s" % ("On" if s.get("voices", true) else "Off")
	_pause_buttons.subs.text = "Subtitles: %s" % ("On" if s.subtitles else "Off")
	_pause_buttons.weather.text = "Weather: %s" % (str(w.state).capitalize() if w else "-")
	_pause_buttons.time.text = "Skip 3 hours (now %s)" % Game.clock_text()
	_pause_buttons.stuck.text = "Ah'm stuck! (move me oot)"
	_pause_buttons.faults.text = "Fault log (crash reports)"
	_pause_buttons.help.text = "Controls help"
	_pause_buttons.quit.text = "Quit game"


func _on_menu(id: String) -> void:
	if Game.audio:
		Game.audio.play("click", -6.0)
	var s: Dictionary = Game.settings
	match id:
		"resume":
			toggle_pause_menu()
			return
		"graphics":
			s.graphics = (int(s.graphics) + 1) % 3
			if Game.safe_mode:
				Game.leave_safe_mode()
				notify("Safe mode off. If the game stops on start-up again, it'll come back on by itself.", 5.0)
		"fps":
			s.fps60 = not s.fps60
		"steer":
			var modes := ["stick", "arrows", "tilt"]
			s.steer_mode = modes[(modes.find(s.steer_mode) + 1) % modes.size()]
		"hand":
			s.left_handed = not s.left_handed
		"bsize":
			var sizes := [0.8, 1.0, 1.2, 1.4]
			var i := sizes.find(snappedf(float(s.button_scale), 0.1))
			s.button_scale = sizes[(i + 1) % sizes.size()]
		"opacity":
			var ops := [0.35, 0.55, 0.75, 0.95]
			var j := ops.find(snappedf(float(s.button_opacity), 0.05))
			s.button_opacity = ops[(j + 1) % ops.size()]
		"profanity":
			s.reduced_violence = not s.reduced_violence
		"voices":
			s.voices = not bool(s.get("voices", true))
		"subs":
			s.subtitles = not s.subtitles
		"weather":
			if Game.weather:
				Game.weather.cycle()
		"time":
			Game.skip_hours(3.0)
		"stuck":
			if Game.player:
				Game.player.unstick(true)
		"faults":
			_show_faults()
			return
		"help":
			if Game.using_gamepad:
				notify("CONTROLLER - Left stick: move/steer.  Right stick: camera.  A: jump.  Click left stick: run.  Y: enter/exit car.  RT: gas.  LT: brake/reverse.  B: handbrake.  Click right stick: horn.  Start: pause.", 10.0)
			else:
				notify("TOUCH - Left side: move/steer.  Drag right side: camera.  RUN toggles jogging.  Tap ENTER near a car to get in (STEAL = hotwire).  Pause menu: steering, layout and graphics.  A Bluetooth controller also works: just press a button.", 10.0)
			toggle_pause_menu()
			return
		"quit":
			get_tree().quit()
			return
	Game.apply_settings()
	Game.save_settings()
	_refresh_menu()


# --- Hotwire mini-game -------------------------------------------------------------
func _build_hotwire() -> void:
	_hotwire_panel = PanelContainer.new()
	_hotwire_panel.set_anchors_preset(Control.PRESET_CENTER)
	_hotwire_panel.position = Vector2(-330, -190)
	_hotwire_panel.size = Vector2(660, 380)
	_hotwire_panel.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.08, 0.1, 0.95)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.95, 0.8, 0.45)
	_hotwire_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_hotwire_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	_hotwire_panel.add_child(vb)
	var t := _label("HOTWIRE", _ls(38, Color(0.95, 0.8, 0.45), 0), vb)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hotwire_label = RichTextLabel.new()
	_hotwire_label.bbcode_enabled = true
	_hotwire_label.fit_content = true
	_hotwire_label.add_theme_font_size_override("normal_font_size", 26)
	_hotwire_label.add_theme_font_size_override("bold_font_size", 26)
	vb.add_child(_hotwire_label)
	_hotwire_bar = ProgressBar.new()
	_hotwire_bar.show_percentage = false
	_hotwire_bar.custom_minimum_size = Vector2(0, 14)
	vb.add_child(_hotwire_bar)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(hb)
	for wname in WIRES.keys():
		var b := Button.new()
		b.text = "%s\n(%s)" % [wname, PAD_WIRE_LABEL[wname]]
		b.custom_minimum_size = Vector2(140, 110)
		var st := StyleBoxFlat.new()
		st.bg_color = WIRES[wname]
		st.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", st)
		b.add_theme_stylebox_override("hover", st)
		var st2 := st.duplicate() as StyleBoxFlat
		st2.bg_color = (WIRES[wname] as Color).lightened(0.4)
		b.add_theme_stylebox_override("pressed", st2)
		b.add_theme_color_override("font_color", Color.BLACK)
		b.pressed.connect(_on_wire.bind(wname))
		hb.add_child(b)
	var cancel := Button.new()
	cancel.text = "Walk away"
	cancel.custom_minimum_size = Vector2(0, 54)
	cancel.pressed.connect(_end_hotwire.bind(false, true))
	vb.add_child(cancel)


func start_hotwire(v: Vehicle) -> void:
	_hotwire_vehicle = v
	_hotwire_seq.clear()
	var names := WIRES.keys()
	for k in 3:
		_hotwire_seq.append(names[randi() % names.size()])
	_hotwire_step = 0
	_hotwire_time = 7.0
	_hotwire_panel.visible = true
	if Game.touch:
		Game.touch.set_enabled(false)
	_update_hotwire_text()


func _update_hotwire_text() -> void:
	var parts: Array = []
	for k in _hotwire_seq.size():
		var wn: String = _hotwire_seq[k]
		var col: String = (WIRES[wn] as Color).to_html(false)
		if k < _hotwire_step:
			parts.append("[s][color=#666666]%s[/color][/s]" % wn)
		elif k == _hotwire_step:
			parts.append("[b][color=#%s]> %s <[/color][/b]" % [col, wn])
		else:
			parts.append("[color=#%s]%s[/color]" % [col, wn])
	_hotwire_label.text = "[center]Touch the wires in order:\n%s[/center]" % " - ".join(parts)


func _hotwire_tick(delta: float) -> void:
	_hotwire_time -= delta
	_hotwire_bar.value = _hotwire_time / 7.0 * 100.0
	if _hotwire_time <= 0.0:
		_end_hotwire(false)


func _input(event: InputEvent) -> void:
	# Hotwire with a controller: press the face button of the wire's colour.
	if _hotwire_panel.visible and event is InputEventJoypadButton and event.pressed:
		var jb := event as InputEventJoypadButton
		if PAD_WIRE.has(jb.button_index):
			get_viewport().set_input_as_handled()
			_on_wire(PAD_WIRE[jb.button_index])


func _on_wire(wname: String) -> void:
	if _hotwire_seq.is_empty():
		return
	if Game.audio:
		Game.audio.play("spark", -4.0, randf_range(0.8, 1.3))
	if _hotwire_seq[_hotwire_step] == wname:
		_hotwire_step += 1
		if _hotwire_step >= _hotwire_seq.size():
			_end_hotwire(true)
			return
		_update_hotwire_text()
	else:
		_end_hotwire(false)


func _end_hotwire(success: bool, cancelled := false) -> void:
	_hotwire_panel.visible = false
	if Game.touch:
		Game.touch.set_enabled(true)
	var v := _hotwire_vehicle
	_hotwire_vehicle = null
	_hotwire_seq.clear()
	if v == null or not is_instance_valid(v):
		return
	if success:
		v.locked = false
		notify("Sparked it. Nice one.", 2.0)
		Game.player.enter_vehicle(v)
	elif not cancelled:
		notify("Wrong wire! The alarm's screamin'. Try again or leg it.", 3.0)


## The Guid Cunt <-> Cunt Cunt bar (Sound <-> Roaster in streamer mode).
class BehaviourBar extends Control:
	func _draw() -> void:
		var b = Game.behaviour
		if b == null:
			return
		var labels := BehaviourScale.labels()
		var w := size.x
		var y := 20.0
		var bar := Rect2(0, y, w, 9)
		# Gold/green on the left (good), crimson on the right (bad).
		var steps := 20
		for i in steps:
			var t := float(i) / float(steps - 1)
			var c := Color(0.95, 0.8, 0.2).lerp(Color(0.25, 0.8, 0.3), clampf(t * 2.0, 0.0, 1.0)) if t < 0.5 else Color(0.25, 0.8, 0.3).lerp(Color(0.85, 0.08, 0.1), (t - 0.5) * 2.0)
			c = Color(0.4, 0.4, 0.4) if absf(t - 0.5) < 0.02 else c
			draw_rect(Rect2(bar.position.x + w * i / steps, y, w / steps + 0.5, 9), c)
		draw_rect(bar, Color(0, 0, 0, 0.9), false, 1.5)
		var v: float = b.value
		var mx := w * (0.5 - v / 200.0)
		draw_colored_polygon(PackedVector2Array([Vector2(mx - 7, y - 8), Vector2(mx + 7, y - 8), Vector2(mx, y + 2)]), Color.WHITE)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(0, 14), labels[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.95, 0.85, 0.4))
		var rw := font.get_string_size(labels[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(w - rw, 14), labels[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.35, 0.3))


## Draws the five wanted stars (Game.wanted_level filled).
class WantedStars extends Control:
	func _draw() -> void:
		var level: int = Game.wanted_level
		for i in 5:
			var c := Vector2(size.x - 18 - (4 - i) * 40, size.y * 0.5)
			var pts := PackedVector2Array()
			for k in 10:
				var r := 15.0 if k % 2 == 0 else 6.5
				var a := -PI * 0.5 + k * PI / 5.0
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			var filled := i < level
			draw_colored_polygon(pts, Color(1, 1, 1, 0.95) if filled else Color(0, 0, 0, 0.35))
			pts.append(pts[0])
			draw_polyline(pts, Color(0, 0, 0, 0.9), 2.0)


## Pause menu: the last five crash reports, for screenshotting.
func _show_faults() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.03, 0.04, 0.97)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 20
	box.offset_bottom = -20
	layer.add_child(box)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var lab := Label.new()
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lab.add_theme_font_size_override("font_size", 17)
	var txt := Game.faults_history.replace("\n@@\n", "\n\n")
	lab.text = "FAULT LOG (newest first)\nThis phone: %s\n\n%s" % [Game.device_info(), txt if txt != "" else "No crashes recorded. Brilliant."]
	scroll.add_child(lab)
	var close := Button.new()
	close.text = "  CLOSE  "
	close.custom_minimum_size = Vector2(0, 64)
	close.add_theme_font_size_override("font_size", 28)
	close.pressed.connect(layer.queue_free)
	box.add_child(close)
	close.grab_focus()
