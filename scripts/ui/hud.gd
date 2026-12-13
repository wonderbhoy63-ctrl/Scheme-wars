class_name HUD
extends CanvasLayer
## Everything on the glass: money, clock, wanted stars, the Guid/Cunt scale,
## objective, subtitles, big notices, the touch controls (stick + buttons that
## change on foot / in a motor), the MAP screen, pause menu and fault report.
## All drawn in code, multi-touch handled here.

signal line_done
signal asked(i: int)

var font: Font
var screen := Vector2(1280, 720)
var _speaker := ""
var _line := ""
var _line_t := 0.0
var _notice := ""
var _notice_t := 0.0
var _objective := ""
var _toast := ""
var _toast_t := 0.0
var _loading := false
var _fade := 0.0
var _fade_target := 0.0
var _map_open := false
var _paused := false
var _markers: Array = []
var _mission_marks: Array = []   # [pos, color, label] from the running mission
var _question := ""
var _options: Array = []
# Touch
var _stick_id := -1
var _stick_origin := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _held := {}                  # touch index -> action
var _buttons: Array = []         # [action, centre, radius, label, hold]
var _map_tex: Texture2D
var _ui: Control


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = ThemeDB.fallback_font
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_on_draw)
	add_child(_ui)
	if ResourceLoader.exists("res://data/map/minimap.png"):
		_map_tex = load("res://data/map/minimap.png")
	Game.objective_changed.connect(func(t: String) -> void: _objective = Game.clean(t))
	Game.notify.connect(func(t: String, s: float) -> void: toast(t, s))


const AREA_TAGS := {
	"Dalmuir": "Hame sweet hame. Mostly.",
	"Clydebank": "Where the big ships came fae.",
	"Yoker": "Nae ferry. Nae chance.",
	"Partick": "The West End's skint cousin.",
	"West End": "Flat whites an' student debt.",
	"Kelvingrove": "Culture. Allegedly.",
	"Finnieston": "Ye cannae move for small plates.",
	"Govan": "Govan's no' dead. It's resting.",
	"Ibrox": "Sevco country. Hide the scarf.",
	"City Centre": "People make Glesga. Mostly late.",
	"Merchant City": "Cocktails at a tenner a go.",
	"Calton": "Barras an' bargains.",
	"Parkhead": "Paradise. Mon the Clovers.",
	"Gorbals": "New flats, auld stories.",
	"Bridgeton": "Brigton Cross. Watch yersel'.",
	"Dennistoun": "Hipsters an' grannies, side by side.",
	"Govanhill": "The world in four streets.",
	"Maryhill": "Up the hill, doon the road.",
	"Garnethill": "Steep. Bring a sherpa.",
	"Townhead": "Motorway on yer heid.",
	"Old Kilpatrick": "Where the Erskine Bridge starts. An' the wind.",
	"Duntocher": "Roman wall. Nae Roman Greggs.",
	"Drumchapel": "The Drum. Big sky, bigger dugs.",
	"Knightswood": "Nae knights. Plenty wood. Some o' it chipboard.",
	"Anniesland": "Annie's no' in. Annie's never in.",
	"Kelvindale": "Posh. Mind yer language. Naw, don't bother.",
	"Ruchill": "The hill's real. The rest is rumour.",
	"Possil": "The heart o' the north. Mind the potholes.",
	"Robroyston": "New builds an' nae Rob Roy.",
	"Riddrie": "Next door tae the Bar-L. Quiet neighbours.",
	"Carntyne": "Even the dugs drive here.",
	"Shettleston": "Shettleston. The M8's no' bothered.",
	"Tollcross": "Nae toll. Plenty cross.",
	"Dalmarnock": "Commonwealth Games. Still talkin' aboot it.",
	"Rutherglen": "Ru'glen. Older than Glesga, an' it'll tell ye.",
	"Toryglen": "Toryglen. Nae Tories. Promise.",
	"Mount Florida": "Nae mountain. Nae Florida. Hampden, but.",
	"Cathcart": "The Cathcart Circle's still goin' roon.",
	"Langside": "Mary Queen o' Scots lost a battle here. Still ragin'.",
	"Shawlands": "Brunch capital o' the Southside.",
	"Pollokshaws": "Say it fast three times.",
	"Pollok Park": "Hielan' coos. They're bigger than ye.",
	"Cardonald": "The M8 sings ye tae sleep.",
	"Hillington": "Smells o' biscuits on a good day.",
	"Renfrew": "Technically no' Glesga. Don't tell them.",
	"Glasgow Airport": "Gate 6 is aye a forty-minute walk.",
	"Paisley": "Buddies, abbeys an' yer granny's curtains.",
	"Paisley South": "Further sooth. Still Paisley. Still rainin'.",
	"Ralston": "Nice gardens. Nae balls ower the fence.",
	"Linwood": "Built the Hillman Imp. Nae refunds.",
	"Erskine": "The bridge is the best bit. Sorry, Erskine.",
}
var _area := ""
var _area_show := ""
var _area_t := 0.0
var _area_check := 0.0


func _process(dt: float) -> void:
	screen = _ui.get_viewport_rect().size
	_area_check -= dt
	_area_t -= dt
	if _area_check <= 0.0 and Game.map and Game.player and not _loading:
		_area_check = 0.5
		var d: String = Game.map.district_at(Game.player.global_position)
		if d != _area:
			if _area != "" and d != "":
				_area_show = d
				_area_t = 4.0
			_area = d
	_line_t -= dt
	if _line_t <= 0.0 and _line != "":
		_line = ""
		line_done.emit()
	_notice_t -= dt
	_toast_t -= dt
	_big_t -= dt
	_pager_t -= dt
	_radio_t -= dt
	for pu in _popups:
		pu[2] -= dt
	_popups = _popups.filter(func(pu): return pu[2] > 0.0)
	_fade = move_toward(_fade, _fade_target, dt * 2.0)
	_layout_buttons()
	_apply_stick()
	_ui.queue_redraw()


# --- API used by the game ----------------------------------------------------------
func say(speaker: String, text: String, secs: float) -> void:
	_speaker = speaker
	_line = Game.clean(text)
	_line_t = secs


## Say a line and wait for it (a tap or SKIP moves on early).
func say_wait(speaker: String, text: String, secs := -1.0) -> void:
	if secs < 0.0:
		secs = clampf(1.6 + text.length() * 0.055, 2.2, 6.0)
	say(speaker, text, secs)
	await line_done


func notify(text: String, secs := 3.0) -> void:
	_notice = Game.clean(text)
	_notice_t = secs


