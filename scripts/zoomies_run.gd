extends RefCounted

class_name ZoomiesRun

# ZOOMIES RUN (backlog 13, the run mode): a short trip that is different every time.
#   - STOPS planets drawn from the ones the player has reached, always in story order so it gets harder;
#   - WAVES_PER_STOP of each planet's waves, then its boss;
#   - before every planet the player picks 1 of OFFERS treats (TREATS): small powers for this run only;
#   - LIVES lives for the whole trip and no refills: when they are gone the run is over.
# Everything random comes from `run_seed`, so the same seed gives the same trip and the same offers
# (the daily run, backlog 15, needs that). Game.run holds the current run, null in every other mode.
# Not in BULLET HELL. A run never touches the story's progress, ranks or stars; captured cards and the
# lifetime counts behind trophies do count.

const STOPS = 4
const WAVES_PER_STOP = 6
const OFFERS = 3
const LIVES = 9
const LIFE_BONUS = 5000        # points per life left at the end of a finished run
const UNLOCK_LEVEL = 4         # Game.unlocked_level once planet 4 (the end of world 1) is cleared
const TWIST_FROM = 2           # the planet's twist starts at the 3rd wave (also on planet 1)

# id -> name and what it does. Icons: Art/Generated/treat_<id>.png (tools/gen_treats.py).
const TREATS = {
	"milk": {"name": "WARM MILK", "text": "+2 lives, right now"},
	"claws": {"name": "SHARP CLAWS", "text": "Your shots do 25% more damage"},
	"nose": {"name": "CHEESE NOSE", "text": "Cheese and other pickups fly to you. 11 cheese make a spell charge, not 15"},
	"pip": {"name": "LOYAL PIP", "text": "Pip flies and shoots with you for the whole run, combo or not"},
	"paws": {"name": "STEADY PAWS", "text": "Every 8 seconds, one off-beat shot doesn't break your combo"},
	"fever": {"name": "QUICK FEVER", "text": "FEVER (stronger, piercing shots) comes after 12 on-beat hits in a row, not 24"},
	"bubble": {"name": "BUBBLE BATH", "text": "A bubble takes a hit for you. A new one comes every 20 seconds or faster"},
	"yarn": {"name": "YARN KNOT", "text": "+2 gun levels now, and getting hit never costs you one"},
	"snack": {"name": "SPELL SNACK", "text": "3 spell charges at the start of every planet and every boss"},
	"stash": {"name": "CATNIP STASH", "text": "You start every planet with an OVERDRIVE ready: a giant rainbow beam (press %s)"},
	# Slice 2: treats that change how you play ("play": every offer has one). "spell": the spell it changes
	# (its shape is on the card); picking one also gives a spell charge, so it can be tried at once.
	"cross": {"name": "CROSS SLASH", "play": true, "spell": "laser", "text": "LINE SLASH cuts a second time on the next beat, across the first cut"},
	"whirl": {"name": "CHEESE WHIRL", "play": true, "spell": "shockwave", "text": "CIRCLE BURST turns up to 5 of the bullets it catches into cheese"},
	"bowl": {"name": "FISH BOWL", "play": true, "spell": "shield", "text": "TRIANGLE SHIELD turns the bullets it blocks into fish that chase mice"},
	"wire": {"name": "LIVE WIRE", "play": true, "spell": "lightning", "text": "ZIGZAG BOLT stays where you drew it and zaps mice on the next 8 beats"},
	"one": {"name": "THE BIG ONE", "play": true, "text": "Tap PERFECT on a tall gold mark of the beat bar to throw a giant ball of yarn too"},
}
const MILK_LIVES = 2
const CLAWS_DAMAGE = 1.25
const NOSE_CHEESE_PER_CHARGE = 11
const PAWS_SECONDS = 8.0
const PAWS_MIN_COMBO = 5        # a shorter combo isn't worth the forgiven miss
const FEVER_EVERY = 12
const FEVER_REST_BEATS = 10     # ...but never again sooner than this: 8 beats on, 4 off at best, also with double taps
const YARN_LEVELS = 2
const BUBBLE_SECONDS = 20.0
const WHIRL_CHEESE = 5          # per circle: a third of the charge it cost (spells must not pay for themselves)
const BOWL_FISH = 12            # per shield
const BOWL_DAMAGE = 2.0         # per fish

