extends RefCounted

class_name ZoomiesRun

# ZOOMIES RUN (backlog 13, the run mode): a short trip that is different every time.
#   - STOPS planets drawn from the ones the player has reached, always in story order so it gets harder;
#   - WAVES_PER_STOP of each planet's waves, then its boss;
#   - before every planet the player picks 1 of OFFERS treats (TREATS): small powers for this run only;
#   - LIVES lives for the whole trip and no refills: when they are gone the run is over.
# Everything random comes from `run_seed`, so the same seed gives the same trip and the same offers
# (the daily run, backlog 15, needs that). Game.run holds the current run, null in every other mode.
# Not in BULLET HELL. A run never touches the story's progress, ranks or stars.

const STOPS = 4
const WAVES_PER_STOP = 6
const OFFERS = 3
const LIVES = 9
const LIFE_BONUS = 1000        # points per life left at the end of a finished run
const UNLOCK_LEVEL = 4         # Game.unlocked_level once planet 4 (the end of world 1) is cleared
const TWIST_FROM = 2           # the planet's twist starts at the 3rd wave (also on planet 1)

# id -> name and what it does. Icons: Art/Generated/treat_<id>.png (tools/gen_treats.py).
const TREATS = {
	"milk": {"name": "WARM MILK", "text": "+2 lives, right now"},
	"claws": {"name": "SHARP CLAWS", "text": "Your shots do 25% more damage"},
	"nose": {"name": "CHEESE NOSE", "text": "All cheese flies to you, and 11 cheese make a spell charge (not 15)"},
	"pip": {"name": "LOYAL PIP", "text": "Pip flies with you for the whole run, even without a combo"},
	"paws": {"name": "STEADY PAWS", "text": "Every 8 seconds, one off-beat shot doesn't break your combo"},
	"fever": {"name": "DOUBLE FEVER", "text": "FEVER lasts twice as long (24 on-beat shots in a row start it)"},
	"bubble": {"name": "BUBBLE BATH", "text": "A bubble takes one hit for you. A new one comes after 20 seconds"},
	"yarn": {"name": "YARN KNOT", "text": "Getting hit never costs you a gun level"},
	"snack": {"name": "SPELL SNACK", "text": "You start every planet with 3 spell charges"},
	"stash": {"name": "CATNIP STASH", "text": "You start every planet with an OVERDRIVE ready (press F)"},
}
const MILK_LIVES = 2
const CLAWS_DAMAGE = 1.25
const NOSE_CHEESE_PER_CHARGE = 11
const PAWS_SECONDS = 8.0
const FEVER_TIMES = 2
const BUBBLE_SECONDS = 20.0

var run_seed: int = 0
var planets: Array[int] = []        # level index of each stop
var waves: Array[Array] = []        # each stop's drawn waves, as indices into its planet's wave list
var stop: int = -1                  # current stop, -1 before the first pick
var treats: Array[String] = []      # treats picked so far
var finished: bool = false          # the last boss is down
var _levels: Array[Dictionary] = [] # each stop's level data with only the drawn waves
var _last_offer: Array[String] = []


# open_planets: how many planets (from the first) the trip may visit; at least STOPS.
static func create(new_seed: int, open_planets: int) -> ZoomiesRun:
	var run = ZoomiesRun.new()
	run.run_seed = new_seed
	var rng = RandomNumberGenerator.new()
	rng.seed = new_seed
	open_planets = clampi(open_planets, STOPS, Levels.count())
	for i in STOPS:
		# one planet from each quarter of the open ones, so a run never starts with the hardest
		var first: int = i * open_planets / STOPS
		var last: int = (i + 1) * open_planets / STOPS - 1
		var planet: int = rng.randi_range(first, last)
		run.planets.append(planet)
		run.waves.append(_draw_waves(Levels.LEVELS[planet].waves, rng))
		var level: Dictionary = Levels.LEVELS[planet].duplicate()
		level["waves"] = run.waves[i].map(func(w): return Levels.LEVELS[planet].waves[w])
		level["twist_from"] = TWIST_FROM
		run._levels.append(level)
	return run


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
	return _levels[clampi(stop, 0, STOPS - 1)]


func next_planet() -> int:
	return planets[mini(stop + 1, STOPS - 1)]


func is_last_stop() -> bool:
	return stop >= STOPS - 1


# The treats to choose from before the next stop: none already picked, and none of the ones just
# turned down while there are others.
func offer() -> Array[String]:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, stop])
	var fresh: Array = TREATS.keys().filter(func(t): return not has(t) and not _last_offer.has(t))
	var again: Array = _last_offer.filter(func(t): return not has(t))
	var out: Array[String] = []
	while out.size() < OFFERS and not (fresh.is_empty() and again.is_empty()):
		var pool: Array = again if fresh.is_empty() else fresh
		out.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	_last_offer = out
	return out


static func icon(treat: String) -> Texture2D:
	return load("res://Art/Generated/treat_%s.png" % treat)