func toast(text: String, secs := 2.0) -> void:
	_toast = Game.clean(text)
	_toast_t = secs


func fade(to: float) -> void:
	_fade_target = to


func show_loading(on: bool) -> void:
	_loading = on


func set_markers(list: Array) -> void:
	_markers = list


func set_mission_marks(list: Array) -> void:
	_mission_marks = list


## "+£20" etc floating up from a spot in the world.
func popup(world_pos: Vector2, text: String, col := Color(1, 0.9, 0.3)) -> void:
	_popups.append([world_pos, Game.clean(text), 1.4, col])
	if _popups.size() > 12:
		_popups.pop_front()


## Huge centre-screen word: WASTED, LIFTED, JOB DONE...
func big(text: String, col: Color) -> void:
	_big = text
	_big_col = col
	_big_t = 2.8


func big_showing() -> bool:
	return _big_t > 0.0 and (_big == "LIFTED" or _big == "WASTED")


## The pager: a wee green screen at the top that bleeps wi' messages.
func pager(text: String, secs := 6.0) -> void:
	_pager = Game.clean(text)
	_pager_t = secs
	if Game.main:
		Game.main.sfx("blip")


## Words fae the car radio (station names, DJ patter, adverts).
func radio_caption(text: String, secs := 4.5) -> void:
	_radio = Game.clean(text)
	_radio_t = secs


var _radio := ""
var _radio_t := 0.0
var _pager := ""
var _pager_t := 0.0


func stick_active() -> bool:
	return _stick_id >= 0


func stick_vector() -> Vector2:
	return _stick_vec


var _popups: Array = []
var _big := ""
var _big_col := Color.WHITE
var _big_t := 0.0


## Phone-style list menu with pages. Returns the picked index, or -1 if closed.
signal menu_picked(i: int)
var _menu_title := ""
var _menu_opts: Array = []
var _menu_page := 0
const MENU_PER_PAGE := 8


func menu(title: String, options: Array) -> int:
	_menu_title = title
	_menu_opts = options
	_menu_page = 0
	var was_paused := get_tree().paused
	get_tree().paused = true
	var i: int = await menu_picked
	_menu_title = ""
	_menu_opts = []
	get_tree().paused = was_paused and _map_open
	return i


func menu_open() -> bool:
	return _menu_title != ""


func _phone_rect() -> Rect2:
	var pw := minf(screen.x * 0.62, 760.0)
	return Rect2(screen.x * 0.5 - pw * 0.5, 14, pw, screen.y - 28)


func _menu_item_rect(k: int) -> Rect2:
	var pr := _phone_rect()
	var col := k % 2
	var row := k / 2
	var bw := (pr.size.x - 60) * 0.5
	var top := pr.position.y + 112
	var bh := (pr.size.y - 112 - 96) / 4.0
	return Rect2(pr.position.x + 20 + col * (bw + 20), top + row * bh, bw, bh - 12)


func _menu_nav_rects() -> Array:
	var pr := _phone_rect()
	var y := pr.end.y - 80
	var bw := (pr.size.x - 80) / 3.0
	return [Rect2(pr.position.x + 20, y, bw, 62), Rect2(pr.position.x + 40 + bw, y, bw, 62), Rect2(pr.position.x + 60 + bw * 2, y, bw, 62)]


func _menu_tap(p: Vector2) -> void:
	var pages := maxi(1, ceili(float(_menu_opts.size()) / MENU_PER_PAGE))
	for k in MENU_PER_PAGE:
		var i := _menu_page * MENU_PER_PAGE + k
		if i < _menu_opts.size() and _menu_item_rect(k).has_point(p):
			menu_picked.emit(i)
			return
	var nav := _menu_nav_rects()
	if (nav[0] as Rect2).has_point(p) and _menu_page > 0:
		_menu_page -= 1
	elif (nav[1] as Rect2).has_point(p) or not _phone_rect().has_point(p):
		menu_picked.emit(-1)
	elif (nav[2] as Rect2).has_point(p) and _menu_page < pages - 1:
		_menu_page += 1


