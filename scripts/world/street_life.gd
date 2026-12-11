class_name StreetLife
extends Node3D
## Characters that belong to a place rather than wandering:
##  * pipers busking (Buchanan Street, Central Station, George Square, the Clyde)
##  * Big Issue sellers outside the shops
##  * ice cream vans in the parks, playing their (original) wee chime
## They appear when Mick is near, and everyone can be talked to with TALK.

const SPOTS := [
	# [kind, landmark, dx, dz]
	["piper", "george_square", -150.0, 40.0],     # foot of Buchanan Street
	["piper", "central_station", 30.0, -25.0],
	["piper", "george_square", 20.0, 30.0],
	["piper", "titan_crane", 40.0, 30.0],
	["piper", "kelvingrove", 0.0, 60.0],
	["big_issue", "central_station", -35.0, 20.0],
	["big_issue", "queen_street", 25.0, 30.0],
	["big_issue", "byres_road", 10.0, 40.0],
	["big_issue", "clydebank_station", 30.0, 25.0],
	["big_issue", "barrowland", 20.0, -20.0],
	["ice_cream", "kelvingrove", 60.0, 90.0],
	["ice_cream", "peoples_palace", -60.0, 40.0],
	["ice_cream", "dalmuir", 40.0, 60.0],
]
const RADIUS := 170.0

var _live := {}           # spot index -> {nodes: Array, audio}
var _check := 0.0
var _rng := RandomNumberGenerator.new()
var _pipes: AudioStreamWAV
var _chime: AudioStreamWAV


func _ready() -> void:
	_rng.randomize()
	_pipes = _make_pipes()
	_chime = _make_chime()


func _process(dt: float) -> void:
	_check -= dt
	if _check > 0.0 or Game.player == null or Game.city == null:
		return
	_check = 1.0
	var pp: Vector3 = Game.player.global_position
	var night: float = Game.night_factor() if Game.has_method("night_factor") else 0.0
	for i in SPOTS.size():
		var sp: Array = SPOTS[i]
		var at := _spot_pos(sp)
		if at == Vector3.INF:
			continue
		var d := at.distance_to(pp)
		# Buskers and vans pack up at night; sellers too.
		var want := d < RADIUS and night < 0.6
		if want and not _live.has(i):
			_spawn(i, sp, at)
		elif not want and _live.has(i) and d > RADIUS + 30.0 or (not want and _live.has(i) and night >= 0.6 and d > 40.0):
			_despawn(i)


var _spot_cache := {}


## Where a busker / seller / van stands. The rough spot is used for distance
## checks; the exact safe spot is only worked out (once) when Mick is near,
## because finding it means loading the ground there.
func _spot_pos(sp: Array) -> Vector3:
	var base: Vector3 = Game.city.landmark(sp[1])
	if base == Vector3.ZERO:
		return Vector3.INF
	var p := base + Vector3(float(sp[2]), 0, float(sp[3]))
	var key := "%s|%s|%s" % [sp[1], sp[2], sp[3]]
	if _spot_cache.has(key):
		return _spot_cache[key]
	if Game.player == null or p.distance_to(Game.player.global_position) > RADIUS + 20.0:
		return p
	var ok: Vector3 = Game.city.find_open_spot(p, 1.2, 40.0)
	_spot_cache[key] = ok
	return ok


