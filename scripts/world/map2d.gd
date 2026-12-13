class_name Map2D
extends Node2D
## Top-down Glasgow, built from the real map data in data/map (OpenStreetMap /
## Overture, converted by tools/osm/build_map.py in the 3D project).
## Units are metres: x east, y south. The map is cut into 250 m tiles that are
## built around Mick as he moves and thrown away behind him.
##
## Each tile draws, bottom to top: ground, parks, plazas, water, bridge decks,
## pavements and roads (with markings), building shadows, then the buildings
## themselves as one mesh whose roofs lean away from the camera (buildings.gdshader),
## which gives the old-school top-down 3D look. Trees go on top.

const TILE := 250.0
const DATA := "res://data/map/"
const VIEW_RADIUS := 2          # tiles drawn round the camera (5x5)
const SOLID_RADIUS := 1         # tiles with collision round Mick (3x3)

const GROUND := Color(0.43, 0.43, 0.42)
const PAVEMENT := Color(0.58, 0.57, 0.55)
const GRASS := Color(0.30, 0.45, 0.24)
const PLAZA := Color(0.62, 0.58, 0.52)
const AIRSIDE := Color(0.36, 0.37, 0.38)
const WATER := Color(0.16, 0.26, 0.33)
const DECK := Color(0.40, 0.39, 0.38)
const ROAD := Color(0.21, 0.21, 0.22)
const MOTORWAY := Color(0.17, 0.17, 0.18)
const FOOTPATH := Color(0.55, 0.50, 0.42)
const LINE := Color(0.92, 0.92, 0.88)
const YELLOW := Color(0.92, 0.78, 0.2)


## A surface colour tagged for the ground shader (see ground.gdshader).
static func code(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, a)

var index: Dictionary = {}
var tiles := {}                 # Vector2i -> TileNode
var building_material: ShaderMaterial
var ground_material: ShaderMaterial
var _wet := 0.0
var font: Font
var _queue: Array = []
var _focus := Vector2.ZERO


var window_lit := 1.0     # how many windows are lit at night (1 normal; the Blitz changes it)
var lamp_level := 1.0     # street lamps (0 = blackout)

func _ready() -> void:
	index = read_json(DATA + "index.json")
	building_material = ShaderMaterial.new()
	building_material.shader = load("res://shaders/buildings.gdshader")
	ground_material = ShaderMaterial.new()
	ground_material.shader = load("res://shaders/ground.gdshader")
	font = ThemeDB.fallback_font


func landmark(name_: String) -> Vector2:
	var l: Array = index.landmarks.get(name_, [0, 0])
	return Vector2(l[0], l[1])


func has_landmark(name_: String) -> bool:
	return index.landmarks.has(name_)


## World position of a real longitude/latitude.
func geo(lon: float, lat: float) -> Vector2:
	var o: Array = index.origin
	var kx := cos(deg_to_rad(float(o[1]))) * 111320.0
	return Vector2((lon - float(o[0])) * kx, -(lat - float(o[1])) * 110574.0)


func district_at(p: Vector2) -> String:
	var best := ""
	var bd := INF
	for d in index.districts:
		var dd: float = Vector2(d[1], d[2]).distance_squared_to(p)
		if dd < bd:
			bd = dd
			best = d[0]
	return best


static func key_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / TILE), floori(p.y / TILE))


## Build what's needed round p: everything near at once (used at start and
## after teleports), the rest a little each frame.
func load_around(p: Vector2, now := true) -> void:
	_focus = p
	var k0 := key_of(p)
	var want := {}
	for dx in range(-VIEW_RADIUS, VIEW_RADIUS + 1):
		for dy in range(-VIEW_RADIUS, VIEW_RADIUS + 1):
			var k := k0 + Vector2i(dx, dy)
			want[k] = absi(dx) <= SOLID_RADIUS and absi(dy) <= SOLID_RADIUS
	for k in tiles.keys():
		if not want.has(k):
			(tiles[k] as Node).queue_free()
			tiles.erase(k)
	_queue.clear()
	for k in want:
		var solid: bool = want[k]
		if now and absi(k.x - k0.x) <= 1 and absi(k.y - k0.y) <= 1:
			_ensure(k, solid)
		elif not tiles.has(k) or (solid and not (tiles[k] as TileNode).solid):
			_queue.append([k, solid])
	_queue.sort_custom(func(a, b): return Vector2(a[0] - k0).length() < Vector2(b[0] - k0).length())


