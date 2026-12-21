extends Boss

class_name Frostbite

# World 2, Frostwhisker: CAPTAIN FROSTBITE on his snowflake sled. Three cards:
#   0 "Snowfall"        - drifting orb snow from the top + staff notes.
#   1 "Icicle Lattice"  - the spear pincer from top and bottom + a 2-arm spiral.
#   2 "Blizzard"        - BEAT ARMOUR: freeze rings that re-aim, HAIL and a bounce fan.
# HAIL is his signature (backlog H2; owner playtest 2026-11-30: "the ice boss fires icicles"): the
# burst orbs of the other bosses' split_orbs, as hailstones that speed up as they fly and shatter
# into icicle shards on the next DOWNBEAT (not the next hi-hat). Same count, kind, launch speed,
# angles and pieces as the split orbs they replace; only when and where they shatter changes. In
# the song's calm bars (intro, bridge) he throws the plain split orbs.

const TEXTURE = preload("res://Art/Generated/boss_frostbite.png")
# Backlog 0.D5: Snowfall killed the bots 2.5 (average) and 4.0 (noob) times a minute, about 2-3x
# the next worst boss card (AUDIT_LOG phase 28). Its rows slant left or right, and the slant changed
# every bar (0.25 * sin(bar * 1.3)), so the lanes between the orbs jumped every bar and rows crossed.
# On NORMAL story the slant is smaller and turns slowly. HARD/TOUHOU and Endless keep the old one.
const SNOWFALL_DRIFT = 0.15
const SNOWFALL_DRIFT_TURN = 0.65
const SNOWFALL_DRIFT_FULL = 0.25
const SNOWFALL_DRIFT_TURN_FULL = 1.3
# Hail (see above): px/s² and the speed cap (both times the shot-speed factor). From 120 px/s it
# reaches about 250 px/s and ~110 px from the boss by the downbeat at 102 BPM.
const HAIL_ACCEL = 220.0
const HAIL_MAX_SPEED = 260.0


func _init():
	build(TEXTURE, 5.0, 80.0, 1500.0)
	health_scale = 0.6   # backlog 0.D4 (P7, NORMAL only)
	boss_name = "CAPTAIN FROSTBITE"
	cards = [
		{"name": "Snowfall", "share": 0.34, "seconds": 35.0, "armored": false, "weak": "shockwave"},
		{"name": "Icicle Lattice", "share": 0.33, "seconds": 35.0, "armored": false, "weak": "lightning"},
		{"name": "Blizzard", "share": 0.33, "seconds": 42.0, "armored": true, "weak": "lightning"},
	]


func on_beat(n: int):
	var beat = n % 4
	var bar = n / 4
	match card:
		0:
			if beat == 0 or beat == 2:
				curtain(11, 130.0, 300.0 + 220.0 * sin(bar * 0.6), EnemyShot.Kind.ORB, snowfall_drift(bar))
		1:
			if beat == 0:
				pincer(10, 150.0, 320.0 + 200.0 * sin(bar * 0.9))
			if beat == 2:
				spiral(2, 150.0, 33.0)
		_:
			if beat == 1 and bar % 2 == 0:
				freeze_ring(12, 160.0, 220.0, EnemyShot.Kind.ORB, bar * 0.3)
			if beat == 3:
				if PlanetTwists.calm_bar(bar):
					split_orbs(3, 120.0)   # intro and bridge: the plain orbs (rhythm: no signature there)
				else:
					hail(3, 120.0, bar + 1)
			if beat == 2 and bar % 2 == 1:
				bounce_fan(6, 190.0)
	if beat == 0 and bar % 2 == 0:
		drift_to(360.0 + 160.0 * sin(bar * 0.5), Conductor.seconds_per_beat * 8.0)
	if beat == 3:
		telegraph()


# Sideways slant of Snowfall's rows for this bar (see SNOWFALL_DRIFT).
func snowfall_drift(bar: int) -> float:
	if normal_tuning():
		return SNOWFALL_DRIFT * sin(bar * SNOWFALL_DRIFT_TURN)
	return SNOWFALL_DRIFT_FULL * sin(bar * SNOWFALL_DRIFT_TURN_FULL)


# split_orbs (boss.gd), with the hail's speed-up and its shatter on the downbeat of `shatter_bar`.
func hail(count: int, speed: float, shatter_bar: int) -> void:
	for shot in split_orbs(count, speed, 4, "hail"):
		shot.accel = HAIL_ACCEL * Game.shot_speed_factor()
		shot.max_speed = HAIL_MAX_SPEED * Game.shot_speed_factor()
		shot.split_bar = shatter_bar


func on_lead_note(pitch: int, _length: int):
	staff_note(pitch, 200.0)
