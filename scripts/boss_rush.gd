extends ZoomiesRun

class_name BossRush

# BOSS RUSH (backlog 15): the planet bosses back to back, against the clock. No waves and no treats.
# Two lengths, each with its own best time: world 1's four bosses, and all eight once planet 8 is beaten.
# It is a run like the ZOOMIES RUN (Game.run holds it), so the same rules apply: lives for the whole
# rush, nothing kept for the story, not in BULLET HELL.
# The clock runs only while a boss is on screen: pauses, warnings and the rest between two bosses are
# free. It keeps its speed in the slow motion of drawing: the beat and its shots do too, so with a slowed
# clock, holding a stroke between any two beats would halve every time (review panel).

const SIZES = [4, 8]
const RUSH_LIVES = {4: 5, 8: 9}
const GUN = 3        # every boss is met with at least this gun level (story players arrive with 3 to 5)
const CHARGES = 1    # ...and at least this many spell charges
# short names, by planet (the end card has room for eight)
const NAMES = ["TANKY", "CHEESE SAUCER", "KING RATBERT", "SHOCIREL", "BIG CHEESE", "DJ SQUEAK", "FROSTBITE", "MAX FLEX SHO"]

var clock: float = 0.0              # seconds of boss fight so far
var splits: Array[float] = []       # the clock as each boss went down
var gained: float = 0.0             # a new best: seconds faster than the old one (0 = there was none)


static func of_size(bosses: int) -> BossRush:
	var rush = BossRush.new()
	rush.start_lives = RUSH_LIVES[bosses]
	rush.stops = bosses
	for i in bosses:
		rush.planets.append(i)
		var level: Dictionary = Levels.LEVELS[i].duplicate()
		level["waves"] = []
		rush._levels.append(level)
	return rush


func size() -> int:
	return planets.size()


func title() -> String:
	return "BOSS RUSH"


func stat_key() -> String:
	return "rush"


func boss_down() -> void:
	splits.append(clock)


func gun_floor() -> int:
	return GUN


func charge_floor() -> int:
	return CHARGES


func score_key() -> String:
	return key_for(size(), hard)


# The lives a rush starts with now (RELAXED adds one, as everywhere).
static func lives_for(bosses: int) -> int:
	return RUSH_LIVES[bosses] + int(Game.relaxed_mode)


# The key of a best time in Game.best_rushes; with help it gets "_help" on top. Every cat has her own: a
# rush is a damage race, and they don't hit equally hard.
static func key_for(bosses: int, on_hard: bool) -> String:
	var by: String = "" if Game.cat == Cats.DEFAULT else "_" + Game.cat
	return "rush%d%s%s" % [bosses, "_hard" if on_hard else "", by]


# 83.46 -> "1:23.4" (cut, not rounded: a clock never shows a time that isn't reached yet)
static func time_text(seconds: float) -> String:
	var tenths: int = int(seconds * 10.0 + 0.001)
	return "%d:%02d.%d" % [tenths / 600, tenths / 10 % 60, tenths % 10]


static func portrait(planet: int) -> Texture2D:
	return Levels.BOSS_SCRIPTS[Levels.LEVELS[planet].boss].TEXTURE
