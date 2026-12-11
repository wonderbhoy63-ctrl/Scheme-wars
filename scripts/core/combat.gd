class_name Combat
extends RefCounted
## Shared fighting code for the player, pedestrians and the polis.
## Anything that can be hurt has take_hit(amount, from_pos, attacker, kind).
## kinds: "punch", "melee", "bullet", "car", "fall".

const LAYER_WORLD := 1
const LAYER_VEHICLES := 2
const LAYER_PEOPLE := 4


## Melee: hit the best target in an arc in front of `who`. Returns the target or null.
static func melee(who: Node3D, fwd: Vector3, reach: float, damage: float, kind: String) -> Node:
	var best: Node = null
	var best_d := reach
	var pos := who.global_position
	for group in ["npc", "player"]:
		for n in who.get_tree().get_nodes_in_group(group):
			if n == who or not (n is Node3D) or not n.has_method("take_hit"):
				continue
			if n.get("dead") == true:
				continue
			var to: Vector3 = (n as Node3D).global_position - pos
			to.y = 0.0
			var d := to.length()
			if d > best_d:
				continue
			if d > 0.9 and to.normalized().dot(fwd) < 0.2:
				continue
			best = n
			best_d = d
	if best:
		best.take_hit(damage, pos, who, kind)
	return best


## Hitscan shot from `from` along `dir`. Returns [hit_position, collider or null].
static func shoot(world: World3D, from: Vector3, dir: Vector3, reach: float, exclude: Array) -> Array:
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, LAYER_WORLD | LAYER_VEHICLES | LAYER_PEOPLE, exclude)
	var hit := world.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return [from + dir * reach, null]
	return [hit.position, hit.collider]


## Fire one weapon "trigger pull" (all pellets) and apply damage.
static func fire(shooter: Node3D, muzzle: Vector3, aim_dir: Vector3, weapon_id: String, exclude: Array) -> void:
	var w: Dictionary = WeaponData.TYPES[weapon_id]
	var world := shooter.get_world_3d()
	var tree := shooter.get_tree()
	for k in int(w.get("pellets", 1)):
		var spread: float = w.spread
		var d := (aim_dir + Vector3(randf_range(-spread, spread), randf_range(-spread, spread) * 0.6, randf_range(-spread, spread))).normalized()
		var res := shoot(world, muzzle, d, w.range, exclude)
		var hit_pos: Vector3 = res[0]
		var col = res[1]
		tracer(tree, muzzle, hit_pos)
		if col and col.has_method("take_hit"):
			col.take_hit(w.damage, muzzle, shooter, "bullet")
			puff(tree, hit_pos, Color(0.55, 0.02, 0.02))
		elif col is Vehicle:
			(col as Vehicle).take_damage(w.damage * 0.5)
			puff(tree, hit_pos, Color(1.0, 0.8, 0.3))
		elif col:
			puff(tree, hit_pos, Color(0.6, 0.6, 0.6))
	flash(tree, muzzle)
	if Game.audio:
		Game.audio.play_at(w.get("sound", "pistol"), muzzle, 4.0, randf_range(0.95, 1.05))
	# Everyone nearby hears it.
	Events.gunshot.emit(muzzle, shooter)


static func _unshaded(c: Color, add := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if add:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static var _tracer_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D


static func tracer(tree: SceneTree, a: Vector3, b: Vector3) -> void:
	if _tracer_mat == null:
		_tracer_mat = _unshaded(Color(1.0, 0.85, 0.5, 0.8))
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var len := a.distance_to(b)
	if len < 0.2:
		return
	bm.size = Vector3(0.025, 0.025, len)
	mi.mesh = bm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tree.root.add_child(mi)
	mi.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	tree.create_timer(0.05).timeout.connect(mi.queue_free)


static func flash(tree: SceneTree, at: Vector3) -> void:
	if _flash_mat == null:
		_flash_mat = _unshaded(Color(1.0, 0.75, 0.3, 0.9))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.75, 0.4)
	l.light_energy = 3.0
	l.omni_range = 6.0
	tree.root.add_child(l)
	l.global_position = at
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	mi.mesh = sm
	mi.material_override = _flash_mat
	l.add_child(mi)
	tree.create_timer(0.06).timeout.connect(l.queue_free)


## A small puff of particles (blood, sparks or dust).
static func puff(tree: SceneTree, at: Vector3, col: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 10
	p.lifetime = 0.5
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 3.0
	p.gravity = Vector3(0, -6, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var q := SphereMesh.new()
	q.radius = 0.04
	q.height = 0.08
	q.radial_segments = 4
	q.rings = 2
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.mesh = q
	tree.root.add_child(p)
	p.global_position = at
	tree.create_timer(1.0).timeout.connect(p.queue_free)
