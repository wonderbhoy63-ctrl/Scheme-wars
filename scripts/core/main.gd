extends Node3D
## Entry point: shows the loading screen, builds Glasgow, then the player,
## camera, vehicles and on-screen controls, and starts the opening scene.

var city: CityStreamer
var spawner: VehicleSpawner
## Mick's flat in Dalmuir (the safehouse).
var home_pos := Vector3.ZERO


func _ready() -> void:
	Game.main = self
	# After a failed start, say where it died on a plain screen before
	# loading anything heavy, so it can be reported even if it dies again.
	if Game.boot_report != "" or Game.play_crash != "":
		await _boot_screen()
	Game.wanted = WantedSystem.new()
	add_child(Game.wanted)
	add_child(BehaviourScale.new())
	add_child(GPS.new())
	add_child(TaxiService.new())
	var audio := AudioManager.new()
	audio.name = "Audio"
	add_child(audio)
	var radio := Radio.new()
	radio.name = "Radio"
	add_child(radio)
	var voice := VoiceManager.new()
	voice.name = "Voice"
	add_child(voice)
	var hud := HUD.new()
	add_child(hud)
	Game.crumb("showing the loading screen")
	# Let the loading screen draw before the heavy work starts.
	await get_tree().process_frame
	await get_tree().process_frame

	var weather := Weather.new()
	weather.name = "Weather"
	add_child(weather)
	Game.weather = weather
	weather.set_state("overcast", true)

	var day_night := DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	Game.day_night = day_night

	Game.crumb("building the city")
	city = CityStreamer.new()
	city.name = "City"
	add_child(city)
	city.build()
	Game.city = city

	# Start on the quay at Clydebank, next to the Titan crane.
	var titan: Vector3 = city.landmark("titan_crane")
	# A wide-open bit of quay, so the cutscene cameras have room.
	var spawn_pos: Vector3 = city.find_open_spot(titan + Vector3(-10, 0, -30), 6.0, 120.0)

	Game.crumb("loading the streets round the Titan")
	spawner = VehicleSpawner.new()
	spawner.name = "Vehicles"
	spawner.city = city
	add_child(spawner)

	var player := Player.new()
	player.name = "Mick"
	add_child(player)
	player.global_position = spawn_pos + Vector3(0, 0.3, 0)
	var to_crane := (titan - spawn_pos).normalized()
	var face_yaw := atan2(-to_crane.x, -to_crane.z)
	player.model.rotation.y = face_yaw

	# Mick's own car, a tired old hatchback, parked up beside him.
	Game.crumb("parking Mick's car")
	var car_pos: Vector3 = city.find_open_spot(spawn_pos + Vector3(5, 0, 3), 2.6, 60.0)
	var car := spawner.spawn("hatchback", car_pos + Vector3(0, 0.3, 0), face_yaw + PI * 0.5, Color(0.42, 0.5, 0.36))
	car.is_player_owned = true

	Game.crumb("adding the camera")
	var rig := CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	rig.global_position = player.global_position + Vector3(0, 1.6, 0)
	rig.snap_behind(face_yaw)

	Game.crumb("adding the controls and phone")
	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 4
	add_child(touch_layer)
	touch_layer.add_child(TouchControls.new())
	var phone_layer := CanvasLayer.new()
	phone_layer.layer = 6
	add_child(phone_layer)
	phone_layer.add_child(Phone.new())
	Game.crumb("loading Dalmuir")
	home_pos = city.find_open_spot(city.landmark("dalmuir"), 1.0, 80.0)
	hud.minimap.blips.append({"pos": home_pos, "color": Color(0.95, 0.8, 0.2), "label": "H"})
	_build_home_door(home_pos)
	Game.crumb("loading traffic and people")
	RoadNet.load_net()
	var lite := int(Game.settings.safe_level) >= 3
	if not lite:
		Game.crumb("starting the traffic")
		var traffic := TrafficManager.new()
		traffic.name = "Traffic"
		add_child(traffic)
	Game.crumb("adding gulls and pigeons")
	add_child(Gulls.new())
	add_child(Pigeons.new())
	if not lite:
		Game.crumb("adding buskers and sellers")
		add_child(StreetLife.new())
		Game.crumb("adding people on the streets")
		var peds := PedManager.new()
		peds.name = "Peds"
		add_child(peds)
	Game.crumb("adding the polis")
	var polis := PoliceManager.new()
	polis.name = "Polis"
	add_child(polis)
	_place_pickups()

	Game.crumb("drawing the first picture")
	await get_tree().process_frame
	_boot_watch()
	# A saved game carries on from Mick's close in Dalmuir.
	if SaveGame.has_save():
		SaveGame.load_game()
		if Game.flags.get("chapter1_done", false):
			Game.player.global_position = home_pos + Vector3(0, 0.3, 0)
			city.load_around(home_pos)
			await get_tree().process_frame
			hud.hide_loading()
			Events.district_changed.emit("Dalmuir")
			hud.notify("Welcome back, Mick.\nDeepest Darkest Dalmuir", 4.0)
			Events.objective_changed.emit("Free roam. Green M on the map: next story mission. Blue S: specials. HOME at yer close saves.")
			offer_haste_ye_back()
			return
	hud.hide_loading()
	_opening_scene(hud)


