class_name RailNet
extends RefCounted
## The real railway lines (rails.json) joined into one network the trains can
## route over. Vertices closer than SNAP metres are the same node, which joins
## the lines at junctions.

const SNAP := 3.0

static var nodes := PackedVector2Array()
static var adj: Array = []                 # node -> Array of [other node, length]
static var grid := {}                      # Vector2i (100 m cells) -> Array of node ids
static var loaded := false


static func load_net() -> void:
	if loaded:
		return
	loaded = true
	var f := FileAccess.open("res://data/map/rails.json", FileAccess.READ)
	if f == null:
		return
	var lines: Array = JSON.parse_string(f.get_as_text())
	var index := {}
	for l in lines:
		var arr: Array = l
		var prev := -1
		var i := 0
		while i + 1 < arr.size():
			var p := Vector2(float(arr[i]) * 0.1, float(arr[i + 1]) * 0.1)
			i += 2
			var k := Vector2i(roundi(p.x / SNAP), roundi(p.y / SNAP))
			var n: int
			if index.has(k):
				n = index[k]
			else:
				n = nodes.size()
				index[k] = n
				nodes.append(p)
				adj.append([])
				var c := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
				if not grid.has(c):
					grid[c] = []
				(grid[c] as Array).append(n)
			if prev >= 0 and prev != n:
				var d := nodes[prev].distance_to(nodes[n])
				(adj[prev] as Array).append([n, d])
				(adj[n] as Array).append([prev, d])
			prev = n


## Nearest rail node to p (or -1 if none within max_d).
static func nearest(p: Vector2, max_d := 150.0) -> int:
	load_net()
	var best := -1
	var bd := max_d
	var c := Vector2i(floori(p.x / 100.0), floori(p.y / 100.0))
	var r := ceili(max_d / 100.0)
	for dx in range(-r, r + 1):
		for dy in range(-r, r + 1):
			for n in grid.get(c + Vector2i(dx, dy), []):
				var d := nodes[n].distance_to(p)
				if d < bd:
					bd = d
					best = n
	return best


## Track from a to b (lists of points), empty if no line joins them.
static func plan(a: Vector2, b: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var na := nearest(a)
	var nb := nearest(b)
	if na < 0 or nb < 0:
		return out
	var goal := nodes[nb]
	var g := {na: 0.0}
	var came := {}
	var open_f := PackedFloat32Array([nodes[na].distance_to(goal)])
	var open_n := PackedInt32Array([na])
	var done := false
	var expanded := 0
	while open_n.size() > 0 and expanded < 200000:
		var top := Route._pop(open_f, open_n)
		var n: int = top[1]
		if top[0] - nodes[n].distance_to(goal) > float(g[n]) + 0.5:
			continue
		expanded += 1
		if n == nb:
			done = true
			break
		for link in adj[n]:
			var m: int = link[0]
			var cost: float = float(g[n]) + float(link[1])
			if not g.has(m) or cost < float(g[m]):
				g[m] = cost
				came[m] = n
				Route._push(open_f, open_n, cost + nodes[m].distance_to(goal), m)
	if not done:
		return out
	var cur := nb
	var rev := [cur]
	while came.has(cur):
		cur = came[cur]
		rev.append(cur)
	rev.reverse()
	for n in rev:
		out.append(nodes[n])
	return out