func _spawn(i: int, sp: Array, at: Vector3) -> void:
	Game.step("street life %d" % i)
	var rec := {"nodes": [], "audio": null}
	match String(sp[0]):
		"piper":
			var n := _npc("piper", "PIPER", at)
			n.model.apply_look({"jacket": Color(0.08, 0.1, 0.2), "trousers": Color(0.1, 0.1, 0.1), "kilt": Color(0.55, 0.08, 0.1),
				"beard": _rng.randf() < 0.6, "hair": Color(0.5, 0.3, 0.15), "shoes": Color(0.05, 0.05, 0.05)})
			_add_pipes(n)
			var a := AudioStreamPlayer3D.new()
			a.stream = _pipes
			a.unit_size = 9.0
			a.max_distance = 120.0
			a.volume_db = -4.0
			a.position = Vector3(0, 1.6, 0)
			n.add_child(a)
			a.play(_rng.randf() * 10.0)
			rec.audio = a
			# An open case with coins in it.
			var case := MeshInstance3D.new()
			var cm := BoxMesh.new()
			cm.size = Vector3(0.5, 0.1, 0.8)
			case.mesh = cm
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.45, 0.05, 0.08)
			case.material_override = m
			Game.main.add_child(case)
			case.global_position = at + n.global_basis * Vector3(0, 0.05, -1.1)
			rec.nodes.append(case)
			rec.nodes.append(n)
		"big_issue":
			var n := _npc("big_issue", "BIG ISHOO", at)
			var look := CharacterModel.random_look("worker", _rng)
			look.vest = "hivis"
			look.jacket = Color(0.75, 0.08, 0.1)
			look.hat = "beanie"
			look.hat_col = Color(0.75, 0.08, 0.1)
			n.model.apply_look(look)
			rec.nodes.append(n)
		"ice_cream":
			var v := Game.main.spawner.spawn("van", at + Vector3(0, 0.4, 0), _rng.randf() * TAU) as Vehicle
			if v:
				v.locked = true
				_dress_van(v)
				var a2 := AudioStreamPlayer3D.new()
				a2.stream = _chime
				a2.unit_size = 10.0
				a2.max_distance = 150.0
				a2.volume_db = -6.0
				v.add_child(a2)
				a2.play()
				rec.audio = a2
				rec.nodes.append(v)
				var side := v.global_basis * Vector3(1.9, 0, 0.5)
				var man := _npc("ice_cream", "TONY", v.global_position + side)
				man.model.apply_look({"jacket": Color(0.95, 0.95, 0.95), "trousers": Color(0.2, 0.2, 0.25), "beard": false, "hair": Color(0.15, 0.1, 0.08)})
				man.look_at(man.global_position + side, Vector3.UP)
				rec.nodes.append(man)
	_live[i] = rec


func _npc(kind: String, name_: String, at: Vector3) -> NPC:
	var n := NPC.new()
	n.kind = kind
	n.display_name = name_
	n.model = CharacterModel.new()
	n.add_child(n.model)
	Game.main.add_child(n)
	n.global_position = at + Vector3(0, 0.05, 0)
	n.rotation.y = _rng.randf() * TAU
	n.walk_to = Vector3.INF
	n.add_to_group("street_life")
	return n


func _despawn(i: int) -> void:
	for nd in _live[i].nodes:
		if is_instance_valid(nd):
			# Never yank away a van Mick's driving.
			if nd is Vehicle and (nd as Vehicle).driver != null:
				continue
			(nd as Node).queue_free()
	_live.erase(i)


## Bagpipes: bag, chanter and three drones over the shoulder.
func _add_pipes(n: NPC) -> void:
	var root := Node3D.new()
	root.position = Vector3(0.12, 1.25, -0.12)
	n.model.add_child(root)
	var tartan := StandardMaterial3D.new()
	tartan.albedo_color = Color(0.5, 0.08, 0.1)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.05, 0.04, 0.03)
	var bag := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.16
	bm.height = 0.26
	bag.mesh = bm
	bag.material_override = tartan
	root.add_child(bag)
	var chanter := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.015
	cm.bottom_radius = 0.025
	cm.height = 0.35
	chanter.mesh = cm
	chanter.material_override = black
	chanter.position = Vector3(-0.1, -0.15, -0.12)
	chanter.rotation.x = 0.3
	root.add_child(chanter)
	for k in 3:
		var dr := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.018
		dm.bottom_radius = 0.018
		dm.height = 0.55 if k == 0 else 0.4
		dr.mesh = dm
		dr.material_override = black
		dr.position = Vector3(0.05 + k * 0.05, 0.3, 0.05)
		dr.rotation.z = -0.25 - k * 0.05
		root.add_child(dr)