## A wee sign and a lit door at Mick's close in Deepest Darkest Dalmuir so you can find it.
func _build_home_door(p: Vector3) -> void:
	var lbl := Label3D.new()
	lbl.text = "DEEPEST DARKEST DALMUIR\n(Mick's close)"
	lbl.font_size = 48
	lbl.pixel_size = 0.006
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = Color(1.0, 0.85, 0.4)
	lbl.outline_size = 10
	lbl.position = p + Vector3(0, 3.2, 0)
	lbl.visibility_range_end = 60.0
	add_child(lbl)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.45)
	l.light_energy = 1.5
	l.omni_range = 6.0
	l.position = p + Vector3(0, 2.6, 0)
	add_child(l)


## Weapons, Girder and armour lying about the city. Each comes back a
## few minutes after it's lifted.
const PICKUP_SPOTS := [
	["titan_crane", "bottle", 3, Vector3(14, 0, 10)],
	["dalmuir", "bat", 1, Vector3(-12, 0, 8)],
	["dalmuir", "health", 1, Vector3(10, 0, -14)],
	["clydebank_station", "knife", 1, Vector3(8, 0, 12)],
	["barrowland", "knife", 1, Vector3(-10, 0, 6)],
	["peoples_palace", "pistol", 36, Vector3(20, 0, 15)],
	["riverside_museum", "pistol", 24, Vector3(-18, 0, 12)],
	["byres_road", "bat", 1, Vector3(6, 0, 20)],
	["central_station", "armour", 1, Vector3(15, 0, -10)],
	["queen_street", "health", 1, Vector3(-12, 0, 10)],
	["hydro", "shotgun", 18, Vector3(-25, 0, 20)],
	["cathedral", "health", 1, Vector3(15, 0, 12)],
	["armadillo", "smg", 90, Vector3(30, 0, -20)],
	["kelvingrove", "armour", 1, Vector3(-20, 0, -15)],
	["glasgow_airport", "health", 1, Vector3(25, 0, 25)],
]
var _pickups: Array = []   # [Pickup or null, respawn_at_msec]


func _place_pickups() -> void:
	for i in PICKUP_SPOTS.size():
		_pickups.append([null, 0])
	var t := Timer.new()
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(_refresh_pickups)
	add_child(t)
	_refresh_pickups()


func _refresh_pickups() -> void:
	var now := Time.get_ticks_msec()
	for i in PICKUP_SPOTS.size():
		var spot: Array = PICKUP_SPOTS[i]
		var rec: Array = _pickups[i]
		if rec[0] != null and is_instance_valid(rec[0]):
			continue
		if rec[0] != null:
			# Just collected: come back in 4 minutes.
			rec[0] = null
			rec[1] = now + 240000
		if now < int(rec[1]):
			continue
		var at: Vector3 = city.find_open_spot(city.landmark(spot[0]) + spot[3], 0.6, 40.0)
		var pk := Pickup.spawn(self, at, spot[1], spot[2])
		pk.global_position = at
		rec[0] = pk


