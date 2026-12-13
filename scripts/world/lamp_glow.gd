class_name LampGlow
extends Node2D
## Street lamps at night: soft additive pools of sodium-orange light on the
## pavements round the camera (the lamps come from the real map data).

var map: Map2D


func setup(m: Map2D) -> void:
	map = m
	z_index = 8
	z_as_relative = false
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = mat


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var n := Game.night()
	if n < 0.25 or map == null:
		return
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var c := cam.get_screen_center_position()
	var half := get_viewport_rect().size / cam.zoom * 0.5 + Vector2(10, 10)
	var view := Rect2(c - half, half * 2.0)
	var a := clampf((n - 0.25) * 1.5, 0.0, 1.0) * map.lamp_level
	if a < 0.02:
		return
	var glow := Color(0.5, 0.3, 0.08, 0.26 * a)
	var core := Color(1.0, 0.85, 0.5, 0.9 * a)
	for k in map.tiles:
		var t = map.tiles[k]
		if not Rect2(t.position, Vector2(Map2D.TILE, Map2D.TILE)).intersects(view):
			continue
		var lp: Array = t.data.get("lamps", [])
		var i := 0
		while i + 1 < lp.size():
			var p: Vector2 = t.position + Vector2(lp[i], lp[i + 1]) * 0.1
			i += 2
			if not view.has_point(p):
				continue
			draw_circle(p, 5.0, glow)
			draw_circle(p, 2.4, glow)
			draw_circle(p, 0.35, core)
