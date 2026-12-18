extends Node2D

# Backlog 0.D5 step 3 (staff-note readability): faint stave lines that mark the band a boss's
# melody notes fly in. Boss.staff_note fires each note straight left at a height set by its pitch,
# within ±Boss.staff_half_height() px of the boss's row, so the lines show where the notes can be
# and where the cat is safe from them. They fade in with the first note of a tune (a note takes
# several seconds to cross the screen, so the lines are up long before it arrives), stay while the
# boss keeps playing notes, fade out a couple of bars after the last one, and swell softly on the
# beat. Only looks: no hitbox, no gameplay change.

const LINES = 5
const ALPHA = 0.18              # the lines at full strength, right next to the boss
const FAR_ALPHA = 0.06          # at the left edge of the screen
const FADE_PER_SECOND = 3.0
const COLOR = Color(0.82, 0.72, 1.0)   # the same lilac as the notes (EnemyShot.NOTE_TINT)

var boss: Node2D   # the Boss that owns the stave (its parent)
var strength = 0.0   # 0 hidden .. 1 fully shown


func _ready():
	z_index = -5   # above the starfield (-10) and beat FX (-9), behind mice, bullets and the cat


func _process(delta):
	if boss == null:
		return
	var before = strength
	strength = move_toward(strength, 1.0 if boss.stave_active() else 0.0, delta * FADE_PER_SECOND)
	if strength > 0.0 or before > 0.0:
		queue_redraw()


func _draw():
	if strength <= 0.0 or boss == null:
		return
	var half = boss.staff_half_height()
	var near_x = -boss.hit_radius * 0.6   # where the notes leave the boss (Boss.staff_note)
	var far_x = -boss.global_position.x   # the left edge of the screen
	var p = 1.0 - Conductor.frame_phase
	var swell = 0.75 + 0.25 * p * p
	var near = Color(COLOR, ALPHA * strength * swell)
	var far = Color(COLOR, FAR_ALPHA * strength * swell)
	for i in LINES:
		var y = lerpf(-half, half, i / float(LINES - 1))
		draw_polyline_colors(PackedVector2Array([Vector2(near_x, y), Vector2(far_x, y)]), PackedColorArray([near, far]), 2.0)