func _draw_menu() -> void:
	var pr := _phone_rect()
	_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.55))
	_ui.draw_rect(pr.grow(6), Color(0.05, 0.05, 0.06))
	_ui.draw_rect(pr, Color(0.09, 0.12, 0.18))
	var lines := _menu_title.split("\n")
	_text(pr.position + Vector2(0, 46), lines[0], 30, Color(0.4, 1.0, 0.55), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	if lines.size() > 1:
		_text(pr.position + Vector2(0, 84), lines[1], 20, Color(0.85, 0.9, 1.0), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x)
	for k in MENU_PER_PAGE:
		var i := _menu_page * MENU_PER_PAGE + k
		if i >= _menu_opts.size():
			break
		var r := _menu_item_rect(k)
		_ui.draw_rect(r, Color(0.16, 0.22, 0.34))
		_ui.draw_rect(Rect2(r.position, Vector2(6, r.size.y)), Color(0.3, 0.7, 1.0))
		_ui.draw_multiline_string(font, r.position + Vector2(16, r.size.y * 0.5 - 4), String(_menu_opts[i]), HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 24, 21, 2, Color.WHITE)
	var pages := maxi(1, ceili(float(_menu_opts.size()) / MENU_PER_PAGE))
	var nav := _menu_nav_rects()
	var labels := ["◂ BACK" if _menu_page > 0 else "", "CLOSE", ("MAIR ▸  %d/%d" % [_menu_page + 1, pages]) if _menu_page < pages - 1 else ""]
	for j in 3:
		if labels[j] == "":
			continue
		var r2: Rect2 = nav[j]
		_ui.draw_rect(r2, Color(0.55, 0.1, 0.1) if j == 1 else Color(0.2, 0.3, 0.45))
		_text(r2.position + Vector2(0, 41), labels[j], 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r2.size.x)


func ask(question: String, options: Array) -> int:
	_question = question
	_options = options
	var i: int = await asked
	_question = ""
	_options = []
	return i


# --- Touch controls -----------------------------------------------------------------
func _layout_buttons() -> void:
	_buttons.clear()
	if _loading or _map_open or _paused or _question != "" or _menu_title != "":
		return
	var s: float = float(Game.settings.get("button_scale", 1.0)) * screen.y / 720.0
	var r := 54.0 * s
	var right := screen.x - 90.0 * s
	var bottom := screen.y - 90.0 * s
	var lh: bool = Game.settings.get("left_handed", false)
	var m: Mick = Game.player
	var tx = Game.main.taxi if Game.main else null
	if m and m.riding:
		if tx and tx.riding():
			_buttons.append(["taxi_skip", Vector2(right, bottom - 30.0 * s), r * 1.1, "SKIP £%d" % tx.skip_price(), false])
			_buttons.append(["enter", Vector2(right - 150.0 * s, bottom + 10.0 * s), r * 0.85, "OOT", false])
		else:
			_buttons.append(["taxi_skip", Vector2(right, bottom - 30.0 * s), r * 1.1, "SKIP", false])
	elif m and m.car:
		_buttons.append(["gas", Vector2(right, bottom - 40.0 * s), r * 1.15, "GAS", true])
		_buttons.append(["brake", Vector2(right - 135.0 * s, bottom + 10.0 * s), r, "BRAKE", true])
		_buttons.append(["handbrake", Vector2(right - 40.0 * s, bottom - 175.0 * s), r * 0.8, "SKID", true])
		_buttons.append(["enter", Vector2(right - 165.0 * s, bottom - 125.0 * s), r * 0.75, "OOT", false])
		_buttons.append(["horn", Vector2(right - 250.0 * s, bottom + 20.0 * s), r * 0.6, "HORN", false])
		_buttons.append(["radio", Vector2(right - 270.0 * s, bottom - 95.0 * s), r * 0.55, "RADIO", false])
	else:
		_buttons.append(["punch", Vector2(right, bottom - 30.0 * s), r * 1.1, "PUNCH", false])
		_buttons.append(["enter", Vector2(right - 140.0 * s, bottom + 10.0 * s), r * 0.85, "MOTOR", false])
		_buttons.append(["run", Vector2(right - 40.0 * s, bottom - 165.0 * s), r * 0.8, "RUN ON" if Game.run_on else "RUN", false])
		var has_gun := false
		if m:
			for g in Mick.GUNS:
				if int(m.weapons.get(g, 0)) > 0:
					has_gun = true
		if has_gun:
			_buttons.append(["shoot", Vector2(right - 165.0 * s, bottom - 110.0 * s), r * 0.85, "SHOOT", true])
		if m and m.weapons.size() > 1:
			_buttons.append(["weapon", Vector2(right - 270.0 * s, bottom + 20.0 * s), r * 0.6, "SWAP", false])
		var tl := "TAXI"
		var here: String = Game.main.transit.here() if Game.main and Game.main.transit else ""
		if Game.main and Game.main.night_life and Game.main.night_life.dealer_near():
			tl = "BUY"
		elif here != "":
			tl = {"train": "TRAIN", "bus": "BUS", "fly": "FLY"}[here]
		elif tx and (tx.state == "coming" or tx.state == "waiting"):
			tl = "CANCEL"
		_buttons.append(["taxi", Vector2(right - 280.0 * s, bottom - 100.0 * s), r * 0.6, tl, false])
		_buttons.append(["jump", Vector2(right - 150.0 * s, bottom - 220.0 * s), r * 0.72, "JUMP", false])
	_buttons.append(["map", Vector2(screen.x - 50.0 * s, 150.0 * s), 34.0 * s, "MAP", false])
	_buttons.append(["pause", Vector2(screen.x - 50.0 * s, 230.0 * s), 34.0 * s, "II", false])
	_buttons.append(["phone", Vector2(screen.x - 50.0 * s, 310.0 * s), 34.0 * s, "PHONE", false])
	if _line != "":
		_buttons.append(["skip", Vector2(screen.x * 0.5, screen.y - 40.0 * s), 30.0 * s, "SKIP", false])
	if lh:
		for b in _buttons:
			if not b[0] in ["map", "pause", "skip", "phone"]:
				b[1].x = screen.x - b[1].x


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _stick_id:
			var v := (d.position - _stick_origin) / (70.0 * screen.y / 720.0)
			_stick_vec = v.limit_length(1.0)


func _touch_down(idx: int, p: Vector2) -> void:
	if _fault_on:
		_gui_fault_tap(p)
		return
	if _menu_title != "":
		_menu_tap(p)
		return
	if _question != "":
		for i in _options.size():
			if _option_rect(i).has_point(p):
				asked.emit(i)
		return
	if _map_open:
		if _map_close_rect().has_point(p):
			_map_open = false
			_map_zoom = 1.0
			get_tree().paused = false
			return
		if _map_places_rect().has_point(p):
			_map_open = false
			_map_zoom = 1.0
			get_tree().paused = false
			Game.main.phone.open_satnav()
			return
		if _map_zoom > 1.0 and _map_zoomout_rect().has_point(p):
			_map_zoom = 1.0
			return
		var wp := _map_to_world(p)
		if wp != Vector2.INF and _map_zoom <= 1.0:
			# First tap zooms in on that bit; the next one drops the pin.
			_map_zoom = 4.0
			_map_centre = wp
			return
		if wp != Vector2.INF and Game.main and Game.main.satnav:
			var nav: SatNav = Game.main.satnav
			if nav.waypoint != Vector2.INF and wp.distance_to(nav.waypoint) < 60.0:
				nav.clear_waypoint()
			else:
				nav.set_waypoint(wp)
			return      # stay open so ye can see the route
		_map_open = false
		get_tree().paused = false
		return
	if _paused:
		_pause_tap(p)
		return
	for b in _buttons:
		if p.distance_to(b[1]) < b[2] * 1.15:
			var a: String = b[0]
			if a == "map":
				_map_open = true
				get_tree().paused = true
			elif a == "pause":
				_paused = true
				get_tree().paused = true
			elif a == "skip":
				_line_t = 0.0
			elif a == "taxi_skip":
				Game.main.ride_skip()
			elif a == "run":
				Game.run_on = not Game.run_on
				Game.notify.emit("Runnin'" if Game.run_on else "Walkin'", 0.8)
			elif a == "phone":
				Game.main.phone.open()
			else:
				Input.action_press(a)
				_held[idx] = a
				if not b[4]:
					get_tree().create_timer(0.12, true, false, true).timeout.connect(func() -> void: Input.action_release(a))
			return
	if _line != "" and p.y > screen.y * 0.55 and p.x > screen.x * 0.3 and p.x < screen.x * 0.7:
		_line_t = 0.0
		return
	var lh: bool = Game.settings.get("left_handed", false)
	var stick_side := p.x > screen.x * 0.5 if lh else p.x < screen.x * 0.5
	if stick_side and _stick_id < 0:
		_stick_id = idx
		_stick_origin = p
		_stick_vec = Vector2.ZERO


func _touch_up(idx: int) -> void:
	if idx == _stick_id:
		_stick_id = -1
		_stick_vec = Vector2.ZERO
	if _held.has(idx):
		Input.action_release(_held[idx])
		_held.erase(idx)


var _stick_was := false

func _apply_stick() -> void:
	var v := _stick_vec
	var active := _stick_id >= 0
	if not active and not _stick_was:
		return
	for pair in [["left", -v.x], ["right", v.x], ["up", -v.y], ["down", v.y]]:
		var a: String = pair[0]
		var st: float = pair[1]
		if active and st > 0.15:
			Input.action_press(a, clampf(st, 0.0, 1.0))
		else:
			Input.action_release(a)
	_stick_was = active


# --- Pause menu -----------------------------------------------------------------
const PAUSE_ITEMS := ["Resume", "Swearing: %s", "Blood: %s", "Driving: %s", "Buttons: %s", "Left-handed: %s", "Sat nav: %s", "Fault log", "Quit"]

func _pause_rect(i: int) -> Rect2:
	var w := 460.0
	return Rect2(screen.x * 0.5 - w * 0.5, 100.0 + i * 62.0, w, 52.0)


func _pause_label(i: int) -> String:
	var s: String = PAUSE_ITEMS[i]
	match i:
		1:
			return s % ("ON" if Game.settings.profanity else "BLEEPED")
		2:
			return s % ("ON" if Game.settings.get("blood", true) else "OFF")
		3:
			return s % ("point the stick" if Game.settings.get("drive_stick", true) else "GAS + steer")
		4:
			return s % ("Big" if float(Game.settings.button_scale) > 1.05 else "Normal")
		5:
			return s % ("ON" if Game.settings.left_handed else "OFF")
		6:
			return s % ("ON" if Game.settings.get("satnav", true) else "OFF")
	return s


func _pause_tap(p: Vector2) -> void:
	if _showing_faults:
		_showing_faults = false
		return
	for i in PAUSE_ITEMS.size():
		if _pause_rect(i).has_point(p):
			match i:
				0:
					_paused = false
					get_tree().paused = false
				1:
					Game.settings.profanity = not Game.settings.profanity
				2:
					Game.settings.blood = not Game.settings.get("blood", true)
				3:
					Game.settings.drive_stick = not Game.settings.get("drive_stick", true)
				4:
					Game.settings.button_scale = 1.0 if float(Game.settings.button_scale) > 1.05 else 1.25
				5:
					Game.settings.left_handed = not Game.settings.left_handed
				6:
					Game.settings.satnav = not Game.settings.get("satnav", true)
				7:
					_showing_faults = true
				8:
					get_tree().quit()
			Game.save_settings()


var _showing_faults := false


func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("pause"):
		_paused = not _paused
		get_tree().paused = _paused
	elif e.is_action_pressed("skip") and _line != "":
		_line_t = 0.0


# --- Fault report (shown at start after a crash) -------------------------------------
func fault_screen() -> void:
	_fault_on = true
	Game.crumb("running")
	Game.trace("showed the fault report")
	while _fault_on:
		await get_tree().process_frame


var _fault_on := false


func _gui_fault_tap(p: Vector2) -> void:
	if Rect2(40, screen.y - 100, 520, 70).has_point(p):
		_fault_on = false
		Game.boot_report = ""
		Game.play_crash = ""


func _option_rect(i: int) -> Rect2:
	return Rect2(screen.x * 0.5 - 330, screen.y * 0.45 + i * 80.0, 660, 64)


# --- Drawing ------------------------------------------------------------------------
func _text(p: Vector2, t: String, size: int, col := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := true) -> void:
	if outline:
		_ui.draw_string_outline(font, p, t, align, width, size, 6, Color(0, 0, 0, 0.85))
	_ui.draw_string(font, p, t, align, width, size, col)


func _on_draw() -> void:
	var w := screen.x
	var h := screen.y
	if _fault_on:
		_draw_fault()
		return
	if _loading:
		_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.05, 0.05, 0.07))
		_text(Vector2(0, h * 0.42), "SCHEME WARS", 64, Color(0.2, 0.9, 0.4), HORIZONTAL_ALIGNMENT_CENTER, w)
		_text(Vector2(0, h * 0.52), "Loadin' Glesga...", 28, Color(0.85, 0.85, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)
		return
	var m: Mick = Game.player
	# Top left: money, clock, district.
	_text(Vector2(24, 48), "£%d" % Game.cash, 38, Color(0.4, 1.0, 0.45))
	_text(Vector2(24, 86), Game.clock_text(), 26)
	if Game.map and m:
		_text(Vector2(24, 116), Game.map.district_at(m.global_position), 22, Color(0.9, 0.9, 0.7))
	# Health / armour.
	if m:
		_ui.draw_rect(Rect2(24, 128, 200, 12), Color(0, 0, 0, 0.6))
		_ui.draw_rect(Rect2(24, 128, 200 * clampf(m.health / m.max_health, 0, 1), 12), Color(0.85, 0.2, 0.2))
		if m.armour > 0.0:
			_ui.draw_rect(Rect2(24, 144, 200 * clampf(m.armour / 100.0, 0, 1), 8), Color(0.3, 0.6, 1.0))
		var wtxt: String = String(Mick.GUN_NAMES.get(m.weapon, m.weapon.capitalize()))
		if m.weapon in Mick.GUNS:
			wtxt += "  %d" % int(m.weapons.get(m.weapon, 0))
		_text(Vector2(24, 178), wtxt, 22, Color(1, 0.9, 0.6))
	# Lives and multiplier, under the stars.
	_text(Vector2(w - 330, 146), "LIVES %d" % Game.lives, 22, Color(1, 0.55, 0.7))
	_text(Vector2(w - 200, 146), "x%d" % Game.multiplier, 30, Color(1, 0.85, 0.2))
	if Game.frenzy_t > 0.0:
		_text(Vector2(0, 150), "RAMMY!  %d / %d   %d s" % [Game.frenzy_count, Game.frenzy_goal, int(Game.frenzy_t)], 34, Color(1, 0.25, 0.2), HORIZONTAL_ALIGNMENT_CENTER, w)
	# Pager.
	if _pager_t > 0.0:
		var pw := minf(w * 0.36, 460.0)
		var pr := Rect2(24, 196, pw, 40)
		_ui.draw_rect(pr.grow(4), Color(0.1, 0.1, 0.1, 0.9))
		_ui.draw_rect(pr, Color(0.55, 0.68, 0.35))
		var scroll := _pager
		if font.get_string_size(_pager, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x > pw - 20:
			var shift := int((6.0 - _pager_t) * 9.0) % maxi(1, _pager.length())
			scroll = (_pager + "     " + _pager).substr(shift, 40)
		_ui.draw_string(font, pr.position + Vector2(10, 28), scroll, HORIZONTAL_ALIGNMENT_LEFT, pw - 20, 20, Color(0.08, 0.12, 0.05))
	# Car radio caption, bottom left like a stereo display.
	if _radio_t > 0.0 and Game.player and Game.player.car:
		var rw := minf(w * 0.42, 560.0)
		var rr := Rect2(24, h - 150, rw, 54)
		_ui.draw_rect(rr, Color(0.03, 0.05, 0.1, 0.75))
		_ui.draw_rect(Rect2(rr.position, Vector2(6, rr.size.y)), Color(0.2, 0.8, 1.0))
		_ui.draw_multiline_string(font, rr.position + Vector2(16, 22), _radio, HORIZONTAL_ALIGNMENT_LEFT, rw - 26, 18, 2, Color(0.75, 0.95, 1.0))
	# The big arrow round Mick, pointing at where ye're meant tae go.
	_draw_mick_arrow()
	# Floating cash popups.
	var ct := _ui.get_viewport().get_canvas_transform()
	for pu in _popups:
		var sp: Vector2 = ct * (pu[0] as Vector2) + Vector2(0, -60.0 * (1.4 - float(pu[2])))
		var pc: Color = pu[3]
		pc.a = clampf(float(pu[2]), 0.0, 1.0)
		_text(sp - Vector2(200, 0), pu[1], 26, pc, HORIZONTAL_ALIGNMENT_CENTER, 400)
	if _big_t > 0.0:
		var bc := _big_col
		bc.a = clampf(_big_t, 0.0, 1.0)
		_text(Vector2(0, h * 0.45), _big, 92, bc, HORIZONTAL_ALIGNMENT_CENTER, w)
	# Wanted stars.
	for i in 5:
		var c := Vector2(w - 330 + i * 46, 46)
		var on := i < Game.wanted_level
		_star(c, 18.0, Color(1, 0.85, 0.2) if on else Color(0.2, 0.2, 0.2, 0.7))
	# Behaviour scale.
	var labels := Game.scale_labels()
	var bx := w - 330.0
	_ui.draw_rect(Rect2(bx, 78, 220, 10), Color(0, 0, 0, 0.6))
	for k in 22:
		var cc := Color(0.95, 0.8, 0.15).lerp(Color(0.85, 0.1, 0.1), k / 21.0)
		_ui.draw_rect(Rect2(bx + k * 10, 78, 10, 10), cc)
	var mk := bx + 110.0 - Game.behaviour * 1.1
	_ui.draw_rect(Rect2(mk - 3, 72, 6, 22), Color.WHITE)
	_text(Vector2(bx, 112), labels[0], 16, Color(0.95, 0.85, 0.3))
	_text(Vector2(bx + 120, 112), labels[1], 16, Color(1, 0.35, 0.35), HORIZONTAL_ALIGNMENT_RIGHT, 100)
	# Objective.
	if _objective != "":
		_ui.draw_multiline_string_outline(font, Vector2(w * 0.2, 46), _objective, HORIZONTAL_ALIGNMENT_CENTER, w * 0.5, 22, 2, 6, Color(0, 0, 0, 0.85))
		_ui.draw_multiline_string(font, Vector2(w * 0.2, 46), _objective, HORIZONTAL_ALIGNMENT_CENTER, w * 0.5, 22, 2, Color(1, 1, 0.75))
	_draw_satnav()
	_draw_minimap()
	# Pointer to mission targets off screen.
	_draw_arrows()
	# Subtitles.
	if _line != "":
		var bw := minf(w * 0.7, 900.0)
		var r := Rect2(w * 0.5 - bw * 0.5, h - 210, bw, 120)
		_ui.draw_rect(r, Color(0, 0, 0, 0.7))
		if _speaker != "":
			_text(r.position + Vector2(20, 34), _speaker, 22, Color(1.0, 0.8, 0.3), HORIZONTAL_ALIGNMENT_LEFT, -1, false)
		_ui.draw_multiline_string(font, r.position + Vector2(20, 66), _line, HORIZONTAL_ALIGNMENT_LEFT, bw - 40, 24, 3, Color.WHITE)
	# Big notice.
	if _notice_t > 0.0:
		var lines := _notice.split("\n")
		var y := h * 0.32
		for i in lines.size():
			_text(Vector2(0, y + i * 56), lines[i], 48 if i == 0 else 34, Color(1, 0.85, 0.3) if i == 0 else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
	if _toast_t > 0.0:
		_text(Vector2(w * 0.22, h * 0.26), _toast, 24, Color(0.85, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w * 0.56)
	# Ye've just driven into a new bit o' toon.
	if _area_t > 0.0 and _area_show != "":
		var a := clampf(_area_t, 0.0, 1.0) * clampf((4.0 - _area_t) * 3.0, 0.0, 1.0)
		var ay := h - 230.0
		_text(Vector2(30, ay), _area_show.to_upper(), 52, Color(1, 0.92, 0.55, a))
		if AREA_TAGS.has(_area_show):
			_text(Vector2(34, ay + 34), AREA_TAGS[_area_show], 22, Color(1, 1, 1, a * 0.9))
	# Space Dust: the colours, man. The colours.
	if Game.high_t > 0.0:
		var hue := fmod(Time.get_ticks_msec() * 0.00025, 1.0)
		var tint := Color.from_hsv(hue, 0.8, 1.0, 0.16 * clampf(Game.high_t / 3.0, 0.0, 1.0))
		_ui.draw_rect(Rect2(Vector2.ZERO, screen), tint)
		_text(Vector2(0, 160), "FLYIN'  %d" % int(ceilf(Game.high_t)), 30, Color.from_hsv(fmod(hue + 0.5, 1.0), 0.6, 1.0), HORIZONTAL_ALIGNMENT_CENTER, w)
	# Buttons and stick.
	for b in _buttons:
		var pressed: bool = (InputMap.has_action(b[0]) and Input.is_action_pressed(b[0])) or (b[0] == "run" and Game.run_on)
		_ui.draw_circle(b[1], b[2], Color(1, 1, 1, 0.28 if pressed else 0.13))
		_ui.draw_arc(b[1], b[2], 0, TAU, 32, Color(1, 1, 1, 0.55), 3.0)
		_text(b[1] + Vector2(-b[2], 8), b[3], int(maxf(16.0, b[2] * 0.36)), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, b[2] * 2.0)
	if _stick_id >= 0:
		var rr := 70.0 * h / 720.0
		_ui.draw_circle(_stick_origin, rr, Color(1, 1, 1, 0.12))
		_ui.draw_circle(_stick_origin + _stick_vec * rr, rr * 0.45, Color(1, 1, 1, 0.35))
	elif not _paused and not _map_open:
		_text(Vector2(30, h - 40), "Drag here tae move", 18, Color(1, 1, 1, 0.35))
	if _fade > 0.0:
		_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, _fade))
	if _question != "":
		_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.6))
		_text(Vector2(0, h * 0.35), _question, 30, Color(1, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER, w)
		for i in _options.size():
			var orc := _option_rect(i)
			_ui.draw_rect(orc, Color(0.15, 0.15, 0.2, 0.95))
			_text(orc.position + Vector2(0, 42), _options[i], 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, orc.size.x)
	if _map_open:
		_draw_map()
	if _paused:
		_draw_pause()
	if _menu_title != "":
		_draw_menu()
	# Phone held upright (mostly iPhone in Safari): ask for sideways.
	if h > w * 1.1:
		_ui.draw_rect(Rect2(Vector2(0, h * 0.42), Vector2(w, 130)), Color(0, 0, 0, 0.8))
		_text(Vector2(0, h * 0.42 + 58), "Turn yer phone sideways, pal", 40, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER, w)
		_text(Vector2(0, h * 0.42 + 104), "The game's built for landscape.", 24, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, w)


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	_ui.draw_colored_polygon(pts, col)


func _draw_satnav() -> void:
	if Game.main == null or Game.main.satnav == null or Game.settings.get("satnav", true) == false:
		return
	var nav: SatNav = Game.main.satnav
	if nav.text == "":
		return
	var w := screen.x
	var r := Rect2(w * 0.5 - 210, 96, 420, 50)
	_ui.draw_rect(r, Color(0.03, 0.08, 0.18, 0.85))
	_ui.draw_rect(Rect2(r.position, Vector2(54, r.size.y)), Color(0.15, 0.45, 0.85))
	# Turn arrow icon.
	var c := r.position + Vector2(27, 25)
	var col := Color.WHITE
	match nav.turn:
		-1:
			_ui.draw_polyline(PackedVector2Array([c + Vector2(6, 16), c + Vector2(6, -4), c + Vector2(-10, -4)]), col, 5.0)
			_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(-16, -4), c + Vector2(-8, -12), c + Vector2(-8, 4)]), col)
		1:
			_ui.draw_polyline(PackedVector2Array([c + Vector2(-6, 16), c + Vector2(-6, -4), c + Vector2(10, -4)]), col, 5.0)
			_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(16, -4), c + Vector2(8, -12), c + Vector2(8, 4)]), col)
		2:
			_ui.draw_circle(c, 9, col)
			_ui.draw_circle(c, 4, Color(0.15, 0.45, 0.85))
		_:
			_ui.draw_line(c + Vector2(0, 16), c + Vector2(0, -6), col, 5.0)
			_ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -16), c + Vector2(-9, -6), c + Vector2(9, -6)]), col)
	_text(r.position + Vector2(64, 24), nav.text, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, 300, false)
	var sub := nav.label
	if nav.dist_left > 0.0:
		sub += "  ·  " + SatNav._metres(nav.dist_left) + " tae go"
	_text(r.position + Vector2(64, 44), sub, 15, Color(0.7, 0.85, 1.0), HORIZONTAL_ALIGNMENT_LEFT, 300, false)


