class_name Landmarks2D
extends Node2D
## The big Glasgow sights drawn over the map, leaning away from the camera like
## the buildings do: the Titan crane at Clydebank (where the story starts), the
## Finnieston crane, the Armadillo, the Hydro, the Squinty Bridge and the Duke
## of Wellington with his cone.

const LEAN := 0.012
var map: Map2D
var items: Array = []           # [kind, pos, angle]
var cone_on := true


func setup(m: Map2D) -> void:
	map = m
	z_index = 7
	z_as_relative = false
	for k in ["titan_crane", "finnieston_crane", "armadillo", "hydro", "clyde_arc", "duke_statue"]:
		if map.has_landmark(k):
			var p := map.landmark(k)
			items.append([k, p, null])


## Which way the water is from p (cranes reach out over the river).
func _river_dir(p: Vector2) -> float:
	var best := 0.0
	var best_d := INF
	for i in 24:
		var a := TAU * i / 24.0
		for r in [10.0, 20.0, 35.0, 55.0, 80.0]:
			if map.is_water(p + Vector2.from_angle(a) * r):
				if r < best_d:
					best_d = r
					best = a
				break
	return best


func _process(_dt: float) -> void:
	queue_redraw()


func _cam() -> Vector2:
	var c := get_viewport().get_camera_2d()
	return c.get_screen_center_position() if c else Vector2.ZERO


func _up(p: Vector2, h: float, cam: Vector2) -> Vector2:
	return p + (p - cam) * h * LEAN


func _draw() -> void:
	var cam := _cam()
	for it in items:
		var p: Vector2 = it[1]
		if p.distance_to(cam) > 260.0:
			continue
		if it[2] == null:
			it[2] = _river_dir(p)
		match it[0]:
			"titan_crane":
				_crane(p, it[2], cam, 26.0, 14.0, 80.0, Color(0.35, 0.36, 0.38, 0.9))
			"finnieston_crane":
				_crane(p, it[2], cam, 28.0, 12.0, 65.0, Color(0.12, 0.12, 0.13, 0.9))
			"armadillo":
				_armadillo(p, cam)
			"hydro":
				_hydro(p, cam)
			"clyde_arc":
				_arc(p, it[2], cam)
			"duke_statue":
				_duke(p, cam)


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([a, b, c, d]), col)


## A cantilever crane: lattice tower up to height h, then a long jib out over the water.
func _crane(p: Vector2, ang: float, cam: Vector2, h: float, tower: float, jib: float, col: Color) -> void:
	var fwd := Vector2.from_angle(ang)
	var side := fwd.orthogonal()
	var t := tower * 0.5
	# Shadow on the ground.
	var sh := Vector2(6, 8)
	_quad(p - fwd * 30.0 - side * 4.0 + sh, p + fwd * jib - side * 4.0 + sh, p + fwd * jib + side * 4.0 + sh, p - fwd * 30.0 + side * 4.0 + sh, Color(0, 0, 0, 0.25))
	# Tower legs.
	var corners := [p - fwd * t - side * t, p + fwd * t - side * t, p + fwd * t + side * t, p - fwd * t + side * t]
	for i in 4:
		var c0: Vector2 = corners[i]
		var c1: Vector2 = corners[(i + 1) % 4]
		draw_line(c0, _up(c0, h, cam), col.darkened(0.2), 1.0)
		for lvl in [0.25, 0.5, 0.75]:
			draw_line(_up(c0, h * lvl, cam), _up(c1, h * lvl + h * 0.25, cam), col, 0.4)
	# The jib: a long box girder at the top, counterweight behind.
	var a := _up(p - fwd * 30.0 - side * 4.0, h, cam)
	var b := _up(p + fwd * jib - side * 4.0, h, cam)
	var c := _up(p + fwd * jib + side * 4.0, h, cam)
	var d := _up(p - fwd * 30.0 + side * 4.0, h, cam)
	_quad(a, b, c, d, col)
	for k in range(0, int(jib + 30.0), 6):
		var q0 := _up(p + fwd * (k - 30.0) - side * 4.0, h, cam)
		var q1 := _up(p + fwd * (k - 27.0) + side * 4.0, h, cam)
		draw_line(q0, q1, col.darkened(0.35), 0.5)
	var cw0 := _up(p - fwd * 30.0 - side * 4.5, h + 3.0, cam)
	var cw1 := _up(p - fwd * 18.0 - side * 4.5, h + 3.0, cam)
	var cw2 := _up(p - fwd * 18.0 + side * 4.5, h + 3.0, cam)
	var cw3 := _up(p - fwd * 30.0 + side * 4.5, h + 3.0, cam)
	_quad(cw0, cw1, cw2, cw3, col.darkened(0.4))
	# The wee cabin and trolley.
	var cab := _up(p + side * 2.0, h + 4.0, cam)
	draw_rect(Rect2(cab - Vector2(3, 3), Vector2(6, 6)), Color(0.85, 0.85, 0.8))
	var tr := _up(p + fwd * jib * 0.7, h, cam)
	draw_rect(Rect2(tr - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.9, 0.7, 0.1))


