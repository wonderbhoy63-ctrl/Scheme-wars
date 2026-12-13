"""Turn the downloaded Overture Maps data (raw/*.parquet) into the game's map:

  data/map/index.json         bounds, tile list, districts, landmarks, spawn points
  data/map/tiles/X_Z.json     one 250 m tile: ground, water, parks, roads, rails,
                              buildings, trees, lamps, signals, bus stops, walls,
                              bridge decks, parking spots
  data/map/minimap.png        the whole map drawn at 5 m per pixel

Coordinates: metres, +X east, +Z south (Godot's -Z is north), origin at
lon -4.30 / lat 55.866 (near the Kingston Bridge). Inside a tile file every
number is decimetres relative to the tile's north-west corner, to keep files small.

Run: python3 build_map.py   (needs: pip install pyarrow shapely pillow numpy)
"""
import json, math, os, random, sys, time
import numpy as np
import pyarrow.parquet as pq
import shapely
import shapely.ops
from shapely.geometry import Polygon, MultiPolygon, LineString, Point, box
from shapely.geometry.polygon import orient
from shapely import STRtree

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.environ.get("MAP_OUT", os.path.join(HERE, "..", "..", "data", "map"))
RAW = os.environ.get("MAP_RAW", os.path.join(HERE, "raw"))
BBOX = (-4.500, 55.800, -4.130, 55.930)   # W, S, E, N: keep in step with fetch_overture.py
TILE = 250.0
LON0, LAT0 = -4.30, 55.866
KX = math.cos(math.radians(LAT0)) * 111320.0
KZ = 110574.0
rng = random.Random(42)

# Districts: name, lon, lat, building palette key. Nearest centre wins.
DISTRICTS = [
    ("Dalmuir", -4.425, 55.910, "harl"),
    ("Clydebank", -4.402, 55.900, "red"),
    ("Yoker", -4.375, 55.887, "harl"),
    ("Scotstoun", -4.350, 55.878, "red"),
    ("Whiteinch", -4.333, 55.871, "red"),
    ("Partick", -4.310, 55.869, "red"),
    ("West End", -4.293, 55.876, "blond"),
    ("Maryhill", -4.290, 55.895, "red"),
    ("Kelvingrove", -4.284, 55.868, "blond"),
    ("Finnieston", -4.280, 55.862, "blond"),
    ("Govan", -4.312, 55.857, "red"),
    ("Ibrox", -4.300, 55.849, "red"),
    ("Kinning Park", -4.283, 55.851, "red"),
    ("City Centre", -4.258, 55.862, "blond"),
    ("Garnethill", -4.266, 55.867, "red"),
    ("Merchant City", -4.244, 55.858, "blond"),
    ("Townhead", -4.240, 55.866, "blond"),
    ("Calton", -4.233, 55.853, "red"),
    ("Dennistoun", -4.215, 55.861, "red"),
    ("Bridgeton", -4.225, 55.848, "red"),
    ("Parkhead", -4.200, 55.851, "red"),
    ("Gorbals", -4.252, 55.849, "red"),
    ("Tradeston", -4.265, 55.854, "blond"),
    ("Pollokshields", -4.285, 55.840, "red"),
    ("Govanhill", -4.259, 55.837, "red"),
    ("Queen's Park", -4.270, 55.831, "red"),
    ("Possilpark", -4.255, 55.885, "harl"),
    ("Springburn", -4.230, 55.882, "harl"),
    ("Firhill", -4.270, 55.880, "red"),
    # Added with the bigger map (v2.8).
    ("Old Kilpatrick", -4.462, 55.924, "harl"),
    ("Duntocher", -4.415, 55.923, "harl"),
    ("Drumchapel", -4.370, 55.910, "harl"),
    ("Knightswood", -4.340, 55.897, "harl"),
    ("Anniesland", -4.322, 55.889, "red"),
    ("Kelvindale", -4.307, 55.900, "blond"),
    ("Ruchill", -4.270, 55.895, "harl"),
    ("Possil", -4.250, 55.900, "harl"),
    ("Robroyston", -4.205, 55.890, "harl"),
    ("Riddrie", -4.190, 55.872, "harl"),
    ("Carntyne", -4.180, 55.863, "harl"),
    ("Shettleston", -4.160, 55.853, "red"),
    ("Tollcross", -4.170, 55.843, "red"),
    ("Dalmarnock", -4.205, 55.840, "harl"),
    ("Rutherglen", -4.215, 55.828, "red"),
    ("Toryglen", -4.235, 55.822, "harl"),
    ("Mount Florida", -4.252, 55.825, "red"),
    ("Cathcart", -4.260, 55.812, "red"),
    ("Langside", -4.272, 55.822, "red"),
    ("Shawlands", -4.290, 55.828, "red"),
    ("Pollokshaws", -4.300, 55.817, "harl"),
    ("Pollok Park", -4.318, 55.828, "blond"),
    ("Cardonald", -4.345, 55.848, "harl"),
    ("Hillington", -4.375, 55.855, "harl"),
    ("Renfrew", -4.390, 55.873, "red"),
    ("Glasgow Airport", -4.433, 55.870, "harl"),
    ("Paisley", -4.425, 55.845, "red"),
    ("Paisley South", -4.430, 55.828, "red"),
    ("Ralston", -4.392, 55.845, "harl"),
    ("Linwood", -4.480, 55.847, "harl"),
    ("Erskine", -4.470, 55.905, "harl"),
]