## Wee north-up map in the corner with the route on it.
func _draw_minimap() -> void:
	var m = Game.player
	if _map_tex == null or Game.map == null or m == null:
		return
	var w := screen.x
	var sz := 190.0
	var r := Rect2(w - 330, 160, sz, sz)
	var span := 520.0      # metres across
	var veh: Node2D = m.car if m.car else m.riding
	if veh and is_instance_valid(veh):
		span = lerpf(520.0, 900.0, clampf(absf(float(veh.get("speed"))) / 35.0, 0.0, 1.0))
	var b: Array = Game.map.index.bounds
	var wr := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	var tsz := _map_tex.get_size()
	var pp: Vector2 = m.global_position
	var src_w := Rect2(pp - Vector2(span, span) * 0.5, Vector2(span, span))
	var scale := tsz / wr.size
	var src := Rect2((src_w.position - wr.position) * scale, src_w.size * scale)
	_ui.draw_rect(r.grow(4), Color(0, 0, 0, 0.7))
	_ui.draw_texture_rect_region(_map_tex, r, src)
	var k := sz / span
	var to_mm := func(p: Vector2) -> Vector2: return r.position + (p - src_w.position) * k
	var nav: SatNav = Game.main.satnav if Game.main else null
	if nav and nav.route.size() > 1:
		var rp := PackedVector2Array()
		for i in range(nav.idx, nav.route.size()):
			var q: Vector2 = to_mm.call(nav.route[i])
			rp.append(q.clamp(r.position, r.end))
			if not r.grow(sz).has_point(q):
				break
		if rp.size() > 1:
			_ui.draw_polyline(rp, Color(0.25, 0.65, 1.0), 4.0)
	# Target dot (pinned to the edge if it's off the wee map).
	if nav and nav.target != Vector2.INF:
		var tq: Vector2 = to_mm.call(nav.target)
		_ui.draw_circle(tq.clamp(r.position + Vector2(6, 6), r.end - Vector2(6, 6)), 7, Color(0.95, 0.2, 0.2))
	# Mick, pointing the way he's facing.
	var mc: Vector2 = to_mm.call(pp)
	var fa: float = veh.rotation if veh and is_instance_valid(veh) else float(m.facing)
	var fd := Vector2.from_angle(fa)
	_ui.draw_colored_polygon(PackedVector2Array([mc + fd * 9.0, mc - fd * 6.0 + fd.orthogonal() * 6.0, mc - fd * 6.0 - fd.orthogonal() * 6.0]), Color.WHITE)
	_ui.draw_rect(r, Color(1, 1, 1, 0.5), false, 2.0)
	_text(r.position + Vector2(0, sz + 22), "N ↑", 16, Color(0.8, 0.8, 0.8), HORIZONTAL_ALIGNMENT_LEFT, -1)


