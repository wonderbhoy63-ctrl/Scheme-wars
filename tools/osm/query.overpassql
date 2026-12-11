[out:json][timeout:180];
(
  way["highway"](55.843,-4.312,55.874,-4.222);
  way["building"](55.843,-4.312,55.874,-4.222);
  way["natural"="water"](55.843,-4.312,55.874,-4.222);
  way["waterway"="riverbank"](55.843,-4.312,55.874,-4.222);
  relation["natural"="water"](55.843,-4.312,55.874,-4.222);
  way["leisure"~"park|garden|pitch"](55.843,-4.312,55.874,-4.222);
  way["landuse"~"grass|railway|industrial"](55.843,-4.312,55.874,-4.222);
  way["railway"~"rail|subway"](55.843,-4.312,55.874,-4.222);
  node["railway"="station"](55.843,-4.312,55.874,-4.222);
  node["amenity"~"pub|bar|fast_food|cafe"](55.843,-4.312,55.874,-4.222);
  node["shop"](55.843,-4.312,55.874,-4.222);
);
out geom qt;
