class_name Tins
extends Node2D
## Forty tins o' tablet hidden aboot the toon, aff the main drag. Each yin's
## worth a few quid; every ten found brings a wee extra, an' finding the lot
## makes Mick the Tablet King. Found tins are kept in Game.flags["tins"].

const COUNT := 40
const SEED := 1941

var spots := PackedVector2Array()
var _bob := 0.0


func _ready() -> void:
	z_index = 4
	z_as_relative = false
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var tries := 0
	var n := RoadNet.nodes.size()
	while spots.size() < COUNT and tries < 6000 and n > 0:
		tries += 1
		var p := RoadNet.nodes[rng.randi() % n]
		var far := true
		for q in spots:
			if q.distance_to(p) < 700.0:
				far = false
				break
		if not far:
			continue
		var hit := RoadNet.nearest(p, 15.0, false)
		if hit.is_empty() or RoadNet.e_cls[hit[0]] == 0:
			continue
		spots.append(RoadNet.pavement_point(hit[0], hit[1], 1 if rng.randf() < 0.5 else -1))


static func found() -> Array:
	return Game.flags.get("tins", [])


static func found_count() -> int:
	return found().size()


func is_found(i: int) -> bool:
	for v in found():
		if int(v) == i:
			return true
	return false


## Where's the nearest yin Mick hasnae got? (Vector2.INF if he's got them all.)
func nearest_left(from: Vector2) -> Vector2:
	var best := Vector2.INF
	for i in spots.size():
		if is_found(i):
			continue
		if best == Vector2.INF or spots[i].distance_to(from) < best.distance_to(from):
			best = spots[i]
	return best


func _process(dt: float) -> void:
	_bob += dt
	var m = Game.player
	if m == null or (Game.main and Game.main.era != ""):
		return
	var cam: Vector2 = Game.main.camera.global_position
	var mp: Vector2 = m.global_position
	var near_any := false
	for i in spots.size():
		var d := spots[i].distance_to(cam)
		if d < 70.0 and not is_found(i):
			near_any = true
			if spots[i].distance_to(mp) < 2.2:
				_collect(i)
	if near_any:
		queue_redraw()


func _collect(i: int) -> void:
	var list: Array = found().duplicate()
	list.append(i)
	Game.flags["tins"] = list
	var n := list.size()
	Game.add_cash(250)
	Game.main.sfx("pickup")
	Game.hud.big("TABLET TIN %d/%d" % [n, COUNT], Color(1.0, 0.85, 0.3))
	match n:
		10:
			Game.hud.toast("Ten tins! Sugar rush: free body armour.", 4.0)
			Game.player.armour = 100.0
		20:
			Game.hud.toast("Twenty tins! Yer granny's proud. Here's £2,000.", 4.0)
			Game.add_cash(2000)
		30:
			Game.hud.toast("Thirty tins! Yer dentist's greetin'. Extra life.", 4.0)
			Game.lives += 1
		COUNT:
			Game.hud.toast("ALL FORTY! Mick Reid: Tablet King o' Glesga. £10,000 an' a dentist's appointment.", 6.0)
			Game.add_cash(10000)
			Game.add_behaviour(10.0)
		_:
			Game.hud.toast(["Pure sugar. Lovely.", "Aw, the good stuff.", "Granny's recipe, that.", "Dentist'll be buyin' a new motor.", "Tablet! Get it doon ye."][n % 5], 2.5)
	Game.save_game()
	queue_redraw()


func _draw() -> void:
	if Game.main == null or Game.main.era != "":
		return
	var cam: Vector2 = Game.main.camera.global_position
	for i in spots.size():
		var p := spots[i]
		if p.distance_to(cam) > 70.0 or is_found(i):
			continue
		var b := sin(_bob * 3.0 + i) * 0.12
		var c := p + Vector2(0, b)
		draw_circle(p + Vector2(0.25, 0.35), 0.5, Color(0, 0, 0, 0.3))
		draw_rect(Rect2(c - Vector2(0.45, 0.35), Vector2(0.9, 0.7)), Color(0.1, 0.25, 0.55))
		draw_rect(Rect2(c - Vector2(0.4, 0.3), Vector2(0.8, 0.6)), Color(0.85, 0.15, 0.2))
		draw_rect(Rect2(c - Vector2(0.4, 0.08), Vector2(0.8, 0.16)), Color(0.95, 0.85, 0.4))
		var g := 0.5 + 0.5 * sin(_bob * 5.0 + i * 2.0)
		draw_circle(c + Vector2(-0.25, -0.2), 0.07 + 0.08 * g, Color(1, 1, 1, 0.8 * g))
		draw_arc(c, 0.9 + 0.2 * g, 0.0, TAU, 16, Color(1.0, 0.85, 0.3, 0.35 * g), 0.08)