func _armadillo(p: Vector2, cam: Vector2) -> void:
	# Overlapping silver shells, highest in the middle.
	for i in 8:
		var k := float(i) / 7.0
		var cp := p + Vector2(-30.0 + k * 60.0, 0)
		var h := 10.0 + sin(k * PI) * 18.0
		var top := _up(cp, h, cam)
		draw_circle(top, 12.0 - absf(k - 0.5) * 8.0, Color(0.72, 0.74, 0.78).darkened(float(i % 2) * 0.12))
		draw_arc(top, 12.0 - absf(k - 0.5) * 8.0, PI, TAU, 12, Color(0.92, 0.93, 0.95), 0.6)


func _hydro(p: Vector2, cam: Vector2) -> void:
	var top := _up(p, 30.0, cam)
	draw_circle(p + Vector2(5, 7), 52.0, Color(0, 0, 0, 0.25))
	draw_circle(top, 52.0, Color(0.85, 0.86, 0.88))
	draw_circle(top, 40.0, Color(0.75, 0.77, 0.8))
	var glow := Color(0.4, 0.6, 1.0) if Game.night() > 0.5 else Color(0.6, 0.65, 0.7)
	draw_arc(top, 52.0, 0, TAU, 48, glow, 2.0)
	draw_arc(top, 46.0, 0, TAU, 48, glow.darkened(0.3), 1.0)


func _arc(p: Vector2, ang: float, cam: Vector2) -> void:
	# The Squinty Bridge's big leaning arch over the deck.
	var fwd := Vector2.from_angle(ang)
	var side := fwd.orthogonal().rotated(0.35)
	var pts := PackedVector2Array()
	for i in 21:
		var k := float(i) / 20.0
		var g := p + side * (k - 0.5) * 120.0
		pts.append(_up(g, sin(k * PI) * 36.0, cam))
	draw_polyline(pts, Color(0.92, 0.92, 0.9), 3.0)
	for i in range(2, 19, 2):
		var k := float(i) / 20.0
		var g := p + side * (k - 0.5) * 120.0
		draw_line(g, pts[i], Color(0.8, 0.8, 0.8, 0.8), 0.25)


func _duke(p: Vector2, cam: Vector2) -> void:
	# Plinth, horse, the Duke, and (usually) a traffic cone on his heid.
	_quad(p + Vector2(-2.5, -3.5), p + Vector2(2.5, -3.5), p + Vector2(2.5, 3.5), p + Vector2(-2.5, 3.5), Color(0.55, 0.53, 0.5))
	var plinth := _up(p, 3.5, cam)
	draw_rect(Rect2(plinth - Vector2(2.3, 3.3), Vector2(4.6, 6.6)), Color(0.62, 0.6, 0.57))
	var horse := _up(p, 5.0, cam)
	draw_rect(Rect2(horse - Vector2(0.8, 2.3), Vector2(1.6, 4.6)), Color(0.18, 0.22, 0.2))
	draw_circle(_up(p + Vector2(0, -2.5), 5.5, cam), 0.6, Color(0.18, 0.22, 0.2))
	var rider := _up(p, 6.6, cam)
	draw_circle(rider, 0.8, Color(0.2, 0.25, 0.22))
	if cone_on and not Game.flags.get("cone_missing", false):
		var cone := _up(p, 7.6, cam)
		draw_circle(cone, 0.55, Color(1.0, 0.45, 0.05))
		draw_circle(cone, 0.3, Color(1.0, 1.0, 1.0))
		draw_circle(cone, 0.15, Color(1.0, 0.45, 0.05))
