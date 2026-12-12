class_name Crate
extends Node2D
## A wee crate lying in the street. Walk or drive over it to grab what's inside:
## guns, armour, a can of Girder, a better multiplier, an extra life, a bung for
## the polis, or a RAMMY! (knock doon as many as ye can against the clock).

const KINDS := {
	"pistol": {"label": "P", "col": Color(0.45, 0.45, 0.5), "w": 30},
	"smg": {"label": "U", "col": Color(0.35, 0.35, 0.4), "w": 18},
	"shotgun": {"label": "S", "col": Color(0.5, 0.35, 0.2), "w": 14},
	"rocket": {"label": "R", "col": Color(0.4, 0.45, 0.25), "w": 6},
	"flamer": {"label": "F", "col": Color(0.85, 0.35, 0.05), "w": 7},
	"armour": {"label": "A", "col": Color(0.2, 0.35, 0.75), "w": 12},
	"girder": {"label": "G", "col": Color(0.95, 0.5, 0.05), "w": 14},
	"cash": {"label": "£", "col": Color(0.2, 0.6, 0.25), "w": 12},
	"bribe": {"label": "B", "col": Color(0.9, 0.9, 0.95), "w": 6},
	"multi": {"label": "x", "col": Color(0.9, 0.75, 0.1), "w": 3},
	"life": {"label": "1UP", "col": Color(0.9, 0.2, 0.5), "w": 2},
	"rammy": {"label": "!", "col": Color(0.85, 0.05, 0.05), "w": 3},
}
const AMMO := {"pistol": 30, "smg": 120, "shotgun": 16, "rocket": 5, "flamer": 160}

var kind := "pistol"


static func roll(rng: RandomNumberGenerator) -> String:
	var total := 0
	for k in KINDS:
		total += int(KINDS[k].w)
	var r := rng.randi() % total
	for k in KINDS:
		r -= int(KINDS[k].w)
		if r < 0:
			return k
	return "pistol"


func _ready() -> void:
	add_to_group("crates")
	z_index = 1


func _physics_process(_dt: float) -> void:
	var m = Game.player
	if m == null or m.dead or m.riding:
		return
	var reach := 3.0 if m.car else 1.3
	if m.global_position.distance_to(global_position) < reach:
		if kind == "rammy" and (Game.frenzy_t > 0.0 or Game.mission != null):
			return
		_grab(m)
		queue_free()


func _grab(m: Mick) -> void:
	Game.main.sfx("pickup")
	var at := global_position
	match kind:
		"pistol", "smg", "shotgun", "rocket", "flamer":
			m.weapons[kind] = int(m.weapons.get(kind, 0)) + int(AMMO[kind])
			if m.car == null or m.weapon == "fists":
				m.weapon = kind
			Game.hud.popup(at, String(Mick.GUN_NAMES[kind]).to_upper(), Color(0.9, 0.9, 1))
		"armour":
			m.armour = 100.0
			Game.hud.popup(at, "ARMOUR", Color(0.5, 0.7, 1))
		"girder":
			m.health = m.max_health
			Game.hud.popup(at, "GIRDER! Full health", Color(1, 0.6, 0.1))
		"cash":
			Game.award(Game.rng.randi_range(5, 20) * 10, at, "broon envelope")
		"bribe":
			if Game.wanted_level > 0:
				Game.clear_wanted()
				Game.hud.popup(at, "BUNG: the polis look the other way", Color(1, 1, 1))
			else:
				Game.award(50, at, "spare bung")
		"multi":
			Game.bump_multiplier()
			Game.hud.popup(at, "MULTIPLIER x%d" % Game.multiplier, Color(1, 0.85, 0.2))
		"life":
			Game.lives += 1
			Game.hud.popup(at, "EXTRA LIFE", Color(1, 0.4, 0.7))
		"rammy":
			Game.main.start_frenzy()


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var c: Color = KINDS[kind].col
	var bob := sin(Time.get_ticks_msec() * 0.006 + position.x) * 0.08
	draw_rect(Rect2(-0.38 + 0.12, -0.38 + 0.15, 0.76, 0.76), Color(0, 0, 0, 0.3))
	draw_rect(Rect2(-0.42, -0.42 + bob, 0.84, 0.84), c.darkened(0.35))
	draw_rect(Rect2(-0.34, -0.34 + bob, 0.68, 0.68), c)
	draw_line(Vector2(-0.34, -0.34 + bob), Vector2(0.34, 0.34 + bob), c.darkened(0.25), 0.06)
	draw_line(Vector2(0.34, -0.34 + bob), Vector2(-0.34, 0.34 + bob), c.darkened(0.25), 0.06)
	var lbl: String = KINDS[kind].label
	draw_set_transform(Vector2(0, bob), 0, Vector2(0.022, 0.022))
	draw_string(ThemeDB.fallback_font, Vector2(-40, 10), lbl, HORIZONTAL_ALIGNMENT_CENTER, 80, 30 if lbl.length() < 3 else 20, Color.WHITE)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
