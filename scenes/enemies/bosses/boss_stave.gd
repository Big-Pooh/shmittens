extends Node2D

# Backlog 0.D5 step 3 (staff-note readability): faint stave lines that show where a boss's melody
# notes fly. Boss.staff_note fires each note straight left at a height set by its pitch, within
# ±Boss.staff_half_height() px of the boss's row AT THAT MOMENT; a note then keeps its height for
# the several seconds it takes to cross the screen, while the boss drifts on. So the stave is not
# a straight band at the boss's current row: it trails behind the boss like the notes do. Every
# SAMPLE_SECONDS it records where the boss was and whether it was playing notes, and each sample
# is drawn where a note fired then would be now (NOTE_SPEED px/s to the left). The lines show only
# where notes can be: they grow out of the boss with the first note of a tune and run out at the
# left edge after the last one.
#
# Five lines at 0, ±60 and ±120 px around the row of that moment: the eight pitches (±15, ±45,
# ±75, ±105) each sit in a gap, two per gap, and the outer lines are the true edge (a chord pair
# reaches ±113 px, plus the bullet's head). Game time only (physics frames): the stave stops
# with the bullets in a pause and slows with them while a spell is drawn. Only looks: no hitbox.

const LINES = 5
const ALPHA = 0.2               # the lines at full strength, right next to the boss
const FAR_ALPHA = 0.07          # at the left edge of the screen
const FADE_PER_SECOND = 4.0
const SAMPLE_SECONDS = 0.1
const MAX_SAMPLES = 160         # 16 s of history: a slow (assisted) note crosses in about 10 s
const COLOR = Color(0.82, 0.72, 1.0)   # the same lilac as the notes (EnemyShot.NOTE_TINT)
# Backlog 0.D5 step 3b (rhythm review): the lane a note leaves from lights up at the boss's end of
# the lines and fades over half a beat of the music, so the stave plays along with the melody.
const LIT_BEATS = 0.5
const LIT_ALPHA = 0.35
const LIT_LENGTH = 130.0
# While a text on screen talks about "the faint lines" they are drawn stronger (first-time player:
# next to the cat they could barely be seen).
const HIGHLIGHT = 2.5

var boss: Node2D   # the Boss that owns the stave (its parent)
var clock = 0.0    # game seconds since the stave was made
var note_speed = 200.0    # px/s of the last note fired (after the shot-speed factor)
var last_note_clock = -1.0e9
var strength = 0.0  # 0 hidden .. 1 shown, at the boss's end of the lines
var samples: Array = []   # newest first: [clock, boss position, strength, note speed then]
var _since_sample = 0.0
var highlight_left = 0.0   # game seconds the lines stay stronger (see HIGHLIGHT)
var lit: Array = []   # lanes lighting up: [beat position when the note left, its offset from the boss's row]


func _ready():
	z_index = -5   # above the starfield (-10) and beat FX (-9), behind mice, bullets and the cat


# Boss.staff_note: a note just left the boss at `speed` px/s, `offset` px below the boss's row.
func note_fired(speed: float, offset: float = 0.0) -> void:
	lit = lit.filter(func(l): return _glow(l) > 0.0)
	lit.append([Conductor.beat_position(), offset])
	last_note_clock = clock
	note_speed = maxf(speed, 1.0)
	strength = 1.0   # the first note of a tune flies inside its lines, not ahead of their fade-in


# A card ended: its notes turned into cheese, so the lines of that tune go with them.
func clear() -> void:
	for s in samples:
		s[2] = 0.0
	strength = 0.0
	last_note_clock = -1.0e9
	lit.clear()
	queue_redraw()


func highlight(seconds: float) -> void:
	highlight_left = maxf(highlight_left, seconds)


# How bright a lit lane still is: 1 as its note leaves .. 0 half a beat later (or if the song restarted).
func _glow(lane: Array) -> float:
	var gone = Conductor.beat_position() - lane[0]
	return 1.0 - gone / LIT_BEATS if gone >= 0.0 and gone < LIT_BEATS else 0.0


