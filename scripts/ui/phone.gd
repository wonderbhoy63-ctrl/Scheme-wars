class_name Phone
extends Control
## Mick's phone. Opens with the PHONE button (Tab on a keyboard, View/Back on a
## controller). Apps: Texts, Calls, GPS, ClydeCabs (taxi anywhere), Scran Run
## (food delivery), Brassic Bank, GlesgaLive (social feed), GlesgaGo (search),
## Camera, Snake and Settings. The game keeps running while it's up, like the
## big games; Mick just stands still.

var is_open := false
var threads := {}          # contact -> Array[{me: bool, text: String}]
var thread_order: Array = []
var replies := {}          # contact -> Array[[reply, answer]]
var unread := {}           # contact -> int
var feed: Array = []       # [{user, text, likes}]
var photos: Array = []     # file paths
var snapped := {}          # landmark -> true
var snake_best := 0
var flags := {}

var _frame: PanelContainer
var _title: Label
var _status: Label
var _scroll: ScrollContainer
var _body: VBoxContainer
var _app := "home"
var _thread := ""
var _call_id := 0
var _map: MapView
var _map_cb: Callable
var _rng := RandomNumberGenerator.new()
var _font_big := 26
var _post_cd := 0.0
var _courier: NPC = null
var _courier_t := -1.0
var _courier_item := {}

const APPS := [
	["texts", "Texts", Color(0.2, 0.7, 0.3)],
	["calls", "Calls", Color(0.2, 0.45, 0.9)],
	["gps", "GPS", Color(0.1, 0.6, 0.6)],
	["cabs", "ClydeCabs", Color(0.95, 0.78, 0.1)],
	["scran", "Scran Run", Color(0.95, 0.45, 0.1)],
	["bank", "Brassic Bank", Color(0.5, 0.25, 0.75)],
	["feed", "GlesgaLive", Color(0.9, 0.25, 0.5)],
	["search", "GlesgaGo", Color(0.85, 0.85, 0.85)],
	["camera", "Camera", Color(0.4, 0.42, 0.45)],
	["snake", "Snake", Color(0.5, 0.8, 0.15)],
	["settings", "Settings", Color(0.25, 0.27, 0.3)],
]

const PLACES := [
	["home", "Home (Dalmuir)"], ["titan_crane", "Titan Crane"], ["clydebank_station", "Clydebank Station"],
	["dalmuir", "Dalmuir"], ["byres_road", "Byres Road"], ["university", "The Uni"],
	["kelvingrove", "Kelvingrove Museum"], ["riverside_museum", "Riverside Museum"],
	["finnieston_crane", "Finnieston Crane"], ["armadillo", "The Armadillo"], ["hydro", "The Hydro"],
	["clyde_arc", "Squinty Bridge"], ["central_station", "Central Station"], ["queen_street", "Queen Street"],
	["george_square", "George Square"], ["duke_statue", "The Duke (wi' the cone)"],
	["city_chambers", "City Chambers"], ["cathedral", "The Cathedral"], ["barrowland", "The Barras"],
	["peoples_palace", "People's Palace"], ["glasgow_airport", "Glasgow Airport"],
]

const FOOD := [
	["Fish supper", "McMoanagle's", 9.50, 50, 0.0],
	["Steak pie supper", "McMoanagle's", 10.00, 55, 0.0],
	["Munchy box", "Ali's Munchies", 8.00, 60, -0.5],
	["Spice bag", "Lucky Dragon", 7.50, 45, 0.0],
	["Sausage roll x4", "Greggors", 4.80, 30, 0.0],
	["Chicken salad bowl", "Green Jean's", 8.50, 35, 2.0],
	["Girder 2 litre", "Corner shop", 2.20, 20, 0.0],
]

