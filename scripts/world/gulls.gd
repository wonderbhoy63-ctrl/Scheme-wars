class_name Gulls
extends Node3D
## Seagulls: wheeling about over Mick's head, gliding and flapping, louder and
## more of them near the river. (They're after yer chips.)

var _birds: Array = []
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.92, 0.92, 0.9)
	white.roughness = 0.9
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.55, 0.57, 0.6)
	grey.roughness = 0.9
	for i in 7:
		var b := Node3D.new()
		add_child(b)
		var body := MeshInstance3D.new()
		var cm := CapsuleMesh.new()
		cm.radius = 0.09
		cm.height = 0.5
		body.mesh = cm
		body.rotation.x = PI * 0.5
		body.material_override = white
		b.add_child(body)
		var wings: Array = []
		for side in [-1.0, 1.0]:
			var piv := Node3D.new()
			piv.position = Vector3(side * 0.06, 0.02, 0.0)
			b.add_child(piv)
			var w := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.55, 0.02, 0.18)
			w.mesh = bm
			w.position = Vector3(side * 0.28, 0, 0)
			w.material_override = grey
			piv.add_child(w)
			wings.append(piv)
		_birds.append({
			"node": b, "wings": wings,
			"r": _rng.randf_range(14.0, 45.0), "h": _rng.randf_range(14.0, 32.0),
			"a": _rng.randf() * TAU, "spd": _rng.randf_range(0.12, 0.3) * (1.0 if _rng.randf() < 0.5 else -1.0),
			"flap": _rng.randf() * TAU, "off": Vector3(_rng.randf_range(-20, 20), 0, _rng.randf_range(-20, 20)),
		})


func _process(dt: float) -> void:
	if Game.player == null:
		return
	_t += dt
	var night: float = Game.night_factor()
	visible = night < 0.8
	if not visible:
		return
	var c: Vector3 = Game.player.global_position
	for b in _birds:
		b.a += b.spd * dt
		var n: Node3D = b.node
		var p: Vector3 = c + b.off + Vector3(cos(b.a) * b.r, b.h + sin(_t * 0.4 + b.r) * 2.0, sin(b.a) * b.r)
		# Drift the circle centre slowly so they don't look pinned to Mick.
		b.off = b.off.lerp(Vector3.ZERO, dt * 0.02)
		var vel := p - n.global_position
		n.global_position = p
		if vel.length() > 0.01 and absf(vel.normalized().y) < 0.98:
			n.look_at(p + vel, Vector3.UP)
			n.rotate_object_local(Vector3.FORWARD, -0.35 * signf(b.spd))
		# Flap for a bit, then glide.
		var flapping: bool = sin(_t * 0.5 + b.r) > 0.3
		b.flap += dt * (9.0 if flapping else 0.0)
		var ang: float = sin(b.flap) * 0.6 if flapping else 0.08
		b.wings[0].rotation.z = ang
		b.wings[1].rotation.z = -ang
