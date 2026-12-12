extends Node2D
## Glasgow weather: dry, drizzle or proper rain, drawn as streaks round the camera.

var raining := false
var weather := "overcast"
var _drops: Array = []
var _change := 120.0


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
		set_state(["overcast", "overcast", "rain", "clear", "rain"][randi() % 5])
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
	if not raining:
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var size := get_viewport_rect().size / cam.zoom
	var tl := cam.get_screen_center_position() - size * 0.5
	for d in _drops:
		var p: Vector2 = tl + Vector2(d.x * size.x, d.y * size.y)
		draw_line(p, p + Vector2(0.25, 1.1), Color(0.75, 0.8, 0.9, 0.35), 0.06)
