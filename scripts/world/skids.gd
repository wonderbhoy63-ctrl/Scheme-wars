class_name Skids
extends Node2D
## Tyre marks left on the road by skidding motors (they stay a good while and
## fade), plus the short-lived bits: tyre smoke, crash sparks and broken glass.
## Marks sit just above the ground; the smoke and sparks draw over the cars.

const MAX_MARKS := 2400
const MARK_LIFE := 90.0

var _pts := PackedVector2Array()      # pairs: a, b
var _born := PackedFloat32Array()      # per mark
var _head := 0
var _count := 0
var _dirty := false
var _clock := 0.0
var _redraw_t := 0.0
var fx: FxLayer


func _ready() -> void:
	z_index = -9
	z_as_relative = false
	_pts.resize(MAX_MARKS * 2)
	_born.resize(MAX_MARKS)
	fx = FxLayer.new()
	add_child(fx)


func add_mark(a: Vector2, b: Vector2) -> void:
	if a.distance_squared_to(b) > 9.0 or a.distance_squared_to(b) < 0.0004:
		return
	_pts[_head * 2] = a
	_pts[_head * 2 + 1] = b
	_born[_head] = _clock
	_head = (_head + 1) % MAX_MARKS
	_count = mini(_count + 1, MAX_MARKS)
	_dirty = true


func puff(p: Vector2, big := false) -> void:
	fx.add({"p": p, "v": Vector2(randf_range(-1, 1), randf_range(-1, 1)), "t": 0.0, "life": 1.4 if big else 0.9, "kind": 0, "r": 0.6 if big else 0.4})


func sparks(p: Vector2, dir: Vector2, n := 10) -> void:
	for k in n:
		var v := dir.rotated(randf_range(-1.0, 1.0)) * randf_range(6.0, 16.0)
		fx.add({"p": p, "v": v, "t": 0.0, "life": randf_range(0.25, 0.55), "kind": 1, "r": 0.0})
	for k in n / 2:
		var v2 := dir.rotated(randf_range(-1.4, 1.4)) * randf_range(1.5, 4.0)
		fx.add({"p": p, "v": v2, "t": 0.0, "life": 6.0, "kind": 2, "r": randf_range(0.05, 0.12)})


func _process(dt: float) -> void:
	_clock += dt
	_redraw_t += dt
	# Fading is slow, so only redraw now and then (or when there's a new mark).
	if _dirty or (_count > 0 and _redraw_t > 2.0):
		_dirty = false
		_redraw_t = 0.0
		queue_redraw()


func _draw() -> void:
	if _count == 0:
		return
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	for k in _count:
		var age := _clock - _born[k]
		if age > MARK_LIFE:
			continue
		var al := 0.55 * (1.0 - age / MARK_LIFE)
		pts.append(_pts[k * 2])
		pts.append(_pts[k * 2 + 1])
		cols.append(Color(0.05, 0.05, 0.05, al))
	if pts.size() >= 2:
		draw_multiline_colors(pts, cols, 0.32)


## Smoke, sparks and glass, drawn over the motors.
class FxLayer:
	extends Node2D
	var _parts: Array = []

	func _ready() -> void:
		z_index = 3
		z_as_relative = false

	func add(d: Dictionary) -> void:
		if _parts.size() > 400:
			_parts.pop_front()
		_parts.append(d)

	func _process(dt: float) -> void:
		if _parts.is_empty():
			return
		var keep: Array = []
		for d in _parts:
			d.t += dt
			if d.t >= d.life:
				continue
			d.p += d.v * dt
			d.v *= 1.0 - minf(1.0, dt * (1.5 if d.kind == 0 else 3.0))
			keep.append(d)
		_parts = keep
		queue_redraw()

	func _draw() -> void:
		for d in _parts:
			var f: float = d.t / d.life
			match int(d.kind):
				0:
					draw_circle(d.p, d.r + f * 1.6, Color(0.82, 0.82, 0.8, 0.35 * (1.0 - f)))
				1:
					draw_line(d.p, d.p - (d.v as Vector2) * 0.04, Color(1.0, 0.85 - f * 0.5, 0.35, 1.0 - f), 0.12)
				_:
					draw_rect(Rect2(d.p - Vector2(d.r, d.r), Vector2(d.r, d.r) * 2.0), Color(0.75, 0.88, 0.95, 0.8 * (1.0 - f * f)))
