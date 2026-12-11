class_name Pickup
extends Node3D
## Something lying on the ground: cash, a weapon (with ammo), Girder (health)
## or armour. Walk over it to pick it up.

var what := "cash"
var amount := 0
var _t := 0.0


static func spawn(parent: Node, pos: Vector3, p_what: String, p_amount: int) -> Pickup:
	var p := Pickup.new()
	p.what = p_what
	p.amount = p_amount
	parent.add_child(p)
	p.global_position = Vector3(pos.x, 0.0, pos.z)
	return p


func _ready() -> void:
	var col := Color(0.2, 0.9, 0.3)
	var node: Node3D
	if WeaponData.TYPES.has(what):
		node = WeaponData.build_model(what)
		node.scale = Vector3.ONE * 2.0
		col = Color(1.0, 0.8, 0.2)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.3, 0.15, 0.2) if what == "cash" else Vector3(0.25, 0.4, 0.25)
		mi.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = {"cash": Color(0.3, 0.7, 0.3), "health": Color(0.95, 0.5, 0.05), "armour": Color(0.2, 0.3, 0.8)}.get(what, Color.WHITE)
		mi.material_override = m
		node = mi
	node.position.y = 0.5
	add_child(node)
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.8
	l.omni_range = 2.5
	l.position.y = 0.6
	add_child(l)


func _process(dt: float) -> void:
	_t += dt
	rotation.y = _t * 1.5
	if Game.player == null or Game.player.dead or Game.player.vehicle:
		return
	if global_position.distance_to(Game.player.global_position) < 1.3:
		_collect()


func _collect() -> void:
	match what:
		"cash":
			Game.add_cash(amount)
			Events.notify.emit("+£%d" % amount, 1.5)
		"health":
			Game.player.heal(40.0)
			Events.notify.emit("Girder! Made fae girders.", 1.5)
		"armour":
			Game.player.armour = 100.0
			Events.notify.emit("Body armour", 1.5)
		_:
			if Game.player.has_method("give_weapon"):
				Game.player.give_weapon(what, amount)
	if Game.audio:
		Game.audio.play("pickup")
	queue_free()
