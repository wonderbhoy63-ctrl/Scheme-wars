class_name PintGame
extends Control
## The Cathouse stairs: carry a tray of pints down without spilling.
## The tray tips on its own (and more on every step); tilt the phone or push
## the stick/left-right to keep it level. Spill too much and it's a fail.

signal finished(ok: bool)

var pints := 4
var duration := 22.0
var _t := 0.0
var _tilt := 0.0
var _vel := 0.0
var _spill := 0.0
var _step_t := 0.0
var _touch_x := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	Game.in_cutscene = true


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenDrag or e is InputEventMouseMotion:
		_touch_x = clampf((e.position.x / maxf(size.x, 1.0)) * 2.0 - 1.0, -1.0, 1.0)
	elif e is InputEventScreenTouch and e.pressed:
		_touch_x = clampf((e.position.x / maxf(size.x, 1.0)) * 2.0 - 1.0, -1.0, 1.0)
	elif e is InputEventScreenTouch and not e.pressed:
		_touch_x = 0.0


func _process(dt: float) -> void:
	_t += dt
	_step_t -= dt
	if _step_t <= 0.0:
		_step_t = _rng.randf_range(0.45, 0.8)
		_vel += _rng.randf_range(-1.0, 1.0) * (0.7 + _t / duration)
		if Game.audio:
			Game.audio.play("step", -6.0)
	var push := Input.get_axis("move_left", "move_right") + _touch_x
	if OS.has_feature("mobile") and Game.settings.get("steer_mode", "") == "tilt":
		push += clampf(Input.get_accelerometer().x / 4.0, -1.0, 1.0)
	_vel += (_tilt * 1.6 - push * 2.6) * dt
	_vel *= 1.0 - dt * 0.8
	_tilt = clampf(_tilt + _vel * dt, -1.0, 1.0)
	if absf(_tilt) > 0.45:
		_spill += (absf(_tilt) - 0.45) * dt * 60.0
	queue_redraw()
	if _spill >= 100.0:
		_end(false)
	elif _t >= duration:
		_end(true)


func _end(ok: bool) -> void:
	set_process(false)
	Game.in_cutscene = false
	finished.emit(ok)
	queue_free()


func _draw() -> void:
	var s := size
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.02, 0.01, 0.03, 0.75))
	var font := ThemeDB.fallback_font
	var title := "DOON THE CATHOUSE STAIRS"
	draw_string(font, Vector2(s.x * 0.5 - 220, 70), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color(0.95, 0.6, 0.9))
	var hint := "Keep the tray level: tilt, stick, or hold left/right of the screen"
	draw_string(font, Vector2(s.x * 0.5 - 330, 110), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0.85, 0.85, 0.85))
	var c := Vector2(s.x * 0.5, s.y * 0.55)
	var ang := _tilt * 0.6
	var dir := Vector2(cos(ang), sin(ang))
	var up := Vector2(dir.y, -dir.x)
	var w := 300.0
	draw_line(c - dir * w * 0.5, c + dir * w * 0.5, Color(0.6, 0.6, 0.65), 10.0)
	for i in pints:
		var px := -w * 0.36 + i * (w * 0.72 / maxf(1.0, pints - 1))
		var base := c + dir * px + up * 6.0
		var h := 70.0
		var glass := PackedVector2Array([base - dir * 18, base + dir * 18, base + dir * 22 + up * h, base - dir * 22 + up * h])
		draw_colored_polygon(glass, Color(0.85, 0.9, 0.95, 0.35))
		var fill := clampf(1.0 - _spill / 110.0, 0.05, 1.0)
		var liq_top := h * 0.82 * fill
		var slosh := -_tilt * 14.0
		var liquid := PackedVector2Array([base - dir * 17, base + dir * 17, base + dir * 20 + up * (liq_top - slosh), base - dir * 20 + up * (liq_top + slosh)])
		draw_colored_polygon(liquid, Color(0.55, 0.32, 0.08))
		draw_line(base - dir * 20 + up * (liq_top + slosh), base + dir * 20 + up * (liq_top - slosh), Color(0.95, 0.92, 0.85), 6.0)
	# Spill meter and time.
	draw_rect(Rect2(s.x * 0.5 - 200, s.y - 90, 400, 22), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(s.x * 0.5 - 198, s.y - 88, 396 * clampf(_spill / 100.0, 0.0, 1.0), 18), Color(0.9, 0.3, 0.2))
	draw_string(font, Vector2(s.x * 0.5 - 200, s.y - 100), "SPILLED", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
	var left := maxf(0.0, duration - _t)
	draw_string(font, Vector2(s.x * 0.5 + 120, s.y - 100), "%d steps tae go" % int(left * 1.6), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
