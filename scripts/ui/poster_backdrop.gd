class_name PosterBackdrop
extends Control
## The loading screen: a purple-and-orange Glasgow dusk, the Titan crane and
## a row of tenements in silhouette, wet street with reflections.
## All drawn in code (nothing to license).

var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _windows: Array = []


func _ready() -> void:
	_rng.seed = 1979
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0:
		return
	# Sky: deep purple at the top to burnt orange at the horizon.
	var top := Color(0.16, 0.08, 0.3)
	var mid := Color(0.55, 0.22, 0.45)
	var low := Color(1.0, 0.5, 0.22)
	var bands := 48
	var horizon := h * 0.66
	for i in bands:
		var k := float(i) / bands
		var c := top.lerp(mid, k * 1.6) if k < 0.6 else mid.lerp(low, (k - 0.6) / 0.4)
		draw_rect(Rect2(0, horizon * k, w, horizon / bands + 1.0), c)
	# Low sun glow.
	for r in range(8, 0, -1):
		draw_circle(Vector2(w * 0.68, horizon - 8.0), r * 22.0, Color(1.0, 0.65, 0.3, 0.05))
	# Distant hills.
	var hills := PackedVector2Array([Vector2(0, horizon)])
	for x in range(0, int(w) + 40, 40):
		hills.append(Vector2(x, horizon - 30.0 - sin(x * 0.006) * 22.0 - sin(x * 0.017) * 9.0))
	hills.append(Vector2(w, horizon))
	draw_colored_polygon(hills, Color(0.33, 0.16, 0.33))
	# Tenement skyline with chimneys and lit windows.
	var sil := Color(0.1, 0.05, 0.13)
	var x0 := 0.0
	_rng.seed = 1979
	while x0 < w:
		var bw := _rng.randf_range(90.0, 170.0)
		var bh := _rng.randf_range(90.0, 150.0)
		if x0 > w * 0.5 and x0 < w * 0.62:
			bh *= 0.6
		draw_rect(Rect2(x0, horizon - bh, bw + 1.0, bh + 2.0), sil)
		# Chimney stacks.
		for c in 2:
			var cx := x0 + bw * (0.2 + c * 0.55)
			draw_rect(Rect2(cx, horizon - bh - 16.0, 14.0, 16.0), sil)
		# Windows.
		var cols := int(bw / 22.0)
		var rows := int(bh / 30.0)
		for i in cols:
			for j in rows:
				if _rng.randf() < 0.35:
					var lit := Color(1.0, 0.78, 0.45, 0.85) if _rng.randf() < 0.8 else Color(0.6, 0.75, 1.0, 0.7)
					draw_rect(Rect2(x0 + 8.0 + i * 22.0, horizon - bh + 12.0 + j * 30.0, 9.0, 13.0), lit)
		x0 += bw + _rng.randf_range(0.0, 12.0)
	# The Titan: a hammerhead crane on its tower.
	var tx := w * 0.56
	var ty := horizon + 60.0
	var tower := Color(0.08, 0.04, 0.1)
	draw_rect(Rect2(tx - 14.0, ty - 260.0, 28.0, 260.0), tower)
	for k in 10:
		var yy := ty - 26.0 * k
		draw_line(Vector2(tx - 14.0, yy), Vector2(tx + 14.0, yy - 26.0), Color(0.3, 0.15, 0.3), 2.0)
	draw_rect(Rect2(tx - 150.0, ty - 286.0, 300.0, 22.0), tower)
	draw_rect(Rect2(tx + 60.0, ty - 300.0, 50.0, 18.0), tower)
	draw_rect(Rect2(tx - 140.0, ty - 300.0, 40.0, 16.0), tower)
	draw_line(Vector2(tx - 120.0, ty - 264.0), Vector2(tx - 120.0, ty - 180.0 + sin(_t) * 4.0), tower, 2.0)
	# A wee red light on top.
	var blink := 0.5 + 0.5 * sin(_t * 3.0)
	draw_circle(Vector2(tx, ty - 304.0), 4.0, Color(1.0, 0.15, 0.1, 0.4 + blink * 0.6))
	# Wet street: dark with the sky and windows smeared in it.
	for i in 18:
		var k := float(i) / 18.0
		var y0 := floorf(horizon + (h - horizon) * k)
		var y1 := floorf(horizon + (h - horizon) * (k + 1.0 / 18.0))
		var c2 := Color(0.07, 0.04, 0.09).lerp(low.lerp(mid, k), 0.18 * (1.0 - k))
		draw_rect(Rect2(0, y0, w, y1 - y0), c2)
	# Streaks of light reflecting off the wet road.
	_rng.seed = 7
	for i in 26:
		var sx := _rng.randf() * w
		var len := _rng.randf_range(40.0, 140.0)
		var col := Color(1.0, 0.75, 0.4, 0.25) if _rng.randf() < 0.7 else Color(0.75, 0.45, 1.0, 0.25)
		draw_line(Vector2(sx, horizon + 6.0), Vector2(sx + sin(_t * 0.7 + i) * 3.0, horizon + 6.0 + len), col, _rng.randf_range(2.0, 5.0))
	# Street lamps.
	for lx in [w * 0.12, w * 0.33, w * 0.82]:
		draw_line(Vector2(lx, horizon + 30.0), Vector2(lx, horizon - 120.0), Color(0.05, 0.03, 0.06), 4.0)
		draw_line(Vector2(lx, horizon - 120.0), Vector2(lx + 22.0, horizon - 124.0), Color(0.05, 0.03, 0.06), 4.0)
		draw_circle(Vector2(lx + 22.0, horizon - 118.0), 6.0, Color(1.0, 0.8, 0.45))
		draw_circle(Vector2(lx + 22.0, horizon - 118.0), 26.0, Color(1.0, 0.7, 0.35, 0.12))
	# Rain.
	_rng.seed = 99
	for i in 90:
		var rx := fmod(_rng.randf() * w + _t * 40.0, w)
		var ry := fmod(_rng.randf() * h + _t * 700.0 * _rng.randf_range(0.8, 1.2), h)
		draw_line(Vector2(rx, ry), Vector2(rx - 3.0, ry + 16.0), Color(0.8, 0.8, 1.0, 0.25), 1.0)