func _draw_mick_arrow() -> void:
	var m = Game.player
	if m == null or m.dead:
		return
	var tgt := Vector2.INF
	var colr := Color(1.0, 0.85, 0.15)
	if not _mission_marks.is_empty():
		tgt = _mission_marks[0][0]
		colr = _mission_marks[0][1]
	if tgt == Vector2.INF:
		return
	var ct := _ui.get_viewport().get_canvas_transform()
	var mp: Vector2 = ct * (m.global_position as Vector2)
	var dir: Vector2 = (tgt - m.global_position).normalized()
	if (tgt - m.global_position).length() < 6.0:
		return
	var pulse := 1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.12
	var c := mp + dir * 70.0 * pulse
	var side := dir.orthogonal()
	var pts := PackedVector2Array([c + dir * 24.0, c - dir * 6.0 + side * 16.0, c - dir * 6.0 - side * 16.0])
	_ui.draw_colored_polygon(pts, Color(0, 0, 0, 0.5))
	var pts2 := PackedVector2Array([c + dir * 20.0, c - dir * 3.0 + side * 12.0, c - dir * 3.0 - side * 12.0])
	_ui.draw_colored_polygon(pts2, colr)


func _draw_arrows() -> void:
	var cam := _ui.get_viewport().get_camera_2d()
	if cam == null or Game.player == null:
		return
	var marks: Array = []
	for mm in _mission_marks:
		marks.append([mm[0], mm[1]])
	if _mission_marks.is_empty() and Game.mission == null:
		var best := []
		var bd := INF
		for mk in _markers:
			if mk[0] == "blitz" and _markers.size() > 1:
				continue
			var d: float = (mk[1] as Vector2).distance_to(Game.player.global_position)
			if d < bd:
				bd = d
				best = [mk[1], Color(1.0, 0.3, 0.3)]
		if not best.is_empty():
			marks.append(best)
	var centre := screen * 0.5
	for mk in marks:
		var wp: Vector2 = mk[0]
		var sp: Vector2 = (wp - cam.get_screen_center_position()) * cam.zoom + centre
		if Rect2(Vector2(60, 60), screen - Vector2(120, 120)).has_point(sp):
			continue
		var dir := (sp - centre).normalized()
		var edge := centre + dir * minf(screen.x * 0.42, screen.y * 0.4) / maxf(absf(dir.x) * 0.6, absf(dir.y)) * 0.6
		edge = edge.clamp(Vector2(50, 50), screen - Vector2(50, 50))
		var tip := edge + dir * 22.0
		var side := dir.orthogonal() * 14.0
		_ui.draw_colored_polygon(PackedVector2Array([tip, edge - dir * 6.0 + side, edge - dir * 6.0 - side]), mk[1])
		var dist := int(wp.distance_to(Game.player.global_position))
		_text(edge - dir * 30.0 + Vector2(-40, 6), "%d m" % dist, 18, mk[1], HORIZONTAL_ALIGNMENT_CENTER, 80)


