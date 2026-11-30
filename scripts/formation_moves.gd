extends RefCounted

class_name FormationMoves

# Live formations (owner, 2026-11-30: "make them live"): after landing, three shapes keep moving
# as a group, so they play differently from a grid, not just look different.
#   ring   - turns RING_STEP radians around its centre on every beat (spins while it marches)
#   sine   - the snake travels: each mouse's phase moves SINE_TRAVEL on every beat
#   pincer - on every bar the two rows close PINCER_STEP px towards the middle lane, until they
#            are PINCER_CLOSEST from mid-screen; then they hold
# The move is added on top of the mouse's own behaviour (grunt steps, gunner drift) and plays on
# the off-beat ("and"), after the beat's own step or shot, so the two never fight over position.
# Weavers and dashers move themselves and are never given a formation move.

const RING_STEP = 0.2          # radians per beat
const SINE_TRAVEL = 0.3        # radians per beat (one full snake cycle in ~21 beats)
const PINCER_STEP = 15.0       # px per bar
const PINCER_CLOSEST = 120.0   # rows stop at mid-screen +/- this (they start at +/- 210)
const MOVE_SHARE = 0.25        # the move lasts a quarter beat, starting on the off-beat


# Called by Levels.create_group for each mouse of a group: remembers what this mouse's shape does.
static func setup(enemy: EnemyBase, group: Dictionary, slot: Vector2, i: int, n: int) -> void:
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


# The offset this mouse's shape wants after `step` moves (0 = its landing slot).
static func offset(enemy: EnemyBase, step: int) -> Vector2:
	match enemy.form_kind:
		"ring":
			return enemy.form_vec.rotated(step * RING_STEP) - enemy.form_vec
		"sine":
			var p = enemy.form_phase
			return Vector2(0.0, (sin(p + step * SINE_TRAVEL) - sin(p)) * Levels.SINE_AMPLITUDE)
		"pincer":
			var most = int((Levels.PINCER_Y - PINCER_CLOSEST) / PINCER_STEP)
			return -enemy.form_vec * PINCER_STEP * min(step, most)
	return Vector2.ZERO


# Beat hook (EnemyBase._on_conductor_beat, after on_beat): returns the move to play this beat.
static func move_for_beat(enemy: EnemyBase, n: int) -> Vector2:
	if enemy.form_kind == "":
		return Vector2.ZERO
	if enemy.form_kind == "pincer" and n % Conductor.BEATS_PER_BAR != 0:
		return Vector2.ZERO   # pincers close on the bar, everything else moves every beat
	var before = offset(enemy, enemy.form_steps)
	enemy.form_steps += 1
	return offset(enemy, enemy.form_steps) - before