func _process(_dt: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam:
		building_material.set_shader_parameter("cam", cam.get_screen_center_position())
	var raining: bool = Game.main != null and Game.main._rain != null and bool(Game.main._rain.get("raining"))
	_wet = move_toward(_wet, 1.0 if raining else 0.0, _dt / (20.0 if raining else 90.0))
	ground_material.set_shader_parameter("wet", _wet)
	ground_material.set_shader_parameter("night", Game.night())
	building_material.set_shader_parameter("night", Game.night())
	building_material.set_shader_parameter("wet", _wet)
	building_material.set_shader_parameter("lit_share", window_lit)
	if Game.player and is_instance_valid(Game.player):
		var p: Vector2 = Game.player.global_position
		if key_of(p) != key_of(_focus):
			load_around(p, false)
	var t0 := Time.get_ticks_usec()
	while not _queue.is_empty() and Time.get_ticks_usec() - t0 < 5000:
		var job: Array = _queue.pop_front()
		_ensure(job[0], job[1])


func _ensure(k: Vector2i, solid: bool) -> void:
	var t: TileNode = tiles.get(k)
	if t == null:
		var d = _read(k)
		if d == null:
			return
		Game.step("building map tile %d,%d" % [k.x, k.y])
		t = TileNode.new()
		t.map = self
		t.material = ground_material
		t.key = k
		t.data = d
		t.position = Vector2(k) * TILE
		add_child(t)
		tiles[k] = t
	if solid and not t.solid:
		t.make_solid()


func _read(k: Vector2i):
	var d = read_json(DATA + "tiles/%d_%d.json" % [k.x, k.y])
	return d if d != null else {}


## The map files ship squashed (".jsonz", Godot's gzip) to keep the download
## wee; plain ".json" still works if it's there.
static func read_text(path: String) -> String:
	if FileAccess.file_exists(path + "z"):
		var z := FileAccess.open_compressed(path + "z", FileAccess.READ, FileAccess.COMPRESSION_GZIP)
		if z:
			return z.get_as_text()
	if FileAccess.file_exists(path):
		return FileAccess.get_file_as_string(path)
	return ""


static func read_json(path: String):
	var t := read_text(path)
	if t == "":
		return null
	return JSON.parse_string(t)


## True if p is open water (not a bridge deck).
func is_water(p: Vector2) -> bool:
	var t: TileNode = tiles.get(key_of(p))
	if t == null:
		return false
	return t.water_at(p - t.position)


## A spot near p that isn't inside a building or in the river.
func find_open_spot(p: Vector2, clearance := 0.8, max_radius := 40.0) -> Vector2:
	_ensure(key_of(p), true)
	var space := get_world_2d().direct_space_state
	var q := PhysicsShapeQueryParameters2D.new()
	var c := CircleShape2D.new()
	c.radius = clearance
	q.shape = c
	q.collision_mask = 1
	var r := 0.0
	var a := 0.0
	while r <= max_radius:
		var cand := p + Vector2(cos(a), sin(a)) * r
		_ensure(key_of(cand), true)
		q.transform = Transform2D(0, cand)
		if space.intersect_shape(q, 1).is_empty() and not is_water(cand) and not in_building(cand):
			return cand
		a += 1.1
		r += 0.7
	# Nothing close: look further out, in bigger steps, so nobody starts in the river.
	r = max_radius
	while r <= 250.0:
		for i in 16:
			var cand2 := p + Vector2.from_angle(TAU * i / 16.0) * r
			_ensure(key_of(cand2), true)
			q.transform = Transform2D(0, cand2)
			if space.intersect_shape(q, 1).is_empty() and not is_water(cand2) and not in_building(cand2):
				return cand2
		r += 6.0
	return p


## True if p is inside a building (the walls only block at their edges).
func in_building(p: Vector2) -> bool:
	var t: TileNode = tiles.get(key_of(p))
	if t == null:
		return false
	return t.building_at(p - t.position)


# =============================================================================
class TileNode:
	extends Node2D
	var map: Map2D
	var key: Vector2i
	var data: Dictionary
	var solid := false
	var _water: Array = []        # PackedVector2Array triangles (tile-local)
	var _decks: Array = []

	func _ready() -> void:
		z_index = -10
		_water = _tris(data.get("water", [])) + _tris(data.get("shallow", []))
		_decks = _tris(data.get("decks", []))
		_build_buildings()
		_build_trees()

	static func _tris(flat: Array) -> Array:
		var out: Array = []
		var i := 0
		while i + 5 < flat.size():
			out.append(PackedVector2Array([Vector2(flat[i], flat[i + 1]) * 0.1, Vector2(flat[i + 2], flat[i + 3]) * 0.1, Vector2(flat[i + 4], flat[i + 5]) * 0.1]))
			i += 6
		return out

	static func _pts(flat: Array, start := 0) -> PackedVector2Array:
		var out := PackedVector2Array()
		var i := start
		while i + 1 < flat.size():
			out.append(Vector2(float(flat[i]), float(flat[i + 1])) * 0.1)
			i += 2
		return out

	var _footprints: Array = []     # [Rect2, PackedVector2Array] built on first use

	## True if lp (tile-local) is inside a building's footprint.
	func building_at(lp: Vector2, pad := 0.0) -> bool:
		if _footprints.is_empty() and not data.get("bldg", []).is_empty():
			for b in data.bldg:
				var poly := _pts(b.p)
				if poly.size() < 3:
					continue
				var r := Rect2(poly[0], Vector2.ZERO)
				for q in poly:
					r = r.expand(q)
				_footprints.append([r, poly])
		for fp in _footprints:
			var r2: Rect2 = fp[0]
			if not r2.grow(pad).has_point(lp):
				continue
			if Geometry2D.is_point_in_polygon(lp, fp[1]):
				return true
		return false

	func water_at(lp: Vector2) -> bool:
		var inside := false
		for t in _water:
			if Geometry2D.point_is_inside_triangle(lp, t[0], t[1], t[2]):
				inside = true
				break
		if not inside:
			return false
		for t in _decks:
			if Geometry2D.point_is_inside_triangle(lp, t[0], t[1], t[2]):
				return false
		return true

	# --- Flat layers -------------------------------------------------------------
	func _draw() -> void:
		var d := data
		if d.has("ground"):
			draw_rect(Rect2(0, 0, TILE, TILE), Map2D.code(WATER, 0.98))
			for t in _tris(d.ground):
				draw_colored_polygon(t, Map2D.code(GROUND, 0.92))
		else:
			draw_rect(Rect2(0, 0, TILE, TILE), Map2D.code(GROUND, 0.92))
		for t in _tris(d.get("green", [])):
			draw_colored_polygon(t, Map2D.code(GRASS, 0.99))
		for t in _tris(d.get("air", [])):
			draw_colored_polygon(t, Map2D.code(AIRSIDE, 0.91))
		for t in _tris(d.get("plaza", [])):
			draw_colored_polygon(t, Map2D.code(PLAZA, 0.94))
		for t in _water:
			draw_colored_polygon(t, Map2D.code(WATER, 0.98))
		# Quay walls: a pale edge along the river.
		var q: Array = d.get("quay", [])
		var i := 0
		while i + 4 < q.size():
			draw_line(Vector2(q[i], q[i + 1]) * 0.1, Vector2(q[i + 2], q[i + 3]) * 0.1, Color(0.55, 0.52, 0.48), 1.2)
			i += 5
		for t in _decks:
			draw_colored_polygon(t, Map2D.code(DECK, 0.90))
		_draw_roads()
		_draw_street_bits()
		_draw_shadows()
		_draw_parking()
		_draw_shop_signs()

	func _draw_roads() -> void:
		var roads: Array = data.get("roads", [])
		# Pavements first (a wider band under each street), then the tarmac.
		for r in roads:
			var cid: int = r[0]
			if cid >= 7 or cid == 0:
				continue
			var hw: float = float(r[1]) * 0.05
			_band(_pts(r, 2), hw + 2.2, Map2D.code(PAVEMENT, 0.95))
		# Kerbstones: a pale rim just wider than the tarmac (other roads cover it).
		for r in roads:
			var cid: int = r[0]
			if cid >= 7 or cid == 0:
				continue
			_band(_pts(r, 2), float(r[1]) * 0.05 + 0.18, Color(0.6, 0.59, 0.56))
		for r in roads:
			var cid: int = r[0]
			var hw: float = float(r[1]) * 0.05
			var pts := _pts(r, 2)
			var col := Map2D.code(ROAD, 0.97)
			if cid == 8:
				col = Map2D.code(FOOTPATH, 0.93)
				hw = maxf(hw, 0.9)
			elif cid == 7:
				col = Map2D.code(PLAZA.darkened(0.08), 0.94)
			elif cid == 0:
				col = Map2D.code(MOTORWAY, 0.96)
			_band(pts, hw, col)
		# Markings.
		for r in roads:
			var cid: int = r[0]
			if cid >= 7:
				continue
			var hw: float = float(r[1]) * 0.05
			var pts := _pts(r, 2)
			if cid == 0:
				_offset_line(pts, hw - 0.6, LINE, 0.15, false)
				_offset_line(pts, -(hw - 0.6), LINE, 0.15, false)
			elif hw >= 3.0:
				_dashes(pts, LINE, 0.15, 3.0, 6.0)
				if cid >= 4:
					_offset_line(pts, hw - 0.35, YELLOW, 0.12, false)
					_offset_line(pts, -(hw - 0.35), YELLOW, 0.12, false)

	## Kerbs, drains, manhole covers and a bit o' litter. Placed the same every
	## time (seeded off the road), drawn once with the tile.
	func _draw_street_bits() -> void:
		var n := 0
		for r in data.get("roads", []):
			var cid: int = r[0]
			if cid >= 7 or cid == 0:
				continue
			n += 1
			var hw: float = float(r[1]) * 0.05
			var pts := _pts(r, 2)
			if pts.size() < 2:
				continue
			# Walk the street: a drain every ~22 m by each kerb, a manhole now and then.
			var walked := 0.0
			var next_drain := 7.0 + float(n % 5) * 3.0
			for k in range(1, pts.size()):
				var a := pts[k - 1]
				var b := pts[k]
				var seg := a.distance_to(b)
				if seg < 0.01:
					continue
				var dir := (b - a) / seg
				var side := Vector2(-dir.y, dir.x)
				while next_drain < walked + seg:
					var at := a + dir * (next_drain - walked)
					var sd := 1.0 if int(next_drain) % 2 == 0 else -1.0
					var g := at + side * sd * (hw - 0.3)
					draw_set_transform(g, dir.angle(), Vector2.ONE)
					draw_rect(Rect2(-0.3, -0.2, 0.6, 0.4), Color(0.12, 0.12, 0.13))
					for s2 in 4:
						draw_line(Vector2(-0.24 + s2 * 0.16, -0.15), Vector2(-0.24 + s2 * 0.16, 0.15), Color(0.32, 0.32, 0.33), 0.05)
					draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
					if int(next_drain * 1.7) % 3 == 0:
						var mh := at + side * (hw * 0.4 * (-sd))
						draw_circle(mh, 0.42, Color(0.2, 0.2, 0.21))
						draw_arc(mh, 0.42, 0, TAU, 14, Color(0.35, 0.35, 0.36), 0.06)
						draw_line(mh - dir * 0.3, mh + dir * 0.3, Color(0.3, 0.3, 0.31), 0.05)
					# Litter on the pavement: crisp packets, Girder cans, chip papers.
					if int(next_drain * 3.3) % 2 == 0:
						var lp := at + side * (-sd) * (hw + 1.0 + fmod(next_drain, 1.0))
						var lc: Color = [Color(0.85, 0.3, 0.1), Color(0.95, 0.55, 0.1), Color(0.9, 0.9, 0.85), Color(0.2, 0.45, 0.85), Color(0.25, 0.6, 0.3)][int(next_drain) % 5]
						draw_set_transform(lp, next_drain, Vector2.ONE)
						draw_rect(Rect2(-0.12, -0.07, 0.24, 0.14), lc)
						draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
					next_drain += 18.0 + float((int(next_drain) * 7) % 9)
				walked += seg

	func _band(pts: PackedVector2Array, hw: float, col: Color) -> void:
		if pts.size() < 2:
			return
		draw_polyline(pts, col, hw * 2.0)
		for p in pts:
			draw_circle(p, hw, col)

	func _dashes(pts: PackedVector2Array, col: Color, w: float, dash: float, gap: float) -> void:
		var carry := 0.0
		for k in range(1, pts.size()):
			var a := pts[k - 1]
			var b := pts[k]
			var seg := a.distance_to(b)
			if seg < 0.01:
				continue
			var dir := (b - a) / seg
			var s := carry
			while s < seg:
				var e := minf(s + dash, seg)
				draw_line(a + dir * s, a + dir * e, col, w)
				s += dash + gap
			carry = s - seg

	func _offset_line(pts: PackedVector2Array, off: float, col: Color, w: float, _dashed: bool) -> void:
		var out := PackedVector2Array()
		for k in pts.size():
			var a := pts[maxi(0, k - 1)]
			var b := pts[mini(pts.size() - 1, k + 1)]
			var t := (b - a).normalized()
			out.append(pts[k] + Vector2(-t.y, t.x) * off)
		if out.size() >= 2:
			draw_polyline(out, col, w)

	func _draw_shadows() -> void:
		var sun := Vector2(0.55, 0.75)
		for b in data.get("bldg", []):
			var h := minf(float(b.get("h", 90)) * 0.1, 40.0)
			var poly := _pts(b.p)
			if poly.size() < 3:
				continue
			var shifted := PackedVector2Array()
			for p in poly:
				shifted.append(p + sun * h * 0.35)
			var hull := Geometry2D.convex_hull(poly + shifted)
			if hull.size() >= 3:
				draw_colored_polygon(hull, Color(0, 0, 0, 0.22))

	func _draw_parking() -> void:
		# Painted bays: short white ticks at each parking spot.
		var pk: Array = data.get("parking", [])
		var i := 0
		while i + 2 < pk.size():
			var p := Vector2(pk[i], pk[i + 1]) * 0.1
			var yaw := deg_to_rad(float(pk[i + 2]))
			var f := Vector2(cos(yaw), sin(yaw))
			var side := Vector2(-f.y, f.x)
			draw_line(p + side * 1.2 - f * 2.4, p + side * 1.2 + f * 2.4, Color(0.85, 0.85, 0.8, 0.5), 0.1)
			i += 3

	func _draw_shop_signs() -> void:
		if Game.main and Game.main.era != "":
			return              # nae modern shop signs in 1941
		var f: Font = map.font
		for s in data.get("shops", []):
			var p := Vector2(s[0], s[1]) * 0.1
			var nm: String = str(s[4])
			var w := nm.length() * 0.42 + 0.6
			var yaw := deg_to_rad(float(s[2]))
			draw_set_transform(p, yaw, Vector2.ONE)
			draw_rect(Rect2(-w * 0.5, -0.55, w, 1.1), Color(0.08, 0.08, 0.1, 0.85))
			draw_set_transform(p, yaw, Vector2(0.05, 0.05))
			draw_string(f, Vector2(-w * 10.0, 7.0), nm, HORIZONTAL_ALIGNMENT_CENTER, w * 20.0, 16, Color(1, 0.88, 0.5))
			draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

	# --- Buildings: one leaning mesh per tile ------------------------------------
	var smokes: Array = []      # [local pos, height] reekin' chimneys (Smoke draws them)

	func _build_buildings() -> void:
		var blds: Array = data.get("bldg", [])
		if blds.is_empty():
			return
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var uvs := PackedVector2Array()
		var roofs: Array = []
		for b in blds:
			var poly := _pts(b.p)
			if poly.size() < 3:
				continue
			var h := clampf(float(b.get("h", 90)) * 0.1, 3.0, 45.0)
			var c: Array = b.get("c", [150, 120, 100])
			var base := Color8(int(c[0]), int(c[1]), int(c[2]))
			# Walls: a quad per edge, shaded by which way it faces.
			for k in poly.size():
				var a := poly[k]
				var e := poly[(k + 1) % poly.size()]
				var n := (e - a).orthogonal().normalized()
				var lit := 0.62 + 0.25 * n.dot(Vector2(0.3, 0.95).normalized())
				var wc := base * lit
				wc.a = 1.0
				var top := wc.lightened(0.04)
				var L := a.distance_to(e)
				for v in [[a, 0.0, wc, 0.0], [e, 0.0, wc, L], [e, h, top, L], [a, 0.0, wc, 0.0], [e, h, top, L], [a, h, top, 0.0]]:
					verts.append(v[0])
					uvs.append(Vector2(v[1], v[3]))
					cols.append(v[2])
			roofs.append([poly, b.get("t", []), h, base])
		# Roofs last so they sit over the walls.
		for r in roofs:
			var poly: PackedVector2Array = r[0]
			var tri: Array = r[1]
			var h: float = r[2]
			var base: Color = r[3]
			var rc := base.lerp(Color(0.33, 0.32, 0.33), 0.55) if h < 22.0 else base.lerp(Color(0.5, 0.5, 0.52), 0.4)
			if tri.is_empty():
				tri = Array(Geometry2D.triangulate_polygon(poly))
			for idx in tri:
				if int(idx) >= poly.size():
					continue
				verts.append(poly[int(idx)])
				uvs.append(Vector2(h, -1.0))
				cols.append(rc)
			# Parapet: a lighter rim round the roof edge so each block reads crisply.
			var area := 0.0
			for k in poly.size():
				var q0 := poly[k]
				var q1 := poly[(k + 1) % poly.size()]
				area += q0.x * q1.y - q1.x * q0.y
			var sgn := 1.0 if area > 0.0 else -1.0
			var rim := minf(0.7, 0.12 * h + 0.25)
			var pc := rc.lightened(0.22)
			for k in poly.size():
				var a0 := poly[k]
				var e0 := poly[(k + 1) % poly.size()]
				if a0.distance_squared_to(e0) < 0.25:
					continue
				var inn := (e0 - a0).orthogonal().normalized() * rim * sgn
				for v in [a0, e0, e0 + inn, a0, e0 + inn, a0 + inn]:
					verts.append(v)
					uvs.append(Vector2(h, -4.0))
					cols.append(pc)
			# Tenement-height roofs get a pair o' chimney stacks.
			if h >= 9.0 and h <= 24.0 and poly.size() >= 4:
				_chimneys(verts, cols, uvs, poly, h, base, smokes)
		if verts.is_empty():
			return
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance2D.new()
		mi.mesh = mesh
		mi.material = map.building_material
		mi.z_index = 5
		mi.z_as_relative = false
		add_child(mi)

	func _build_trees() -> void:
		var tr: Array = data.get("trees", [])
		var bu: Array = data.get("bush", [])
		if tr.is_empty() and bu.is_empty():
			return
		var verts := PackedVector2Array()
		var cols := PackedColorArray()
		var uvs := PackedVector2Array()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		for pass_ in 2:
			var src: Array = tr if pass_ == 0 else bu
			var i := 0
			while i + 2 < src.size():
				var p := Vector2(src[i], src[i + 1]) * 0.1
				var size := float(src[i + 2]) * 0.01
				var r := (2.2 + size * 1.2) if pass_ == 0 else (0.9 + size * 0.5)
				var h := (7.0 + size * 4.0) if pass_ == 0 else 1.2
				var g := Color(0.16, 0.32, 0.15).lerp(Color(0.3, 0.45, 0.2), rng.randf())
				_disc(verts, cols, uvs, p, r, h, g)
				if pass_ == 0:
					_disc(verts, cols, uvs, p + Vector2(-r * 0.25, -r * 0.25), r * 0.55, h + 0.5, g.lightened(0.15))
				i += 3
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_TEX_UV] = uvs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance2D.new()
		mi.mesh = mesh
		mi.material = map.building_material
		mi.z_index = 6
		mi.z_as_relative = false
		add_child(mi)

	static func _disc(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, c: Vector2, r: float, h: float, col: Color) -> void:
		# A lumpy outline (12 points, each pushed in or out a bit), the same
		# every time for the same tree.
		var n := 12
		var rad: Array = []
		for k in n:
			rad.append(r * (0.82 + 0.3 * fposmod(sin(c.x * 12.9898 + c.y * 78.233 + k * 3.7) * 43758.5453, 1.0)))
		for k in n:
			var a0 := TAU * k / n
			var a1 := TAU * (k + 1) / n
			verts.append(c)
			verts.append(c + Vector2(cos(a0), sin(a0)) * float(rad[k]))
			verts.append(c + Vector2(cos(a1), sin(a1)) * float(rad[(k + 1) % n]))
			for j in 3:
				uvs.append(Vector2(h, -2.0))
			cols.append(col.lightened(0.08))
			cols.append(col)
			cols.append(col)

	## Two chimney stacks along the roof's longest side, wi' pots on top.
	static func _chimneys(verts: PackedVector2Array, cols: PackedColorArray, uvs: PackedVector2Array, poly: PackedVector2Array, h: float, base: Color, out: Array) -> void:
		var best := 0.0
		var dir := Vector2.RIGHT
		var c := Vector2.ZERO
		for k in poly.size():
			c += poly[k]
			var ed := poly[(k + 1) % poly.size()] - poly[k]
			if ed.length() > best:
				best = ed.length()
				dir = ed / best
		c /= poly.size()
		if best < 8.0:
			return
		var side := dir.orthogonal()
		var stack := base.darkened(0.25)
		var top := base.darkened(0.45)
		for s in [-0.28, 0.28]:
			var m: Vector2 = c + dir * best * s
			if not Geometry2D.is_point_in_polygon(m, poly):
				continue
			var hx := dir * 0.8
			var hy := side * 0.4
			var q := [m - hx - hy, m + hx - hy, m + hx + hy, m - hx + hy]
			var h2 := h + 1.8
			for k in 4:
				var a: Vector2 = q[k]
				var e: Vector2 = q[(k + 1) % 4]
				for v in [[a, h], [e, h], [e, h2], [a, h], [e, h2], [a, h2]]:
					verts.append(v[0])
					uvs.append(Vector2(v[1], -3.0))
					cols.append(stack)
			for idx in [0, 1, 2, 0, 2, 3]:
				verts.append(q[idx])
				uvs.append(Vector2(h2, -3.0))
				cols.append(top)
			# About one lum in three is reekin'.
			if int(absf(m.x * 3.0 + m.y * 7.0)) % 3 == 0:
				out.append([m, h2 + 0.4])
			# Clay pots.
			for pk in [-0.45, 0.0, 0.45]:
				var pc: Vector2 = m + dir * pk
				var pq := [pc + (-dir - side) * 0.14, pc + (dir - side) * 0.14, pc + (dir + side) * 0.14, pc + (-dir + side) * 0.14]
				for idx2 in [0, 1, 2, 0, 2, 3]:
					verts.append(pq[idx2])
					uvs.append(Vector2(h2 + 0.4, -3.0))
					cols.append(Color(0.62, 0.32, 0.2))

	# --- Collision ----------------------------------------------------------------
	func make_solid() -> void:
		solid = true
		var body := StaticBody2D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		add_child(body)
		for b in data.get("bldg", []):
			var poly := _pts(b.p)
			if poly.size() < 3:
				continue
			# Outline only: no convex splitting (fast, never fails on odd shapes).
			var cp := CollisionPolygon2D.new()
			cp.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
			poly.append(poly[0])
			cp.polygon = poly
			body.add_child(cp)
