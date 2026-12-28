extends RefCounted

class_name PlanetTwists

# PLANET TWISTS (backlog item 1, owner verdict v0.12: "the gameplay doesn't change"): every planet
# has one signature rule that switches on at its 3rd wave (FROM_WAVE) with a banner, and stays on
# until the boss warning. Twists touch the mice and their bullets only: never the controls' input
# mapping, the beat judgement windows, the spell gestures, bosses or mid-bosses.
# State lives in Game (twist, twist_flow, twist_double); LevelRunner switches it on and off and
# drives the bar-based parts (flow direction, double-time bars, spare mice).

const FROM_WAVE = 2       # 0-based: the 3rd wave of a planet (a level's "twist_from" overrides it)
const GAME_OVERS_OFF = 2  # beginner care: no twist after two game overs on this planet

# Mousetronica: spare mice roll in on a conveyor while a wave is on screen
const SPARE_EVERY_BARS = 2
const SPARES_PER_WAVE = 2
const SPARE_LANES = [560.0, 130.0]   # clear of the HUD labels at the bottom-left (586-630)
const SPARE_STEP = 40.0   # px per beat (normal grunts: 14)
const SPARE_SCORE = 50
# Spares never hold a wave open: they don't count toward clearing it and pop when it's cleared.
# Drainia / Mount Flexmore: the flow switches between down (+1) and up (-1) every FLOW_BARS bars
const FLOW_BARS = 2
const CURRENT_SPEED = 70.0   # px/s pushed on the cat (her top speed is 580)
const WIND = 45.0            # px/s^2 pushed on mouse bullets
# Flexor: a mouse alive for GAINS_BEATS beats flexes once (+GAINS_HEALTH of its max health)
const GAINS_BEATS = 8
const GAINS_BEATS_ASSISTED = 16   # Relaxed / after a game over: twice the time before a flex
const GAINS_HEALTH = 0.5
# Neon Nibble: one bar in DOUBLE_EVERY_BARS, mice also attack on every off-beat 8th
const DOUBLE_EVERY_BARS = 4
# The song's calm sections (MusicPatterns' 32-bar arrangement): intro bars 0-3, bridge 20-23.
# No double-time bars there, and the current / wind rests (flow 0).
const CALM_BARS = [0, 1, 2, 3, 20, 21, 22, 23]
# Frostwhisker: bullets leave at ICE_START of their speed and skate up to ICE_END of it over
# one beat (so they hit top speed on the next beat)
const ICE_START = 0.55
const ICE_END = 1.15
const ICE_TINT = Color(0.7, 0.9, 1.35)

const TWISTS = {
	"assembly": {"name": "ASSEMBLY LINE", "banner": "ASSEMBLY LINE!\nGrey spare mice roll in - pop them for points!"},
	"current": {"name": "SEWER CURRENT", "banner": "SEWER CURRENT!\nThe flow pushes you up and down - watch the arrow"},
	"decree": {"name": "ROYAL DECREE", "banner": "ROYAL DECREE!\nMore CROWNED mice: tougher, x3 points, and they pop into bullets"},
	"gains": {"name": "GAINS DAY", "banner": "GAINS DAY!\nPop mice fast - slow ones FLEX and get tougher"},
	"bouncy": {"name": "BOUNCY CURDS", "banner": "BOUNCY CURDS!\nMouse bullets bounce off the top and bottom"},
	"double_time": {"name": "DOUBLE TIME", "banner": "DOUBLE TIME!\nWhen the arrow says NOW, the mice shoot twice as fast"},
	"black_ice": {"name": "BLACK ICE", "banner": "BLACK ICE!\nMouse bullets start slow, then skate FAST"},
	"winds": {"name": "SUMMIT WINDS", "banner": "SUMMIT WINDS!\nGusts blow mouse bullets up or down - watch the arrow"},
}


static func info(id: String) -> Dictionary:
	return TWISTS.get(id, {})


