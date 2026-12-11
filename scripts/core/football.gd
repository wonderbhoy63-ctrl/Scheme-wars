class_name Football
extends RefCounted
## The Glasgow Clovers' fixture calendar, taken from the real 2026-27 Scottish
## Premiership dates (Celtic's fixtures; the clubs keep their made-up names in game).
##
## In-game day 0 is Sunday 20 September 2026, the first derby of the real season
## (the prologue in docs/STORY.md). Every in-game day is a real calendar date from
## there on; after the season ends (mid-May) the calendar loops back to the start
## of the 2026-27 season, 364 days earlier, so weekdays stay right.
## Mick only wears his scarf on match days.
##
## Sources: Sky Sports, ESPN, GlasgowWorld and Vavel fixture lists, December 2026.
## Where they disagreed, the date two or more sources gave was used. Three pre-split
## dates were not found and are left out rather than guessed. Post-split dates are
## not published until spring 2027, so those five are placeholders on the usual
## split weekends and marked "tbc".

const DERBY := "Glasgow Sevco"
## Real club -> made-up name used in the game.
const CLUBS := {
	"Rangers": DERBY, "Aberdeen": "Granite City", "Dundee": "Tayside Rovers", "Dundee United": "Tayside United",
	"Hearts": "Gorgie Athletic", "Hibernian": "Leith Harbour", "Motherwell": "Lanark Thistle",
	"Kilmarnock": "Ayrshire United", "St Mirren": "Paisley Mill", "St Johnstone": "Perth City", "Falkirk": "Forth Valley",
}
## [date, kick-off hour, home?, real opponent, confirmed?]
const SEASON := [
	["2026-08-03", 19.5, true, "Dundee", true],
	["2026-08-09", 15.0, false, "Kilmarnock", true],
	["2026-08-22", 15.0, false, "St Johnstone", true],
	["2026-08-29", 15.0, true, "Falkirk", true],
	["2026-09-02", 19.75, true, "Aberdeen", true],
	["2026-09-05", 15.0, false, "St Mirren", true],
	["2026-09-20", 12.0, true, "Rangers", true],
	["2026-10-10", 15.0, false, "Motherwell", true],
	["2026-10-18", 15.0, true, "Hearts", true],
	["2026-10-25", 15.0, false, "Hibernian", true],
	["2026-10-28", 19.75, true, "Dundee United", true],
	["2026-11-01", 15.0, false, "Falkirk", true],
	["2026-11-07", 15.0, true, "Kilmarnock", true],
	["2026-11-21", 15.0, true, "St Mirren", true],
	["2026-11-28", 15.0, false, "Hearts", true],
	["2026-12-02", 19.75, false, "Dundee", true],
	["2026-12-05", 15.0, true, "St Johnstone", true],
	["2026-12-12", 15.0, true, "Hibernian", true],
	["2026-12-19", 15.0, false, "Aberdeen", true],
	["2026-12-26", 15.0, true, "Motherwell", true],
	["2026-12-30", 19.75, false, "Dundee United", true],
	["2027-01-02", 12.0, false, "Rangers", true],
	["2027-01-09", 15.0, true, "Dundee", true],
	["2027-01-30", 15.0, true, "Falkirk", true],
	["2027-02-13", 15.0, true, "Hearts", true],
	["2027-02-20", 15.0, false, "Hibernian", true],
	["2027-02-27", 12.0, true, "Rangers", true],
	["2027-03-20", 15.0, true, "Aberdeen", true],
	["2027-04-03", 15.0, false, "Kilmarnock", true],
	["2027-04-10", 15.0, true, "Dundee United", true],
	# After the split (dates not yet announced).
	["2027-04-25", 12.0, false, "Rangers", false],
	["2027-05-02", 15.0, true, "Hearts", false],
	["2027-05-09", 15.0, false, "Aberdeen", false],
	["2027-05-13", 19.75, true, "Hibernian", false],
	["2027-05-16", 15.0, false, "Motherwell", false],
]
const DAY0 := "2026-09-20"
const SEASON_START := "2026-07-27"   # a Monday, a week before the opener
const SEASON_DAYS := 364             # 52 weeks, so weekdays repeat exactly
const WEEKDAYS := ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

static var _cache: Array = []


static func _unix(iso: String) -> int:
	return Time.get_unix_time_from_datetime_string(iso + "T12:00:00")


## Days from the season start for an in-game day (0 .. SEASON_DAYS-1).
static func _season_index(day: int) -> int:
	var off := (_unix(DAY0) - _unix(SEASON_START)) / 86400
	return posmod(day + off, SEASON_DAYS)


## The real calendar date for an in-game day, as a Time datetime dictionary.
static func date_of(day: int) -> Dictionary:
	return Time.get_datetime_dict_from_unix_time(_unix(SEASON_START) + _season_index(day) * 86400)


static func weekday_name(day: int) -> String:
	return WEEKDAYS[int(date_of(day).weekday)]


## "Sun 20 Sep"
static func date_text(day: int) -> String:
	var d := date_of(day)
	return "%s %d %s" % [weekday_name(day).substr(0, 3), int(d.day), MONTHS[int(d.month) - 1]]


## Every fixture: [{index, round, opponent, home, kickoff, confirmed}], index = days from season start.
static func fixtures() -> Array:
	if not _cache.is_empty():
		return _cache
	var out: Array = []
	var start := _unix(SEASON_START)
	var r := 1
	for f in SEASON:
		out.append({"index": int((_unix(f[0]) - start) / 86400), "round": r, "opponent": CLUBS[f[3]],
			"home": f[2], "kickoff": f[1], "confirmed": f[4], "date": f[0]})
		r += 1
	_cache = out
	return out


## The fixture on a given in-game day, or {} if there's no game that day.
static func fixture_on(day: int) -> Dictionary:
	var i := _season_index(day)
	for f in fixtures():
		if f.index == i:
			return f
	return {}


static func is_match_day(day: int) -> bool:
	return not fixture_on(day).is_empty()


## The next fixture from a given day (wrapping into next season).
static func next_fixture(day: int) -> Dictionary:
	var i := _season_index(day)
	for f in fixtures():
		if f.index >= i:
			return f
	return fixtures()[0]


static func describe(f: Dictionary) -> String:
	if f.is_empty():
		return ""
	var t := "%d:%02d" % [int(f.kickoff), int(round(fmod(f.kickoff, 1.0) * 60.0))]
	var parts: PackedStringArray = str(f.date).split("-")
	var when := "%d %s" % [int(parts[2]), MONTHS[int(parts[1]) - 1]]
	var tbc := "" if f.confirmed else " (tbc)"
	if f.home:
		return "Glasgow Clovers v %s, %s %s%s" % [f.opponent, when, t, tbc]
	return "%s v Glasgow Clovers, %s %s%s" % [f.opponent, when, t, tbc]
