class_name Minimap
extends Control
## Rotating minimap drawn from the city's road graph, plus health and armour bars.
## The camera's forward direction is always "up".

const METRES_SHOWN := 420.0   # across the map's width

var blips: Array = []   # [{pos: Vector3, color: Color, label: String}]


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _to_map(world: Vector2, origin: Vector2, yaw: float, scale_px: float) -> Vector2:
	return size * 0.5 + (world - origin).rotated(yaw) * scale_px


func _draw() -> void:
	var map_h := size.y - 22.0
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, map_h)), Color(0.16, 0.17, 0.17, 0.82))
	if Game.player == null or Game.city == null:
		return
	var p3: Vector3 = Game.player.global_position
	var origin := Vector2(p3.x, p3.z)
	var yaw: float = Game.camera_rig.yaw if Game.camera_rig else 0.0
	var k := size.x / METRES_SHOWN
	var centre := Vector2(size.x * 0.5, map_h * 0.5)
	var shift := centre - size * 0.5
	var reach := METRES_SHOWN * 0.8

	# River.
	var rn := CityData.RIVER_NORTH
	var rs := CityData.RIVER_SOUTH
	var river := PackedVector2Array([
		_to_map(Vector2(origin.x - 2000, rn), origin, yaw, k) + shift,
		_to_map(Vector2(origin.x + 2000, rn), origin, yaw, k) + shift,
		_to_map(Vector2(origin.x + 2000, rs), origin, yaw, k) + shift,
		_to_map(Vector2(origin.x - 2000, rs), origin, yaw, k) + shift,
	])
	draw_colored_polygon(river, Color(0.2, 0.35, 0.5))
	# Parks.
	for r in Game.city.park_rects:
		var rect: Rect2 = r
		var pts := PackedVector2Array()
		for c in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
			pts.append(_to_map(c, origin, yaw, k) + shift)
		draw_colored_polygon(pts, Color(0.22, 0.38, 0.22))
	# Roads.
	for e in Game.city.edges:
		var a: Vector2 = e.a
		var b: Vector2 = e.b
		if absf(a.x - origin.x) > reach and absf(b.x - origin.x) > reach:
			continue
		if absf(a.y - origin.y) > reach and absf(b.y - origin.y) > reach:
			continue
		var t: String = e.type
		var col := Color(0.62, 0.62, 0.6)
		var w := 3.0
		if t == "motorway":
			col = Color(0.35, 0.55, 0.85)
			w = 5.0
		elif t == "pedestrian":
			col = Color(0.6, 0.48, 0.44)
		draw_line(_to_map(a, origin, yaw, k) + shift, _to_map(b, origin, yaw, k) + shift, col, w)
	# Blips (missions, safehouse).
	for bl in blips:
		var bp: Vector3 = bl.pos
		var m := _to_map(Vector2(bp.x, bp.z), origin, yaw, k) + shift
		m.x = clampf(m.x, 8, size.x - 8)
		m.y = clampf(m.y, 8, map_h - 8)
		draw_circle(m, 7, Color(0, 0, 0, 0.7))
		draw_circle(m, 5.5, bl.color)
		if bl.has("label"):
			draw_string(ThemeDB.fallback_font, m + Vector2(-4, 4), bl.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.BLACK)
	# Player arrow.
	var facing: float
	if Game.player.vehicle:
		facing = Game.player.vehicle.global_rotation.y
	else:
		facing = Game.player.model.global_rotation.y
	var rel := yaw - facing
	var dir := Vector2(0, -1).rotated(rel)
	var side := Vector2(-dir.y, dir.x)
	var tri := PackedVector2Array([centre + dir * 10, centre - dir * 6 + side * 6, centre - dir * 6 - side * 6])
	draw_colored_polygon(tri, Color(1, 1, 1))
	draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(0, 0, 0), 1.5)
	# North marker.
	var n := _to_map(origin + Vector2(0, -1000), origin, yaw, k) + shift
	var nd := (n - centre).normalized() * (map_h * 0.5 - 10)
	draw_circle(centre + nd, 9, Color(0.1, 0.1, 0.1, 0.9))
	draw_string(ThemeDB.fallback_font, centre + nd + Vector2(-5, 5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, map_h)), Color(0, 0, 0, 0.9), false, 2.0)
	# Health and armour.
	var hp: float = Game.player.health / Game.player.max_health
	var ar: float = Game.player.armour / 100.0
	var bar_w := size.x * 0.5 - 3
	draw_rect(Rect2(0, map_h + 6, bar_w, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(1, map_h + 7, (bar_w - 2) * hp, 8), Color(0.3, 0.8, 0.35) if hp > 0.3 else Color(0.9, 0.25, 0.2))
	draw_rect(Rect2(bar_w + 6, map_h + 6, bar_w, 10), Color(0, 0, 0, 0.6))
	draw_rect(Rect2(bar_w + 7, map_h + 7, (bar_w - 2) * ar, 8), Color(0.3, 0.55, 0.95))
