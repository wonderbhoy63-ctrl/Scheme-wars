# Credits and data licences

## Map data
The Glasgow map (streets, buildings, the river, parks, trees, street lamps, traffic lights,
bus stops) is generated from **Overture Maps Foundation** data, release 2026-11-18.0,
which is built mostly from **OpenStreetMap**.

- © OpenStreetMap contributors. Available under the Open Database Licence (ODbL) 1.0:
  https://www.openstreetmap.org/copyright
- Overture Maps data: https://overturemaps.org (ODbL for OSM-derived layers,
  CDLA Permissive 2.0 for others)

The ODbL needs this credit to be shown in the game (credits screen and store listing).
The converted map in `data/map/` is a "derivative database". If you share the map data on its
own, it must stay under the ODbL. The game itself (code and art) can be under any licence.

To rebuild the map: `python3 tools/osm/fetch_overture.py && python3 tools/osm/build_map.py`.

## Everything else
All code, sounds (synthesised in `scripts/core/audio.gd`), characters, story and brand names
(Glasgow Clovers, Glasgow Sevco, Girder, Moran's Bronze...) are original to this project.