## Ice cream van livery: white with a pink stripe, a big cone on the roof and a sign.
func _dress_van(v: Vehicle) -> void:
	var cone := Node3D.new()
	cone.position = Vector3(0, 2.6, 0.6)
	v.add_child(cone)
	var wafer := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.3
	wm.bottom_radius = 0.02
	wm.height = 0.8
	wafer.mesh = wm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.85, 0.65, 0.35)
	wafer.material_override = wmat
	cone.add_child(wafer)
	var scoop := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.55
	scoop.mesh = sm
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.98, 0.95, 0.88)
	scoop.material_override = smat
	scoop.position = Vector3(0, 0.5, 0)
	cone.add_child(scoop)
	var flake := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.06, 0.35, 0.06)
	flake.mesh = fm
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.4, 0.22, 0.1)
	flake.material_override = fmat
	flake.position = Vector3(0.1, 0.75, 0)
	flake.rotation.z = -0.4
	cone.add_child(flake)
	for side in [-1.0, 1.0]:
		var sign := Label3D.new()
		sign.text = "TONY'S ICES\n99s - SLIDERS - OYSTERS"
		sign.font_size = 56
		sign.pixel_size = 0.006
		sign.modulate = Color(0.85, 0.1, 0.45)
		sign.outline_modulate = Color(1, 1, 1)
		sign.outline_size = 10
		sign.position = Vector3(side * 1.31, 1.6, 0)
		sign.rotation.y = side * PI * 0.5
		v.add_child(sign)


# --- Sound, made in code -------------------------------------------------------
const RATE := 22050


## A wee pipe tune: A-mixolydian chanter over a constant drone, looped.
func _make_pipes() -> AudioStreamWAV:
	var notes := [69, 71, 73, 74, 76, 74, 73, 71, 69, 69, 76, 78, 76, 74, 73, 71,
		69, 71, 73, 76, 74, 73, 71, 69, 67, 69, 71, 73, 71, 69, 69, 69]
	var beat := 0.32
	var n := int(notes.size() * beat * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var dph := [0.0, 0.0, 0.0]
	var drones := [110.0, 110.0 * 0.5, 110.0 * 0.5 * 1.002]
	for i in n:
		var t := float(i) / RATE
		var k := mini(int(t / beat), notes.size() - 1)
		var f := 440.0 * pow(2.0, (float(notes[k]) - 69.0) / 12.0)
		# Grace-note blip at the start of each note, the piper's flourish.
		var into := fmod(t, beat)
		if into < 0.03:
			f *= 1.5
		ph = fmod(ph + f / RATE, 1.0)
		var chanter := (ph * 2.0 - 1.0) * 0.5 + (0.5 if ph < 0.3 else -0.2) * 0.4   # reedy saw/pulse mix
		var dr := 0.0
		for j in 3:
			dph[j] = fmod(dph[j] + drones[j] / RATE, 1.0)
			dr += (dph[j] * 2.0 - 1.0) * 0.18
		out[i] = (chanter * 0.45 + dr) * 0.6
	return _wav(out)


## Ice cream chime: a cheery music-box phrase, then a gap.
func _make_chime() -> AudioStreamWAV:
	var notes := [72, 76, 79, 84, 79, 76, 77, 74, 71, 74, 72, -1, -1, -1, -1, -1]
	var beat := 0.24
	var n := int(notes.size() * beat * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t := float(i) / RATE
		var k := int(t / beat)
		if k >= notes.size() or int(notes[k]) < 0:
			continue
		var f := 440.0 * pow(2.0, (float(notes[k]) - 69.0) / 12.0)
		var into := fmod(t, beat)
		var env := exp(-into * 7.0)
		out[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t) + 0.15 * sin(TAU * f * 3.01 * t)) * env * 0.4
	return _wav(out)


func _wav(data: PackedFloat32Array) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = bytes
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = data.size()
	return w