func _map_close_rect() -> Rect2:
	return Rect2(screen.x - 190, 8, 170, 54)


func _map_places_rect() -> Rect2:
	return Rect2(20, 8, 190, 54)


func _map_zoomout_rect() -> Rect2:
	return Rect2(screen.x - 390, 8, 190, 54)


var _map_zoom := 1.0
var _map_centre := Vector2.ZERO


## [full world rect, world rect shown, screen origin, metres->pixels]
func _map_view() -> Array:
	var b: Array = Game.map.index.bounds
	var full := Rect2(b[0], b[1], b[2] - b[0], b[3] - b[1])
	var view := full
	if _map_zoom > 1.0:
		var sz := full.size / _map_zoom
		var pos := (_map_centre - sz * 0.5).clamp(full.position, full.end - sz)
		view = Rect2(pos, sz)
	var fit := minf((screen.x - 80) / view.size.x, (screen.y - 120) / view.size.y)
	var org := Vector2((screen.x - view.size.x * fit) * 0.5, 70)
	return [full, view, org, fit]


## Screen point on the big map -> world point (INF if off the map).
func _map_to_world(p: Vector2) -> Vector2:
	if _map_tex == null or Game.map == null:
		return Vector2.INF
	var mv := _map_view()
	var view: Rect2 = mv[1]
	var org: Vector2 = mv[2]
	var fit: float = mv[3]
	if not Rect2(org, view.size * fit).has_point(p):
		return Vector2.INF
	return view.position + (p - org) / fit