PALETTES = {
    "red": [(0.46, 0.24, 0.18), (0.52, 0.28, 0.2), (0.42, 0.22, 0.17), (0.5, 0.3, 0.24)],
    "blond": [(0.6, 0.5, 0.37), (0.55, 0.47, 0.36), (0.64, 0.56, 0.42), (0.5, 0.44, 0.36)],
    "harl": [(0.68, 0.66, 0.61), (0.56, 0.56, 0.53), (0.72, 0.66, 0.57), (0.64, 0.58, 0.55)],
}
HOUSE_COLS = [(0.7, 0.68, 0.62), (0.58, 0.57, 0.54), (0.74, 0.69, 0.6), (0.66, 0.6, 0.56), (0.5, 0.48, 0.45)]
OFFICE_COLS = [(0.5, 0.5, 0.48), (0.42, 0.46, 0.5), (0.55, 0.52, 0.47), (0.35, 0.4, 0.45)]
INDUSTRIAL_COLS = [(0.3, 0.35, 0.4), (0.45, 0.42, 0.38), (0.26, 0.31, 0.28), (0.22, 0.28, 0.4), (0.5, 0.5, 0.5)]

# Road classes: id, half-width (m), drawn layer.
ROADS = {
    "motorway": (0, 5.5), "trunk": (1, 5.0), "primary": (2, 5.0), "secondary": (3, 4.5),
    "tertiary": (4, 4.0), "residential": (5, 3.5), "unclassified": (5, 3.5),
    "living_street": (5, 3.0), "service": (6, 2.3), "pedestrian": (7, 3.0),
    "footway": (8, 1.2), "path": (8, 1.0), "cycleway": (8, 1.1), "steps": (8, 1.1),
    "bridleway": (8, 1.0), "track": (8, 1.5), "unknown": (6, 2.3),
}
VEHICLE_CLASSES = {0, 1, 2, 3, 4, 5, 6}
GREEN_USE = {"garden", "grass", "park", "pitch", "playground", "recreation_ground", "golf_course",
             "fairway", "rough", "green", "tee", "cemetery", "grave_yard", "village_green", "meadow",
             "allotments", "flowerbed", "dog_park", "zoo", "nature_reserve", "greenfield", "common"}
GREEN_LAND = {"grass", "wood", "forest", "scrub", "grassland", "heath", "shrubbery", "meadow", "wetland"}
PLAZA_USE = {"pedestrian", "plaza"}


def proj_xy(lon, lat):
    return (lon - LON0) * KX, -(lat - LAT0) * KZ


def proj(geom):
    return shapely.transform(geom, lambda c: np.column_stack(((c[:, 0] - LON0) * KX, -(c[:, 1] - LAT0) * KZ)))


def load(name, cols):
    t = pq.read_table(os.path.join(RAW, f"{name}.parquet"), columns=cols).to_pydict()
    t["geom"] = [proj(g) for g in shapely.from_wkb(t["geometry"])]
    return t