## Prologue "Whit's Fur Ye'll No' Go By Ye" (storyboard in docs/STORY.md).
func _opening_scene(hud: HUD) -> void:
	await get_tree().create_timer(0.8).timeout
	var titan: Vector3 = city.landmark("titan_crane")
	var mick: Vector3 = Game.player.global_position
	var d := Vector3(titan.x - mick.x, 0, titan.z - mick.z).normalized()
	var side := d.cross(Vector3.UP)
	var up := Vector3.UP
	var shots := [
		{"from": mick - d * 34 + side * 22 + up * 3, "to": mick - d * 18 + side * 12 + up * 4,
		 "look": titan + up * 34, "dur": 5.0, "caption": "CLYDEBANK"},
		{"from": titan + up * 52 - d * 4, "to": titan + up * 40 - d * 22, "look": mick + up * 1.5, "dur": 5.0,
		 "lines": [["MICK", "The Titan. My granda built ships under that. Now it's a tourist thing wi' a gift shop."]]},
		{"from": mick - d * 1.3 + side * 0.55 + up * 1.85, "to": mick - d * 1.1 + side * 0.5 + up * 1.8,
		 "look": mick + d * 3 + up * 1.2, "dur": 4.0, "fov": 50.0,
		 "lines": [["TEXT – STEVIE", "CLOVERS 3 – 0 SEVCO. GET IT RIGHT UP THEM"], ["MICK", "Three-nil. *Three-nil.* Ya dancer."]]},
		{"from": mick + d * 1.7 + side * 0.3 + up * 1.7, "to": mick + d * 1.5 + side * 0.2 + up * 1.7,
		 "look": mick + up * 1.62, "dur": 4.5, "fov": 45.0,
		 "lines": [["TEXT – TAM MORAN", "Tomorrow. Nine sharp. Bring yer da's manners."], ["MICK", "...Aw, for fuck's sake."]]},
		{"from": mick - d * 9 + side * -2 + up * 2.6, "to": mick - d * 6 + up * 2.1, "look": titan + up * 26, "dur": 4.0,
		 "lines": [["MICK", "Eleven minutes. That's how long the good days last roond here."]]},
	]
	await Cutscene.play(self, shots)
	Events.district_changed.emit("Clydebank")
	_clyde_built(hud)


## Chapter 1 "Clyde Built", opening beat: the TV licence man (punch tutorial).
## The van chase follows in the missions update.
func _clyde_built(hud: HUD) -> void:
	hud.notify("CHAPTER 1\nCLYDE BUILT")
	var mick: Vector3 = Game.player.global_position
	var fwd: Vector3 = -Game.player.model.global_basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var man := NPC.new()
	man.setup(Color(0.95, 0.85, 0.05), Color(0.12, 0.12, 0.14), "TV LICENCE MAN")
	add_child(man)
	var start: Vector3 = city.find_open_spot(mick + fwd * 9.0, 0.8, 20.0)
	man.global_position = start
	man.walk_to = mick + (start - mick).normalized() * 1.4
	man.face = Game.player
	man.one_punch = true
	await get_tree().create_timer(2.0).timeout
	hud.say("TV LICENCE MAN", "Afternoon, sir. TV Licensing. Ye're due three hunner. Cash.", 4.0)
	await get_tree().create_timer(4.2).timeout
	hud.say("MICK", "I've no' got a telly, pal.", 2.5)
	await get_tree().create_timer(2.7).timeout
	hud.say("TV LICENCE MAN", "Then ye'll need a licence for no' havin' one. Three hunner or I'm takin' yer microwave.", 5.0)
	var pad: bool = Game.using_gamepad
	Events.objective_changed.emit("Punch the TV licence man (%s)" % ("RB" if pad else "the PUNCH button"))
	await _until_knocked(man)
	Game.audio.play("thud")
	await get_tree().create_timer(1.2).timeout
	hud.say("MICK", "Tell yer boss I've paid. In full.", 3.0)
	await get_tree().create_timer(3.2).timeout
	hud.say("TV LICENCE MAN", "Ye've no' heard the last o' this! I've got a CLIPBOARD!", 3.5)
	if is_instance_valid(man):
		man.get_up_and_flee(Game.player.global_position)
	Game.add_cash(50)
	hud.notify("+£50\nHe dropped his float")
	await get_tree().create_timer(3.8).timeout
	hud.say("MICK", "Right. The motor's there. Let's see whit the city's got.", 4.0)
	Game.flags["chapter1_done"] = true
	SaveGame.save()
	Events.objective_changed.emit("Free roam. Green M on the map: next story mission (Byres Road). Blue S: specials.")
	offer_haste_ye_back()


