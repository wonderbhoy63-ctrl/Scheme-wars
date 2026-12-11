class_name Route
extends RefCounted
## Shortest drivable route over the real road network (RoadNet), by A*.
## Returns a list of lane points (left-hand lane) a driver can follow, and is
## also drawn on the minimap as the GPS line.


## Plan from a to b. Returns PackedVector3Array (empty if no road nearby).
static func plan(a: Vector3, b: Vector3) -> PackedVector3Array:
	RoadNet.load_net()
	var out := PackedVector3Array()
	var sa := RoadNet.nearest(Vector2(a.x, a.z), 400.0)
	var sb := RoadNet.nearest(Vector2(b.x, b.z), 400.0)
	if sa.is_empty() or sb.is_empty():
		return out
	var ea: int = sa[0]
	var eb: int = sb[0]
	var s_a: float = sa[1]
	var s_b: float = sb[1]
	if ea == eb:
		var dir := 1 if s_b >= s_a else -1
		_append_edge(out, ea, s_a, s_b, dir)
		return out
	# Start: the two ends of the start edge, with the distance to reach them.
	var goal := RoadNet.nodes[RoadNet.e_a[eb]].lerp(RoadNet.nodes[RoadNet.e_b[eb]], 0.5)
	var g := {}            # node -> cost
	var came := {}         # node -> [prev node, edge]
	var heap_f := PackedFloat32Array()
	var heap_n := PackedInt32Array()
	var len_a := RoadNet.length(ea)
	var start_b: int = RoadNet.e_b[ea]
	var start_a: int = RoadNet.e_a[ea]
	g[start_b] = len_a - s_a
	came[start_b] = [-1, ea]
	_push(heap_f, heap_n, g[start_b] + RoadNet.nodes[start_b].distance_to(goal), start_b)
	if not g.has(start_a) or s_a < g[start_a]:
		g[start_a] = s_a
		came[start_a] = [-2, ea]
		_push(heap_f, heap_n, s_a + RoadNet.nodes[start_a].distance_to(goal), start_a)
	var goal_a: int = RoadNet.e_a[eb]
	var goal_b: int = RoadNet.e_b[eb]
	var reached := -1
	var expanded := 0
	while heap_n.size() > 0 and expanded < 60000:
		var top := _pop(heap_f, heap_n)
		var n: int = top[1]
		var gn: float = g[n]
		if top[0] - RoadNet.nodes[n].distance_to(goal) > gn + 0.5:
			continue   # stale heap entry
		expanded += 1
		if n == goal_a or n == goal_b:
			reached = n
			break
		for e in RoadNet.adj[n]:
			if RoadNet.e_cls[e] > 6:
				continue
			var m: int = RoadNet.e_b[e] if RoadNet.e_a[e] == n else RoadNet.e_a[e]
			# Big roads are a wee bit cheaper, so routes use main streets.
			var cost := gn + RoadNet.length(e) * (1.0 + float(RoadNet.e_cls[e]) * 0.06)
			if not g.has(m) or cost < g[m]:
				g[m] = cost
				came[m] = [n, e]
				_push(heap_f, heap_n, cost + RoadNet.nodes[m].distance_to(goal), m)
	if reached == -1:
		return out
	# Walk back.
	var chain: Array = []   # [edge, from node]
	var cur := reached
	while true:
		var c: Array = came[cur]
		if int(c[0]) < 0:
			break
		chain.push_front([int(c[1]), int(c[0])])
		cur = int(c[0])
	# First edge partial: from s_a to the node we left by.
	if cur == start_b:
		_append_edge(out, ea, s_a, len_a, 1)
	else:
		_append_edge(out, ea, s_a, 0.0, -1)
	for link in chain:
		var e: int = link[0]
		var from: int = link[1]
		if RoadNet.e_a[e] == from:
			_append_edge(out, e, 0.0, RoadNet.length(e), 1)
		else:
			_append_edge(out, e, RoadNet.length(e), 0.0, -1)
	# Last edge partial: from the node we arrived at to s_b.
	if reached == goal_a:
		_append_edge(out, eb, 0.0, s_b, 1)
	else:
		_append_edge(out, eb, RoadNet.length(eb), s_b, -1)
	return out


static func _append_edge(out: PackedVector3Array, e: int, s0: float, s1: float, dir: int) -> void:
	var step := 7.0
	var d := absf(s1 - s0)
	var n := maxi(1, ceili(d / step))
	for i in n + 1:
		var s := lerpf(s0, s1, float(i) / float(n))
		var p := RoadNet.lane_point(e, s, dir)
		if out.size() > 0 and out[out.size() - 1].distance_to(p) < 2.0:
			continue
		out.append(p)


static func length_of(path: PackedVector3Array) -> float:
	var t := 0.0
	for i in range(1, path.size()):
		t += path[i].distance_to(path[i - 1])
	return t


# --- Binary heap (min on f) ---------------------------------------------------
static func _push(hf: PackedFloat32Array, hn: PackedInt32Array, f: float, n: int) -> void:
	hf.append(f)
	hn.append(n)
	var i := hf.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hf[p] <= hf[i]:
			break
		var tf := hf[p]; hf[p] = hf[i]; hf[i] = tf
		var tn := hn[p]; hn[p] = hn[i]; hn[i] = tn
		i = p


static func _pop(hf: PackedFloat32Array, hn: PackedInt32Array) -> Array:
	var res := [hf[0], hn[0]]
	var last := hf.size() - 1
	hf[0] = hf[last]
	hn[0] = hn[last]
	hf.resize(last)
	hn.resize(last)
	var i := 0
	while true:
		var l := i * 2 + 1
		var r := l + 1
		var m := i
		if l < last and hf[l] < hf[m]:
			m = l
		if r < last and hf[r] < hf[m]:
			m = r
		if m == i:
			break
		var tf := hf[m]; hf[m] = hf[i]; hf[i] = tf
		var tn := hn[m]; hn[m] = hn[i]; hn[i] = tn
		i = m
	return res
