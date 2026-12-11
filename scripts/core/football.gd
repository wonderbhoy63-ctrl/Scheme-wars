class_name Football
extends RefCounted
## The Glasgow Clovers' fixture calendar, spaced like a real Scottish Premiership season:
## 12 clubs, 38 league games from early August to mid-May. 33 rounds (each side met three
## times), then the league splits and everyone plays five more. Games are mostly on
## Saturdays at 3pm, with a few midweek rounds (Wednesday nights), a winter break
## in January, and four derbies against Glasgow Sevco: three before the split, one after.
##
## In-game day 0 is the opening Saturday of the season, which is derby day
## (the prologue in docs/STORY.md). Mick only wears his scarf on match days.

const OPPONENTS := ["Granite City", "Tayside Rovers", "Leith Harbour", "Ayrshire United",
	"Fife Athletic", "Highland Stags", "Lanark Thistle", "Perth City", "Paisley Mill", "Borders Albion"]
const DERBY := "Glasgow Sevco"
const DAYS_PER_SEASON := 7 * 52
## Real Premiership seasons fit a few midweek rounds round the winter break and cup weeks.
const MIDWEEK_ROUNDS := [6, 13, 19, 27, 31]
## Weeks after the start with no league game: international breaks and the winter break.
const BLANK_WEEKS := [5, 10, 15, 22, 23]

static var _cache: Array = []


## Every fixture of the season: [{day, round, opponent, home, kickoff}].
static func fixtures() -> Array:
	if not _cache.is_empty():
		return _cache
	var out: Array = []
	var week := 0
	var round_ := 1
	var opp_i := 0
	var derby_rounds := [1, 12, 25, 35]
	while round_ <= 38:
		if BLANK_WEEKS.has(week):
			week += 1
			continue
		var opp: String = DERBY if derby_rounds.has(round_) else OPPONENTS[opp_i % OPPONENTS.size()]
		if opp != DERBY:
			opp_i += 1
		out.append({"day": week * 7, "round": round_, "opponent": opp, "home": round_ % 2 == 1, "kickoff": 15.0})
		round_ += 1
		if MIDWEEK_ROUNDS.has(round_ - 1) and round_ <= 38:
			# A Wednesday-night game four days later.
			var opp2: String = DERBY if derby_rounds.has(round_) else OPPONENTS[opp_i % OPPONENTS.size()]
			if opp2 != DERBY:
				opp_i += 1
			out.append({"day": week * 7 + 4, "round": round_, "opponent": opp2, "home": round_ % 2 == 1, "kickoff": 19.75})
			round_ += 1
		week += 1
	_cache = out
	return out


## The fixture on a given in-game day, or {} if there's no game that day.
static func fixture_on(day: int) -> Dictionary:
	var d := posmod(day, DAYS_PER_SEASON)
	for f in fixtures():
		if f.day == d:
			return f
	return {}


static func is_match_day(day: int) -> bool:
	return not fixture_on(day).is_empty()


## The next fixture from a given day (wrapping into next season).
static func next_fixture(day: int) -> Dictionary:
	var d := posmod(day, DAYS_PER_SEASON)
	for f in fixtures():
		if f.day >= d:
			return f
	return fixtures()[0]


static func describe(f: Dictionary) -> String:
	if f.is_empty():
		return ""
	var t := "%d:%02d" % [int(f.kickoff), int(fmod(f.kickoff, 1.0) * 60.0)]
	if f.home:
		return "Glasgow Clovers v %s, %s" % [f.opponent, t]
	return "%s v Glasgow Clovers, %s" % [f.opponent, t]