# Half the height of the stave: the outer lines, half a pitch step outside the highest/lowest note.
func half_height() -> float:
	return boss.staff_half_height() + boss.STAFF_SPACING * 0.5


# The boss is playing its tune: a note in the last Boss.STAVE_SHOW_BEATS beats (game time).
func playing() -> bool:
	if boss == null or boss.is_dead or boss.card < 0:
		return false
	return clock - last_note_clock < boss.STAVE_SHOW_BEATS * Conductor.seconds_per_beat


func _physics_process(delta):
	if boss == null:
		return
	clock += delta
	highlight_left = maxf(highlight_left - delta, 0.0)
	strength = move_toward(strength, 1.0 if playing() else 0.0, delta * FADE_PER_SECOND)
	_since_sample += delta
	if _since_sample >= SAMPLE_SECONDS:
		_since_sample = 0.0
		samples.push_front([clock, boss.global_position, strength, note_speed])
		while samples.size() > MAX_SAMPLES or (samples.size() > 1 and _x_now(samples[samples.size() - 2]) < 0.0):
			samples.pop_back()   # keep one sample past the left edge so the lines reach it
	if visible_anywhere():
		queue_redraw()


# Where the notes fired at `sample`'s moment are now (world x), at the speed notes had then (Second
# Wind or help can change the shot speed mid-card; notes in flight keep theirs).
func _x_now(sample: Array) -> float:
	return sample[1].x - boss.hit_radius * 0.6 - sample[3] * (clock - sample[0])


func visible_anywhere() -> bool:
	if strength > 0.0:
		return true
	for s in samples:
		if s[2] > 0.0:
			return true
	return false


# The world y of the stave's middle line at world x (where a note fired then flies now), or NAN
# where no line is shown. Used by the boss-row session stat.
func center_y_at(world_x: float) -> float:
	var newer = [clock, boss.global_position, strength, note_speed]
	for s in samples:
		var x_new = _x_now(newer)
		var x_old = _x_now(s)
		if world_x <= x_new and world_x >= x_old:
			var t = 0.0 if x_new - x_old < 0.001 else (x_new - world_x) / (x_new - x_old)
			if lerpf(newer[2], s[2], t) <= 0.0:
				return NAN
			return lerpf(newer[1].y, s[1].y, t)
		newer = s
	return NAN


func _draw():
	if boss == null or not visible_anywhere():
		return
	var here: Vector2 = boss.global_position
	var points = [[here.x - boss.hit_radius * 0.6, here.y, strength]]
	for s in samples:
		points.append([_x_now(s), s[1].y, s[2]])
	if points.size() < 2:
		return
	var p = 1.0 - Conductor.frame_phase
	var swell = (0.8 + 0.2 * p * p) * lerpf(1.0, HIGHLIGHT, minf(highlight_left * 2.0, 1.0))
	var half = half_height()
	var span = maxf(here.x, 1.0)
	var lane = boss.STAFF_SPACING * 0.5
	for l in lit:
		var glow = _glow(l)
		if glow > 0.0:
			var right = -boss.hit_radius * 0.6
			var bright = Color(COLOR, LIT_ALPHA * glow * (0.5 if Game.reduce_effects else 1.0))
			var gone = Color(COLOR, 0.0)
			draw_polygon(PackedVector2Array([Vector2(right, l[1] - lane), Vector2(right, l[1] + lane),
				Vector2(right - LIT_LENGTH, l[1] + lane), Vector2(right - LIT_LENGTH, l[1] - lane)]),
				PackedColorArray([bright, bright, gone, gone]))
	for i in LINES:
		var offset = lerpf(-half, half, i / float(LINES - 1))
		var line = PackedVector2Array()
		var colors = PackedColorArray()
		for pt in points:
			line.append(Vector2(pt[0], pt[1] + offset) - here)
			var a = lerpf(FAR_ALPHA, ALPHA, clampf(pt[0] / span, 0.0, 1.0)) * pt[2] * swell
			colors.append(Color(COLOR, a))
		draw_polyline_colors(line, colors, 2.0)
