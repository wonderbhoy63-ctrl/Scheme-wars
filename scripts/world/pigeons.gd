class_name Pigeons
extends Node3D
## Pigeons: wee flocks pecking about on the pavements outside shops. Walk (or
## drive) at them and they clatter off into the sky, then a new flock lands
## somewhere else round Mick.

const MAX_FLOCKS := 5
const PER_FLOCK := 7

var _flocks: Array = []      # {centre, birds: Array[Dictionary], scared, t}
var _rng := RandomNumberGenerator.new()
var _check := 0.0
var _body_mesh: Mesh
var _wing_mesh: BoxMesh
var _mats: Array = []


func _ready() -> void:
	_rng.randomize()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sph := SphereMesh.new()
	sph.radial_segments = 6
	sph.rings = 4
	sph.radius = 0.5
	sph.height = 1.0
	st.set_color(Color(1, 1, 1))
	st.append_from(sph, 0, Transform3D(Basis.from_scale(Vector3(0.16, 0.15, 0.26)), Vector3(0, 0.13, 0)))   # body
	st.set_color(Color(0.75, 0.75, 0.8))
	st.append_from(sph, 0, Transform3D(Basis.from_scale(Vector3(0.09, 0.1, 0.1)), Vector3(0, 0.26, -0.12)))  # head
	st.set_color(Color(0.45, 0.6, 0.5))
	st.append_from(sph, 0, Transform3D(Basis.from_scale(Vector3(0.1, 0.08, 0.08)), Vector3(0, 0.2, -0.08)))  # green neck sheen
	st.set_color(Color(0.6, 0.62, 0.66))
	st.append_from(sph, 0, Transform3D(Basis.from_scale(Vector3(0.1, 0.03, 0.16)), Vector3(0, 0.12, 0.17)))  # tail
	st.generate_normals()
	_body_mesh = st.commit()
	_wing_mesh = BoxMesh.new()
	_wing_mesh.size = Vector3(0.22, 0.015, 0.14)
	for c in [Color(0.48, 0.5, 0.56), Color(0.4, 0.42, 0.47), Color(0.6, 0.6, 0.62), Color(0.3, 0.3, 0.32), Color(0.75, 0.72, 0.68)]:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_color = c
		m.roughness = 0.9
		_mats.append(m)


func _process(dt: float) -> void:
	if Game.player == null or Game.city == null:
		return
	var pp: Vector3 = Game.player.global_position
	_check -= dt
	if _check <= 0.0:
		_check = 1.5
		_cull_and_spawn(pp)
	for f in _flocks:
		_update_flock(f, dt, pp)


func _cull_and_spawn(pp: Vector3) -> void:
	for f in _flocks.duplicate():
		var fd: Dictionary = f
		var far := (fd.centre as Vector3).distance_to(pp) > 140.0
		if far or (fd.scared and fd.t > 9.0):
			for b in fd.birds:
				(b.node as Node3D).queue_free()
			_flocks.erase(f)
	if _flocks.size() >= MAX_FLOCKS:
		return
	var shops: Array = Game.city.shops_within(pp, 110.0)
	if shops.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	for attempt in 3:
		var sp: Array = shops[_rng.randi() % shops.size()]
		var base: Vector3 = sp[0]
		var d := base.distance_to(pp)
		if d < 25.0:
			continue
		if cam and d < 70.0 and cam.is_position_in_frustum(base):
			continue
		var clash := false
		for f in _flocks:
			if (f.centre as Vector3).distance_to(base) < 20.0:
				clash = true
		if clash:
			continue
		_spawn_flock(base)
		return


func _spawn_flock(c: Vector3) -> void:
	var flock := {"centre": c, "birds": [], "scared": false, "t": 0.0}
	var n := _rng.randi_range(3, PER_FLOCK)
	for i in n:
		var node := Node3D.new()
		add_child(node)
		var body := MeshInstance3D.new()
		body.mesh = _body_mesh
		body.material_override = _mats[_rng.randi() % _mats.size()]
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(body)
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			w.mesh = _wing_mesh
			w.material_override = body.material_override
			w.position = Vector3(side * 0.12, 0.17, 0.02)
			w.visible = false
			node.add_child(w)
			wings.append(w)
		var p := c + Vector3(_rng.randf_range(-2.5, 2.5), 0.0, _rng.randf_range(-2.5, 2.5))
		node.position = Vector3(p.x, 0.02, p.z)
		node.rotation.y = _rng.randf() * TAU
		(flock.birds as Array).append({"node": node, "body": body, "wings": wings, "goal": node.position,
			"wait": _rng.randf() * 2.0, "peck": _rng.randf() * 3.0, "vel": Vector3.ZERO, "flap": _rng.randf() * TAU})
	_flocks.append(flock)


func _threat(c: Vector3, pp: Vector3) -> bool:
	if c.distance_to(pp) < 4.5:
		return true
	var v = Game.player.vehicle
	if v and (v as Node3D).global_position.distance_to(c) < 9.0:
		return true
	return false


func _update_flock(f: Dictionary, dt: float, pp: Vector3) -> void:
	f.t += dt
	if not f.scared:
		for b in f.birds:
			if _threat((b.node as Node3D).position, pp):
				f.scared = true
				f.t = 0.0
				if Game.audio:
					Game.audio.play_at("flap", f.centre, -4.0)
				for bb in f.birds:
					var away: Vector3 = ((bb.node as Node3D).position - pp)
					away.y = 0.0
					away = away.normalized() if away.length() > 0.01 else Vector3.FORWARD
					bb.vel = away * _rng.randf_range(3.0, 5.0) + Vector3(0, _rng.randf_range(3.5, 5.0), 0)
					for w in bb.wings:
						(w as Node3D).visible = true
				break
	for b in f.birds:
		var node: Node3D = b.node
		if f.scared:
			b.vel += Vector3(0, 1.2, 0) * dt
			node.position += b.vel * dt
			var hv := Vector3(b.vel.x, 0, b.vel.z)
			if hv.length() > 0.1:
				node.rotation.y = atan2(hv.x, hv.z) + PI
			b.flap += dt * 22.0
			var a := sin(b.flap) * 0.9
			(b.wings[0] as Node3D).rotation.z = a
			(b.wings[1] as Node3D).rotation.z = -a
			continue
		# On the ground: wander, stop, peck.
		b.wait -= dt
		var to: Vector3 = b.goal - node.position
		to.y = 0.0
		if to.length() > 0.08:
			var step := to.normalized() * minf(to.length(), 0.45 * dt)
			node.position += step
			node.rotation.y = atan2(step.x, step.z) + PI
			(b.body as Node3D).position.y = absf(sin(f.t * 14.0 + b.flap)) * 0.02
		elif b.wait <= 0.0:
			b.wait = _rng.randf_range(0.8, 3.5)
			b.goal = (f.centre as Vector3) + Vector3(_rng.randf_range(-3.0, 3.0), 0.0, _rng.randf_range(-3.0, 3.0))
			b.goal.y = 0.02
		# Head-bob peck.
		b.peck -= dt
		if b.peck < 0.0:
			b.peck = _rng.randf_range(0.6, 2.5)
		(b.body as Node3D).rotation.x = -0.45 if b.peck < 0.18 else 0.0
