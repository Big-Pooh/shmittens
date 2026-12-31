extends RefCounted

class_name Dumbbell

# Backlog H2 (owner playtest 2026-11-30: boss patterns that fit the boss): Sho's signature. Two of
# his bullets are the plates of one dumbbell: its middle flies straight on like any boss bullet (it
# surges after the beat), and the plates turn around it, half a turn every beat, so on every beat all
# the dumbbells on screen stand upright together.
# The turn is read from the MUSIC clock, so it lands on the beat at any time scale; it is fast after
# the beat and settles into the next one (`flips`). The plates never leave the ring drawn around them:
# outside it a dumbbell can't hurt. While a spell is drawn the middle slows down and the turn doesn't,
# which would make the plates sweep a much wider lane (72 instead of 49 px), so they are pulled in to
# DRAW_GRIP of their reach until the spell is cast (46 px); the ring stays as it is.
# Only the plates hurt, as the same two bullets they were (hitbox, graze, cheese); the handle is a
# picture. When one plate is shot or erased, the other flies straight on (still looking like a plate).

const HEAD = preload("res://Art/Generated/shot_gym_bell.png")
const SPIN = PI                                   # rad a beat
const DRAW_GRIP = 0.5
const GRIP_RATE = 2.0                             # how fast they are pulled in and let out, per real second
const RING_MARGIN = 10.0                          # the ring clears the plates' picture (half of it, and the beat swell)
const HANDLE = Color(0.6, 0.62, 0.7)              # duller than the plates: it doesn't hurt
const HANDLE_EDGE = Color(0.27, 0.1, 0.31)        # the bullets' own plum outline
const REACH_RING = Color(1.0, 0.8, 0.95, 0.4)

var ends: Array = []          # the two shots; the first one moves the middle and draws the handle
var center: Vector2
var velocity: Vector2         # the middle's
var reach: float = 0.0        # px from the middle to each plate
var grip: float = 1.0         # the share of its reach a plate is at now (DRAW_GRIP while drawing)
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
		var hold = DRAW_GRIP if Game.drawing else 1.0
		if grip != hold:
			grip = move_toward(grip, hold, GRIP_RATE * delta / maxf(Engine.time_scale, 0.05))
			shot.queue_redraw()
	_place(shot)
	return true


# Half turns made after `beats` beats: whole ones on every beat, fast after it and slowing into the next
# (rhythm review: with the cheese wheel's easing the upright pose was gone in a blink).
static func flips(beats: float) -> float:
	var whole = floorf(beats)
	var left = 1.0 - (beats - whole)
	return whole + 1.0 - left * left


func _spin() -> void:
	# without music (a game over) the song's clock reads 0: hold still instead of jumping there
	if Conductor.playing or Conductor.time_override >= 0.0:
		angle = PI / 2.0 + turn * SPIN * flips(Conductor.beat_position())


func _place(shot: EnemyShot) -> void:
	shot.rotation = angle if shot == ends[0] else angle + PI
	shot.position = center + Vector2.from_angle(shot.rotation) * reach * grip


# Drawn by the first plate, in its own space: the middle is behind it. The shot turns with the
# handle, so this is drawn once, not every frame (only again while the grip changes).
func draw_on(shot: EnemyShot) -> void:
	var middle = Vector2(-reach * grip, 0.0)
	var ring = Color(EnemyShot.HIGH_CONTRAST_LINE, 0.6) if Game.high_contrast else REACH_RING
	shot.draw_arc(middle, reach + RING_MARGIN, 0.0, TAU, 32, ring, 2.0)
	shot.draw_line(Vector2.ZERO, middle * 2.0, HANDLE_EDGE, 8.0)
	shot.draw_line(Vector2.ZERO, middle * 2.0, EnemyShot.HIGH_CONTRAST_LINE if Game.high_contrast else HANDLE, 4.0)
