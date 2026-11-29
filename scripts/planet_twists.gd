extends RefCounted

class_name PlanetTwists

# PLANET TWISTS (backlog item 1, owner verdict v0.12: "the gameplay doesn't change"): every planet
# has one signature rule that switches on at its 3rd wave (FROM_WAVE) with a banner, and stays on
# until the boss warning. Twists touch the mice and their bullets only: never the controls' input
# mapping, the beat judgement windows, the spell gestures, bosses or mid-bosses.
# State lives in Game (twist, twist_flow, twist_double); LevelRunner switches it on and off and
# drives the bar-based parts (flow direction, double-time bars, spare mice).

const FROM_WAVE = 2       # 0-based: the 3rd wave of a planet
const ASSIST_OFF = 2      # beginner care: no twist after two game overs on the planet (assist >= 2)

# Mousetronica: spare mice roll in on a conveyor while a wave is on screen
const SPARE_EVERY_BARS = 2
const SPARES_PER_WAVE = 2
const SPARE_LANES = [610.0, 110.0]
const SPARE_STEP = 40.0   # px per beat (normal grunts: 14) so an ignored spare leaves in ~8 bars
const SPARE_SCORE = 50
# Drainia / Mount Flexmore: the flow switches between down (+1) and up (-1) every FLOW_BARS bars
const FLOW_BARS = 2
const CURRENT_SPEED = 70.0   # px/s pushed on the cat (her top speed is 580)
const WIND = 45.0            # px/s^2 pushed on mouse bullets
# Flexor: a mouse alive for GAINS_BEATS beats flexes once (+GAINS_HEALTH of its max health)
const GAINS_BEATS = 8
const GAINS_HEALTH = 0.5
# Neon Nibble: one bar in DOUBLE_EVERY_BARS, mice also act on every off-beat 8th
const DOUBLE_EVERY_BARS = 4
# Frostwhisker: bullets leave at ICE_START of their speed, then skate up to full in ICE_RAMP s
const ICE_START = 0.55
const ICE_RAMP = 0.7
const ICE_TINT = Color(0.7, 0.9, 1.35)

const TWISTS = {
	"assembly": {"name": "ASSEMBLY LINE", "banner": "PLANET TWIST: ASSEMBLY LINE!\nThe factory keeps rolling out spare mice"},
	"current": {"name": "SEWER CURRENT", "banner": "PLANET TWIST: SEWER CURRENT!\nThe flow pushes you up and down"},
	"decree": {"name": "ROYAL DECREE", "banner": "PLANET TWIST: ROYAL DECREE!\nCrowned mice twice as often"},
	"gains": {"name": "GAINS DAY", "banner": "PLANET TWIST: GAINS DAY!\nMice left alive for 2 bars FLEX and get tougher"},
	"bouncy": {"name": "BOUNCY CURDS", "banner": "PLANET TWIST: BOUNCY CURDS!\nMouse bullets bounce off the top and bottom"},
	"double_time": {"name": "DOUBLE TIME", "banner": "PLANET TWIST: DOUBLE TIME!\nEvery 4th bar the mice attack twice as fast"},
	"black_ice": {"name": "BLACK ICE", "banner": "PLANET TWIST: BLACK ICE!\nMouse bullets start slow, then skate faster"},
	"winds": {"name": "SUMMIT WINDS", "banner": "PLANET TWIST: SUMMIT WINDS!\nGusts blow mouse bullets up or down"},
}


static func info(id: String) -> Dictionary:
	return TWISTS.get(id, {})


# The twist a story planet would switch on at this wave ("" = none yet / not for this player).
static func for_wave(level: Dictionary, wave_index: int) -> String:
	if wave_index < FROM_WAVE or Game.assist >= ASSIST_OFF or Game.tutorial_mode or Game.endless_mode:
		return ""
	return level.get("twist", "")


# Bar-based state, called on every bar while a twist is on.
static func on_bar(n: int):
	if Game.twist == "current" or Game.twist == "winds":
		Game.twist_flow = 1 if (n / FLOW_BARS) % 2 == 0 else -1
	else:
		Game.twist_flow = 0
	Game.twist_double = Game.twist == "double_time" and n % DOUBLE_EVERY_BARS == DOUBLE_EVERY_BARS - 1
	Game.twist_double_next = Game.twist == "double_time" and n % DOUBLE_EVERY_BARS == DOUBLE_EVERY_BARS - 2


# A mouse (never a boss) just fired this shot: apply the bullet twists before it enters the tree.
static func apply_to_shot(shot: EnemyShot):
	match Game.twist:
		"bouncy":
			shot.bounces = max(shot.bounces, 1)
			shot.modulate = Color(1.25, 1.1, 0.6)
		"black_ice":
			var full = shot.velocity.length()
			shot.velocity *= ICE_START
			shot.accel = full * (1.0 - ICE_START) / ICE_RAMP
			shot.max_speed = full
			shot.modulate = ICE_TINT
		"winds":
			shot.windy = true


# Mousetronica's spare mouse: a 1-hit grunt that never fires and rolls left fast along a lane.
static func create_spare(index: int) -> Node2D:
	var spare = Levels.ENEMY_SCENES["grunt"].instantiate()
	var lane = SPARE_LANES[index % SPARE_LANES.size()]
	spare.slot_position = Vector2(Levels.DEFAULT_RIGHT_X, lane)
	spare.position = Vector2(Levels.SPAWN_X, lane)
	spare.max_health = 1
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
			text += "  " + ("↓" if Game.twist_flow > 0 else "↑")
		"double_time":
			if Game.twist_double:
				text += "  ♪♪ NOW!"
			elif Game.twist_double_next:
				text += "  next bar!"
	return text
