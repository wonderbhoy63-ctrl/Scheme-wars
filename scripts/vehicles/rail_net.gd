class_name RailNet
extends RefCounted
## The real railway lines of the map (data/map/rails.json, written by
## tools/osm/build_map.py). Trains run along these polylines. Lines meet at
## their end points, which is where a train can pick the next line.

static var lines: Array = []        # Array of PackedVector2Array (x, z)
static var cum: Array = []          # Array of PackedFloat32Array: distance along line at each point
static var _loaded := false


static func load_net() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open("res://data/map/rails.json", FileAccess.READ)
	if f == null:
		return
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_ARRAY:
		return
	for flat in data:
		var pts := PackedVector2Array()
		var arr: Array = flat
		var i := 0
		while i + 1 < arr.size():
			pts.append(Vector2(float(arr[i]) * 0.1, float(arr[i + 1]) * 0.1))
			i += 2
		if pts.size() < 2:
			continue
		var c := PackedFloat32Array()
		c.append(0.0)
		for k in range(1, pts.size()):
			c.append(c[k - 1] + pts[k].distance_to(pts[k - 1]))
		lines.append(pts)
		cum.append(c)


static func length_of(li: int) -> float:
	var c: PackedFloat32Array = cum[li]
	return c[c.size() - 1]


## Position and unit tangent at distance s along line li.
static func sample(li: int, s: float) -> Array:
	var pts: PackedVector2Array = lines[li]
	var c: PackedFloat32Array = cum[li]
	s = clampf(s, 0.0, c[c.size() - 1])
	var k := c.bsearch(s)
	k = clampi(k, 1, pts.size() - 1)
	var seg := c[k] - c[k - 1]
	var t := 0.0 if seg < 0.001 else (s - c[k - 1]) / seg
	var p := pts[k - 1].lerp(pts[k], t)
	var d := (pts[k] - pts[k - 1]).normalized()
	return [p, d]


## Nearest point on any line to p, within max_d. Returns [line, s] or [].
static func nearest(p: Vector2, max_d := 30.0) -> Array:
	var best: Array = []
	var bd := max_d
	for li in lines.size():
		var pts: PackedVector2Array = lines[li]
		var c: PackedFloat32Array = cum[li]
		for k in range(1, pts.size()):
			var a := pts[k - 1]
			var b := pts[k]
			var ab := b - a
			var l2 := ab.length_squared()
			var t := 0.0 if l2 < 0.0001 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
			var q := a + ab * t
			var d := q.distance_to(p)
			if d < bd:
				bd = d
				best = [li, c[k - 1] + sqrt(l2) * t]
	return best


## The line to continue onto when a train runs off the end of line li at the
## given end (0 = start, 1 = end), heading in direction `heading`.
## steer < 0 prefers the left branch, > 0 the right, 0 the straightest.
## Returns [line, s, dir] or [] for a buffer stop.
static func next_line(li: int, at_end: int, heading: Vector2, steer: float) -> Array:
	var pts: PackedVector2Array = lines[li]
	var p := pts[pts.size() - 1] if at_end == 1 else pts[0]
	var options: Array = []
	for lj in lines.size():
		if lj == li:
			continue
		var q: PackedVector2Array = lines[lj]
		for e in 2:
			var ep := q[q.size() - 1] if e == 1 else q[0]
			if ep.distance_to(p) > 4.0:
				continue
			# Leaving from that end: into the line if it's the start, backwards if the end.
			var dir := 1 if e == 0 else -1
			var tangent := (q[1] - q[0]).normalized() if e == 0 else (q[q.size() - 2] - q[q.size() - 1]).normalized()
			var align := tangent.dot(heading)
			if align < 0.5:
				continue
			var side := heading.cross(tangent)   # > 0 = turns right in x/z (z points south)
			options.append([lj, 0.0 if e == 0 else length_of(lj), dir, align, side])
	if options.is_empty():
		return []
	var best: Array = options[0]
	for o in options:
		if absf(steer) < 0.3:
			if o[3] > best[3]:
				best = o
		elif steer > 0.0:
			if o[4] > best[4]:
				best = o
		else:
			if o[4] < best[4]:
				best = o
	return [best[0], best[1], best[2]]