var board: MissionBoard = null

## Old entry point (Haste Ye Back calls it on fail): show the mission markers.
func offer_haste_ye_back() -> void:
	if board == null:
		board = MissionBoard.new()
		board.name = "MissionBoard"
		add_child(board)
	board.running = null
	board.refresh()


## Waits until someone is punched over. If they vanish first (wandered off and
## got tidied away), carry on anyway so the story can't get stuck.
func _until_knocked(who: Node) -> void:
	var done := [false]
	who.knocked_down.connect(func(): done[0] = true)
	while not done[0] and is_instance_valid(who):
		await get_tree().create_timer(0.2).timeout


## Start-up recorder: once the game has run for a while, mark the start as good.
## If last start failed, say where on screen so it can be reported.
func _boot_watch() -> void:
	Game.crumb("running the game")
	await get_tree().create_timer(20.0).timeout
	Game.crumb("running")
	Game.playing = true


func _boot_screen() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.25, 0.03, 0.04)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = 24
	box.offset_bottom = -24
	box.add_theme_constant_override("separation", 10)
	layer.add_child(box)
	var lvl := int(Game.settings.safe_level)
	var modes := ["off", "on: Low graphics, no far crowds or stand-in cars", "on: plus plain box cars", "on: plus no traffic or people on the streets"]
	var head := Label.new()
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_theme_font_size_override("font_size", 26)
	var where := Game.boot_report if Game.boot_report != "" else Game.play_crash
	head.text = "SCHEME WARS - FAULT REPORT  (screenshot this and send it to Claude)\n%s: %s\nSafe mode %s" % [
		"CRASHED WHILE STARTING" if Game.boot_report != "" else "CRASHED WHILE PLAYING", where, modes[clampi(lvl, 0, 3)]]
	box.add_child(head)
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 17)
	body.add_theme_color_override("font_color", Color(1, 0.92, 0.8))
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.clip_text = true
	var lines: Array = Array(Game.crash_trail.split("\n"))
	var info: String = lines[0] if lines.size() > 1 else Game.device_info() + "  (step list starts from v0.21)"
	var steps: Array = lines.slice(1)
	body.text = "Phone: %s\nLast things it did before it died (newest at the bottom):\n%s" % [info, "\n".join(steps.slice(maxi(0, steps.size() - 15)))]
	if Game.boot_log != "":
		body.text += "\nLog: " + Game.boot_log
	box.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 30)
	box.add_child(row)
	var go := Button.new()
	go.text = "  GOT MY SCREENSHOT - CARRY ON  "
	go.add_theme_font_size_override("font_size", 30)
	row.add_child(go)
	var normal := Button.new()
	normal.text = "  TRY NORMAL START  "
	normal.add_theme_font_size_override("font_size", 30)
	normal.visible = lvl > 0
	row.add_child(normal)
	var done := [false]
	go.pressed.connect(func() -> void: done[0] = true)
	normal.pressed.connect(func() -> void:
		Game.leave_safe_mode()
		Game.save_settings()
		done[0] = true)
	Game.crumb("fault report screen")
	while not done[0]:
		await get_tree().process_frame
	layer.queue_free()
	Game.boot_report = ""
	Game.play_crash = ""
