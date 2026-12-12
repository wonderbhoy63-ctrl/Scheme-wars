class_name Ride
extends Node2D
## A vehicle Mick rides in as a passenger that follows a fixed path: a Scot
## Trail train on the rails, a wee plane off the runway, or the helicopter.
## Speeds up, cruises, slows to a stop at the end of the path.

signal finished

var kind := "train"             # "train", "plane", "heli"
var path := PackedVector2Array()
var cum := PackedFloat32Array()
var total := 0.0
var s := 0.0                    # distance along the path
var speed := 0.0
var top := 28.0
var accel := 3.0
var velocity := Vector2.ZERO    # for the camera lead
var alt := 0.0                  # 0 on the ground, 1 cruising (planes)
var done := false
var _climb := 0.0               # metres of path used to take off / land


func setup(kind_: String, p: PackedVector2Array) -> void:
	kind = kind_
	path = p
	cum = PackedFloat32Array([0.0])
	for i in range(1, path.size()):
		cum.append(cum[i - 1] + path[i].distance_to(path[i - 1]))
	total = cum[cum.size() - 1] if cum.size() > 0 else 0.0
	match kind:
		"train":
			top = 30.0
			accel = 2.2
			z_index = 3
		"plane":
			top = 70.0
			accel = 6.0
			_climb = 900.0
			z_index = 12
		"heli":
			top = 45.0
			accel = 5.0
			_climb = 150.0
			z_index = 12
	if path.size() > 0:
		global_position = path[0]
		rotation = (path[mini(1, path.size() - 1)] - path[0]).angle() if path.size() > 1 else 0.0


## Point and heading at distance d along the path.
func sample(d: float) -> Array:
	if path.size() < 2:
		return [global_position, rotation]
	d = clampf(d, 0.0, total)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg := cum[hi] - cum[lo]
	var t := 0.0 if seg < 0.001 else (d - cum[lo]) / seg
	var a := path[lo]
	var b := path[hi]
	return [a.lerp(b, t), (b - a).angle()]


func jump_to_end() -> void:
	s = total
	speed = 0.0


func _physics_process(dt: float) -> void:
	if done or path.size() < 2:
		return
	var left := total - s
	var stop_d := speed * speed / (2.0 * accel) + 2.0
	if left <= 1.0:
		s = total
		speed = 0.0
	elif left <= stop_d:
		speed = maxf(2.0, speed - accel * 1.3 * dt)
	else:
		speed = minf(top, speed + accel * dt)
	if kind == "heli" and s < 1.0 and alt < 1.0:
		alt = minf(1.0, alt + dt * 0.35)       # straight up first
		speed = 0.0 if alt < 0.6 else speed
	var old := global_position
	s = minf(total, s + speed * dt)
	var smp := sample(s)
	global_position = smp[0]
	var want_rot: float = smp[1]
	rotation = lerp_angle(rotation, want_rot, clampf(dt * (3.0 if kind == "train" else 1.6), 0.0, 1.0))
	velocity = (global_position - old) / maxf(dt, 0.001)
	match kind:
		"plane":
			# Off the runway after a run-up, doon again at the end.
			if left < _climb:
				alt = clampf(left / _climb, 0.0, 1.0)
			elif s > 450.0:
				alt = clampf((s - 450.0) / 600.0, 0.0, 1.0)
		"heli":
			if left < _climb:
				alt = clampf(left / _climb, 0.0, 1.0)
			elif s > 1.0:
				alt = minf(1.0, alt + dt * 0.35)
	if s >= total - 0.5 and speed <= 2.5:
		done = true
		speed = 0.0
		velocity = Vector2.ZERO
		finished.emit()


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	match kind:
		"train":
			_draw_train()
		"plane":
			_draw_plane()
		"heli":
			_draw_heli()


