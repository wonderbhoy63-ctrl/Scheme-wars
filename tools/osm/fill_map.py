"""Fills the empty spaces in the converted map tiles (run after build_map.py).

The real map data has buildings and roads, but open land often has nothing on it:
no trees, no hedges, no lamps. This pass adds, per tile, without moving anything real:
  * trees in parks and green spaces (clumped, kept off paths)
  * grass, scattered trees and scrub on vacant land between buildings
  * hedges and shrubs in front gardens (just off building fronts)
  * street trees along ordinary streets
  * extra street lamps where roads have none nearby
Run:  python3 -I tools/osm/fill_map.py data/map/tiles
It is idempotent: tiles already filled carry "filled": 1 and are skipped.
"""
import glob, json, math, os, random, sys

import shapely
from shapely.geometry import Polygon, LineString, Point, box
from shapely import STRtree

TILE = 250.0
FULL = box(0, 0, TILE, TILE)


def pts(flat, start=0):
    return [(flat[i] * 0.1, flat[i + 1] * 0.1) for i in range(start, len(flat) - 1, 2)]


def tris_to_poly(flat):
    polys = []
    for i in range(0, len(flat) - 5, 6):
        p = Polygon([(flat[i] * 0.1, flat[i + 1] * 0.1), (flat[i + 2] * 0.1, flat[i + 3] * 0.1), (flat[i + 4] * 0.1, flat[i + 5] * 0.1)])
        if p.area > 0.01:
            polys.append(p)
    if not polys:
        return Polygon()
    return shapely.union_all([p.buffer(0.02) for p in polys]).buffer(-0.02)


def tri_flat(geom):
    out = []
    for p in getattr(geom, "geoms", [geom]):
        if p.geom_type != "Polygon" or p.area < 1.0:
            continue
        try:
            tris = shapely.constrained_delaunay_triangles(p)
        except Exception:
            continue
        for t in tris.geoms:
            for (x, z) in list(t.exterior.coords)[:3]:
                out += [round(x * 10), round(z * 10)]
    return out


def vnoise(x, z, s, seed):
    """Cheap smooth value noise, 0..1."""
    x, z = x / s, z / s
    ix, iz = math.floor(x), math.floor(z)
    fx, fz = x - ix, z - iz
    def h(a, b):
        n = (a * 374761393 + b * 668265263 + seed * 982451653) & 0xFFFFFFFF
        n = (n ^ (n >> 13)) * 1274126177 & 0xFFFFFFFF
        return (n & 0xFFFF) / 65535.0
    u, v = fx * fx * (3 - 2 * fx), fz * fz * (3 - 2 * fz)
    a = h(ix, iz) + (h(ix + 1, iz) - h(ix, iz)) * u
    b = h(ix, iz + 1) + (h(ix + 1, iz + 1) - h(ix, iz + 1)) * u
    return a + (b - a) * v


def sample(geom, rng, per_m2, cap):
    """Random points inside geom at a density."""
    if geom.is_empty or geom.area < 4.0:
        return []
    n = min(cap, int(geom.area * per_m2 + rng.random()))
    if n <= 0:
        return []
    minx, minz, maxx, maxz = geom.bounds
    prepared = shapely.prepared.prep(geom) if hasattr(shapely, "prepared") else None
    out, tries = [], 0
    while len(out) < n and tries < n * 12:
        tries += 1
        x, z = rng.uniform(minx, maxx), rng.uniform(minz, maxz)
        if (prepared.contains(Point(x, z)) if prepared else geom.contains(Point(x, z))):
            out.append((x, z))
    return out


