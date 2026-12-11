"""Download real Glasgow map data from Overture Maps (open data, ODbL/CDLA:
see docs/CREDITS.md) for the game's bounding box, into raw/*.parquet.

Run once: python3 fetch_overture.py   (needs: pip install pyarrow)
"""
import os, sys, time
import pyarrow.fs as fs
import pyarrow.dataset as ds
import pyarrow.parquet as pq
import pyarrow.compute as pc

RELEASE = "2026-11-18.0"
# West: Dalmuir/Clydebank (Titan crane). East: Parkhead. South: Queen's Park. North: Maryhill.
W, S, E, N = -4.475, 55.828, -4.195, 55.916
THEMES = {
    "building": "theme=buildings/type=building",
    "segment": "theme=transportation/type=segment",
    "water": "theme=base/type=water",
    "land_use": "theme=base/type=land_use",
    "land": "theme=base/type=land",
    "infrastructure": "theme=base/type=infrastructure",
    "place": "theme=places/type=place",
}

proxy = os.environ.get("HTTPS_PROXY") or None
s3 = fs.S3FileSystem(anonymous=True, region="us-west-2", proxy_options=proxy)
os.makedirs("raw", exist_ok=True)
for name in sys.argv[1:] or THEMES:
    t = time.time()
    path = f"overturemaps-us-west-2/release/{RELEASE}/{THEMES[name]}/"
    d = ds.dataset(path, filesystem=s3, format="parquet")
    f = ((pc.field("bbox", "xmin") < E) & (pc.field("bbox", "xmax") > W) &
         (pc.field("bbox", "ymin") < N) & (pc.field("bbox", "ymax") > S))
    cols = [c for c in ["id", "geometry", "bbox", "class", "subtype", "names", "height",
                        "num_floors", "roof_shape", "roof_color", "facade_color", "facade_material",
                        "roof_material", "subclass", "road_flags", "level_rules", "road_surface",
                        "is_underground", "level", "surface", "elevation", "has_parts", "speed_limits",
                        "access_restrictions", "rail_flags", "is_bridge", "is_tunnel",
                        "categories", "confidence", "basic_category", "taxonomy"] if c in d.schema.names]
    tbl = d.to_table(columns=cols, filter=f)
    pq.write_table(tbl, f"raw/{name}.parquet")
    print(name, tbl.num_rows, f"{time.time()-t:.0f}s", flush=True)