const CALLS := {
	"Maw": [
		[["MICK", "Awright Maw."], ["MA", "Michael Reid. Ye've no' phoned yer maw in a week."], ["MICK", "Ah phoned ye yesterday."], ["MA", "Did ye? Well. Are ye eatin'? Ye look thin on the Facebook."]],
		[["MA", "Ah've made a big pot o' soup. Ye're gettin' some whether ye like it or no'."], ["MICK", "Ah'm no' even hungry, Maw."], ["MA", "Ah didnae ask if ye were hungry."]],
		[["MA", "The weans at the school were animals the day. One o' them threw a fish finger at me."], ["MICK", "Did ye throw it back?"], ["MA", "Ah'm a professional, Michael. Ah ate it."]],
	],
	"Jolene": [
		[["JOLENE", "Babe, ma toes are trendin'. TRENDIN'."], ["MICK", "Brilliant. Can we no' talk aboot yer toes?"], ["JOLENE", "They're payin' the leccy, so naw."]],
		[["JOLENE", "Get milk. And bread. And they wee cakes."], ["MICK", "Which wee cakes?"], ["JOLENE", "Ye know fine which wee cakes."]],
	],
	"Tam": [
		[["TAM", "Mick, ma boy. Ah might have a wee job for ye. Cannae talk on the phone."], ["MICK", "Then how come ye phoned?"], ["TAM", "Tae tell ye ah cannae talk on the phone."]],
		[["TAM", "If anybody asks, ah was at the bingo all night."], ["MICK", "Who's askin'?"], ["TAM", "Naebody. Yet."]],
	],
	"Thomas": [
		[["THOMAS", "Ah, Michael! Lovely to hear from you."], ["MICK", "It's Mick."], ["THOMAS", "Of course it is, Michael. Now, about your bins."]],
	],
	"999": [
		[["999", "Emergency, which service?"], ["MICK", "Eh... is there wan for when yer pal's ate yer chips?"], ["999", "Sir, this line is for emergencies."], ["MICK", "It IS an emergency."]],
	],
	"Speaking Clock": [],
	"ClydeCabs": [],
	"Scran Run": [],
}

const SEARCH := [
	["titan crane clydebank", "Titan Crane, Clydebank", "Built 1907 for the John Brown shipyard, where the QE2 was built. 150 feet of riveted steel. You can see it from Mick's bedroom window if you squint."],
	["duke wellington cone statue", "The Duke wi' the cone", "The Duke of Wellington statue outside the Gallery of Modern Art has worn a traffic cone since the 1980s. The council gave up taking it off. Glasgow kept putting it back."],
	["squinty bridge clyde arc", "The Squinty Bridge", "The Clyde Arc, opened 2006. Squint at it and you'll see why."],
	["armadillo sec", "The Armadillo", "Concert hall on the Clyde that looks like an armadillo. Or a pile of crisps. Depends who you ask."],
	["mcmonagles mcmoanagles chips boat", "McMoanagle's", "Fish and chips on a boat on the canal at Clydebank. Best chips in the West. Ask Mick's Da. Actually, don't."],
	["taxi cab clydecabs", "Tip: taxis", "Open ClydeCabs, drop a pin anywhere on the map, and a black cab drives to you. Ride along, or press SKIP to pay a wee bit extra and get there now."],
	["gps route directions map", "Tip: GPS", "Open GPS, pick a place or drop a pin. A blue line appears on your minimap and the sat-nav reads out the turns."],
	["reverse gear drive", "Tip: reverse", "In a motor, press the D button (it turns to R) to go backwards with the GAS pedal. On a controller, press D-pad up. Or just hold BRAKE when stopped."],
	["bank money cash", "Tip: money", "Cash in your pocket gets lost if you're wasted. Pay it into Brassic Bank on your phone to keep it safe. Cabs and food come out of the bank first."],
	["food hungry scran", "Tip: scran", "Scran Run delivers anywhere. A courier walks it right up to you. Fish supper heals the most; the salad makes you a Guid Cunt."],
	["glasgow airport", "Glasgow Airport", "Out by Paisley. Planes to Amsterdam, Tenerife, and everywhere Mick can't afford."],
	["hydro", "The Hydro", "Big round arena by the river. Lights up at night like a giant spaceship landed in Finnieston."],
	["barras barrowland", "The Barras", "Weekend market and the Barrowland Ballroom. Famous gig venue. Famous for everything else too."],
	["guid scale behaviour roaster", "The scale", "Do good: pay fares, help folk, save people. You become a Guid Cunt. Rob, batter and steal: Cunt Cunt. Folk notice."],
]