# Twists with a direction (+1 down / -1 up) that flips every FLOW_BARS bars.
static func has_flow(id: String) -> bool:
	return id == "current" or id == "winds"


static func calm_bar(n: int) -> bool:
	return CALM_BARS.has(n % MusicPatterns.BARS)


static func flow_for_bar(n: int) -> int:
	if calm_bar(n):
		return 0
	return 1 if (n / FLOW_BARS) % 2 == 0 else -1


static func is_double_bar(n: int) -> bool:
	return n % DOUBLE_EVERY_BARS == DOUBLE_EVERY_BARS - 1 and not calm_bar(n)


static func gains_beats() -> int:
	return GAINS_BEATS_ASSISTED if Game.assist > 0 else GAINS_BEATS


# The twist a story planet would switch on at this wave ("" = none yet / not for this player).
static func for_wave(level: Dictionary, wave_index: int) -> String:
	if wave_index < level.get("twist_from", FROM_WAVE) or Game.tutorial_mode or Game.endless_mode:
		return ""
	if Game.run == null and Game.planet_game_overs_level == Game.level and Game.planet_game_overs >= GAME_OVERS_OFF:
		return ""
	return level.get("twist", "")


# Bar-based state, called on every bar while a twist is on.
static func on_bar(n: int):
	var flows = has_flow(Game.twist)
	Game.twist_flow = flow_for_bar(n) if flows else 0
	Game.twist_flip_soon = flows and flow_for_bar(n + 1) != Game.twist_flow
	Game.twist_double = Game.twist == "double_time" and is_double_bar(n)
	Game.twist_double_next = Game.twist == "double_time" and is_double_bar(n + 1)


# A mouse (never a boss) just fired this shot: apply the bullet twists before it enters the tree.
# Called from EnemyBase.fire_shot, the Bomber's bombs and the crowned mice's death bursts.
static func apply_to_shot(shot: EnemyShot):
	if Game.twist == "":
		return
	match Game.twist:
		"bouncy":
			shot.bounces = max(shot.bounces, 1)
			shot.modulate = Color(1.25, 1.1, 0.6)
		"black_ice":
			var base = shot.velocity.length()
			shot.velocity *= ICE_START
			shot.accel = base * (ICE_END - ICE_START) / Conductor.seconds_per_beat
			shot.max_speed = base * ICE_END
			shot.modulate = ICE_TINT
		"winds":
			shot.windy = true


# Mousetronica's spare mouse: a 1-hit grunt that never fires and rolls left fast along a lane.
static func create_spare(index: int) -> Grunt:
	var spare = Levels.ENEMY_SCENES["grunt"].instantiate()
	var lane = SPARE_LANES[index % SPARE_LANES.size()]
	spare.slot_position = Vector2(Levels.DEFAULT_RIGHT_X, lane)
	spare.position = Vector2(Levels.SPAWN_X, lane)
	spare.max_health = 1
	spare.is_spare = true   # EnemyBase: no rank/assist health scaling, never crowned
	spare.score_value = SPARE_SCORE
	spare.fire_slot = -1   # never matches: spares don't shoot
	spare.step_distance = SPARE_STEP
	spare.modulate = Color(0.8, 0.85, 0.95)   # unpainted factory-grey
	return spare


# HUD chip text for the active twist ("" = hidden).
static func chip_text() -> String:
	if Game.twist == "":
		return ""
	var text = "✦ " + info(Game.twist).get("name", "")
	match Game.twist:
		"current", "winds":
			if Game.twist_flow == 0:
				text += "  ~ calm ~"
			else:
				text += "  " + ("↓ DOWN" if Game.twist_flow > 0 else "↑ UP")
			if Game.twist_flip_soon:
				text += "  (changes next bar!)"
		"double_time":
			if Game.twist_double:
				text += "  ♪♪ NOW!"
			elif Game.twist_double_next:
				text += "  next bar!"
	return text
