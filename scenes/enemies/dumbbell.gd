extends RefCounted

class_name Dumbbell

# Backlog H2 (owner playtest 2026-11-30: boss patterns that fit the boss): Sho's signature. Two of
# his bullets are the plates of one dumbbell: its middle flies straight on like any boss bullet (it
# surges after the beat), and the plates turn around it, half a turn every beat, so on every beat all
# the dumbbells on screen stand upright together.
# The turn is read from the MUSIC clock, so it lands on the beat at any time scale. While a spell is
# drawn the middle slows down and the plates don't, but they never leave the faint circle drawn
# around them: outside it a dumbbell can't hurt. Only the plates hurt, as the same two bullets they
# were (hitbox, graze, cheese); the handle is a picture.
# When one plate is shot or erased, the other flies straight on.

const HEAD = preload("res://Art/Generated/shot_gym_bell.png")
const SPIN = PI                                   # rad a beat
const HANDLE = Color(0.88, 0.92, 0.98)
const HANDLE_EDGE = Color(0.27, 0.1, 0.31)        # the bullets' own plum outline
const REACH_RING = Color(1.0, 0.8, 0.95, 0.22)

var ends: Array = []          # the two shots; the first one moves the middle and draws the handle
var center: Vector2
var velocity: Vector2         # the middle's
var reach: float = 0.0        # px from the middle to each plate
var turn: float = 1.0         # +1 / -1: clockwise / anticlockwise on screen
var angle: float = PI / 2.0   # from the middle to the first plate


# Joins two shots that are already in the tree.
static func join(a: EnemyShot, b: EnemyShot, at: Vector2, flight: Vector2, plate_reach: float, direction: float) -> Dumbbell:
	var bell = Dumbbell.new()
	bell.ends = [a, b]
	bell.center = at
	bell.velocity = flight
	bell.reach = plate_reach
	bell.turn = direction
	bell._spin()
	for shot in bell.ends:
		shot.dumbbell = bell
		shot.velocity = flight   # the way it goes on the whole (the bots read it)
		shot.step = 0.0          # the plates turn with the handle, not on their own
		shot.sprite.rotation = 0.0
		if shot.themed():
			shot.sprite.texture = HEAD
		bell._place(shot)
		shot.queue_redraw()
	return bell


# Moves one plate for this physics frame. False: it is on its own from now on.
func fly(shot: EnemyShot, delta: float) -> bool:
	for end in ends:
		if not is_instance_valid(end) or end.is_queued_for_deletion():
			return false
	if shot == ends[0]:
		var p = 1.0 - Conductor.frame_phase
		center += velocity * (0.7 + 0.9 * p * p) * delta   # the pulse of every boss bullet
		_spin()
	_place(shot)
	return true


func _spin() -> void:
	# without music (a game over) the song's clock reads 0: hold still instead of jumping there
	if Conductor.playing or Conductor.time_override >= 0.0:
		angle = PI / 2.0 + turn * SPIN * EnemyShot.wheel_progress(Conductor.beat_position())


func _place(shot: EnemyShot) -> void:
	shot.rotation = angle if shot == ends[0] else angle + PI
	shot.position = center + Vector2.from_angle(shot.rotation) * reach


# Drawn by the first plate, in its own space: the middle is `reach` px behind it. The shot turns with
# the handle, so this is drawn once, not every frame.
func draw_on(shot: EnemyShot) -> void:
	var middle = Vector2(-reach, 0.0)
	var ring = Color(EnemyShot.HIGH_CONTRAST_LINE, 0.4) if Game.high_contrast else REACH_RING
	shot.draw_arc(middle, reach + EnemyShot.HIT_RADIUS[shot.kind], 0.0, TAU, 32, ring, 1.5)
	shot.draw_line(Vector2.ZERO, middle * 2.0, HANDLE_EDGE, 8.0)
	shot.draw_line(Vector2.ZERO, middle * 2.0, EnemyShot.HIGH_CONTRAST_LINE if Game.high_contrast else HANDLE, 4.0)
