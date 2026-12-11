"""Adds kerbside parking to ordinary streets (run after fill_map.py).

The first pass only parked cars on some residential streets, so main roads
like Byres Road looked empty. This pass lines secondary, tertiary and
residential streets with spots every car length or so, in runs with gaps,
kept away from junctions, buildings, bridges, water and existing spots.
The game decides what (if anything) is parked in each spot.
Run:  python3 -I tools/osm/more_parking.py data/map/tiles
Idempotent: tiles already done carry "pk3": 1. Each run of a new version
replaces all parking in the tile (earlier passes parked inside the traffic lanes).
Cars sit half up on the pavement, clear of the lane the game's traffic drives in
(road_net.gd lane_point: lane centre = clamp(hw / 2, 1.6, 3.0)).
"""
import glob, json, math, os, random, sys

import shapely
from shapely.geometry import Polygon, LineString, Point, box

TILE = 250.0
FULL = box(0, 0, TILE, TILE)


def pts(flat, start=0):
    return [(flat[i] * 0.1, flat[i + 1] * 0.1) for i in range(start, len(flat) - 1, 2)]


def tris_to_poly(flat):
    polys = []
    for i in range(0, len(flat) - 5, 6):
        p = Polygon([(flat[i] * 0.1, flat[i + 1] * 0.1), (flat[i + 2] * 0.1, flat[i + 3] * 0.1), (flat[i + 4] * 0.1, flat[i + 5] * 0.1)])
        if p.is_valid and p.area > 1e-6:
            polys.append(p)
    return shapely.union_all(polys) if polys else Polygon()


def do_tile(path):
    with open(path) as f:
        d = json.load(f)
    if d.get("pk3"):
        return None
    kx, kz = [int(v) for v in os.path.basename(path)[:-5].split("_")]
    rng = random.Random(kx * 6007 + kz * 92821)
    land = tris_to_poly(d["ground"]) if "ground" in d else FULL
    blocked = []
    for b in d.get("bldg", []):
        ring = pts(b["p"][: b["n"][0] * 2])
        if len(ring) >= 3:
            bp = Polygon(ring).buffer(0)
            if not bp.is_empty:
                blocked.append(bp.buffer(1.6))
    for key in ("decks", "plaza", "air"):
        if key in d:
            blocked.append(tris_to_poly(d[key]).buffer(1.0))
    lines = []
    for r in d.get("roads", []):
        p = pts(r, 2)
        if len(p) >= 2:
            lines.append((r[0], r[1] * 0.05, LineString(p)))
    # Other roads crossing a street mark a junction: keep 11 m clear of them.
    junction_pts = []
    for cid, hw, ln in lines:
        if cid in (8,):
            continue
        for q in (ln.coords[0], ln.coords[-1]):
            junction_pts.append(Point(q))
    blocked.append(shapely.union_all([q.buffer(11.0) for q in junction_pts]) if junction_pts else Polygon())
    blocked_u = shapely.union_all(blocked) if blocked else Polygon()
    shapely.prepare(blocked_u)
    shapely.prepare(land)
    pk = []
    have = []
    lamps = [(d["lamps"][i] * 0.1, d["lamps"][i + 1] * 0.1) for i in range(0, len(d.get("lamps", [])) - 1, 2)]
    added = 0
    for cid, hw, ln in lines:
        if cid not in (3, 4, 5) or ln.length < 16 or hw < 3.0:
            continue
        L = ln.length
        for side in (-1, 1):
            t = rng.uniform(2.0, 6.0)
            run = rng.randint(2, 7)
            while t < L - 2.0:
                if run <= 0:
                    t += rng.uniform(6.0, 18.0)   # a gap: driveway, bus stop, double yellows
                    run = rng.randint(2, 8)
                    continue
                a, b = ln.interpolate(max(0.0, t - 1.0)), ln.interpolate(min(L, t + 1.0))
                dx, dz = b.x - a.x, b.y - a.y
                ll = math.hypot(dx, dz) or 1.0
                dx, dz = dx / ll, dz / ll
                # Clear of the traffic lane (car half-width 0.95 + a gap).
                lane = min(max(hw * 0.5, 1.6), 3.0)
                off = max(hw - 1.1, lane + 2.05)
                px = (a.x + b.x) / 2 + (-dz) * off * side
                pz = (a.y + b.y) / 2 + dx * off * side
                t += rng.uniform(5.8, 7.2)
                run -= 1
                if not (0.5 < px < TILE - 0.5 and 0.5 < pz < TILE - 0.5):
                    continue
                pt = Point(px, pz)
                if blocked_u.contains(pt) or not land.contains(pt):
                    continue
                if any((hx - px) ** 2 + (hz - pz) ** 2 < 25.0 for hx, hz in have):
                    continue
                if any((hx - px) ** 2 + (hz - pz) ** 2 < 9.0 for hx, hz in lamps):
                    continue
                yaw = math.atan2(-dx, -dz) if side > 0 else math.atan2(dx, dz)
                pk += [round(px * 10), round(pz * 10), round(yaw * 100)]
                have.append((px, pz))
                added += 1
    d["parking"] = pk
    d.pop("pk2", None)
    d["pk3"] = 1
    return d, added


def work(f):
    res = do_tile(f)
    if res is None:
        return 0
    d, n = res
    tmp = f + ".tmp"
    with open(tmp, "w") as fh:
        json.dump(d, fh, separators=(",", ":"))
    os.replace(tmp, f)
    return n


def main():
    import multiprocessing
    folder = sys.argv[1] if len(sys.argv) > 1 else "data/map/tiles"
    files = sorted(glob.glob(os.path.join(folder, "*.json")))
    tot = 0
    with multiprocessing.Pool() as pool:
        for i, n in enumerate(pool.imap_unordered(work, files, chunksize=4)):
            tot += n
            if i % 300 == 0:
                print(i, len(files), tot, flush=True)
    print("done", tot)


if __name__ == "__main__":
    main()
