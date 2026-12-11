class_name MissionBoard
extends Node
## Puts start markers in the world for the next story mission (green, "M")
## and any special missions that are open (blue, "S"). Walk into one to start.
## Also builds the red phone box on Buchanan Street (the Buchanan Time Box).

var _markers: Array = []   # [MissionMarker, blip, Label3D]
var running: Node = null
var _phone_box: Node3D = null


func _ready() -> void:
	Events.mission_passed.connect(func(_id: String) -> void: _later())
	Events.mission_failed.connect(func(_id: String) -> void: _later())


func _later() -> void:
	await get_tree().create_timer(5.0).timeout
	running = null
	refresh()


func refresh() -> void:
	_clear()
	_build_phone_box()
	if running != null and is_instance_valid(running):
		return
	var main_done := false
	for id in StoryData.ORDER:
		if StoryData.unlocked(id):
			_offer(id, true)
			main_done = true
			break
	for id in StoryData.SPECIALS:
		if StoryData.unlocked(id):
			_offer(id, false)
	if not main_done and Game.flags.get("game_complete", false):
		Events.objective_changed.emit("")


func _clear() -> void:
	for m in _markers:
		if is_instance_valid(m[0]):
			(m[0] as Node).queue_free()
		if Game.hud.minimap.blips.has(m[1]):
			Game.hud.minimap.blips.erase(m[1])
		if is_instance_valid(m[2]):
			(m[2] as Node).queue_free()
	_markers.clear()


func _offer(id: String, is_main: bool) -> void:
	var def: Dictionary = StoryData.MISSIONS[id]
	var p: Vector3 = StoryMission.place(def.start)
	var col := Color(0.2, 0.9, 0.4) if is_main else Color(0.3, 0.6, 1.0)
	var mk := MissionMarker.make(Game.main, p, str(def.title), col)
	var blip := {"pos": p, "color": col, "label": "M" if is_main else "S"}
	Game.hud.minimap.blips.append(blip)
	var lbl := Label3D.new()
	lbl.text = str(def.title) + "\n" + str(def.get("blurb", ""))
	lbl.font_size = 40
	lbl.pixel_size = 0.006
	lbl.outline_size = 10
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.modulate = col.lightened(0.3)
	lbl.width = 900
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.visibility_range_end = 70.0
	Game.main.add_child(lbl)
	lbl.global_position = p + Vector3(0, 4.2, 0)
	_markers.append([mk, blip, lbl])
	mk.entered.connect(_start.bind(id), CONNECT_ONE_SHOT)


func _start(id: String) -> void:
	if running != null and is_instance_valid(running):
		return
	if Game.player.vehicle and id != "haste_ye_back":
		# Most missions start on foot; that's fine, they'll say if not.
		pass
	_clear()
	if id == "haste_ye_back":
		running = HasteYeBack.start(Game.main)
		running.tree_exited.connect(func() -> void:
			running = null
			await get_tree().create_timer(5.0).timeout
			refresh())
		return
	running = StoryMission.start(Game.main, id)


## Where the next story mission starts (for the phone's GPS).
func next_mission() -> Array:
	for id in StoryData.ORDER:
		if StoryData.unlocked(id):
			return [id, StoryData.MISSIONS[id].title, StoryMission.place(StoryData.MISSIONS[id].start)]
	return []


func _build_phone_box() -> void:
	if _phone_box != null:
		return
	var p: Vector3 = StoryMission.place("geo:-4.2541:55.8613")
	_phone_box = Node3D.new()
	_phone_box.name = "BuchananTimeBox"
	Game.main.add_child(_phone_box)
	_phone_box.global_position = p + Vector3(2.2, 0, 2.2)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.75, 0.05, 0.05)
	red.roughness = 0.35
	red.metallic = 0.1
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.85, 0.7)
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.9, 0.6)
	glass.emission_energy_multiplier = 0.6
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 2.4, 0.95)
	body.mesh = bm
	body.position.y = 1.2
	body.material_override = red
	_phone_box.add_child(body)
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.0
	rm.bottom_radius = 0.7
	rm.height = 0.25
	rm.radial_segments = 4
	roof.mesh = rm
	roof.rotation.y = PI * 0.25
	roof.position.y = 2.52
	roof.material_override = red
	_phone_box.add_child(roof)
	for k in 4:
		var pane := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.62, 1.5, 0.02)
		pane.mesh = pm
		pane.material_override = glass
		var a := k * PI * 0.5
		pane.position = Vector3(sin(a) * 0.48, 1.15, cos(a) * 0.48)
		pane.rotation.y = a
		_phone_box.add_child(pane)
		var sign := Label3D.new()
		sign.text = "TELEPHONE"
		sign.font_size = 24
		sign.pixel_size = 0.004
		sign.modulate = Color(0.1, 0.1, 0.1)
		sign.position = Vector3(sin(a) * 0.485, 2.2, cos(a) * 0.485)
		sign.rotation.y = a
		_phone_box.add_child(sign)
	var col := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.95, 2.4, 0.95)
	cs.shape = bs
	cs.position.y = 1.2
	col.add_child(cs)
	_phone_box.add_child(col)
