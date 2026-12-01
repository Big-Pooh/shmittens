extends RefCounted

class_name FormationMoves

# Live formations (owner, 2026-11-30: "make them live"): after landing, three shapes keep moving
# as a group, so they play differently from a grid, not just look different.
#   ring   - turns RING_STEP radians around its centre on every beat: one full turn per
#            16 bars, 20 px a beat at the biggest radius (well under a mouse's 32 px body)
#   sine   - the snake travels: each mouse's phase moves SINE_TRAVEL per beat (one cycle per 8 bars)
#   pincer - on every phrase downbeat (16 beats) the two rows bite PINCER_STEP px towards the
#            middle lane, until they are PINCER_CLOSEST (or the group's "closest") from mid-screen
# The whole group shares one clock (counted from the first beat any of its mice is in place), so
# a mouse that lands late catches up with its shape instead of falling out of step.
# A move is added on top of the mouse's own behaviour (grunt steps, gunner drift) and plays on the
# off-beat ("and"), after the beat's own step or shot, so the two never fight over position.
# Weavers and dashers move themselves and are never given a formation move.

const RING_STEP = TAU / 64.0    # radians per beat
const SINE_TRAVEL = TAU / 32.0  # radians per beat
const PINCER_STEP = 30.0        # px per bite
const PINCER_CLOSEST = 150.0    # rows stop at mid-screen +/- this (they start at +/- PINCER_Y)
const PHRASE_BEATS = 16         # pincers bite on the phrase downbeat (4 bars)
const MOVE_SHARE = 0.25         # the move lasts a quarter beat, starting on the off-beat


# Called by Levels.create_group for each mouse of a group (clock: one Dictionary per group).
static func setup(enemy: EnemyBase, group: Dictionary, slot: Vector2, i: int, n: int, clock: Dictionary) -> void:
	if enemy is Weaver or enemy is Dasher:
		return
	var mid_y: float = Game.SCREEN.get_center().y
	match group.formation:
		"ring":
			var r = group.get("radius", Levels.ring_radius(n))
			enemy.form_kind = "ring"
			enemy.form_vec = slot - Vector2(group.get("x", Levels.DEFAULT_RIGHT_X) - r, mid_y)
		"sine":
			enemy.form_kind = "sine"
			enemy.form_phase = (i - (n - 1) / 2.0) * Levels.SINE_PHASE
		"pincer":
			enemy.form_kind = "pincer"
			enemy.form_vec = Vector2(0.0, -1.0 if slot.y < mid_y else 1.0)
			enemy.form_limit = Levels.PINCER_Y - group.get("closest", PINCER_CLOSEST)
		_:
			return
	enemy.form_clock = clock


# The offset this mouse's shape wants after `step` steps of its clock (0 = its landing slot).
static func offset(enemy: EnemyBase, step: int) -> Vector2:
	match enemy.form_kind:
		"ring":
			return enemy.form_vec.rotated(step * RING_STEP) - enemy.form_vec
		"sine":
			var p = enemy.form_phase
			return Vector2(0.0, (sin(p + step * SINE_TRAVEL) - sin(p)) * Levels.SINE_AMPLITUDE)
		"pincer":
			return -enemy.form_vec * clampf(step * PINCER_STEP, 0.0, max(enemy.form_limit, 0.0))
	return Vector2.ZERO


# Steps of the group clock at beat n: beats for rings and snakes, phrase downbeats for pincers.
static func clock_steps(kind: String, start: int, n: int) -> int:
	if kind == "pincer":
		return n / PHRASE_BEATS - start / PHRASE_BEATS
	return n - start


# Beat hook (EnemyBase._on_conductor_beat, after on_beat): the move to play this beat.
static func move_for_beat(enemy: EnemyBase, n: int) -> Vector2:
	if enemy.form_kind == "":
		return Vector2.ZERO
	var clock: Dictionary = enemy.form_clock
	if clock.get("start", -1) < 0 or n < clock.start:
		clock.start = n   # first mouse in place (or the track restarted): the clock starts
	var target = clock_steps(enemy.form_kind, clock.start, n)
	if target == enemy.form_steps:
		return Vector2.ZERO
	var move = offset(enemy, target) - offset(enemy, enemy.form_steps)
	enemy.form_steps = target
	return move