func _draw_map() -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.04, 0.05, 0.07, 0.96))
	if _map_tex == null or Game.map == null:
		return
	var mv := _map_view()
	var full: Rect2 = mv[0]
	var view: Rect2 = mv[1]
	var org: Vector2 = mv[2]
	var fit: float = mv[3]
	var size := view.size * fit
	var tscale := _map_tex.get_size() / full.size
	_ui.draw_texture_rect_region(_map_tex, Rect2(org, size), Rect2((view.position - full.position) * tscale, view.size * tscale))
	var wr := view
	var to_screen := func(p: Vector2) -> Vector2: return org + (p - wr.position) * fit
	if Game.main:
		for jb in Game.main.job_boxes:
			var jsp: Vector2 = to_screen.call(jb[0])
			_ui.draw_rect(Rect2(jsp - Vector2(6, 6), Vector2(12, 12)), Color(0.95, 0.75, 0.1))
		for cr in Game.main.crushers:
			var csp: Vector2 = to_screen.call(cr[0])
			_ui.draw_circle(csp, 8, Color(0.9, 0.75, 0.1))
			_text(csp + Vector2(-10, 6), "C", 15, Color.BLACK, HORIZONTAL_ALIGNMENT_CENTER, 20, false)
		for ss in Game.main.spray_shops:
			var ssp: Vector2 = to_screen.call(ss[0])
			_ui.draw_circle(ssp, 8, Color(0.2, 0.8, 1.0))
			_text(ssp + Vector2(-10, 6), "S", 15, Color.BLACK, HORIZONTAL_ALIGNMENT_CENTER, 20, false)
	for mk in _markers:
		var sp: Vector2 = to_screen.call(mk[1])
		var tb: bool = mk[0] == "blitz"
		_ui.draw_rect(Rect2(sp - Vector2(9, 9), Vector2(18, 18)), Color(0.85, 0.08, 0.08))
		if tb:
			_ui.draw_rect(Rect2(sp - Vector2(11, 11), Vector2(22, 22)), Color(0.6, 0.85, 1.0), false, 2.0)
		_text(sp + Vector2(-10, 6), "T" if tb else "M", 16, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 20, false)
	for mm in _mission_marks:
		_ui.draw_circle(to_screen.call(mm[0]), 8, mm[1])
	if Game.main:
		_ui.draw_circle(to_screen.call(Game.main.home_pos), 8, Color(1, 0.8, 0.2))
		var nav: SatNav = Game.main.satnav
		if nav and nav.route.size() > 1:
			var rp := PackedVector2Array()
			for i in range(nav.idx, nav.route.size(), 2):
				rp.append(to_screen.call(nav.route[i]))
			rp.append(to_screen.call(nav.route[nav.route.size() - 1]))
			if rp.size() > 1:
				_ui.draw_polyline(rp, Color(0.25, 0.65, 1.0), 4.0)
		if nav and nav.waypoint != Vector2.INF:
			var wsp: Vector2 = to_screen.call(nav.waypoint)
			_ui.draw_line(wsp, wsp + Vector2(0, -26), Color.WHITE, 3.0)
			_ui.draw_colored_polygon(PackedVector2Array([wsp + Vector2(0, -26), wsp + Vector2(18, -20), wsp + Vector2(0, -14)]), Color(0.25, 0.65, 1.0))
	if Game.player:
		var pp: Vector2 = to_screen.call(Game.player.global_position)
		_ui.draw_circle(pp, 10, Color.WHITE)
		_ui.draw_circle(pp, 6, Color(0.9, 0.1, 0.1))
	# Transit: stations (navy), bus stops (purple), departures (yellow plane).
	if Game.main and Game.main.transit and _map_zoom > 1.0:
		for st in Game.main.transit.stations:
			var tsp: Vector2 = to_screen.call(st[1])
			_ui.draw_rect(Rect2(tsp - Vector2(7, 7), Vector2(14, 14)), Color(0.15, 0.3, 0.8))
			_text(tsp + Vector2(10, 6), String(st[0]), 14, Color(0.8, 0.88, 1.0))
		for bs in Game.main.transit.stops:
			_ui.draw_circle(to_screen.call(bs[1]), 6, Color(0.7, 0.3, 0.9))
	if Game.main and Game.main.transit:
		for fp in [Game.main.transit.airport, Game.main.transit.heliport]:
			if fp != Vector2.INF:
				var fsp: Vector2 = to_screen.call(fp)
				_ui.draw_circle(fsp, 9, Color(0.95, 0.85, 0.15))
				_text(fsp + Vector2(-10, 6), "✈", 15, Color.BLACK, HORIZONTAL_ALIGNMENT_CENTER, 20, false)
	# Hide anything drawn past the edge of the map when zoomed in.
	var mr := Rect2(org, size)
	var bg := Color(0.04, 0.05, 0.07)
	_ui.draw_rect(Rect2(0, 0, screen.x, mr.position.y), bg)
	_ui.draw_rect(Rect2(0, mr.end.y, screen.x, screen.y - mr.end.y), bg)
	_ui.draw_rect(Rect2(0, 0, mr.position.x, screen.y), bg)
	_ui.draw_rect(Rect2(mr.end.x, 0, screen.x - mr.end.x, screen.y), bg)
	var tip := "Tap where ye want tae go tae zoom in" if _map_zoom <= 1.0 else "Tap tae drop the sat-nav pin (tap it again tae clear)"
	_text(Vector2(0, screen.y - 16), tip + "     M: story   Yellow: Tam's jobs   S: spray   C: crusher   Blue: stations   Purple: buses", 17, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	var pl := _map_places_rect()
	_ui.draw_rect(pl, Color(0.15, 0.45, 0.85, 0.95))
	_text(pl.position + Vector2(0, 37), "PLACES", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, pl.size.x)
	if _map_zoom > 1.0:
		var zr := _map_zoomout_rect()
		_ui.draw_rect(zr, Color(0.2, 0.3, 0.45, 0.95))
		_text(zr.position + Vector2(0, 37), "ZOOM OOT", 24, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, zr.size.x)
	var cr := _map_close_rect()
	_ui.draw_rect(cr, Color(0.6, 0.1, 0.1, 0.95))
	_text(cr.position + Vector2(0, 37), "CLOSE", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)


func _draw_pause() -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.75))
	if _showing_faults:
		var txt := Game.crash_trail if Game.crash_trail != "" else "No crashes recorded. Brilliant."
		_text(Vector2(40, 60), "FAULT LOG (tap tae close)", 26, Color(1, 0.6, 0.5))
		_ui.draw_multiline_string(font, Vector2(40, 100), txt, HORIZONTAL_ALIGNMENT_LEFT, screen.x - 80, 16, 34, Color(1, 0.92, 0.8))
		return
	_text(Vector2(0, 110), "PAUSED", 44, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_CENTER, screen.x)
	for i in PAUSE_ITEMS.size():
		var r := _pause_rect(i)
		_ui.draw_rect(r, Color(0.15, 0.15, 0.2, 0.95))
		_text(r.position + Vector2(0, 39), _pause_label(i), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)