func _ready() -> void:
	Game.phone = self
	_rng.randomize()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 22
	theme = th
	_build_frame()
	_map = MapView.new()
	_map.visible = false
	_map.picked.connect(_on_map_picked)
	add_child(_map)
	visible = false
	# Opening texts.
	text("Maw", "Don't forget ye're comin' for yer tea on Sunday. Love Maw x", [["Aye, nae bother Maw x", "Good boy. Bring a dessert. A NICE one."], ["Might be workin'", "Ye'll be workin' a skelped arse if ye don't turn up."]], false)
	text("Jolene", "Toes did £40 the day. Get milk.", [["Ye're a legend", "I know x"], ["Whose toes?", "MINE ya rocket"]], false)
	text("Tam", "Gies a bell when ye're free. Got a wee job.", [], false)
	text("Thomas", "Michael, your bins are out on the wrong day again. Regards, Thomas (across the landing).", [["It's MICK", "Noted, Michael."], ["Flag him off", "That was uncalled for, Michael."]], false)
	text("Brassic Bank", "Your balance is £420.00. Treat yourself responsibly.", [], false)
	post("@GlesgaWeather", "Rain due at 3. And 4. And forever.")
	post("@ClydebankChat", "Somebody's nicked the wee wheelie bin oot the back close AGAIN")
	post("@ScotTrailUpdates", "Delays between Dalmuir and Partick due to a man refusing to get off the train at Partick.")
	Events.crime.connect(_on_crime)
	Events.wanted_changed.connect(_on_wanted)
	Events.weather_changed.connect(func(st): post("@GlesgaWeather", "Weather update: %s. Ye'll need a jaicket." % st))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("phone"):
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel") and not _map.visible:
		_back()
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	_post_cd -= dt
	if is_open:
		_status.text = "%s   %s   87%%" % [Game.clock_text(), (str(Game.weather.state).capitalize() if Game.weather else "")]
		if _app == "gps" or _app == "cabs":
			_live_status()
	if _app == "snake" and is_open:
		pass
	_courier_tick(dt)


# --- Frame ---------------------------------------------------------------------
func _build_frame() -> void:
	_frame = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.07, 0.97)
	sb.set_corner_radius_all(26)
	sb.border_color = Color(0.25, 0.25, 0.28)
	sb.set_border_width_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	_frame.add_theme_stylebox_override("panel", sb)
	add_child(_frame)
	get_viewport().size_changed.connect(_place)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	_frame.add_child(vb)
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", Color(0.7, 0.7, 0.75))
	vb.add_child(_status)
	var top := HBoxContainer.new()
	vb.add_child(top)
	var back := Button.new()
	back.text = "<"
	back.custom_minimum_size = Vector2(56, 52)
	back.pressed.connect(_back)
	top.add_child(back)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 26)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_title)
	var close := Button.new()
	close.text = "X"
	close.custom_minimum_size = Vector2(56, 52)
	close.pressed.connect(close_phone)
	top.add_child(close)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	_scroll.add_child(_body)
	_place()


func _place() -> void:
	var vp := get_viewport().get_visible_rect().size
	var h := minf(vp.y - 30.0, 760.0)
	var w := minf(460.0, vp.x * 0.42)
	var left_handed: bool = Game.settings.get("left_handed", false)
	_frame.position = Vector2(30.0 if left_handed else vp.x - w - 30.0, (vp.y - h) * 0.5)
	_frame.size = Vector2(w, h)


func toggle() -> void:
	if is_open:
		close_phone()
	else:
		open_phone()


func open_phone(app := "home") -> void:
	if Game.in_cutscene or get_tree().paused:
		return
	is_open = true
	visible = true
	Game.phone_open = true
	if Game.touch:
		Game.touch.set_enabled(false)
	if Game.audio:
		Game.audio.play("click", -4.0)
	if Game.player and Game.player.vehicle == null and Game.player.riding == null:
		Game.player.model.set_pose("phone")
	_place()
	show_app(app)


func close_phone() -> void:
	is_open = false
	visible = false
	_map.visible = false
	Game.phone_open = false
	_call_id += 1
	if Game.touch:
		Game.touch.set_enabled(true)
	if Game.player:
		Game.player.model.set_pose("")


func _back() -> void:
	if _app == "home":
		close_phone()
	elif _app == "thread":
		show_app("texts")
	elif _app == "pin_confirm":
		show_app("cabs")
	else:
		show_app("home")


# --- Helpers -------------------------------------------------------------------
func _clear() -> void:
	for c in _body.get_children():
		c.queue_free()


