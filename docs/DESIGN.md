# The Scheme: design document (v0.2)

An original open-world crime drama for Android, set in a stylised Glasgow.
All characters, gangs, brands and businesses are invented. Real place names are
used for geography only.

## Engine decision
Godot 4.8 (Mobile renderer, Vulkan) instead of Unity. Unity can't be installed
or licensed in the cloud session that builds the game, but Godot can. That means
every build is compiled, run and screenshot-tested before it reaches you.
Folders follow the original spec: `scripts/{core,player,vehicles,ai,missions,ui,world,save}`.
Data lives in plain GDScript data classes (Godot's equivalent of ScriptableObjects),
for example `scripts/world/city_data.gd` and `scripts/vehicles/vehicle_data.gd`.

## Protagonist
**Mick Reid**, late 20s, bearded ex-courier from Dalmuir, Clydebank, and a die-hard Glasgow Clovers fan (green and white hoops, never without his scarf). His da Rab,
a black-cab driver, "owes" the Moran firm £60,000, and Big Tam Moran has passed the debt to Mick.
His Mrs, Jolene, sells pictures of her hairy toes online; his maw Senga is a school dinner lady;
his wee sister Shannon is the leverage. Rab dies at the wheel of his cab after a sausage supper, midway through the story.

## Story
The full plot, cast and storyboards are in `docs/STORY.md`.

## Arc (summary)
- **Hook:** Mick's courier van is nicked with a Moran package in the back. He chases it through the West End.
- **Rising action:** debt collecting, getaway driving, robberies and a nightclub break-in. The work gets nastier.
- **Twist:** the debt was paid years ago. DS Alan Kerr, the bent detective who keeps "warning him off", kept it alive with Tam Moran so they'd always have a deniable getaway driver: Rab, and now Mick.
- **Finale:** a shootout at the shipyards, then a boat chase down the Clyde at dusk. Mick chooses: hand the evidence to the press, or take the money and run.

## Tone and content (mature)
- Adult story with strong language, stylised violence and robberies.
- A settings toggle reduces violence and swearing.
- Dialogue is written in Glaswegian voice and slang, readable with subtitles.
- Street types include neds (tracksuits, aggressive, will mug or square up to you) and goths (black clothes, hang about Kelvingrove and the Merchant City steps). Ordinary punters, students, buskers and so on make up the rest.
- **Football derby:** two fictional rival Glasgow clubs, Glasgow Clovers (green and white hoops) and Glasgow Sevco (royal blue). On derby days rival fans brawl in the streets, as a random event and in one mission beat. Real club names and crests are left out (trademarks), and so is sectarian or religious abuse (Play Store hate-speech policy). There's plenty of banter and swearing.
- **Girder**, a fictional orange fizzy drink, "Made in Scotland. Fae scrap." It appears on billboards and shop fronts, and later in vending machines as a health pick-up. Irn-Bru itself is a registered trademark, so the game uses a parody brand.

## Missions (6 main, plus a special)
Chapter titles are well-known Scottish sayings (see `docs/STORY.md`).
1. **Clyde Built:** punch the TV licence man, then a stolen van chase through the West End (tutorial)
2. **Gonnae No' Dae That:** debt collection round the Merchant City (intimidation and timed driving)
3. **It's a Braw Bricht Moonlicht Nicht:** getaway from a Finnieston warehouse, with a police chase over the Clyde
4. **Haud Yer Wheesht:** stealth break-in at an East End goth club
5. **Gaun Yersel':** Subway pursuit with a boarding sequence
6. **Here's Tae Us, Wha's Like Us:** finale, shipyard shootout and boat chase at dusk

**Special mission, "Haste Ye Back" (playable):** race to Glasgow Airport for the Amsterdam away game, punch a stag-do lad whose kilt is on fire, make the flight, end up in Prestwick.

**Stealable vehicles:** cars, vans, bikes, buses and black cabs on the roads; rib boats on the Clyde and canals; Scot Trail electric trains (navy and white) on the real railway lines, guarded by the purple-vested Track Safe team at every station (they run through tunnels and pick a branch at junctions with left/right); turboprop planes at the Glasgow Airport gates (stick to pitch and bank, pedals for throttle, no getting out in mid-air).

**Special mission, "Keep the Heid":** drunk students nick the traffic cone off the Duke's head. Chase them through the city centre, get the cone back and put it back on the Duke before the polis arrive.

Side activities: taxi fares, street racing, package delivery, vigilante patrol,
landmark photography, pub darts, and shop and bookie robberies.

## Map
The world is **real Glasgow at real scale**: about 14 km by 9 km, from Clydebank and the
Titan crane in the west to Parkhead in the east, Maryhill in the north and Queen's Park in the
south. It's generated from Overture Maps / OpenStreetMap data (see `docs/CREDITS.md`):
- 79,000 real building footprints with real heights where known
- every street, the M8 and the Kingston Bridge, the Clyde, the Kelvin and the Forth & Clyde Canal
- parks, 56,000 real trees, 48,000 street lamps, traffic lights, bus stops, benches, walls

`tools/osm/build_map.py` cuts it into 250 m tiles. `scripts/world/city_streamer.gd` loads
the tiles around the player and builds them a few at a time, so the whole city fits on a phone.
The game starts on the quay beside the Titan crane in Clydebank.
Mick's home (Dalmuir) is just west of the map edge, next door.

## Graphics target and honest limits
GTA IV-level visuals came from hundreds of artists hand-modelling every street.
This project is code-generated, so it can't match that by itself. The plan is to
get as close as possible on a mid-range phone:
- Real map layout and building footprints
- Textured facades with normal maps (CC0 sandstone, brick and glass)
- Better street props, wet-road reflections, sky and fog, and post-processing
- Proper character and vehicle models (CC0 and Mixamo) to replace the box placeholders

## Milestones
1. **Done (v0.1):** the city, on-foot movement, driving 6 vehicle types, touch, keyboard and gamepad controls, HUD, minimap, day/night, weather, hotwire, pause/settings menu.
2. Real Glasgow map from OpenStreetMap, plus the graphics overhaul.
3. Traffic, pedestrians (neds, goths, fans), combat and weapons.
4. Wanted system, police and helicopter.
5. Missions, dialogue, story and the cone mission.
6. Economy, shops, phone, save/load.
7. Audio and radio, then Play Store release build (AAB, signing, store listing).
