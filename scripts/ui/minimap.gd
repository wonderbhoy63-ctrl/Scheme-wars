class_name Minimap
extends Control
## Rotating minimap of the real Glasgow map image, plus health and armour bars.
## The camera's forward direction is always "up".

const METRES_SHOWN := 420.0   # across the map's width

const MAP_MPP := 4.0
var _tex: Texture2D = null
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

	# The real map, pre-drawn by tools/osm/build_map.py at 4 m per pixel.
	if _tex == null:
		_tex = load("res://data/map/minimap.png")
	var b: Rect2 = Game.city.bounds()
	var t_origin := (origin - b.position) / MAP_MPP
	var r := reach / MAP_MPP
	var src := Rect2(t_origin - Vector2(r, r), Vector2(r, r) * 2.0)
	draw_set_transform(centre, yaw, Vector2.ONE * k * MAP_MPP)
	draw_texture_rect_region(_tex, Rect2(src.position - t_origin, src.size), src)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# GPS route (sat-nav line).
	var path := Game.gps_path
	if path.size() > 1:
		var pts := PackedVector2Array()
		var started := false
		for i in path.size():
			var w := Vector2(path[i].x, path[i].z)
			if w.distance_to(origin) > reach * 1.6:
				if started:
					break
				continue
			started = true
			pts.append(_to_map(w, origin, yaw, k) + shift)
		if pts.size() > 1:
			draw_polyline(pts, Color(0, 0, 0, 0.6), 7.0, true)
			draw_polyline(pts, Color(0.15, 0.6, 1.0), 4.5, true)
	if Game.map_pin != Vector3.INF:
		var pm := _to_map(Vector2(Game.map_pin.x, Game.map_pin.z), origin, yaw, k) + shift
		pm.x = clampf(pm.x, 8, size.x - 8)
		pm.y = clampf(pm.y, 8, map_h - 8)
		draw_circle(pm, 7, Color.BLACK)
		draw_circle(pm, 5.5, Color(0.9, 0.15, 0.15))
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
	elif Game.player.riding:
		facing = Game.player.riding.global_rotation.y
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