func _btn(text_: String, cb: Callable, col: Color = Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.text = text_
	b.custom_minimum_size = Vector2(0, 60)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	if col.a > 0.0:
		var sb := StyleBoxFlat.new()
		sb.bg_color = col.darkened(0.25)
		sb.set_corner_radius_all(12)
		b.add_theme_stylebox_override("normal", sb)
		var sh := sb.duplicate() as StyleBoxFlat
		sh.bg_color = col
		b.add_theme_stylebox_override("hover", sh)
		b.add_theme_stylebox_override("focus", sh)
		b.add_theme_stylebox_override("pressed", sh)
		b.add_theme_color_override("font_color", Color.BLACK if col.get_luminance() > 0.55 else Color.WHITE)
	b.pressed.connect(func():
		if Game.audio:
			Game.audio.play("click", -8.0)
		cb.call())
	_body.add_child(b)
	return b


func _lbl(text_: String, size := 20, col := Color(0.92, 0.92, 0.92), align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = Game.clean_text(text_)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(l)
	return l


func _focus_first() -> void:
	await get_tree().process_frame
	for c in _body.get_children():
		if c is Button:
			(c as Button).grab_focus()
			return
		for cc in c.get_children():
			if cc is Button:
				(cc as Button).grab_focus()
				return


func show_app(app: String) -> void:
	_app = app
	_clear()
	_scroll.scroll_vertical = 0
	match app:
		"home": _home()
		"texts": _texts()
		"thread": _open_thread(_thread)
		"calls": _calls()
		"gps": _gps()
		"cabs": _cabs()
		"scran": _scran()
		"bank": _bank()
		"feed": _feed()
		"search": _search()
		"camera": _camera()
		"snake": _snake()
		"settings": _settings()
	_focus_first()


# --- Home ----------------------------------------------------------------------
func _home() -> void:
	_title.text = "Mick's Phone"
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(grid)
	var total_unread := 0
	for k in unread.keys():
		total_unread += int(unread[k])
	for a in APPS:
		var label: String = a[1]
		if a[0] == "texts" and total_unread > 0:
			label += " (%d)" % total_unread
		var b := _btn(label, show_app.bind(a[0]), a[2])
		b.custom_minimum_size = Vector2(0, 76)
		_body.remove_child(b)
		grid.add_child(b)
	if Game.behaviour:
		var l := BehaviourScale.labels()
		_lbl("Reputation: %s (%d)   [%s ... %s]" % [Game.behaviour.label(), int(Game.behaviour.value), l[0], l[1]], 16, Color(0.7, 0.7, 0.7))


# --- Texts ---------------------------------------------------------------------
## Receive a text. replies: [[what Mick can send, what they answer], ...]
func text(from: String, msg: String, reply_opts: Array = [], notify_ := true) -> void:
	if not threads.has(from):
		threads[from] = []
	threads[from].append({"me": false, "text": msg})
	thread_order.erase(from)
	thread_order.push_front(from)
	unread[from] = int(unread.get(from, 0)) + 1
	if not reply_opts.is_empty():
		replies[from] = reply_opts
	if notify_:
		Events.notify.emit("New text from %s" % from, 2.5)
		if Game.audio:
			Game.audio.play("buzz", -4.0)
		Game.rumble(0.3, 0.0, 0.3)


func _texts() -> void:
	_title.text = "Texts"
	for who in thread_order:
		var msgs: Array = threads[who]
		var last: String = msgs[msgs.size() - 1].text
		var n := int(unread.get(who, 0))
		var label := "%s%s\n%s" % [who, ("  (%d new)" % n) if n > 0 else "", last.substr(0, 34) + ("..." if last.length() > 34 else "")]
		var b := _btn(Game.clean_text(label), func():
			_thread = who
			show_app("thread"))
		b.custom_minimum_size = Vector2(0, 74)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT


func _open_thread(who: String) -> void:
	_title.text = who
	unread[who] = 0
	for m in threads.get(who, []):
		if m.me:
			_lbl(m.text, 20, Color(0.55, 0.85, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_lbl(m.text, 20, Color(0.95, 0.95, 0.95))
	if replies.has(who):
		_lbl("Reply:", 16, Color(0.6, 0.6, 0.6))
		for opt in replies[who]:
			_btn(Game.clean_text(opt[0]), _send_reply.bind(who, opt), Color(0.2, 0.45, 0.8))
	await get_tree().process_frame
	_scroll.scroll_vertical = 100000


func _send_reply(who: String, opt: Array) -> void:
	replies.erase(who)
	threads[who].append({"me": true, "text": opt[0]})
	if Game.audio:
		Game.audio.play("sent", -6.0)
	show_app("thread")
	await get_tree().create_timer(2.5).timeout
	text(who, opt[1], [], true)
	if is_open and _app == "thread" and _thread == who:
		show_app("thread")


# --- Calls ---------------------------------------------------------------------
func _calls() -> void:
	_title.text = "Contacts"
	for who in CALLS.keys():
		_btn("Call  " + who, _call.bind(who), Color(0.15, 0.4, 0.2))


func _call(who: String) -> void:
	match who:
		"ClydeCabs":
			show_app("cabs")
			return
		"Scran Run":
			show_app("scran")
			return
	_call_id += 1
	var my_id := _call_id
	_clear()
	_title.text = who
	_lbl("Calling %s..." % who, 26, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_btn("Hang up", func():
		_call_id += 1
		show_app("calls"), Color(0.8, 0.15, 0.15))
	_focus_first()
	for i in 2:
		if Game.audio:
			Game.audio.play("ring", -6.0)
		await get_tree().create_timer(1.7).timeout
		if my_id != _call_id:
			return
	var lines: Array
	if who == "Speaking Clock":
		var h := int(Game.time_of_day)
		var m := int((Game.time_of_day - h) * 60.0)
		lines = [["999", "At the third stroke, it will be %d %02d precisely. And ye're still skint." % [h, m]]]
	else:
		var sets: Array = CALLS[who]
		lines = sets[_rng.randi() % sets.size()]
		if who == "Thomas" and flags.get("thomas_calls_mick", false):
			lines = [["THOMAS", "Mick! Good to hear from you, mate."], ["MICK", "...Ye called me Mick."], ["THOMAS", "Well. You earned it. Fancy a cuppa?"]]
	if is_open and _app == who or is_open:
		_clear()
		_lbl("On call with %s" % who, 24, Color(0.5, 1.0, 0.6), HORIZONTAL_ALIGNMENT_CENTER)
		_btn("Hang up", func():
			_call_id += 1
			show_app("calls"), Color(0.8, 0.15, 0.15))
	for ln in lines:
		if my_id != _call_id:
			return
		var t := clampf(float(str(ln[1]).length()) * 0.06 + 1.2, 2.0, 5.0)
		Game.hud.say(ln[0], ln[1], t)
		await get_tree().create_timer(t).timeout
	if my_id == _call_id and is_open and _app == "calls":
		show_app("calls")


# --- GPS -----------------------------------------------------------------------
func _gps() -> void:
	_title.text = "GPS"
	_lbl("", 18, Color(0.5, 0.9, 1.0)).name = "LiveStatus"
	_btn("Drop a pin on the map", _open_map.bind(func(p: Vector3):
		Game.gps.set_target(p, "your pin")
		Events.notify.emit("GPS: route set. Follow the blue line.", 3.0)
		show_app("gps")), Color(0.1, 0.55, 0.55))
	if Game.gps.active():
		_btn("Clear route", func():
			Game.gps.clear()
			show_app("gps"), Color(0.6, 0.2, 0.2))
	_lbl("Places:", 16, Color(0.6, 0.6, 0.6))
	for pl in PLACES:
		_btn(pl[1], func():
			Game.gps.set_target(_place_pos(pl[0]), pl[1])
			Events.notify.emit("GPS: route to %s set." % pl[1], 3.0)
			close_phone())


func _live_status() -> void:
	var l := _body.get_node_or_null("LiveStatus") as Label
	if l == null:
		return
	if _app == "gps":
		l.text = Game.gps.instruction if Game.gps.active() else "No route. Pick a place or drop a pin."
	else:
		var t = Game.taxi
		match t.state:
			"coming": l.text = "Your cab is on its way."
			"waiting": l.text = "Your cab is here! Get in the back (ENTER)."
			"riding": l.text = "On your way to %s." % t.dest_name
			_: l.text = "Where tae? Drop a pin anywhere, or pick a place."


func _place_pos(key: String) -> Vector3:
	if key == "home":
		return Game.main.home_pos
	return Game.city.landmark(key)


func _open_map(cb: Callable) -> void:
	_map_cb = cb
	_map.open()


func _on_map_picked(p: Vector3) -> void:
	Game.map_pin = p
	if _map_cb.is_valid():
		_map_cb.call(p)


# --- ClydeCabs -------------------------------------------------------------------
func _cabs() -> void:
	_title.text = "ClydeCabs"
	_lbl("", 18, Color(1.0, 0.85, 0.3)).name = "LiveStatus"
	var t = Game.taxi
	if t.is_busy() and t.state != "leaving":
		if t.state != "riding":
			_btn("Cancel cab", func():
				t.cancel("Cab cancelled. The driver called ye a few names.")
				show_app("cabs"), Color(0.7, 0.2, 0.2))
		else:
			_btn("SKIP: get there now (pay extra)", func():
				close_phone()
				t.skip(), Color(0.95, 0.78, 0.1))
		return
	_btn("Drop a pin anywhere on the map", _open_map.bind(func(p: Vector3):
		_confirm_cab(p, "your pin")), Color(0.95, 0.78, 0.1))
	_lbl("Or pick a place:", 16, Color(0.6, 0.6, 0.6))
	for pl in PLACES:
		_btn(pl[1], func(): _confirm_cab(_place_pos(pl[0]), pl[1]))


func _confirm_cab(p: Vector3, label: String) -> void:
	_app = "pin_confirm"
	_clear()
	_title.text = "ClydeCabs"
	var est: float = Game.taxi.estimate(p)
	_lbl("To: %s" % label, 24)
	_lbl("Fare about £%.2f" % est, 22, Color(1.0, 0.85, 0.3))
	_lbl("Skip the drive: about £%.2f" % (est * (1.0 + TaxiService.SKIP_EXTRA)), 18, Color(0.75, 0.75, 0.75))
	_lbl("You've got £%.2f (bank + cash)" % Bank.total(), 18, Color(0.75, 0.75, 0.75))
	_btn("Book black cab", func():
		var why: String = Game.taxi.book(p, label)
		if why != "":
			Events.notify.emit(why, 3.0)
			show_app("cabs")
		else:
			Game.gps.set_target(p, label)
			close_phone(), Color(0.95, 0.78, 0.1))
	_btn("Back", show_app.bind("cabs"))
	_focus_first()


# --- Scran Run -----------------------------------------------------------------
func _scran() -> void:
	_title.text = "Scran Run"
	if _courier_t >= 0.0 or _courier != null:
		_lbl("Yer %s is on its way. The courier will find ye." % _courier_item.get("name", "scran"), 22, Color(1.0, 0.7, 0.4))
		return
	_lbl("Delivered anywhere in Glasgow. Even the bus stop.", 16, Color(0.7, 0.7, 0.7))
	for f in FOOD:
		_btn("%s  -  %s   £%.2f" % [f[0], f[1], f[2]], _order.bind(f), Color(0.85, 0.4, 0.1))


func _order(f: Array) -> void:
	if not Bank.pay(f[2], "Scran Run: " + str(f[0])):
		Events.notify.emit("Card declined. Ye're brassic.", 3.0)
		return
	_courier_item = {"name": f[0], "heal": f[3], "guid": f[4]}
	_courier_t = _rng.randf_range(20.0, 35.0)
	Events.notify.emit("Order placed! Courier arrives in about %d seconds." % int(_courier_t), 3.0)
	if Game.audio:
		Game.audio.play("cash", -8.0)
	show_app("scran")


func _courier_tick(dt: float) -> void:
	var pl = Game.player
	if pl == null:
		return
	if _courier_t >= 0.0:
		_courier_t -= dt
		if _courier_t < 0.0:
			var at: Vector3 = Game.city.find_open_spot(pl.global_position + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized() * 22.0, 0.5, 30.0)
			_courier = NPC.new()
			_courier.display_name = "COURIER"
			_courier.setup_kind("student", _rng)
			Game.main.add_child(_courier)
			_courier.model.recolor(Color(0.1, 0.75, 0.7), Color(0.12, 0.12, 0.14))
			_courier.global_position = at + Vector3(0, 0.3, 0)
			_courier.walk_speed = 3.2
			Events.notify.emit("Scran Run courier's here. Stand still!", 2.5)
	if _courier != null:
		if not is_instance_valid(_courier) or _courier.down or _courier.dead:
			_courier = null
			return
		var target: Vector3 = pl.vehicle.global_position if pl.vehicle else pl.global_position
		var d := _courier.global_position.distance_to(target)
		if _courier.has_meta("delivered"):
			if d > 60.0:
				_courier.queue_free()
				_courier = null
			return
		_courier.walk_to = target
		if d < 2.4 or (pl.vehicle and d < 3.5):
			_courier.walk_to = Vector3.INF
			_courier.face = pl
			_courier.set_meta("delivered", true)
			pl.heal(float(_courier_item.heal))
			if float(_courier_item.guid) != 0.0 and Game.behaviour:
				Game.behaviour.add(float(_courier_item.guid), "Ate yer greens")
			Game.hud.say("COURIER", "%s for Mick? Enjoy, pal. Five stars, aye?" % _courier_item.name, 3.0)
			Events.notify.emit("Ate a %s. +%d health" % [_courier_item.name, int(_courier_item.heal)], 3.0)
			var away := _courier.global_position + (_courier.global_position - target).normalized() * 80.0
			get_tree().create_timer(3.0).timeout.connect(func():
				if is_instance_valid(_courier):
					_courier.face = null
					_courier.walk_to = away)


# --- Bank ----------------------------------------------------------------------
func _bank() -> void:
	_title.text = "Brassic Bank"
	_lbl("Account:  £%.2f" % Game.bank, 28, Color(0.75, 0.6, 1.0))
	_lbl("Cash in pocket:  £%d" % Game.cash, 22)
	_lbl("Cash in your pocket is lost if you're wasted. The bank's safe.", 15, Color(0.6, 0.6, 0.6))
	_btn("Pay in all my cash", func():
		Bank.deposit(Game.cash)
		_cash_sound()
		show_app("bank"), Color(0.45, 0.25, 0.7))
	_btn("Take out £50", func():
		if not Bank.withdraw(50):
			Events.notify.emit("Insufficient funds. Story o' yer life.", 2.5)
		_cash_sound()
		show_app("bank"))
	_btn("Take out £200", func():
		if not Bank.withdraw(200):
			Events.notify.emit("Insufficient funds. Story o' yer life.", 2.5)
		_cash_sound()
		show_app("bank"))
	_btn("Send Maw £20", func():
		if Bank.pay(20.0, "Sent to Maw"):
			_cash_sound()
			if Game.behaviour:
				Game.behaviour.add(3.0, "Looked efter yer maw")
			get_tree().create_timer(4.0).timeout.connect(func(): text("Maw", "Ye didnae need tae do that son. Ah'm keepin' it but. x"))
		show_app("bank"))
	_lbl("Recent:", 16, Color(0.6, 0.6, 0.6))
	for tx in Game.bank_log.slice(0, 12):
		var amt: float = tx.amount
		_lbl("%s   %s   %s£%.2f" % [tx.t, tx.text, "+" if amt > 0 else "-", absf(amt)], 16, Color(0.6, 1.0, 0.6) if amt > 0 else Color(1.0, 0.7, 0.7))


func _cash_sound() -> void:
	if Game.audio:
		Game.audio.play("cash", -8.0)


# --- GlesgaLive (social feed) ----------------------------------------------------
func post(user: String, msg: String) -> void:
	feed.push_front({"user": user, "text": msg, "likes": _rng.randi_range(2, 4000)})
	if feed.size() > 40:
		feed.resize(40)


func _on_crime(kind: String, _pos: Vector3, offender: Node, _victim: Node) -> void:
	if offender != Game.player or _post_cd > 0.0:
		return
	_post_cd = 25.0
	var where: String = Game.city.district_at(Game.player.global_position) if Game.city else "Glasgow"
	var lines := {
		"assault": ["Some bampot just leathered a boy in %s. Bearded. Built like a wardrobe." % where, "Square go in %s. Ma money's on the beardy yin." % where],
		"car_theft": ["Somebody's just nicked a motor in %s. In broad daylight. Brass neck." % where],
		"carjack": ["Boy just got dragged oot his car in %s. Mad scenes." % where],
		"murder": ["Polis everywhere in %s. Stay in, folks." % where],
	}
	var opts: Array = lines.get(kind, ["Mad scenes in %s the now." % where])
	post(["@WeegieWatcher", "@BankieBanter", "@GlesgaGossip", "@NosyNeebor"][_rng.randi() % 4], opts[_rng.randi() % opts.size()])


func _on_wanted(level: int) -> void:
	if level >= 3:
		post("@PolisWatchGlasgow", "Helicopter's up again. Somebody's in BIG bother.")


func _feed() -> void:
	_title.text = "GlesgaLive"
	for p in feed:
		_lbl(p.user, 16, Color(0.95, 0.45, 0.65))
		_lbl(p.text, 20)
		_lbl("%d likes" % int(p.likes), 14, Color(0.55, 0.55, 0.55))
		var sep := HSeparator.new()
		_body.add_child(sep)


# --- GlesgaGo (search) -------------------------------------------------------------
func _search() -> void:
	_title.text = "GlesgaGo"
	var le := LineEdit.new()
	le.placeholder_text = "Search Glasgow..."
	le.custom_minimum_size = Vector2(0, 56)
	_body.add_child(le)
	var go := _btn("Search", func(): _results(le.text), Color(0.8, 0.8, 0.8))
	le.text_submitted.connect(func(t): _results(t))
	_lbl("Try: fixtures, taxi, gps, reverse, bank, cone, chips", 15, Color(0.6, 0.6, 0.6))
	go.name = "Go"


func _results(q: String) -> void:
	q = q.strip_edges().to_lower()
	# Remove old results.
	for c in _body.get_children():
		if c.has_meta("result"):
			c.queue_free()
	var found := 0
	if q.contains("fixture") or q.contains("clovers") or q.contains("football") or q.contains("match"):
		var f := Football.next_fixture(Game.day)
		var l := _lbl("Next Clovers game: " + Football.describe(f), 20, Color(0.5, 1.0, 0.5))
		l.set_meta("result", true)
		found += 1
	for e in SEARCH:
		var hit := false
		for w in q.split(" ", false):
			if w.length() >= 3 and str(e[0]).contains(w):
				hit = true
		if hit:
			var t := _lbl(e[1], 22, Color(0.6, 0.8, 1.0))
			t.set_meta("result", true)
			var b := _lbl(e[2], 18)
			b.set_meta("result", true)
			found += 1
	if found == 0:
		_lbl("Nae results. Did ye mean: chips?", 18, Color(0.7, 0.7, 0.7)).set_meta("result", true)


# --- Camera ----------------------------------------------------------------------
func _camera() -> void:
	_title.text = "Camera"
	_lbl("Snap a landmark for a wee bonus. %d of %d landmarks snapped." % [snapped.size(), Game.city.index.landmarks.size()], 16, Color(0.7, 0.7, 0.7))
	_btn("Take photo", _take_photo, Color(0.5, 0.5, 0.55))
	for i in range(photos.size() - 1, maxi(-1, photos.size() - 5), -1):
		var img := Image.load_from_file(photos[i])
		if img:
			img.resize(400, int(400.0 * img.get_height() / img.get_width()))
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(img)
			tr.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
			tr.custom_minimum_size = Vector2(0, 220)
			_body.add_child(tr)


func _take_photo() -> void:
	close_phone()
	Game.hud.set_hud_visible(false)
	if Game.touch:
		Game.touch.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://photos")
	var path := "user://photos/photo_%d.png" % Time.get_unix_time_from_system()
	img.save_png(path)
	photos.append(path)
	Game.hud.set_hud_visible(true)
	if Game.touch:
		Game.touch.visible = true
	if Game.audio:
		Game.audio.play("click", 0.0, 0.5)
	Game.hud.fade(0.15, Color.WHITE)
	# Landmark bonus.
	var cam: Camera3D = get_viewport().get_camera_3d()
	var got := ""
	for key in Game.city.index.landmarks.keys():
		if snapped.has(key) or key == "airport_drop_off":
			continue
		var lp: Vector3 = Game.city.landmark(key) + Vector3(0, 12, 0)
		if cam and cam.is_position_in_frustum(lp) and cam.global_position.distance_to(lp) < 260.0:
			snapped[key] = true
			got = key
			break
	if got != "":
		Bank.receive(25.0, "Photo sold: " + got.replace("_", " ").capitalize())
		Events.notify.emit("Snapped %s! GlesgaLive paid £25 for it." % got.replace("_", " ").capitalize(), 3.5)
		post("@MickReid", "Look at this beauty. %s, ya dancer." % got.replace("_", " ").capitalize())
	else:
		Events.notify.emit("Photo saved.", 2.0)


# --- Snake ------------------------------------------------------------------------
func _snake() -> void:
	_title.text = "Snake"
	var game := SnakeGame.new()
	game.custom_minimum_size = Vector2(0, 380)
	game.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game.best = snake_best
	game.finished.connect(func(score: int):
		snake_best = maxi(snake_best, score)
		if score >= 5:
			var prize := int(score / 5) * 2
			Bank.receive(prize, "Snake prize")
			Events.notify.emit("Snake: %d points. Won £%d." % [score, prize], 3.0))
	_body.add_child(game)
	var pad := GridContainer.new()
	pad.columns = 3
	pad.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_body.add_child(pad)
	for cell in ["", "UP", "", "LEFT", "GO", "RIGHT", "", "DOWN", ""]:
		if cell == "":
			pad.add_child(Control.new())
			continue
		var b := Button.new()
		b.text = cell
		b.custom_minimum_size = Vector2(90, 58)
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(func(): game.press(cell))
		pad.add_child(b)


# --- Settings ---------------------------------------------------------------------
func _settings() -> void:
	_title.text = "Settings"
	_btn("Game menu and settings", func():
		close_phone()
		Game.hud.toggle_pause_menu(), Color(0.3, 0.32, 0.36))
	var s: Dictionary = Game.settings
	_btn("Streamer mode: %s" % ("On" if s.get("streamer_mode", false) else "Off"), func():
		s.streamer_mode = not s.get("streamer_mode", false)
		Game.save_settings()
		show_app("settings"))
	_lbl("Streamer mode changes the reputation labels to Sound / Roaster.", 15, Color(0.6, 0.6, 0.6))
