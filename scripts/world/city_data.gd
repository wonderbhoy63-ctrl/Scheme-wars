class_name CityData
extends RefCounted
## The layout of stylised Glasgow, kept as plain data.
## Coordinates are metres. X runs west (-) to east (+); Z runs north (-) to south (+).
## The map spans -1000..1000 on both axes (2 km x 2 km).
##
## The street network is a 100 m grid (21 x 21 junctions). District rules decide
## which grid edges exist, what kind of road they are and what is built in each
## 100 m cell. Change the tables below to reshape the city: the builder reads
## nothing else.

const HALF := 1000.0
const GRID := 100.0
const N := 21  # junctions per axis

# The River Clyde runs east-west between the quay roads at z=100 and z=200.
const RIVER_NORTH := 110.0
const RIVER_SOUTH := 190.0
const WATER_Y := -2.6
const RIVER_BED_Y := -9.0

# Road corridor widths (asphalt plus pavements).
const ROAD_W := 18.0
const ROAD_ASPHALT := 12.0
const MOTORWAY_W := 30.0
const MOTORWAY_ASPHALT := 26.0

## Bridges over the Clyde (x position -> name).
const BRIDGES := {
	-600: "Clyde Arc (the Squinty Bridge)",
	-300: "Kingston Bridge (M8)",
	0: "Jamaica Bridge",
	300: "Victoria Bridge",
	700: "Albert Bridge",
}

## The M8: across the north of the map at z=-800, then south over the river at x=-300.
const M8_Z := -800.0
const M8_X := -300.0

## Districts. Each has one or more rects (x, z, width, depth) and building rules.
## heights: [min, max] metres. colors: palette picked per building.
## style: 1.0 = stone/tenement windows, 0.6 = office glass, 0.2 = industrial.
const DISTRICTS := [
	{
		"id": "clydebank", "name": "Dalmuir & Clydebank",
		"rects": [Rect2(-1000, -500, 300, 600)],
		"heights": [12.0, 15.0], "tower_chance": 0.10, "tower_height": [34.0, 48.0],
		"depth": [13.0, 16.0], "style": 1.0, "gap_chance": 0.12,
		"colors": [Color(0.5, 0.21, 0.14), Color(0.6, 0.5, 0.38), Color(0.42, 0.42, 0.44)],
	},
	{
		"id": "west_end", "name": "West End",
		"rects": [Rect2(-1000, -1000, 700, 500), Rect2(-700, -500, 400, 100)],
		"heights": [14.0, 18.0], "tower_chance": 0.0, "tower_height": [0.0, 0.0],
		"depth": [14.0, 17.0], "style": 1.0, "gap_chance": 0.06,
		"colors": [Color(0.52, 0.2, 0.13), Color(0.46, 0.18, 0.12), Color(0.66, 0.53, 0.36)],
	},
	{
		"id": "finnieston", "name": "Finnieston & the Waterfront",
		"rects": [Rect2(-700, -400, 400, 500)],
		"heights": [12.0, 24.0], "tower_chance": 0.08, "tower_height": [30.0, 45.0],
		"depth": [14.0, 20.0], "style": 0.6, "gap_chance": 0.15,
		"colors": [Color(0.44, 0.2, 0.14), Color(0.38, 0.43, 0.48), Color(0.64, 0.55, 0.42)],
	},
	{
		"id": "city_centre", "name": "City Centre",
		"rects": [Rect2(-300, -1000, 600, 1100)],
		"heights": [18.0, 34.0], "tower_chance": 0.12, "tower_height": [45.0, 70.0],
		"depth": [16.0, 24.0], "style": 0.6, "gap_chance": 0.03,
		"colors": [Color(0.66, 0.57, 0.43), Color(0.55, 0.5, 0.43), Color(0.3, 0.36, 0.42), Color(0.5, 0.22, 0.15)],
	},
	{
		"id": "merchant_city", "name": "Merchant City",
		"rects": [Rect2(300, -600, 300, 700)],
		"heights": [14.0, 22.0], "tower_chance": 0.0, "tower_height": [0.0, 0.0],
		"depth": [14.0, 18.0], "style": 1.0, "gap_chance": 0.08,
		"colors": [Color(0.44, 0.19, 0.12), Color(0.64, 0.53, 0.38), Color(0.38, 0.23, 0.18)],
	},
	{
		"id": "east_end", "name": "East End",
		"rects": [Rect2(300, -1000, 700, 400), Rect2(600, -600, 400, 700)],
		"heights": [7.0, 12.0], "tower_chance": 0.05, "tower_height": [30.0, 40.0],
		"depth": [18.0, 30.0], "style": 0.2, "gap_chance": 0.2,
		"colors": [Color(0.4, 0.43, 0.45), Color(0.44, 0.2, 0.14), Color(0.33, 0.35, 0.31)],
	},
	{
		"id": "southside", "name": "Southside",
		"rects": [Rect2(-1000, 200, 2000, 800)],
		"heights": [13.0, 16.0], "tower_chance": 0.03, "tower_height": [36.0, 50.0],
		"depth": [13.0, 16.0], "style": 1.0, "gap_chance": 0.08,
		"colors": [Color(0.52, 0.2, 0.14), Color(0.47, 0.18, 0.13), Color(0.56, 0.25, 0.17)],
	},
]

## Open spaces: no buildings, internal roads removed.
const PARKS := [
	{"name": "Kelvingrove Park", "rect": Rect2(-900, -600, 300, 200), "pond": Vector2(-760, -500)},
	{"name": "Glasgow Green", "rect": Rect2(500, 0, 400, 100), "pond": Vector2(-99999, 0)},
	{"name": "Queen's Park", "rect": Rect2(0, 600, 300, 200), "pond": Vector2(150, 720)},
]

