extends Node2D
## Glasgow weather: dry, overcast, haar (fog) or proper rain, drawn round the camera.

var raining := false
var weather := "overcast"
var _drops: Array = []
var _change := 120.0
var fog := 0.0                 # 0..1, eases in and out
var _splash: Array = []        # [pos (0..1 screen), age]


func _ready() -> void:
	z_index = 20
	for i in 160:
		_drops.append(Vector2(randf(), randf()))


func set_state(w: String) -> void:
	weather = w
	raining = w == "rain"


func _process(dt: float) -> void:
	_change -= dt
	if _change <= 0.0:
		_change = randf_range(90.0, 240.0)
		set_state(["overcast", "overcast", "rain", "clear", "rain", "fog"][randi() % 6])
	fog = move_toward(fog, 1.0 if weather == "fog" else 0.0, dt * 0.08)
	if raining:
		for k in 3:
			_splash.append([Vector2(randf(), randf()), 0.0])
	for s in _splash:
		s[1] = float(s[1]) + dt
	_splash = _splash.filter(func(s): return float(s[1]) < 0.35)
	if raining:
		dt = minf(dt, 0.1)    # a slow frame shouldnae bunch the rain into a line
		for i in _drops.size():
			var d: Vector2 = _drops[i]
			d.y += dt * 2.2
			d.x += dt * 0.35
			if d.y > 1.0:
				d = Vector2(randf(), fmod(d.y, 1.0) * randf())
			_drops[i] = d
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var size := get_viewport_rect().size / cam.zoom
	var tl := cam.get_screen_center_position() - size * 0.5
	if fog > 0.01:
		# The haar: big soft banks driftin' in off the Clyde, anchored to the
		# world so they slide past as ye move.
		var t := Time.get_ticks_msec() * 0.001
		var cell := 28.0
		var gx := floorf(tl.x / cell) - 1.0
		var gy := floorf(tl.y / cell) - 1.0
		for ix in int(size.x / cell) + 3:
			for iy in int(size.y / cell) + 3:
				var cx := (gx + ix) * cell
				var cy := (gy + iy) * cell
				var h := fmod(absf(sin(cx * 12.9898 + cy * 78.233) * 43758.5453), 1.0)
				var p := Vector2(cx + h * cell + t * 1.5, cy + fmod(h * 7.0, 1.0) * cell)
				var r := cell * (0.9 + h * 0.8)
				draw_circle(p, r, Color(0.78, 0.8, 0.82, 0.09 * fog))
				draw_circle(p, r * 0.6, Color(0.82, 0.84, 0.86, 0.08 * fog))
		draw_rect(Rect2(tl, size), Color(0.7, 0.72, 0.75, 0.25 * fog))
	if not raining:
		return
	for s in _splash:
		var sp: Vector2 = tl + Vector2(s[0].x * size.x, s[0].y * size.y)
		var k: float = float(s[1]) / 0.35
		draw_arc(sp, 0.1 + k * 0.35, 0, TAU, 10, Color(0.8, 0.85, 0.95, 0.4 * (1.0 - k)), 0.04)
	for d in _drops:
		var p: Vector2 = tl + Vector2(d.x * size.x, d.y * size.y)
		draw_line(p, p + Vector2(0.25, 1.1), Color(0.75, 0.8, 0.9, 0.35), 0.06)
