"""Join the road graph at every junction.

build_map.py writes data/map/roads.json with one edge per road segment, but
segments that cross mid-way were not split, so the graph fell into thousands
of separate pieces and cars could not route across the city. This splits every
line where it meets another (shapely unary_union), snaps loose ends within
3 m onto a nearby node, and rewrites roads.json in the same format.
Bridges over roads are joined too; for an arcade game that is fine.
"""
import json, os, sys, collections
import shapely
import shapely.ops
from shapely.geometry import LineString, Point
from shapely.strtree import STRtree

HERE = os.path.dirname(os.path.abspath(__file__))
PATH = os.path.join(os.environ.get("MAP_OUT", os.path.join(HERE, "..", "..", "data", "map")), "roads.json")
d = json.load(open(PATH))
nodes = [(d["n"][i] / 10.0, d["n"][i + 1] / 10.0) for i in range(0, len(d["n"]), 2)]
sig_pts = [Point(nodes[i]) for i in d.get("s", [])]
lines, attrs = [], []
for e in d["e"]:
    cs = [(e[k] / 10.0, e[k + 1] / 10.0) for k in range(4, len(e) - 1, 2)]
    if len(cs) >= 2:
        lines.append(LineString(cs))
        attrs.append((e[2], e[3]))
print("in", len(lines), "lines", flush=True)
tree = STRtree(lines)
# Snap dangling ends onto the nearest other line within 3 m (extend to it).
ends = collections.Counter()
for ln in lines:
    for p in (ln.coords[0], ln.coords[-1]):
        ends[(round(p[0] * 2), round(p[1] * 2))] += 1
fixed = []
for i, ln in enumerate(lines):
    cs = list(ln.coords)
    for j in (0, -1):
        p = cs[j]
        if ends[(round(p[0] * 2), round(p[1] * 2))] > 1:
            continue
        pt = Point(p)
        best, bd = None, 3.0
        for k in tree.query(pt.buffer(3.0)):
            if k == i:
                continue
            dd = lines[k].distance(pt)
            if dd < bd:
                bd, best = dd, k
        if best is not None:
            q = shapely.ops.nearest_points(lines[best], pt)[0]
            if j == 0:
                cs.insert(0, (q.x, q.y))
            else:
                cs.append((q.x, q.y))
    fixed.append(LineString(cs))
lines = fixed
tree = STRtree(lines)
union = shapely.unary_union(lines)
pieces = list(union.geoms) if hasattr(union, "geoms") else [union]
print("noded pieces", len(pieces), flush=True)
node_id, out_nodes, edges = {}, [], []


def nid(x, z):
    k = (round(x * 2), round(z * 2))
    if k not in node_id:
        node_id[k] = len(out_nodes)
        out_nodes.append((x, z))
    return node_id[k]


for pc in pieces:
    if pc.length < 0.5:
        continue
    mid = pc.interpolate(0.5, normalized=True)
    k = tree.nearest(mid)
    cls, hw = attrs[int(k)]
    cs = list(shapely.simplify(pc, 0.6).coords)
    a, b = nid(*cs[0]), nid(*cs[-1])
    if a == b:
        continue
    edges.append([a, b, cls, hw] + [round(v * 10) for xy in cs for v in xy])
ntree = STRtree([Point(p) for p in out_nodes])
sig = set()
for sp in sig_pts:
    for i in ntree.query(sp.buffer(6.0)):
        sig.add(int(i))
json.dump({"n": [round(v * 10) for xy in out_nodes for v in xy], "e": edges, "s": sorted(sig)}, open(PATH, "w"), separators=(",", ":"))
# Report connectivity.
adj = collections.defaultdict(list)
for e in edges:
    adj[e[0]].append(e[1]); adj[e[1]].append(e[0])
seen, comps = {}, []
for s in range(len(out_nodes)):
    if s in seen:
        continue
    st, c = [s], 0
    seen[s] = 1
    while st:
        x = st.pop(); c += 1
        for y in adj[x]:
            if y not in seen:
                seen[y] = 1; st.append(y)
    comps.append(c)
comps.sort(reverse=True)
print("out", len(out_nodes), "nodes", len(edges), "edges; largest piece", comps[0], "of", len(out_nodes), flush=True)
