class_name Cutscene
extends CanvasLayer
## In-engine cutscenes: letterbox bars, a moving camera, captions and subtitles.
## A cutscene is a list of shots (see docs/STORY.md for the storyboards):
##   {
##     "from": Vector3, "to": Vector3,          camera start and end positions
##     "look": Vector3, "look_to": Vector3,     what it looks at (start, end; end optional)
##     "dur": 4.0,                              seconds
##     "fov": 60.0,                             optional
##     "caption": "CLYDEBANK",                  optional big title
##     "lines": [["MICK", "Aye."], ...],        subtitles, spread across the shot
##     "call": Callable                         optional, run when the shot starts
##   }
## Usage: await Cutscene.play(self, shots)   - the player can skip with the button,
## a tap on SKIP, or Start/B on a controller.

signal finished

var _shots: Array = []
var _cam: Camera3D
var _prev_cam: Camera3D
var _top: ColorRect
var _bottom: ColorRect
var _caption: Label
var _speaker: Label
var _line: Label
var _skip: Button
var _skipped := false
var _bar_h := 0.0


static func play(host: Node, shots: Array) -> void:
	var cs := Cutscene.new()
	cs._shots = shots
	host.get_tree().root.add_child(cs)
	await cs.finished


func _ready() -> void:
	layer = 6
	process_mode = Node.PROCESS_MODE_ALWAYS
	Game.in_cutscene = true
	if Game.touch:
		Game.touch.set_enabled(false)
	if Game.hud:
		Game.hud.set_hud_visible(false)
	var vp := get_viewport().get_visible_rect().size
	_bar_h = vp.y * 0.15
	_top = _bar(Vector2(0, -_bar_h), vp.x)
	_bottom = _bar(Vector2(0, vp.y), vp.x)
	var tw := create_tween().set_parallel()
	tw.tween_property(_top, "position:y", 0.0, 0.6)
	tw.tween_property(_bottom, "position:y", vp.y - _bar_h, 0.6)

	_caption = Label.new()
	_caption.add_theme_font_size_override("font_size", 54)
	_caption.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	_caption.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_caption.add_theme_constant_override("outline_size", 10)
	_caption.position = Vector2(60, _bar_h + 30)
	_caption.modulate.a = 0.0
	add_child(_caption)

	_speaker = Label.new()
	_speaker.add_theme_font_size_override("font_size", 24)
	_speaker.add_theme_color_override("font_color", Color(0.95, 0.8, 0.45))
	_speaker.position = Vector2(vp.x * 0.1, vp.y - _bar_h + 4)
	_speaker.size = Vector2(vp.x * 0.8, 30)
	_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_speaker)
	_line = Label.new()
	_line.add_theme_font_size_override("font_size", 26)
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.position = Vector2(vp.x * 0.08, vp.y - _bar_h + 32)
	_line.size = Vector2(vp.x * 0.84, _bar_h - 32)
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_line)

	_skip = Button.new()
	_skip.text = "SKIP  ▶▶"
	_skip.add_theme_font_size_override("font_size", 22)
	_skip.position = Vector2(vp.x - 170, 14)
	_skip.size = Vector2(150, 52)
	_skip.pressed.connect(skip)
	add_child(_skip)

	_prev_cam = get_viewport().get_camera_3d()
	_cam = Camera3D.new()
	_cam.far = 1500.0
	get_tree().current_scene.add_child(_cam)
	_cam.make_current()
	_run()


func _bar(pos: Vector2, w: float) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color.BLACK
	r.position = pos
	r.size = Vector2(w, _bar_h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	return r


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_START, JOY_BUTTON_B]:
		skip()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		skip()


func skip() -> void:
	_skipped = true
	if Game.voice:
		Game.voice.stop()


func _run() -> void:
	for s in _shots:
		if _skipped:
			break
		var shot: Dictionary = s
		await _play_shot(shot)
	_end()


func _play_shot(shot: Dictionary) -> void:
	var dur: float = shot.get("dur", 4.0)
	var from: Vector3 = shot.get("from", Vector3.ZERO)
	var to: Vector3 = shot.get("to", from)
	var look: Vector3 = shot.get("look", Vector3.ZERO)
	var look_to: Vector3 = shot.get("look_to", look)
	_cam.fov = shot.get("fov", 60.0)
	if shot.has("call"):
		(shot.call as Callable).call()
	if shot.has("caption"):
		_caption.text = shot.caption
		var ct := create_tween()
		ct.tween_property(_caption, "modulate:a", 1.0, 0.6)
		ct.tween_interval(maxf(0.5, dur - 1.6))
		ct.tween_property(_caption, "modulate:a", 0.0, 0.8)
	var lines: Array = shot.get("lines", [])
	var t := 0.0
	var per_line := dur / maxf(1.0, lines.size())
	var shown := -1
	while t < dur and not _skipped:
		var k := clampf(t / dur, 0.0, 1.0)
		var e := k * k * (3.0 - 2.0 * k)    # ease in-out
		var p := from.lerp(to, e)
		_cam.global_position = p
		var target := look.lerp(look_to, e)
		if p.distance_to(target) > 0.01:
			_cam.look_at(target, Vector3.UP)
		var idx := mini(int(t / per_line), lines.size() - 1)
		if idx != shown and idx >= 0 and not lines.is_empty():
			shown = idx
			var ln: Array = lines[idx]
			_speaker.text = str(ln[0])
			_line.text = Game.clean_text(str(ln[1]))
			if Game.voice:
				Game.voice.say(str(ln[0]), str(ln[1]))
		await get_tree().process_frame
		t += get_process_delta_time()
	_speaker.text = ""
	_line.text = ""


func _end() -> void:
	var vp := get_viewport().get_visible_rect().size
	var tw := create_tween().set_parallel()
	tw.tween_property(_top, "position:y", -_bar_h, 0.4)
	tw.tween_property(_bottom, "position:y", vp.y, 0.4)
	_caption.visible = false
	_skip.visible = false
	await tw.finished
	if is_instance_valid(_prev_cam):
		_prev_cam.make_current()
	_cam.queue_free()
	Game.in_cutscene = false
	if Game.hud:
		Game.hud.set_hud_visible(true)
	if Game.touch:
		Game.touch.set_enabled(true)
	finished.emit()
	queue_free()
