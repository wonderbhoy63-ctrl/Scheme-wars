class_name Birds
extends Node2D
## Glasgow's real residents: seagulls and pigeons. They loaf about on the
## pavements round the camera, peck at chips, and scatter when Mick or a motor
## comes near. Now and then a gull flies over (ye see its shadow first).

const MAX_GROUND := 14

var _birds: Array = []     # {p, v, gull, state: "ground"|"fly", t, peck}
var _rng := RandomNumberGenerator.new()
var _spawn_t := 0.0


func _ready() -> void:
	_rng.randomize()
	z_index = 8
	z_as_relative = false


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null or Game.player == null or Game.map == null:
		return
	var c := cam.get_screen_center_position()
	var half := get_viewport_rect().size / cam.zoom * 0.5
	var era: String = Game.main.era if Game.main else ""
	_spawn_t -= dt
	if _spawn_t <= 0.0 and era == "":
		_spawn_t = 0.6
		var ground := 0
		for b in _birds:
			if b.state == "ground":
				ground += 1
		if ground < MAX_GROUND and Game.night() < 0.6:
			_spawn_ground(c, half)
		if _rng.randf() < 0.08:
			_spawn_flyover(c, half)
	var movers: Array = [Game.player]
	if Game.player.car:
		movers.append(Game.player.car)
	for b in _birds:
		b.t += dt
		if b.state == "ground":
			b.peck = fmod(b.peck + dt * (2.0 + _rng.randf()), 1.0)
			if _rng.randf() < dt * 0.3:
				b.p += Vector2.from_angle(_rng.randf() * TAU) * 0.4
			for mv in movers:
				var d: float = (mv as Node2D).global_position.distance_to(b.p)
				var fast: bool = mv is Car and absf((mv as Car).speed) > 3.0
				if d < (7.0 if fast else 3.2):
					b.state = "fly"
					b.v = ((b.p - (mv as Node2D).global_position).normalized() + Vector2(_rng.randf_range(-0.4, 0.4), -0.6)).normalized() * _rng.randf_range(7.0, 11.0)
					b.t = 0.0
					break
		else:
			b.p += b.v * dt
	# Tidy away anything far off screen.
	var keep: Array = []
	for b in _birds:
		if b.p.distance_to(c) < half.length() * 1.6 + 20.0:
			keep.append(b)
	_birds = keep
	queue_redraw()


func _spawn_ground(c: Vector2, half: Vector2) -> void:
	var at := c + Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y)) * 0.9
	var hit := RoadNet.nearest(at, 30.0, false)
	if hit.is_empty():
		return
	var p := RoadNet.pavement_point(hit[0], hit[1], 1 if _rng.randf() < 0.5 else -1)
	if Game.map.in_building(p) or Game.map.is_water(p) or p.distance_to(Game.player.global_position) < 8.0:
		return
	# Pigeons come in wee gangs; gulls in ones and twos, mostly near the river.
	var gull := _rng.randf() < 0.4
	var n := _rng.randi_range(1, 2) if gull else _rng.randi_range(2, 5)
	for k in n:
		_birds.append({"p": p + Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2)), "v": Vector2.ZERO, "gull": gull, "state": "ground", "t": 0.0, "peck": _rng.randf()})


func _spawn_flyover(c: Vector2, half: Vector2) -> void:
	var dir := Vector2.from_angle(_rng.randf() * TAU)
	var start := c - dir * (half.length() + 10.0) + dir.orthogonal() * _rng.randf_range(-half.y, half.y)
	_birds.append({"p": start, "v": dir * _rng.randf_range(9.0, 13.0), "gull": true, "state": "fly", "t": 0.0, "peck": 0.0})


func _draw() -> void:
	for b in _birds:
		var p: Vector2 = b.p
		var gull: bool = b.gull
		var body := Color(0.94, 0.94, 0.92) if gull else Color(0.5, 0.52, 0.58)
		var wing := Color(0.62, 0.66, 0.7) if gull else Color(0.4, 0.42, 0.48)
		var sz := 0.34 if gull else 0.22
		if b.state == "ground":
			var head := Vector2(sz * 0.9, 0).rotated(float(int(p.x * 7.0) % 6))
			var bob := 0.06 * sin(float(b.peck) * TAU)
			draw_circle(p + Vector2(0.05, 0.07), sz * 0.9, Color(0, 0, 0, 0.25))
			draw_circle(p, sz, body)
			draw_circle(p - head * 0.25, sz * 0.7, wing)
			draw_circle(p + head * (1.0 + bob), sz * 0.45, body if gull else Color(0.35, 0.45, 0.42))
			if gull:
				draw_circle(p + head * (1.0 + bob) * 1.45, sz * 0.18, Color(0.95, 0.75, 0.1))
		else:
			# In the air: flapping wings, and a shadow on the ground below.
			var flap := sin(float(b.t) * 14.0)
			var d: Vector2 = (b.v as Vector2).normalized()
			var s := d.orthogonal()
			var alt := minf(float(b.t) * 3.0, 6.0) if b.v.length() < 10.0 or b.t < 2.0 else 6.0
			draw_circle(p + Vector2(alt * 0.3, alt * 0.45), sz * 0.8, Color(0, 0, 0, 0.18))
			var span := sz * (2.6 + 0.8 * flap)
			var wc := PackedColorArray([wing, wing, wing])
			draw_primitive(PackedVector2Array([p + d * sz, p + s * span - d * sz * 0.3, p - d * sz * 0.4]), wc, PackedVector2Array())
			draw_primitive(PackedVector2Array([p + d * sz, p - d * sz * 0.4, p - s * span - d * sz * 0.3]), wc, PackedVector2Array())
			draw_circle(p, sz * 0.55, body)
