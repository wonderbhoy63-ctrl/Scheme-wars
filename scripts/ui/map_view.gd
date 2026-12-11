class_name MapView
extends Control
## Full-screen map from the phone (GPS and ClydeCabs). Drag to move the map,
## pinch or +/- to zoom, then tap anywhere (or press DROP PIN for the
## crosshair in the middle) to choose a spot. A controller pans with the left
## stick, zooms with the triggers, and drops the pin with A.

signal picked(pos: Vector3)

const MAP_MPP := 4.0
const DISTRICT_COLS := [Color(0.95, 0.55, 0.15), Color(0.65, 0.35, 0.9), Color(0.2, 0.75, 0.45), Color(0.95, 0.3, 0.35), Color(0.25, 0.6, 0.95), Color(0.95, 0.85, 0.25), Color(0.9, 0.45, 0.7)]
var _tex: Texture2D
var _centre := Vector2.ZERO      # world x/z at screen centre
var _zoom := 0.55                # screen pixels per map pixel
var _touches := {}
var _pinch_d := 0.0
var _moved := 0.0
var _btn_drop: Button
var _btn_cancel: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.position = Vector2(-330, -90)
	bar.size = Vector2(660, 70)
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	for spec in [["-", _zoom_by.bind(0.7)], ["+", _zoom_by.bind(1.4)], ["DROP PIN HERE", _drop_centre], ["Me", _recentre], ["Cancel", close]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(70 if spec[0].length() < 3 else 150, 64)
		b.pressed.connect(spec[1])
		bar.add_child(b)
		if spec[0] == "DROP PIN HERE":
			_btn_drop = b
			b.custom_minimum_size.x = 210


func open() -> void:
	visible = true
	_recentre()
	_btn_drop.grab_focus()


func close() -> void:
	visible = false


func _recentre() -> void:
	var p: Vector3 = Game.player.global_position
	_centre = Vector2(p.x, p.z)


func _zoom_by(f: float) -> void:
	_zoom = clampf(_zoom * f, 0.12, 4.0)


func _world_to_screen(w: Vector2) -> Vector2:
	return size * 0.5 + (w - _centre) / MAP_MPP * _zoom


func _screen_to_world(s: Vector2) -> Vector2:
	return _centre + (s - size * 0.5) / _zoom * MAP_MPP


func _drop_centre() -> void:
	_pick(_centre)


func _pick(w: Vector2) -> void:
	var b: Rect2 = Game.city.bounds()
	w.x = clampf(w.x, b.position.x + 20, b.end.x - 20)
	w.y = clampf(w.y, b.position.y + 20, b.end.y - 20)
	visible = false
	if Game.audio:
		Game.audio.play("pickup", -6.0)
	picked.emit(Vector3(w.x, 0.0, w.y))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_moved = 0.0
			elif _touches.size() == 2:
				var v: Array = _touches.values()
				_pinch_d = (v[0] as Vector2).distance_to(v[1])
		else:
			_touches.erase(event.index)
			if _touches.is_empty() and _moved < 14.0:
				_pick(_screen_to_world(event.position))
		accept_event()
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var v2: Array = _touches.values()
			var d := (v2[0] as Vector2).distance_to(v2[1])
			if _pinch_d > 1.0:
				_zoom = clampf(_zoom * d / _pinch_d, 0.12, 4.0)
			_pinch_d = d
			_moved = 999.0
		else:
			_centre -= event.relative / _zoom * MAP_MPP
			_moved += event.relative.length()
		accept_event()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_by(1.15)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_by(0.87)


func _process(dt: float) -> void:
	if not visible:
		return
	var stick := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if stick.length() > 0.1:
		_centre += stick * dt * 900.0 / _zoom * MAP_MPP * 0.25
	if Input.is_action_pressed("accelerate"):
		_zoom_by(1.0 + dt)
	if Input.is_action_pressed("brake"):
		_zoom_by(1.0 - dt * 0.8)
	if Input.is_action_just_pressed("ui_cancel"):
		close()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.09, 0.1))
	if _tex == null:
		_tex = load("res://data/map/minimap.png")
	var b: Rect2 = Game.city.bounds()
	var tl := _world_to_screen(b.position)
	draw_texture_rect(_tex, Rect2(tl, _tex.get_size() * _zoom), false)
	# District colours and names, like the paper map.
	var dfont := ThemeDB.fallback_font
	var dlist: Array = Game.city.index.get("districts", [])
	for dd in dlist:
		var dc := Vector2(float(dd[1]), float(dd[2]))
		var col: Color = DISTRICT_COLS[absi(str(dd[0]).hash()) % DISTRICT_COLS.size()]
		var sc := _world_to_screen(dc)
		var rad := 520.0 / MAP_MPP * _zoom
		if sc.x < -rad or sc.y < -rad or sc.x > size.x + rad or sc.y > size.y + rad:
			continue
		draw_circle(sc, rad, Color(col.r, col.g, col.b, 0.13))
	for dd in dlist:
		var dc2 := Vector2(float(dd[1]), float(dd[2]))
		var col2: Color = DISTRICT_COLS[absi(str(dd[0]).hash()) % DISTRICT_COLS.size()]
		var sc2 := _world_to_screen(dc2)
		if sc2.x < -100 or sc2.y < -40 or sc2.x > size.x + 100 or sc2.y > size.y + 40:
			continue
		var nm := str(dd[0]).to_upper()
		var fs := int(clampf(14.0 + _zoom * 14.0, 14.0, 34.0))
		var tw := dfont.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(dfont, sc2 - Vector2(tw * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.8))
		draw_string(dfont, sc2 - Vector2(tw * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col2.lightened(0.35))
	# GPS route.
	var path := Game.gps_path
	if path.size() > 1:
		var pts := PackedVector2Array()
		for i in range(0, path.size(), 2 if path.size() > 400 else 1):
			pts.append(_world_to_screen(Vector2(path[i].x, path[i].z)))
		pts.append(_world_to_screen(Vector2(path[path.size() - 1].x, path[path.size() - 1].z)))
		draw_polyline(pts, Color(0.1, 0.55, 1.0), maxf(3.0, 6.0 * _zoom), true)
	# Landmarks.
	var font := ThemeDB.fallback_font
	for key in Game.city.index.landmarks.keys():
		if key == "airport_drop_off":
			continue
		var lp: Vector3 = Game.city.landmark(key)
		var sp := _world_to_screen(Vector2(lp.x, lp.z))
		draw_circle(sp, 6, Color(0.95, 0.8, 0.3))
		if _zoom > 0.35:
			draw_string(font, sp + Vector2(9, 5), str(key).replace("_", " ").capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	# Pin.
	if Game.map_pin != Vector3.INF:
		var pp := _world_to_screen(Vector2(Game.map_pin.x, Game.map_pin.z))
		draw_circle(pp + Vector2(0, -18), 10, Color(0.9, 0.15, 0.15))
		draw_line(pp + Vector2(0, -10), pp, Color(0.9, 0.15, 0.15), 3.0)
	# Player.
	var me: Vector3 = Game.player.global_position
	var ms := _world_to_screen(Vector2(me.x, me.z))
	draw_circle(ms, 10, Color.BLACK)
	draw_circle(ms, 7, Color(0.3, 0.9, 1.0))
	# Crosshair.
	var c := size * 0.5
	draw_line(c + Vector2(-22, 0), c + Vector2(22, 0), Color(1, 1, 1, 0.9), 2.0)
	draw_line(c + Vector2(0, -22), c + Vector2(0, 22), Color(1, 1, 1, 0.9), 2.0)
	draw_string(font, Vector2(24, 44), "Tap anywhere to drop a pin. Drag to move, pinch to zoom.", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
	var dname: String = Game.city.district_at(Vector3(_centre.x, 0, _centre.y))
	draw_string(font, Vector2(24, 78), dname, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.8, 0.45))