def fill_tile(path):
    with open(path) as f:
        d = json.load(f)
    if d.get("filled"):
        return None
    kx, kz = [int(v) for v in os.path.basename(path)[:-5].split("_")]
    rng = random.Random(kx * 7919 + kz * 104729)
    seed = (kx * 31 + kz) & 0xFFFF
    ox, oz = kx * TILE, kz * TILE

    land = tris_to_poly(d["ground"]) if "ground" in d else FULL
    if land.is_empty:
        d["filled"] = 1
        return d, {}
    block = []
    # Roads plus pavement; footpaths keep a narrower strip.
    road_lines = []
    for r in d.get("roads", []):
        cid, hw = r[0], r[1] * 0.05
        p = pts(r, 2)
        if len(p) < 2:
            continue
        ln = LineString(p)
        road_lines.append((cid, hw, ln))
        block.append(ln.buffer(hw + (0.8 if cid == 8 else 2.6), cap_style="flat"))
    for r in d.get("rails", []):
        p = pts(r, 1) if len(r) % 2 == 1 else pts(r)
        if len(p) >= 2:
            block.append(LineString(p).buffer(5.0))
    bpolys = []
    for b in d.get("bldg", []):
        ring = pts(b["p"][: b["n"][0] * 2])
        if len(ring) >= 3:
            bp = Polygon(ring).buffer(0)
            if not bp.is_empty:
                bpolys.append(bp)
    for bp in bpolys:
        block.append(bp.buffer(1.2))
    for key in ("plaza", "air", "decks"):
        if key in d:
            block.append(tris_to_poly(d[key]).buffer(1.0))
    if "quay" in d:
        q = d["quay"]
        for i in range(0, len(q) - 4, 5):
            block.append(LineString([(q[i] * 0.1, q[i + 1] * 0.1), (q[i + 2] * 0.1, q[i + 3] * 0.1)]).buffer(3.0))
    pk = d.get("parking", [])
    for i in range(0, len(pk) - 2, 3):
        block.append(Point(pk[i] * 0.1, pk[i + 1] * 0.1).buffer(3.0))
    for key in ("walls",):
        for w in d.get(key, []):
            p = pts(w, 1)
            if len(p) >= 2:
                block.append(LineString(p).buffer(0.8))
    blocked = shapely.union_all(block) if block else Polygon()
    free = land.difference(blocked).buffer(-0.3).buffer(0.3)

    green = tris_to_poly(d["green"]) if "green" in d else Polygon()
    green_free = free.intersection(green) if not green.is_empty else Polygon()
    vacant = free.difference(green.buffer(0.5)) if not green.is_empty else free

    old_trees = [(d["trees"][i] * 0.1, d["trees"][i + 1] * 0.1) for i in range(0, len(d.get("trees", [])) - 2, 3)]
    tree_pts = list(old_trees)
    tree_idx = STRtree([Point(p) for p in tree_pts]) if tree_pts else None
    new_trees = []

    def near_tree(x, z, r):
        for (tx, tz) in new_trees:
            if (tx - x) ** 2 + (tz - z) ** 2 < r * r:
                return True
        if tree_idx is not None and tree_idx.query(Point(x, z).buffer(r)).size:
            return True
        return False

    def add_tree(x, z, scale):
        if near_tree(x, z, 3.2):
            return False
        new_trees.append((x, z))
        d.setdefault("trees", []).extend([round(x * 10), round(z * 10), round(scale * 100)])
        return True

    stats = {"trees": 0, "bush": 0, "lamps": 0, "green": 0}
    # 1. Parks: clumped trees, open grass between.
    for (x, z) in sample(green_free, rng, 1 / 70.0, 220):
        n = vnoise(ox + x, oz + z, 38.0, seed)
        if n > 0.5 and add_tree(x, z, rng.uniform(0.85, 1.35)):
            stats["trees"] += 1
    # 2. Vacant land: grass it, with scrubby trees and bushes, clumped.
    vac_big = [p for p in getattr(vacant, "geoms", [vacant]) if p.geom_type == "Polygon" and p.area > 120.0]
    vac = shapely.union_all(vac_big) if vac_big else Polygon()
    if not vac.is_empty:
        # Simplified hard: the grass only needs to be roughly the right shape.
        tf = tri_flat(vac.buffer(-0.6, quad_segs=1, join_style="mitre").simplify(1.5, preserve_topology=True))
        if tf:
            d.setdefault("green", []).extend(tf)
            stats["green"] += 1
        for (x, z) in sample(vac, rng, 1 / 110.0, 160):
            n = vnoise(ox + x, oz + z, 30.0, seed + 7)
            if n > 0.55 and add_tree(x, z, rng.uniform(0.7, 1.15)):
                stats["trees"] += 1
    # 3. Bushes and hedges: front gardens (a strip just off building walls) and park edges.
    bush = []
    garden = Polygon()
    if bpolys:
        ring = shapely.union_all([bp.buffer(4.5) for bp in bpolys]).difference(shapely.union_all([bp.buffer(1.4) for bp in bpolys]))
        garden = ring.intersection(free)
    for (x, z) in sample(garden, rng, 1 / 9.0, 260):
        if vnoise(ox + x, oz + z, 9.0, seed + 3) > 0.52 and not near_tree(x, z, 1.6):
            bush += [round(x * 10), round(z * 10), round(rng.uniform(0.7, 1.4) * 100)]
    edge = green_free.difference(green_free.buffer(-3.0)) if not green_free.is_empty else Polygon()
    for (x, z) in sample(edge, rng, 1 / 14.0, 160):
        if vnoise(ox + x, oz + z, 12.0, seed + 5) > 0.5 and not near_tree(x, z, 1.8):
            bush += [round(x * 10), round(z * 10), round(rng.uniform(0.8, 1.6) * 100)]
    if bush:
        d["bush"] = d.get("bush", []) + bush
        stats["bush"] = len(bush) // 3
    # 4. Street trees on ordinary streets (not motorways), and lamps where missing.
    lamps = [(d["lamps"][i] * 0.1, d["lamps"][i + 1] * 0.1) for i in range(0, len(d.get("lamps", [])) - 1, 2)]
    shapes_block = shapely.union_all([bp.buffer(1.5) for bp in bpolys]) if bpolys else Polygon()
    water_like = FULL.difference(land)
    for cid, hw, ln in road_lines:
        if cid in (7, 8) or ln.length < 20:
            continue
        L = ln.length
        # Lamps every ~30 m, alternating sides.
        t, side = rng.uniform(4, 16), 1
        while t < L:
            a, b = ln.interpolate(max(0.0, t - 1)), ln.interpolate(min(L, t + 1))
            dx, dz = b.x - a.x, b.y - a.y
            ll = math.hypot(dx, dz) or 1.0
            nx, nz = -dz / ll, dx / ll
            off = hw + 0.9
            x, z = (a.x + b.x) / 2 + nx * off * side, (a.y + b.y) / 2 + nz * off * side
            if 0 < x < TILE and 0 < z < TILE and all((lx - x) ** 2 + (lz - z) ** 2 > 196 for lx, lz in lamps):
                pt = Point(x, z)
                if not shapes_block.contains(pt) and not water_like.contains(pt):
                    lamps.append((x, z))
                    d.setdefault("lamps", []).extend([round(x * 10), round(z * 10)])
                    stats["lamps"] += 1
            t += rng.uniform(26, 34)
            side = -side
        if cid in (3, 4, 5):
            t = rng.uniform(5, 14)
            while t < L:
                a, b = ln.interpolate(max(0.0, t - 1)), ln.interpolate(min(L, t + 1))
                dx, dz = b.x - a.x, b.y - a.y
                ll = math.hypot(dx, dz) or 1.0
                nx, nz = -dz / ll, dx / ll
                for side in (-1, 1):
                    if rng.random() < 0.45:
                        continue
                    off = hw + 2.0
                    x, z = (a.x + b.x) / 2 + nx * off * side, (a.y + b.y) / 2 + nz * off * side
                    if not (1 < x < TILE - 1 and 1 < z < TILE - 1):
                        continue
                    pt = Point(x, z)
                    if shapes_block.contains(pt) or water_like.contains(pt) or not land.contains(pt):
                        continue
                    if any((lx - x) ** 2 + (lz - z) ** 2 < 9 for lx, lz in lamps):
                        continue
                    if add_tree(x, z, rng.uniform(0.6, 0.85)):
                        stats["trees"] += 1
                t += rng.uniform(12, 18)
    d["filled"] = 1
    return d, stats


def work(f):
    res = fill_tile(f)
    if res is None:
        return {}
    d, st = res
    tmp = f + ".tmp"
    with open(tmp, "w") as fh:
        json.dump(d, fh, separators=(",", ":"))
    os.replace(tmp, f)
    return st


def main():
    import multiprocessing
    folder = sys.argv[1] if len(sys.argv) > 1 else "data/map/tiles"
    files = sorted(glob.glob(os.path.join(folder, "*.json")))
    tot = {"trees": 0, "bush": 0, "lamps": 0, "green": 0}
    with multiprocessing.Pool() as pool:
        for i, st in enumerate(pool.imap_unordered(work, files, chunksize=4)):
            for k, v in st.items():
                tot[k] += v
            if i % 200 == 0:
                print(i, len(files), tot, flush=True)
    print("done", tot)


if __name__ == "__main__":
    main()
