class_name Smoke
extends Node2D
## Lang may yer lum reek: smoke curling off the tenement chimneys round the
## camera. The puffs start at the chimney top, leaned the same way the
## building shader leans the roofs, and drift off with the wind.

const LEAN := 0.012            # same as buildings.gdshader `lean`

var map: Map2D


func setup(m: Map2D) -> void:
	map = m
	z_index = 7
	z_as_relative = false


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null or map == null:
		return
	var c := cam.get_screen_center_position()
	var half := get_viewport_rect().size / cam.zoom * 0.5 + Vector2(20, 20)
	var view := Rect2(c - half, half * 2.0)
	var t := Time.get_ticks_msec() * 0.001
	var night := Game.night()
	var tint := Color(0.78, 0.78, 0.8).lerp(Color(0.35, 0.36, 0.42), night)
	var drawn := 0
	for k in map.tiles:
		var tile = map.tiles[k]
		if not Rect2(tile.position, Vector2(Map2D.TILE, Map2D.TILE)).intersects(view):
			continue
		for s in tile.smokes:
			var w: Vector2 = tile.position + (s[0] as Vector2)
			if not view.has_point(w):
				continue
			var h: float = s[1]
			var seed := fmod(absf(w.x * 0.37 + w.y * 0.11), 1.0)
			for p in 5:
				var ph := fmod(t * 0.22 + seed + float(p) / 5.0, 1.0)
				var drift := Vector2(2.6, -1.4) * ph * 3.0 + Vector2(sin(t * 0.8 + seed * 9.0 + p), 0) * 0.4 * ph
				# Higher puffs lean further out too (they're higher up).
				var hp := h + ph * 6.0
				var at := w + (w - c) * hp * LEAN + drift
				draw_circle(at, 0.35 + ph * 1.6, Color(tint.r, tint.g, tint.b, 0.32 * (1.0 - ph)))
			drawn += 1
			if drawn > 60:
				return
