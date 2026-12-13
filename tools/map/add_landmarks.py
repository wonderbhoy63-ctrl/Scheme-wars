"""Adds the game's named places for the bigger map (v2.8) to index.json.
Run after build_map.py:  python3 -I tools/map/add_landmarks.py <map folder>
Coordinates are real lon/lat, projected the same way build_map.py does.
Club grounds use the game's made-up names (Clovers Park, Sevco Stadium)."""
import json, math, os, sys

LON0, LAT0 = -4.30, 55.866
KX = math.cos(math.radians(LAT0)) * 111320.0
KZ = 110574.0
NEW = {
    "clovers_park": (-4.2055, 55.8497),
    "sevco_park": (-4.3092, 55.8532),
    "hampden": (-4.2518, 55.8258),
    "paisley_abbey": (-4.4237, 55.8452),
    "pollok_park": (-4.3112, 55.8306),
    "braehead": (-4.3672, 55.8752),
    "tollcross_park": (-4.1755, 55.8453),
    "erskine_bridge": (-4.4628, 55.9222),
    "shawlands": (-4.2925, 55.8290),
    "knightswood": (-4.3355, 55.8965),
    "drumchapel": (-4.3700, 55.9065),
    "shettleston": (-4.1600, 55.8530),
}

folder = sys.argv[1] if len(sys.argv) > 1 else "data/map"
p = os.path.join(folder, "index.json")
d = json.load(open(p))
for k, (lon, lat) in NEW.items():
    d["landmarks"][k] = [round((lon - LON0) * KX, 1), round(-(lat - LAT0) * KZ, 1)]
json.dump(d, open(p, "w"), separators=(",", ":"))
print("landmarks", len(d["landmarks"]))