func _draw_fault() -> void:
	_ui.draw_rect(Rect2(Vector2.ZERO, screen), Color(0.25, 0.03, 0.04))
	var where := Game.boot_report if Game.boot_report != "" else Game.play_crash
	_text(Vector2(40, 50), "SCHEME WARS - FAULT REPORT  (screenshot this and send it to Claude)", 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, false)
	_text(Vector2(40, 90), ("CRASHED WHILE STARTING: " if Game.boot_report != "" else "CRASHED WHILE PLAYING: ") + where, 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, screen.x - 80, false)
	var lines := Array(Game.crash_trail.split("\n"))
	var info: String = lines[0] if lines.size() > 1 else Game.device_info()
	var steps: Array = lines.slice(1)
	var body := "Phone: " + info + "\nLast things it did (newest at the bottom):\n" + "\n".join(steps.slice(maxi(0, steps.size() - 16)))
	_ui.draw_multiline_string(font, Vector2(40, 130), body, HORIZONTAL_ALIGNMENT_LEFT, screen.x - 80, 17, 20, Color(1, 0.92, 0.8))
	var br := Rect2(40, screen.y - 100, 520, 70)
	_ui.draw_rect(br, Color(0.12, 0.08, 0.08))
	_text(br.position + Vector2(0, 46), "GOT MY SCREENSHOT - CARRY ON", 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, br.size.x, false)




func _notification(what: int) -> void:
	# Phone back button opens the pause menu instead of quitting.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _loading:
		if _menu_title != "":
			menu_picked.emit(-1)
			return
		if _map_open:
			_map_open = false
			_map_zoom = 1.0
			get_tree().paused = false
			return
		_paused = true
		get_tree().paused = true