## Edges that stay even though they run through a park (bridge approaches).
const KEEP_EDGES := [Vector2(700, 50)]

## Paved pedestrian streets (Buchanan Street). Edge midpoints.
const PEDESTRIAN_EDGES := [Vector2(-100, -550), Vector2(-100, -450), Vector2(-100, -350), Vector2(-100, -250)]

## High streets get shop signs on the ground floor.
const HIGH_STREETS := [
	{"name": "Byres Road", "x": -900.0, "z0": -1000.0, "z1": -600.0},
	{"name": "Dumbarton Road", "z": -200.0, "x0": -1000.0, "x1": -700.0},
	{"name": "Argyle Street", "z": -100.0, "x0": -700.0, "x1": 300.0},
	{"name": "Gallowgate", "z": -100.0, "x0": 500.0, "x1": 1000.0},
	{"name": "Victoria Road", "x": 100.0, "z0": 300.0, "z1": 1000.0},
	{"name": "Pollokshaws Road", "z": 400.0, "x0": -600.0, "x1": 400.0},
]

## Fictional shop names for ground-floor signs.
const SHOP_NAMES := [
	"The Frying Scotsman", "Steak Bake Co.", "The Drookit Dug", "Pieces & Pies",
	"Clyde Fry", "The Steamie", "Bridie Brothers", "Tam's Barbers", "Scran & Co.",
	"Ginger & Tablet", "The Wee Shop", "Bevvy Off-Licence", "The Clootie", "Haud Yer Horses",
	"Mince 'n' Tatties", "Patter Merchants", "Clydebuilt Records", "The Scunnered Swan",
	"Dear Green Deli", "Messages Mini-Mart", "Peely-Wally Tanning", "Close Mouth Café",
	"Girder Bar & Grill", "Buckie Bargains", "The Bookie's Bung", "Greetin' Faces Tattoo",
]

## Landmark cells, keyed by the cell's minimum x/z corner (its north-west corner).
## The builder skips generic buildings in these cells and calls its own function.
const LANDMARKS := {
	Vector2i(-900, -900): "university",
	Vector2i(-800, -700): "kelvin_galleries",
	Vector2i(-600, 0): "the_shell",
	Vector2i(-700, 0): "the_dome",
	Vector2i(-100, -500): "george_square",
	Vector2i(0, -500): "city_chambers",
	Vector2i(-200, -300): "central_station",
	Vector2i(100, -400): "duke_statue",
	Vector2i(700, -100): "barrowfield_ballroom",
	Vector2i(800, -800): "cathedral",
	Vector2i(-800, 200): "shipyard",
	Vector2i(-700, 200): "shipyard",
}

## Billboards for Girder, the fictional orange fizzy drink (position, facing yaw).
const BILLBOARDS := [
	[Vector3(-860, 0, -812), 0.0], [Vector3(-420, 0, -788), PI], [Vector3(250, 0, -812), 0.0],
	[Vector3(-312, 0, 520), PI * 0.5], [Vector3(-950, 0, -188), PI], [Vector3(560, 0, -112), 0.0],
]
const BILLBOARD_LINES := ["GIRDER. Made in Scotland. Fae scrap.", "GIRDER: Cures whit ails ye*", "Hungover? GIRDER.", "GIRDER: Orange. Fizzy. Pure dead brilliant."]

## Where things are. Used for spawning, missions and the map.
const PLACES := {
	"davies_flat": Vector3(-912, 0, -250),          # Dalmuir tenement, west side of the road
	"player_spawn": Vector3(-908.5, 0.3, -250),
	"davies_car": Vector3(-904.6, 0.3, -226),
	"moran_scrapyard": Vector3(900, 0, -500),
}


static func district_at(x: float, z: float) -> Dictionary:
	for d in DISTRICTS:
		for r in d.rects:
			if r.has_point(Vector2(x, z)):
				return d
	return DISTRICTS[DISTRICTS.size() - 1]


static func park_at(x: float, z: float) -> Dictionary:
	for p in PARKS:
		if p.rect.has_point(Vector2(x, z)):
			return p
	return {}


static func is_river(z: float) -> bool:
	return z > RIVER_NORTH and z < RIVER_SOUTH


static func node_pos(i: int, j: int) -> Vector2:
	return Vector2(-HALF + GRID * i, -HALF + GRID * j)


## Road type for the grid edge between two junctions, or "" if there is no road.
static func edge_type(a: Vector2, b: Vector2) -> String:
	var mid := (a + b) * 0.5
	var vertical := is_equal_approx(a.x, b.x)
	# Crossing the river: only at bridges.
	if vertical and a.y < RIVER_NORTH and b.y > RIVER_SOUTH:
		if BRIDGES.has(int(a.x)):
			return "motorway" if is_equal_approx(a.x, M8_X) else "bridge"
		return ""
	# Parks remove their inner roads.
	for p in PARKS:
		var r: Rect2 = p.rect
		if mid.x > r.position.x + 1 and mid.x < r.end.x - 1 and mid.y > r.position.y + 1 and mid.y < r.end.y - 1:
			if not KEEP_EDGES.has(mid):
				return ""
	if not vertical and is_equal_approx(a.y, M8_Z):
		return "motorway"
	if vertical and is_equal_approx(a.x, M8_X) and a.y >= M8_Z:
		return "motorway"
	if PEDESTRIAN_EDGES.has(mid):
		return "pedestrian"
	var d := district_at(mid.x, mid.y)
	if d.id == "merchant_city":
		return "cobbled"
	return "road"


static func road_width(t: String) -> float:
	return MOTORWAY_W if t == "motorway" else ROAD_W


static func asphalt_width(t: String) -> float:
	return MOTORWAY_ASPHALT if t == "motorway" else ROAD_ASPHALT