func _draw_train() -> void:
	# Three carriages following the track behind the front one.
	var navy := Color(0.08, 0.16, 0.38)
	var gap := 21.0
	for i in 3:
		var smp := sample(s - i * gap)
		var p: Vector2 = to_local(smp[0])
		var ang: float = float(smp[1]) - rotation
		draw_set_transform(p, ang, Vector2.ONE)
		draw_rect(Rect2(-10.0, -1.6, 20.0, 3.2), Color(0, 0, 0, 0.3))
		draw_rect(Rect2(-10.0, -1.45, 19.6, 2.9), navy)
		draw_rect(Rect2(-9.0, -1.45, 17.6, 0.35), Color(0.92, 0.92, 0.95))     # white band
		draw_rect(Rect2(-9.0, 1.1, 17.6, 0.35), Color(0.92, 0.92, 0.95))
		draw_rect(Rect2(-8.5, -0.7, 16.6, 1.4), Color(0.6, 0.65, 0.72))         # roof
		if i == 0:
			draw_rect(Rect2(8.6, -1.45, 1.2, 2.9), Color(0.95, 0.8, 0.15))       # yellow nose
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_plane() -> void:
	var sc := 1.0 + alt * 0.6
	# Shadow drifts away as it climbs.
	var sh := Vector2(4.0, 6.0) * alt * 6.0
	_plane_shape(sh, 1.0, Color(0, 0, 0, 0.25 * (1.0 - alt * 0.5)))
	_plane_shape(Vector2.ZERO, sc, Color(0.95, 0.95, 0.97))


func _plane_shape(off: Vector2, sc: float, col: Color) -> void:
	draw_set_transform(off.rotated(-rotation), 0.0, Vector2(sc, sc))
	draw_rect(Rect2(-9.0, -1.1, 18.0, 2.2), col)                                  # fuselage
	draw_colored_polygon(PackedVector2Array([Vector2(2, -1), Vector2(-2, -11), Vector2(-4.5, -11), Vector2(-2, -1)]), col)
	draw_colored_polygon(PackedVector2Array([Vector2(2, 1), Vector2(-2, 11), Vector2(-4.5, 11), Vector2(-2, 1)]), col)
	draw_colored_polygon(PackedVector2Array([Vector2(-7, -0.6), Vector2(-9.5, -4), Vector2(-10.5, -4), Vector2(-9, -0.6)]), col)
	draw_colored_polygon(PackedVector2Array([Vector2(-7, 0.6), Vector2(-9.5, 4), Vector2(-10.5, 4), Vector2(-9, 0.6)]), col)
	if col.a > 0.5:
		draw_rect(Rect2(-9.0, -0.3, 18.0, 0.6), Color(0.1, 0.35, 0.7))              # livery stripe
		draw_circle(Vector2(8.6, 0), 1.0, Color(0.1, 0.35, 0.7))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_heli() -> void:
	var sc := 1.8 + alt * 0.8
	var sh := Vector2(3.0, 4.0) * alt * 6.0
	for pass_i in 2:
		var off := sh.rotated(-rotation) if pass_i == 0 else Vector2.ZERO
		var col := Color(0, 0, 0, 0.25) if pass_i == 0 else Color(0.85, 0.12, 0.12)
		var k := 1.8 if pass_i == 0 else sc
		draw_set_transform(off, 0.0, Vector2(k, k))
		draw_circle(Vector2(1.0, 0), 2.0, col)
		draw_rect(Rect2(-7.0, -0.35, 7.0, 0.7), col)
		draw_rect(Rect2(-7.4, -1.4, 0.8, 2.8), col)
		if pass_i == 1:
			draw_circle(Vector2(2.2, 0), 0.9, Color(0.5, 0.75, 0.95))
			var a := Time.get_ticks_msec() * 0.03
			for j in 2:
				var d := Vector2.from_angle(a + j * PI * 0.5) * 6.0
				draw_line(Vector2(0.5, 0) - d, Vector2(0.5, 0) + d, Color(0.15, 0.15, 0.15, 0.8), 0.35)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
