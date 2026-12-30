class_name DuelSave
extends RefCounted

# Progress and settings, on the player's own device (user://musical_duel.cfg).

const PATH: String = "user://musical_duel.cfg"
const DEFAULTS: Dictionary = {
	"stars": [0, 0, 0, 0, 0, 0, 0, 0], "best": [0, 0, 0, 0, 0, 0, 0, 0], "b_stars": [0, 0, 0, 0, 0, 0, 0, 0], "b_best": [0, 0, 0, 0, 0, 0, 0, 0],
	"flops": [0, 0, 0, 0, 0, 0, 0, 0],   # CALL THE TUNE, by boss: 1 flopped, so next time the lights go out; 2 flopped in the dark: a medal
	"unlocked": 0, "taught": false, "ended": false,
	"jam": 0, "daily": 0, "daily_day": "", "daily_run": 0, "hat": "", "told": [], "soloed": false, "called": false,
	"offset": 0.0, "volume": 1.0, "level": 1, "shake": true,
}

static var data: Dictionary = DEFAULTS.duplicate(true)
static var keep: bool = true   # false in tests and bot runs: nothing is written


static func read() -> void:
	data = DEFAULTS.duplicate(true)
	var f = ConfigFile.new()
	if keep and f.load(PATH) == OK:
		for k in DEFAULTS:
			var v = f.get_value("duel", k, data[k])
			if typeof(v) == typeof(data[k]):
				data[k] = v
	for k in ["stars", "best", "b_stars", "b_best", "flops"]:
		data[k].resize(8)
		for i in 8:
			data[k][i] = maxi(int(data[k][i]), 0) if data[k][i] is int or data[k][i] is float else 0
	for i in 8:
		data.flops[i] = mini(data.flops[i], 2)
	data.unlocked = clampi(data.unlocked, 0, 7)
	data.offset = clampf(data.offset, -0.15, 0.45)
	data.volume = clampf(data.volume, 0.0, 1.0)
	data.level = clampi(data.level, 0, 2)


static func write() -> void:
	if not keep:
		return
	var f = ConfigFile.new()
	for k in data:
		f.set_value("duel", k, data[k])
	f.save(PATH)


static func total_stars() -> int:
	return (data.stars + data.b_stars).reduce(func(a, b): return a + b, 0)


static func medals() -> int:
	return data.flops.count(2)


# Keeps the best of every planet; returns true when something got better.
static func finish(planet: int, stars: int, score: int, side_b: bool = false) -> bool:
	var s = data.b_stars if side_b else data.stars
	var b = data.b_best if side_b else data.best
	var better = stars > s[planet] or score > b[planet]
	s[planet] = maxi(s[planet], stars)
	b[planet] = maxi(b[planet], score)
	data.unlocked = maxi(data.unlocked, mini(planet + 1, 7))
	if planet == 7 and not side_b:
		data.ended = true
	write()
	return better
