class_name WeaponData
extends RefCounted
## Weapon definitions as data (tune here). Melee weapons hit in an arc in
## front; guns are hitscan with spread. damage is per hit (per pellet for the
## shotgun). rate = seconds between attacks. heat = how much a witnessed use
## adds to the wanted level (see WantedSystem).

const ORDER := ["fists", "bottle", "knife", "bat", "pistol", "shotgun", "smg"]

const TYPES := {
	"fists":   {"name": "Fists", "melee": true, "damage": 12.0, "range": 1.9, "rate": 0.45, "heat": 1},
	"bottle":  {"name": "Girder Bottle", "melee": true, "damage": 22.0, "range": 2.0, "rate": 0.6, "heat": 1, "breaks": true},
	"knife":   {"name": "Stanley Knife", "melee": true, "damage": 38.0, "range": 1.8, "rate": 0.5, "heat": 2},
	"bat":     {"name": "Baseball Bat", "melee": true, "damage": 30.0, "range": 2.3, "rate": 0.75, "heat": 1},
	"pistol":  {"name": "Pistol", "melee": false, "damage": 28.0, "range": 60.0, "rate": 0.32, "clip": 12, "spread": 0.025, "pellets": 1, "heat": 2, "sound": "pistol", "price": 400, "ammo_price": 60},
	"shotgun": {"name": "Shotgun", "melee": false, "damage": 14.0, "range": 28.0, "rate": 0.95, "clip": 6, "spread": 0.12, "pellets": 8, "heat": 2, "sound": "shotgun", "price": 900, "ammo_price": 90},
	"smg":     {"name": "SMG", "melee": false, "damage": 16.0, "range": 45.0, "rate": 0.09, "clip": 30, "spread": 0.06, "pellets": 1, "heat": 3, "sound": "smg", "price": 1500, "ammo_price": 120},
}


static func is_gun(id: String) -> bool:
	return TYPES.has(id) and not TYPES[id].melee


static func _m(c: Color, metal := 0.2, rough := 0.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _box(p: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	p.add_child(mi)
	return mi


## Small model held in the right hand. Local -Z points along the forearm's
## "forward" when the arm is raised, so guns point at the target when aiming.
static func build_model(id: String) -> Node3D:
	var root := Node3D.new()
	var black := _m(Color(0.06, 0.06, 0.07), 0.7, 0.35)
	match id:
		"bottle":
			var glass := _m(Color(0.95, 0.45, 0.05), 0.1, 0.1)
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.025
			cyl.bottom_radius = 0.035
			cyl.height = 0.26
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = glass
			mi.position = Vector3(0, -0.1, 0)
			root.add_child(mi)
		"knife":
			_box(root, Vector3(0.025, 0.1, 0.025), Vector3(0, -0.02, 0), _m(Color(0.9, 0.75, 0.1), 0.0, 0.6))
			_box(root, Vector3(0.008, 0.09, 0.03), Vector3(0, -0.11, 0), _m(Color(0.8, 0.8, 0.85), 0.9, 0.2))
		"bat":
			var wood := _m(Color(0.6, 0.42, 0.22), 0.0, 0.6)
			var cyl2 := CylinderMesh.new()
			cyl2.top_radius = 0.02
			cyl2.bottom_radius = 0.045
			cyl2.height = 0.85
			var mb := MeshInstance3D.new()
			mb.mesh = cyl2
			mb.material_override = wood
			mb.position = Vector3(0, -0.38, 0)
			root.add_child(mb)
		"pistol":
			_box(root, Vector3(0.035, 0.11, 0.05), Vector3(0, -0.03, 0.0), black)
			_box(root, Vector3(0.035, 0.04, 0.2), Vector3(0, 0.03, -0.07), black).rotation.x = 0.0
			root.rotation.x = -PI * 0.5
		"shotgun":
			_box(root, Vector3(0.05, 0.06, 0.75), Vector3(0, 0.0, -0.25), _m(Color(0.25, 0.25, 0.27), 0.8, 0.3))
			_box(root, Vector3(0.06, 0.1, 0.3), Vector3(0, -0.04, 0.2), _m(Color(0.4, 0.25, 0.12), 0.0, 0.6))
			root.rotation.x = -PI * 0.5
		"smg":
			_box(root, Vector3(0.05, 0.1, 0.38), Vector3(0, 0.0, -0.1), black)
			_box(root, Vector3(0.03, 0.16, 0.04), Vector3(0, -0.1, -0.08), black)
			root.rotation.x = -PI * 0.5
	return root
