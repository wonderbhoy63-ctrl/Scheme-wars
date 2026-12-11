class_name RoadNet
extends RefCounted
## The real road network (data/map/roads.json, from tools/osm/build_map.py),
## used by traffic, police and pedestrians. Nodes are junctions and road ends;
## each edge is a polyline with a road class and half width.
## Everyone drives on the LEFT.

const CELL := 100.0
## Cruising speed (m/s) by road class: motorway, trunk, primary, secondary,
## tertiary, residential, service.
const CLASS_SPEED := [27.0, 20.0, 14.0, 13.0, 12.0, 9.5, 6.0]

static var nodes := PackedVector2Array()
static var adj: Array = []                 # node -> Array of edge ids
static var e_a := PackedInt32Array()
static var e_b := PackedInt32Array()
static var e_cls := PackedInt32Array()
static var e_hw := PackedFloat32Array()
static var e_pts: Array = []               # edge -> PackedVector2Array
static var e_cum: Array = []               # edge -> PackedFloat32Array
static var signal_nodes := {}              # node -> true
static var grid := {}                      # Vector2i -> Array of edge ids
static var loaded := false


static func load_net() -> void:
	if loaded:
		return
	loaded = true
	var f := FileAccess.open("res://data/map/roads.json", FileAccess.READ)
	if f == null:
		push_warning("roads.json missing: no traffic")
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	var n: Array = data.n
	nodes.resize(n.size() / 2)
	for i in nodes.size():
		nodes[i] = Vector2(float(n[i * 2]) * 0.1, float(n[i * 2 + 1]) * 0.1)
	adj.resize(nodes.size())
	for i in adj.size():
		adj[i] = []
	var edges: Array = data.e
	for ei in edges.size():
		var e: Array = edges[ei]
		var pts := PackedVector2Array()
		var k := 4
		while k + 1 < e.size():
			pts.append(Vector2(float(e[k]) * 0.1, float(e[k + 1]) * 0.1))
			k += 2
		var cum := PackedFloat32Array()
		cum.append(0.0)
		for j in range(1, pts.size()):
			cum.append(cum[j - 1] + pts[j].distance_to(pts[j - 1]))
		e_a.append(int(e[0]))
		e_b.append(int(e[1]))
		e_cls.append(int(e[2]))
		e_hw.append(float(e[3]) * 0.1)
		e_pts.append(pts)
		e_cum.append(cum)
		# Plain Arrays: appending to a packed array fetched from a container
		# only changes a copy, which left the whole network empty.
		(adj[int(e[0])] as Array).append(ei)
		(adj[int(e[1])] as Array).append(ei)
		# Spatial grid by the cells the polyline passes through.
		var seen := {}
		for p in pts:
			var c := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
			if not seen.has(c):
				seen[c] = true
				if not grid.has(c):
					grid[c] = []
				(grid[c] as Array).append(ei)
	for s in data.get("s", []):
		signal_nodes[int(s)] = true


static func edge_count() -> int:
	return e_a.size()


static func length(e: int) -> float:
	var c: PackedFloat32Array = e_cum[e]
	return c[c.size() - 1]


static func speed_of(e: int) -> float:
	return CLASS_SPEED[clampi(e_cls[e], 0, CLASS_SPEED.size() - 1)]


## Centre-line point and unit tangent (in point order) at distance s.
static func sample(e: int, s: float) -> Array:
	var pts: PackedVector2Array = e_pts[e]
	var c: PackedFloat32Array = e_cum[e]
	var total := c[c.size() - 1]
	s = clampf(s, 0.0, total)
	var k := clampi(c.bsearch(s), 1, pts.size() - 1)
	var seg := c[k] - c[k - 1]
	var t := 0.0 if seg < 0.001 else (s - c[k - 1]) / seg
	return [pts[k - 1].lerp(pts[k], t), (pts[k] - pts[k - 1]).normalized()]


## Where a car travelling along edge e in direction dir (+1 = point order)
## should be at distance s: left-hand lane, half a lane in from the centre.
static func lane_point(e: int, s: float, dir: int) -> Vector3:
	var smp := sample(e, s)
	var p: Vector2 = smp[0]
	var t: Vector2 = smp[1] * float(dir)
	var left := Vector2(t.y, -t.x)       # x/z plane, z points south
	var off := clampf(e_hw[e] * 0.5, 1.6, 3.0)
	if e_cls[e] == 0:
		off = e_hw[e] * 0.55
	var q := p + left * off
	return Vector3(q.x, 0.0, q.y)


## Pavement point for pedestrians: just beyond the kerb on the given side (+1 / -1).
static func pavement_point(e: int, s: float, side: int) -> Vector3:
	var smp := sample(e, s)
	var p: Vector2 = smp[0]
	var t: Vector2 = smp[1]
	var left := Vector2(t.y, -t.x)
	# Footpaths: walk on the path itself, a wee bit to one side.
	var off := 0.6 if e_cls[e] > 6 else e_hw[e] + 1.85   # inside the pavement-parked cars
	var q := p + left * off * float(side)
	return Vector3(q.x, 0.0, q.y)


static func edges_near(p: Vector2, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var seen := {}
	var r := ceili(radius / CELL)
	var c0 := Vector2i(floori(p.x / CELL), floori(p.y / CELL))
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dz)
			if grid.has(c):
				for e in grid[c]:
					if not seen.has(e):
						seen[e] = true
						out.append(e)
	return out


## Nearest edge to p within max_d: [edge, s, distance] or [].
static func nearest(p: Vector2, max_d := 40.0, vehicles_only := true) -> Array:
	var best: Array = []
	var bd := max_d
	for e in edges_near(p, max_d):
		if vehicles_only and e_cls[e] > 6:
			continue
		var pts: PackedVector2Array = e_pts[e]
		var c: PackedFloat32Array = e_cum[e]
		for k in range(1, pts.size()):
			var a := pts[k - 1]
			var ab := pts[k] - a
			var l2 := ab.length_squared()
			var t := 0.0 if l2 < 0.0001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			var d := (a + ab * t).distance_to(p)
			if d < bd:
				bd = d
				best = [e, c[k - 1] + sqrt(l2) * t, d]
	return best


## The node at the end of edge e when travelling in direction dir.
static func end_node(e: int, dir: int) -> int:
	return e_b[e] if dir > 0 else e_a[e]


## Choose the next edge at a node. target = Vector2.INF for a random turn,
## otherwise the edge leading closest to target (greedy pursuit).
## Returns [edge, dir] or [] (dead end: caller turns round).
static func next_edge(node: int, from_edge: int, target: Vector2, rng: RandomNumberGenerator, on_foot := false) -> Array:
	var options: Array = adj[node]
	var best: Array = []
	var best_score := INF
	for e in options:
		if e == from_edge and options.size() > 1:
			continue
		if e_cls[e] > 6 and not on_foot:
			continue
		if on_foot and e_cls[e] <= 1:
			continue
		var dir := 1 if e_a[e] == node else -1
		var far: Vector2 = nodes[e_b[e]] if dir > 0 else nodes[e_a[e]]
		var score: float
		if target == Vector2.INF:
			# Prefer bigger roads a bit so traffic flows on main streets.
			score = rng.randf() + float(e_cls[e]) * 0.08
		else:
			score = far.distance_to(target)
		if score < best_score:
			best_score = score
			best = [e, dir]
	return best


static func is_signal(node: int) -> bool:
	return signal_nodes.has(node)