var run_seed: int = 0
var stops: int = STOPS                # planets of the trip (a DAILY RUN, daily_run.gd, has fewer)
var start_lives: int = LIVES        # (a BOSS RUSH, boss_rush.gd, has its own)
var planets: Array[int] = []        # level index of each stop
var waves: Array[Array] = []        # each stop's drawn waves, as indices into its planet's wave list
var stop: int = -1                  # current stop, -1 before the first pick
var treats: Array[String] = []      # treats picked so far
var finished: bool = false          # the last boss is down
var banked: bool = false            # the life bonus and the best score are settled (once)
var hard: bool = false              # played on HARD from the first planet on: it has its own best score
var _levels: Array[Dictionary] = [] # each stop's level data with only the drawn waves
var _last_offer: Array[String] = []
var _offered_at: int = -2           # the stop _last_offer was drawn for


# open_planets: how many planets (from the first) the trip may visit; at least STOPS.
static func create(new_seed: int, open_planets: int) -> ZoomiesRun:
	var run = ZoomiesRun.new()
	run._draw_trip(new_seed, STOPS, open_planets)
	return run


func _draw_trip(new_seed: int, how_many: int, open_planets: int) -> void:
	run_seed = new_seed
	stops = how_many
	var rng = RandomNumberGenerator.new()
	rng.seed = new_seed
	open_planets = clampi(open_planets, stops, Levels.count())
	for i in stops:
		var planet: int = _pick_planet(i, open_planets, rng)
		planets.append(planet)
		waves.append(_draw_waves(Levels.LEVELS[planet].waves, rng))
		var data: Dictionary = Levels.LEVELS[planet].duplicate()
		data["waves"] = waves[i].map(func(w): return Levels.LEVELS[planet].waves[w])
		data["twist_from"] = TWIST_FROM
		_levels.append(data)


# One planet from each quarter (or third) of the open ones, so a run never starts with the hardest.
func _pick_planet(i: int, open_planets: int, rng: RandomNumberGenerator) -> int:
	return rng.randi_range(i * open_planets / stops, (i + 1) * open_planets / stops - 1)


# WAVES_PER_STOP waves in their planet's order; like the planets themselves (backlog 0.C), never the
# same formation shape twice in a row, if a few draws can avoid it.
static func _draw_waves(all: Array, rng: RandomNumberGenerator) -> Array:
	var drawn: Array = []
	for attempt in 40:
		drawn = range(all.size())
		while drawn.size() > WAVES_PER_STOP:
			drawn.remove_at(rng.randi_range(0, drawn.size() - 1))
		var shapes = drawn.map(func(w): return Levels.wave_shape(all[w]))
		if range(1, shapes.size()).all(func(i): return shapes[i] != shapes[i - 1]):
			break
	return drawn


func has(treat: String) -> bool:
	return treats.has(treat)


func level() -> Dictionary:
	return _levels[clampi(stop, 0, _levels.size() - 1)]


func next_planet() -> int:
	return planets[mini(stop + 1, planets.size() - 1)]


func is_last_stop() -> bool:
	return stop >= planets.size() - 1


# The gun level a stop begins with at least: 1, 2, 3, 4, as the mice of later planets are built for a
# gun that has grown (game-balance).
func gun_floor() -> int:
	return stop + 1


# The spell charges a boss is met with at least.
func charge_floor() -> int:
	return Game.MAX_CHARGES if has("snack") else 0


# The boss of this stop went down.
func boss_down() -> void:
	pass


# The treats to choose from before the next stop: none already picked, and none of the ones just
# turned down while there are others; one that changes how you play if any is left among those.
func offer() -> Array[String]:
	if _offered_at == stop:
		return _last_offer   # asking again doesn't roll again
	_offered_at = stop
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, stop])
	var fresh: Array = TREATS.keys().filter(func(t): return not has(t) and not _last_offer.has(t))
	var again: Array = _last_offer.filter(func(t): return not has(t))
	var out: Array[String] = []
	while out.size() < OFFERS and not (fresh.is_empty() and again.is_empty()):
		var pool: Array = again if fresh.is_empty() else fresh
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	var playful: Array = fresh.filter(func(t): return TREATS[t].has("play"))
	if not playful.is_empty() and not out.any(func(t): return TREATS[t].has("play")):
		out[rng.randi_range(0, out.size() - 1)] = playful[rng.randi_range(0, playful.size() - 1)]
	_last_offer = out
	return out


func title() -> String:
	return "ZOOMIES RUN"


# The start of its keys in the session stats.
func stat_key() -> String:
	return "zoomies"


func score_key() -> String:
	return "zoomies_hard" if hard else "zoomies"


# What the treat's card says (with the key of the device in use).
static func describe(treat: String) -> String:
	var text: String = TREATS[treat].text
	return text % Game.btn("F", "Y") if "%s" in text else text


static func icon(treat: String) -> Texture2D:
	return load("res://Art/Generated/treat_%s.png" % treat)