def polys(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    if isinstance(g, MultiPolygon):
        return list(g.geoms)
    if hasattr(g, "geoms"):
        out = []
        for p in g.geoms:
            out += polys(p)
        return out
    return []


def lines(g):
    if g is None or g.is_empty:
        return []
    if isinstance(g, LineString):
        return [g]
    if hasattr(g, "geoms"):
        out = []
        for p in g.geoms:
            out += lines(p)
        return out
    return []


def flag(flags, name):
    if not flags:
        return False
    for f in flags:
        if f and name in (f.get("values") or []):
            return True
    return False


def district_of(x, z):
    best, bd = None, 1e18
    for d in DISTRICT_XY:
        dd = (d[1] - x) ** 2 + (d[2] - z) ** 2
        if dd < bd:
            best, bd = d, dd
    return best


DISTRICT_XY = [(n, *proj_xy(lo, la), pal) for n, lo, la, pal in DISTRICTS]


def tri_flat(poly, ox, oz):
    """Triangulate a polygon (holes allowed) into flat [x,z,...] decimetres, tile-relative."""
    out = []
    for p in polys(poly):
        if p.area < 0.5:
            continue
        try:
            tris = shapely.constrained_delaunay_triangles(p)
        except Exception:
            continue
        for t in tris.geoms:
            c = list(t.exterior.coords)[:3]
            for (x, z) in c:
                out += [round((x - ox) * 10), round((z - oz) * 10)]
    return out


def ring_dm(coords, ox, oz):
    out = []
    for (x, z) in coords:
        out += [round((x - ox) * 10), round((z - oz) * 10)]
    return out


class Tile:
    def __init__(self, ix, iz):
        self.ix, self.iz = ix, iz
        self.ox, self.oz = ix * TILE, iz * TILE
        self.d = {k: [] for k in ["water", "shallow", "quay", "green", "plaza", "roads", "rails", "bldg",
                                  "trees", "lamps", "signals", "bus", "bench", "bollard", "walls",
                                  "decks", "parapets", "parking", "air", "shops"]}
        self.ground = None   # None = full square

    def rel(self, x, z):
        return [round((x - self.ox) * 10), round((z - self.oz) * 10)]

    def empty(self):
        return all(not v for v in self.d.values())


def main():
    t0 = time.time()
    os.makedirs(os.path.join(OUT, "tiles"), exist_ok=True)
    for f in os.listdir(os.path.join(OUT, "tiles")):
        os.remove(os.path.join(OUT, "tiles", f))

    # ---------------- Load ----------------
    seg = load("segment", ["geometry", "class", "subtype", "subclass", "road_flags", "rail_flags", "names"])
    bld = load("building", ["geometry", "class", "subtype", "height", "num_floors", "roof_shape", "is_underground", "names"])
    wat = load("water", ["geometry", "class", "subtype"])
    use = load("land_use", ["geometry", "class", "subtype"])
    land = load("land", ["geometry", "class", "subtype"])
    inf = load("infrastructure", ["geometry", "class", "subtype", "height", "names"])
    print("loaded", f"{time.time()-t0:.0f}s", flush=True)

    # The download box (see fetch_overture.py), snapped to whole tiles.
    x0, z0 = proj_xy(BBOX[0], BBOX[3])
    x1, z1 = proj_xy(BBOX[2], BBOX[1])
    W = math.floor(x0 / TILE) * TILE
    E = math.ceil(x1 / TILE) * TILE
    N = math.floor(z0 / TILE) * TILE
    S = math.ceil(z1 / TILE) * TILE
    print("bounds m", W, E, N, S)
    tiles = {}

    def tile_at(x, z, create=True):
        key = (math.floor(x / TILE), math.floor(z / TILE))
        if key not in tiles and create:
            tiles[key] = Tile(*key)
        return tiles.get(key)

    def tiles_for(geom):
        minx, minz, maxx, maxz = geom.bounds
        for ix in range(math.floor(minx / TILE), math.floor(maxx / TILE) + 1):
            for iz in range(math.floor(minz / TILE), math.floor(maxz / TILE) + 1):
                yield ix, iz

    for ix in range(int(W / TILE), int(E / TILE)):
        for iz in range(int(N / TILE), int(S / TILE)):
            tiles[(ix, iz)] = Tile(ix, iz)

    # ---------------- Water ----------------
    deep, shallow = [], []
    for g, c, st in zip(wat["geom"], wat["class"], wat["subtype"]):
        for p in polys(g):
            if c == "swimming_pool":
                continue
            if c in ("river", "canal", "dock", "ocean") or (c in ("water", "basin") and p.area > 15000):
                deep.append(p.buffer(0))
            else:
                shallow.append(p.buffer(0))
    deep_u = shapely.unary_union(deep).buffer(0)
    shallow_u = shapely.difference(shapely.unary_union(shallow), deep_u).buffer(0)
    water_u = shapely.unary_union([deep_u, shallow_u])
    print("water", len(deep), len(shallow), f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Roads (vehicle & foot) ----------------
    road_lines = []
    rail_lines = []      # (LineString, cls_id, half_width, is_bridge, name)
    for g, c, st, sc, rf, rlf, nm in zip(seg["geom"], seg["class"], seg["subtype"], seg["subclass"],
                                         seg["road_flags"], seg["rail_flags"], seg["names"]):
        if st == "road":
            if c not in ROADS or flag(rf, "is_tunnel"):
                continue
            cid, hw = ROADS[c]
            if sc in ("parking_aisle", "driveway"):
                hw = 2.2
            if sc == "link" and cid <= 2:
                hw = 3.8
            name = (nm or {}).get("primary") if nm else None
            for ln in lines(g):
                road_lines.append((ln, cid, hw, flag(rf, "is_bridge"), name))
        elif st == "rail":
            # Trains run through tunnels too (rails.json); only open track is drawn.
            if c in ("standard_gauge", "rail", "narrow_gauge"):
                rail_lines.extend(lines(g))
            if flag(rlf, "is_tunnel") or flag(rlf, "is_underground") or c in ("subway", "funicular"):
                continue
            for ln in lines(g):
                for ix, iz in tiles_for(ln):
                    t = tiles.get((ix, iz))
                    if not t:
                        continue
                    cl = shapely.clip_by_rect(ln, t.ox, t.oz, t.ox + TILE, t.oz + TILE)
                    for part in lines(cl):
                        if part.length > 0.5:
                            t.d["rails"].append(ring_dm(part.coords, t.ox, t.oz))
    print("roads", len(road_lines), flush=True)
    vehicle_roads = [r for r in road_lines if r[1] in VEHICLE_CLASSES]
    road_tree = STRtree([r[0] for r in vehicle_roads])
    major_tree = STRtree([r[0] for r in vehicle_roads if r[1] <= 4])
    major_lines = [r for r in vehicle_roads if r[1] <= 4]

    for ln, cid, hw, br, name in road_lines:
        for ix, iz in tiles_for(ln):
            t = tiles.get((ix, iz))
            if not t:
                continue
            cl = shapely.clip_by_rect(ln, t.ox - 0.01, t.oz - 0.01, t.ox + TILE + 0.01, t.oz + TILE + 0.01)
            for part in lines(cl):
                if part.length > 0.3:
                    t.d["roads"].append([cid, round(hw * 20)] + ring_dm(part.coords, t.ox, t.oz))

    # ---------------- Bridges: decks where roads/bridges cross deep water ----------------
    deck_parts = []
    for ln, cid, hw, br, name in road_lines:
        if ln.intersects(deep_u):
            deck_parts.append(ln.buffer(hw + 0.6, cap_style="flat"))
    for g, c in zip(inf["geom"], inf["class"]):
        if c == "bridge":
            for p in polys(g):
                if p.intersects(deep_u):
                    deck_parts.append(p)
    decks = shapely.intersection(shapely.unary_union(deck_parts).buffer(0), deep_u.buffer(2.0)).buffer(0)
    decks = shapely.simplify(decks, 0.3)
    print("decks", len(polys(decks)), f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Airport: runways, taxiways, aprons ----------------
    air_parts, runways, gates, aero_parts = [], [], [], []
    for g, c, sub in zip(inf["geom"], inf["class"], inf["subtype"]):
        if sub != "airport":
            continue
        if c in ("runway", "stopway"):
            for ln in lines(g):
                air_parts.append(ln.buffer(23.0, cap_style="flat"))
                if c == "runway":
                    cs = list(ln.coords)
                    runways.append([round(v, 1) for v in (*cs[0], *cs[-1])])
        elif c == "taxiway":
            for ln in lines(g):
                air_parts.append(ln.buffer(11.0))
        elif c in ("apron", "helipad"):
            air_parts += [p.buffer(0) for p in polys(g)]
        elif c == "airport_gate" and isinstance(g, Point):
            gates.append((g.x, g.y))
        elif c in ("international_airport", "airport", "aerodrome"):
            aero_parts.extend(polys(g))
    air_u = shapely.difference(shapely.unary_union(air_parts), water_u).buffer(0) if air_parts else Polygon()
    air_u = shapely.simplify(air_u, 0.5)
    aero_u = shapely.unary_union(aero_parts).buffer(0) if aero_parts else Polygon()
    shapely.prepare(aero_u)
    print("airport", len(air_parts), len(runways), "runways", len(gates), "gates", flush=True)

    # ---------------- Ground, water, green, plaza per tile ----------------
    greens = []
    for g, c in zip(use["geom"], use["class"]):
        if c in GREEN_USE:
            greens += [p.buffer(0) for p in polys(g)]
    for g, c in zip(land["geom"], land["class"]):
        if c in GREEN_LAND:
            greens += [p.buffer(0) for p in polys(g)]
    green_u = shapely.difference(shapely.unary_union(greens), water_u).buffer(0)
    plazas = [p.buffer(0) for g, c in zip(use["geom"], use["class"]) if c in PLAZA_USE for p in polys(g)]
    plaza_u = shapely.difference(shapely.unary_union(plazas), water_u).buffer(0)
    green_u = shapely.difference(green_u, plaza_u).buffer(0)
    green_u = shapely.difference(green_u, air_u).buffer(0)
    plaza_u = shapely.difference(plaza_u, air_u).buffer(0)
    print("green/plaza unions", f"{time.time()-t0:.0f}s", flush=True)
    shapely.prepare(deep_u)
    for key, t in tiles.items():
        b = box(t.ox, t.oz, t.ox + TILE, t.oz + TILE)
        w = shapely.intersection(water_u, b)
        if not w.is_empty:
            t.ground = tri_flat(shapely.difference(b, water_u), t.ox, t.oz)
            t.d["water"] = tri_flat(shapely.intersection(deep_u, b), t.ox, t.oz)
            t.d["shallow"] = tri_flat(shapely.intersection(shallow_u, b), t.ox, t.oz)
            # Quay walls: water outlines inside this tile. [x1,z1,x2,z2,depth_dm]
            for wp, depth in ((shapely.intersection(deep_u, b), 30), (shapely.intersection(shallow_u, b), 4)):
                for p in polys(wp):
                    for ring in [p.exterior] + list(p.interiors):
                        cs = list(ring.coords)
                        for i in range(len(cs) - 1):
                            (x1, z1), (x2, z2) = cs[i], cs[i + 1]
                            mx, mz = (x1 + x2) / 2, (z1 + z2) / 2
                            # Skip the tile's own cut edges.
                            if min(abs(mx - t.ox), abs(mx - t.ox - TILE), abs(mz - t.oz), abs(mz - t.oz - TILE)) < 0.05 and (abs(x1 - x2) < 0.01 or abs(z1 - z2) < 0.01):
                                continue
                            t.d["quay"] += t.rel(x1, z1) + t.rel(x2, z2) + [depth]
        gp = shapely.intersection(green_u, b)
        if not gp.is_empty:
            t.d["green"] = tri_flat(shapely.simplify(gp, 0.4), t.ox, t.oz)
        ap = shapely.intersection(air_u, b)
        if not ap.is_empty:
            t.d["air"] = tri_flat(ap, t.ox, t.oz)
        pp = shapely.intersection(plaza_u, b)
        if not pp.is_empty:
            t.d["plaza"] = tri_flat(shapely.simplify(pp, 0.3), t.ox, t.oz)
        dk = shapely.intersection(decks, b)
        if not dk.is_empty:
            t.d["decks"] = tri_flat(dk, t.ox, t.oz)
            # Parapets along deck edges that hang over water.
            for p in polys(dk):
                cs = list(p.exterior.coords)
                for i in range(len(cs) - 1):
                    (x1, z1), (x2, z2) = cs[i], cs[i + 1]
                    mid = Point((x1 + x2) / 2, (z1 + z2) / 2)
                    if math.hypot(x2 - x1, z2 - z1) > 1.0 and deep_u.buffer(-1.5).contains(mid.buffer(0.5)):
                        t.d["parapets"] += t.rel(x1, z1) + t.rel(x2, z2)
    print("ground/water/green", f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Buildings ----------------
    n_b = 0
    # OSM sometimes maps the same building twice (outline + part). Keep the
    # first of any pair that mostly overlap, so walls don't flicker.
    def overlaps(poly):
        for q in accepted_grid.get((int(poly.centroid.x // 50), int(poly.centroid.y // 50)), []):
            if q.intersects(poly):
                inter = q.intersection(poly).area
                if inter > 0.6 * min(q.area, poly.area):
                    return True
        return False
    accepted_grid = {}
    for g, c, st, h, fl, rs, ug, nm in zip(bld["geom"], bld["class"], bld["subtype"], bld["height"],
                                         bld["num_floors"], bld["roof_shape"], bld["is_underground"], bld["names"]):
        if ug or c in ("roof", "carport", "construction", "ruins", "bunker"):
            continue
        # The cranes are hand-built landmarks (scripts/world/landmarks.gd).
        if nm and "crane" in str((nm or {}).get("primary") or "").lower():
            continue
        for p in polys(g):
            p = orient(shapely.simplify(p, 0.25).buffer(0), 1.0) if p.is_valid else orient(p.buffer(0), 1.0)
            for p in polys(p):
                p = orient(p, 1.0)
                area = p.area
                if area < 6.0:
                    continue
                if overlaps(p):
                    continue
                gx, gz = int(p.centroid.x // 50), int(p.centroid.y // 50)
                for ddx in (-1, 0, 1):
                    for ddz in (-1, 0, 1):
                        accepted_grid.setdefault((gx + ddx, gz + ddz), []).append(p)
                cx, cz = p.centroid.x, p.centroid.y
                t = tile_at(cx, cz, False)
                if t is None:
                    continue
                cls = c or st or ""
                height = h
                if not height and fl:
                    height = fl * 3.2 + 1.5
                small = area < 140
                is_house = cls in ("house", "detached", "semidetached_house", "terrace", "bungalow") or (not c and small and area > 25)
                is_shed = cls in ("garage", "garages", "shed", "outbuilding", "hut", "kiosk", "toilets", "greenhouse") or area < 25
                is_ind = cls in ("industrial", "warehouse", "factory", "manufacture", "storage_tank", "service", "transportation", "agricultural", "hangar", "parking", "train_station")
                is_office = cls in ("office", "commercial", "hotel", "hospital", "medical", "government")
                is_civic = cls in ("church", "cathedral", "chapel", "religious", "civic", "university", "school", "college", "museum", "public", "education", "library", "entertainment")
                rand = rng.random()
                if not height:
                    if is_shed:
                        height = 3.0
                    elif is_house:
                        height = 7.8
                    elif is_ind:
                        height = 8.0 + (4.0 if area > 2000 else 0.0)
                    elif is_office:
                        height = 16.0
                    elif is_civic:
                        height = 15.0
                    else:
                        height = 15.0 if area > 160 else 8.0
                height = max(2.6, min(float(height), 160.0))
                district = district_of(cx, cz)
                pal = PALETTES[district[3]]
                pitched = False
                rise = 0.0
                at_airport = not is_shed and shapely.contains_xy(aero_u, cx, cz)
                if at_airport:
                    # Terminals and hangars: modern glass and white cladding, flat roofs.
                    style, col = 0.6, rng.choice([(0.85, 0.87, 0.9), (0.7, 0.75, 0.8), (0.9, 0.9, 0.88)])
                    height = max(height, 12.0)
                elif is_shed:
                    style, col = 0.1, rng.choice(INDUSTRIAL_COLS)
                elif is_ind:
                    style, col = 0.1, rng.choice(INDUSTRIAL_COLS)
                elif is_house:
                    style, col = 0.8, rng.choice(HOUSE_COLS)
                    pitched, rise = True, 2.4
                elif height > 24 or (is_office and (area > 1500 or height > 18)):
                    style, col = 0.6, rng.choice(OFFICE_COLS)
                else:
                    style, col = 0.9, rng.choice(pal)
                    if district[3] == "harl" and height < 11:
                        style, col = 0.8, rng.choice(HOUSE_COLS)
                    pitched, rise = area < 4000, 2.8 if not is_civic else 4.5
                    # Shops on the ground floor along busy streets.
                    if (cls in ("retail", "commercial") or major_tree.query(p.buffer(9.0), predicate="intersects").size) and height < 26:
                        style = 1.0 if style == 0.9 else style
                if rs == "flat":
                    pitched = False
                if pitched and height > 6:
                    height -= rise * 0.6
                col = tuple(min(1.0, max(0.0, v * (0.92 + 0.16 * rng.random()))) for v in col)
                # Triangulate (indices into the ring vertices, holes included).
                rings = [list(p.exterior.coords)[:-1]] + [list(r.coords)[:-1] for r in p.interiors]
                rings = [r for r in rings if len(r) >= 3]
                flat_pts = [pt for r in rings for pt in r]
                rel = [t.rel(x, z) for (x, z) in flat_pts]
                index = {}
                for i, rp in enumerate(rel):
                    index.setdefault((rp[0], rp[1]), i)
                tri_idx = []
                try:
                    q = Polygon([(r[0] / 10.0, r[1] / 10.0) for r in rel[:len(rings[0])]],
                                [[(rr[0] / 10.0, rr[1] / 10.0) for rr in rel[sum(len(x) for x in rings[:k]):sum(len(x) for x in rings[:k + 1])]] for k in range(1, len(rings))])
                    for tr in shapely.constrained_delaunay_triangles(q).geoms:
                        ids = [index.get((round(x * 10), round(z * 10))) for (x, z) in list(tr.exterior.coords)[:3]]
                        if None in ids:
                            tri_idx = []
                            break
                        tri_idx += ids
                except Exception:
                    tri_idx = []
                if not tri_idx:
                    continue
                inset = 0.0
                if pitched:
                    # Keep the slope inside thin blocks.
                    mrr = p.minimum_rotated_rectangle
                    cs = list(mrr.exterior.coords)
                    w1 = math.dist(cs[0], cs[1]); w2 = math.dist(cs[1], cs[2])
                    inset = min(3.4, 0.42 * min(w1, w2), max(0.0, (area / max(p.length, 1)) * 0.9))
                    if inset < 1.2:
                        pitched = False
                        inset = 0.0
                b = {
                    "h": round(height * 10),
                    "s": round(style * 100),
                    "c": [round(col[0] * 255), round(col[1] * 255), round(col[2] * 255)],
                    "n": [len(r) for r in rings],
                    "p": [v for rp in rel for v in rp],
                    "t": tri_idx,
                }
                if pitched:
                    b["i"] = round(inset * 10)
                    b["r"] = round(rise * 10)
                t.d["bldg"].append(b)
                n_b += 1
    print("buildings", n_b, f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Points: trees, lamps, signals, bus stops, benches, bollards ----------------
    def road_yaw(x, z):
        """Yaw (radians) so that -Z faces along the nearest road."""
        i = road_tree.nearest(Point(x, z))
        ln = vehicle_roads[i][0]
        d = ln.project(Point(x, z))
        a = ln.interpolate(max(0.0, d - 1.0)); b2 = ln.interpolate(min(ln.length, d + 1.0))
        return math.atan2(-(b2.x - a.x), -(b2.y - a.y)), ln, d

    for g, c in zip(land["geom"], land["class"]):
        if c == "tree":
            if isinstance(g, Point):
                t = tile_at(g.x, g.y, False)
                if t:
                    t.d["trees"] += t.rel(g.x, g.y) + [rng.randint(70, 130)]
        elif c == "tree_row":
            for ln in lines(g):
                n = int(ln.length / 8.0)
                for k in range(n + 1):
                    p = ln.interpolate(k * 8.0)
                    t = tile_at(p.x, p.y, False)
                    if t:
                        t.d["trees"] += t.rel(p.x, p.y) + [rng.randint(70, 120)]
        elif c in ("wood", "forest"):
            for p in polys(g):
                if p.intersects(water_u):
                    p = shapely.difference(p, water_u)
                n = min(4000, int(p.area / 90.0))
                minx, minz, maxx, maxz = p.bounds
                placed = 0
                tries = 0
                shapely.prepare(p)
                while placed < n and tries < n * 4:
                    tries += 1
                    x, z = rng.uniform(minx, maxx), rng.uniform(minz, maxz)
                    if shapely.contains_xy(p, x, z):
                        t = tile_at(x, z, False)
                        if t:
                            t.d["trees"] += t.rel(x, z) + [rng.randint(80, 150)]
                        placed += 1
    for g, c in zip(inf["geom"], inf["class"]):
        if isinstance(g, Point):
            t = tile_at(g.x, g.y, False)
            if not t:
                continue
            if c == "street_lamp":
                t.d["lamps"] += t.rel(g.x, g.y)
            elif c == "traffic_signals":
                yaw, _, _ = road_yaw(g.x, g.y)
                t.d["signals"] += t.rel(g.x, g.y) + [round(yaw * 100)]
            elif c == "bus_stop":
                yaw, ln, dd = road_yaw(g.x, g.y)
                t.d["bus"] += t.rel(g.x, g.y) + [round(yaw * 100)]
            elif c == "bench":
                t.d["bench"] += t.rel(g.x, g.y) + [round(rng.uniform(-3.14, 3.14) * 100)]
            elif c == "bollard":
                t.d["bollard"] += t.rel(g.x, g.y)
        elif c in ("wall", "fence", "hedge", "retaining_wall", "city_wall", "guard_rail", "railing"):
            kind = {"wall": 0, "retaining_wall": 0, "city_wall": 0, "fence": 1, "railing": 1, "guard_rail": 1, "hedge": 2}[c]
            for ln in lines(g):
                for ix, iz in tiles_for(ln):
                    t = tiles.get((ix, iz))
                    if not t:
                        continue
                    cl = shapely.clip_by_rect(ln, t.ox, t.oz, t.ox + TILE, t.oz + TILE)
                    for part in lines(cl):
                        if part.length > 0.5:
                            t.d["walls"].append([kind] + ring_dm(part.coords, t.ox, t.oz))
    print("points", f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Kerbside parking ----------------
    all_fp = []
    for t in tiles.values():
        for b in t.d["bldg"]:
            pts = b["p"][: b["n"][0] * 2]
            all_fp.append(Polygon([((pts[i] / 10.0) + t.ox, (pts[i + 1] / 10.0) + t.oz) for i in range(0, len(pts), 2)]).buffer(0))
    fp_tree = STRtree(all_fp)
    n_pk = 0
    for ln, cid, hw, br, name in vehicle_roads:
        if cid not in (4, 5) or br or ln.length < 40:
            continue
        L = ln.length
        d = 14.0
        while d < L - 14.0:
            a = ln.interpolate(d - 1.0); b2 = ln.interpolate(d + 1.0)
            dx, dz = b2.x - a.x, b2.y - a.y
            ll = math.hypot(dx, dz) or 1.0
            dx, dz = dx / ll, dz / ll
            for side in (-1, 1):
                if rng.random() < 0.45:
                    continue
                off = hw - 1.1
                px, pz = (a.x + b2.x) / 2 + (-dz) * off * side, (a.y + b2.y) / 2 + dx * off * side
                if fp_tree.query(Point(px, pz).buffer(2.6), predicate="intersects").size or water_u.contains(Point(px, pz)):
                    continue
                yaw = math.atan2(-dx, -dz) if side > 0 else math.atan2(dx, dz)
                t = tile_at(px, pz, False)
                if t:
                    t.d["parking"] += t.rel(px, pz) + [round(yaw * 100)]
                    n_pk += 1
            d += rng.uniform(11.0, 16.0)
    print("parking", n_pk, f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Road network for traffic, police and pedestrians ----------------
    # Nodes are segment end points (snapped to 0.5 m); edges keep their polyline,
    # road class and half width. Everyone drives on the left.
    node_id = {}
    nodes = []
    edges = []

    def nid(x, z):
        k = (round(x * 2), round(z * 2))
        if k not in node_id:
            node_id[k] = len(nodes)
            nodes.append((x, z))
        return node_id[k]

    for ln, cid, hw, br, name in vehicle_roads:
        ln = shapely.simplify(ln, 0.6)
        cs = list(ln.coords)
        if len(cs) < 2 or ln.length < 1.0:
            continue
        a = nid(*cs[0])
        b = nid(*cs[-1])
        if a == b:
            continue
        edges.append([a, b, cid, round(hw * 10)] + [round(v * 10) for xy in cs for v in xy])
    # Junctions with traffic lights: nodes within 22 m of a signal.
    node_tree = STRtree([Point(x, z) for x, z in nodes])
    sig_nodes = set()
    for g, c in zip(inf["geom"], inf["class"]):
        if c == "traffic_signals" and isinstance(g, Point):
            for i in node_tree.query(g.buffer(22.0)):
                sig_nodes.add(int(i))
    with open(os.path.join(OUT, "roads.json"), "w") as f:
        json.dump({"n": [round(v * 10) for xy in nodes for v in xy], "e": edges, "s": sorted(sig_nodes)}, f, separators=(",", ":"))
    print("road graph", len(nodes), "nodes", len(edges), "edges", flush=True)

    # ---------------- Businesses: real locations, made-up names ----------------
    sys.path.insert(0, HERE)
    import shop_names
    plc = load("place", ["geometry", "names", "confidence", "basic_category", "taxonomy", "id"])
    n_shop = 0
    for g, conf, basic, tax, pid in zip(plc["geom"], plc["confidence"], plc["basic_category"], plc["taxonomy"], plc["id"]):
        if not isinstance(g, Point) or (conf or 0) < 0.55:
            continue
        kind = shop_names.classify((tax or {}).get("primary"), (tax or {}).get("hierarchy"), basic)
        if kind is None:
            continue
        # Hang the sign on the nearest building wall, facing the nearest road.
        cand = fp_tree.query(g.buffer(12.0))
        if not len(cand):
            continue
        best = min(cand, key=lambda i: all_fp[i].distance(g))
        bp = all_fp[best]
        if bp.distance(g) > 12.0 or bp.area < 30:
            continue
        rl = road_tree.query(g.buffer(60.0))
        if not len(rl):
            continue
        road = min(rl, key=lambda i: vehicle_roads[i][0].distance(g))
        rp = shapely.ops.nearest_points(vehicle_roads[road][0], g)[0]
        wall = shapely.ops.nearest_points(bp.exterior, rp)[0]
        dx, dz = rp.x - wall.x, rp.y - wall.y
        ll = math.hypot(dx, dz)
        if ll < 0.5:
            continue
        dx, dz = dx / ll, dz / ll
        sx, sz = wall.x + dx * 0.25, wall.y + dz * 0.25
        t = tile_at(sx, sz, False)
        if not t:
            continue
        yaw = math.atan2(dx, dz)
        kid = shop_names.KIND_IDS.index(kind)
        t.d["shops"].append(t.rel(sx, sz) + [round(yaw * 100), kid, shop_names.name_for(kind, pid)])
        n_shop += 1
    print("shops", n_shop, f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Write tiles ----------------
    names = []
    total = 0
    for (ix, iz), t in tiles.items():
        if t.empty() and t.ground is None:
            continue
        data = dict(t.d)
        data = {k: v for k, v in data.items() if v}
        if t.ground is not None:
            data["ground"] = t.ground
        s = json.dumps(data, separators=(",", ":"))
        with open(os.path.join(OUT, "tiles", f"{ix}_{iz}.json"), "w") as f:
            f.write(s)
        total += len(s)
        names.append([ix, iz])
    print("tiles", len(names), f"{total/1e6:.1f} MB", f"{time.time()-t0:.0f}s", flush=True)

    # ---------------- Railways (whole lines, for trains) ----------------
    merged = shapely.line_merge(shapely.unary_union(rail_lines)) if rail_lines else None
    rails_out = []
    for ln in lines(merged):
        ln = shapely.simplify(ln, 0.8)
        if ln.length < 30:
            continue
        rails_out.append([round(v * 10) for xy in ln.coords for v in xy])
    with open(os.path.join(OUT, "rails.json"), "w") as f:
        json.dump(rails_out, f, separators=(",", ":"))
    print("rail lines", len(rails_out), flush=True)

    # Stations (train spawns) and boat moorings.
    stations = []
    for g, c, nm in zip(inf["geom"], inf["class"], inf.get("names", [None] * len(inf["geom"]))):
        if c == "railway_station" and isinstance(g, Point):
            stations.append([((nm or {}).get("primary") or "Station"), round(g.x, 1), round(g.y, 1)])
    boat_spots = []
    river = shapely.buffer(deep_u, -9.0)
    for p in polys(river):
        if p.area < 3000:
            continue
        ring = p.exterior
        n = int(ring.length / 320.0)
        for k in range(n):
            a = ring.interpolate(k * 320.0)
            b2 = ring.interpolate(k * 320.0 + 5.0)
            yaw = math.atan2(-(b2.x - a.x), -(b2.y - a.y))
            boat_spots.append([round(a.x, 1), round(a.y, 1), round(yaw, 2)])
    term = proj_xy(-4.4318, 55.8697)
    plane_spots = []
    for gx, gz in gates:
        yaw = math.atan2(-(term[0] - gx), -(term[1] - gz))
        plane_spots.append([round(gx, 1), round(gz, 1), round(yaw, 2)])
    print("stations", len(stations), "boat spots", len(boat_spots), "plane spots", len(plane_spots), flush=True)

    # ---------------- Landmarks & index ----------------
    def P(lon, lat):
        x, z = proj_xy(lon, lat)
        return [round(x, 1), round(z, 1)]

    index = {
        "tile": TILE,
        "origin": [LON0, LAT0],
        "bounds": [W, N, E, S],
        "tiles": names,
        "districts": [[n, round(x, 1), round(z, 1)] for n, x, z, _ in DISTRICT_XY],
        "landmarks": {
            "titan_crane": P(-4.40869, 55.89733),
            "finnieston_crane": P(-4.28453, 55.85825),
            "duke_statue": P(-4.25203, 55.86009),
            "kelvingrove": P(-4.29062, 55.86859),
            "armadillo": P(-4.28784, 55.85965),
            "hydro": P(-4.28521, 55.86015),
            "clyde_arc": P(-4.28292, 55.85706),
            "george_square": P(-4.25022, 55.86115),
            "city_chambers": P(-4.24827, 55.86093),
            "central_station": P(-4.25790, 55.85950),
            "queen_street": P(-4.25123, 55.86249),
            "barrowland": P(-4.23674, 55.85514),
            "peoples_palace": P(-4.23703, 55.85134),
            "cathedral": P(-4.23456, 55.86301),
            "university": P(-4.28854, 55.87149),
            "riverside_museum": P(-4.30632, 55.86516),
            "clydebank_station": P(-4.40416, 55.90057),
            "byres_road": P(-4.29359, 55.87527),
            "glasgow_airport": P(-4.4318, 55.8697),
            "airport_drop_off": P(-4.4335, 55.8668),
            "dalmuir": P(-4.4264, 55.9119),
        },
        "runways": runways,
        "stations": stations,
        "boat_spots": boat_spots,
        "plane_spots": plane_spots,
    }
    with open(os.path.join(OUT, "index.json"), "w") as f:
        json.dump(index, f, separators=(",", ":"))

    # ---------------- Minimap image ----------------
    from PIL import Image, ImageDraw
    MPP = 5.0
    w_px, h_px = int((E - W) / MPP), int((S - N) / MPP)
    img = Image.new("RGB", (w_px, h_px), (44, 46, 50))
    dr = ImageDraw.Draw(img)

    def px(x, z):
        return ((x - W) / MPP, (z - N) / MPP)

    def fill(geom, colr):
        for p in polys(geom):
            dr.polygon([px(*c) for c in p.exterior.coords], fill=colr)
            for r in p.interiors:
                dr.polygon([px(*c) for c in r.coords], fill=(44, 46, 50))

    fill(green_u, (52, 78, 52))
    fill(plaza_u, (70, 68, 66))
    fill(air_u, (58, 58, 60))
    fill(water_u, (38, 62, 92))
    for t in tiles.values():
        for b in t.d["bldg"]:
            pts = b["p"][: b["n"][0] * 2]
            dr.polygon([px(pts[i] / 10.0 + t.ox, pts[i + 1] / 10.0 + t.oz) for i in range(0, len(pts), 2)], fill=(62, 62, 66))
    colours = {0: (222, 160, 70), 1: (210, 175, 100), 2: (200, 200, 200), 3: (190, 190, 190), 4: (175, 175, 175),
               5: (150, 150, 152), 6: (115, 115, 118), 7: (130, 122, 112), 8: (92, 96, 92)}
    for ln, cid, hw, br, name in sorted(road_lines, key=lambda r: -r[1]):
        if cid == 8:
            continue
        dr.line([px(*c) for c in ln.coords], fill=colours[cid], width=max(1, int(round(hw * 2 / MPP))))
    img.save(os.path.join(OUT, "minimap.png"), optimize=True)
    print("minimap", w_px, h_px, f"{time.time()-t0:.0f}s", flush=True)


if __name__ == "__main__":
    main()
