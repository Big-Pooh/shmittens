extends EnemyShot

class_name LobbedBomb

# MICE THAT LEARN (backlog item 2, slice 3): a trained bomber doesn't drop its bomb, it throws it at the
# spot where the cat is. A red target marks that spot from the start; its outer ring closes with the beats
# and meets the inner one on the downbeat, when the bomb lands and bursts into the same ring of rice as a
# plain one. The flight follows the song's clock, because the burst does: at any time scale the bomb is on
# the target when it goes off.

const TARGET_RADIUS = 34.0
const TARGET_WIDE = 62.0         # px the outer ring starts outside the inner one
const LOB_HEIGHT = 90.0          # px the arc rises over a straight line
const TARGET = Color(1.0, 0.3, 0.35, 0.95)
const BOMB_TINT = Color(1.0, 0.45, 0.5)            # the headband's red (a plain bomb is dark blue)
const TARGET_EDGE = Color(0.12, 0.05, 0.2, 0.7)

var from: Vector2
var target: Vector2
var thrown: float = 0.0          # the beat it was thrown on
var lands: float = 0.0           # the downbeat it bursts on


static func throw_at(start: Vector2, spot: Vector2, pieces: int) -> LobbedBomb:
	var bomb = LobbedBomb.new()
	bomb.position = start
	bomb.from = start
	bomb.target = spot
	bomb.kind = Kind.ORB
	bomb.burst_ring = pieces
	bomb.thrown = Conductor.beat_position()
	bomb.burst_bar = next_bar()
	bomb.lands = float(bomb.burst_bar * Conductor.BEATS_PER_BAR)
	return bomb


# 0 = just thrown, 1 = on the target.
func flown() -> float:
	return clampf((Conductor.beat_position() - thrown) / maxf(lands - thrown, 0.1), 0.0, 1.0)


func point_at(share: float) -> Vector2:
	return from.lerp(target, share) + Vector2(0.0, -LOB_HEIGHT * 4.0 * share * (1.0 - share))


func ahead(seconds: float) -> Vector2:
	var beats = seconds / maxf(Conductor.seconds_per_beat, 0.1)
	return point_at(minf(flown() + beats / maxf(lands - thrown, 0.1), 1.0))


func _physics_process(delta):
	age += delta
	if not Conductor.playing and Conductor.time_override < 0.0:
		return   # the music stopped (a game over): it hangs where it is
	if Conductor.beat_position() < thrown - 1.0:
		queue_free()   # another song has begun: it would burst on that one's first beat, far from the target
		return
	var before = position
	position = point_at(flown())
	velocity = (position - before) / maxf(delta, 0.001)
	_check_graze()
	queue_redraw()


func _ready():
	super()
	sprite.modulate = BOMB_TINT


# On the target, whatever the last physics frame made of it.
func _burst(n: int):
	if n >= burst_bar:
		position = target
	super(n)


func _draw():
	var spot = target - position
	var color = HIGH_CONTRAST_LINE if Game.high_contrast else TARGET
	var outer = TARGET_RADIUS + TARGET_WIDE * (1.0 - flown())
	for ring in [TARGET_RADIUS, outer]:
		draw_arc(spot, ring, 0.0, TAU, 40, TARGET_EDGE, 6.0)
		draw_arc(spot, ring, 0.0, TAU, 40, color, 3.0)
	for i in 4:
		var d = Vector2.from_angle(TAU * i / 4.0)
		draw_line(spot + d * TARGET_RADIUS * 0.45, spot + d * TARGET_RADIUS, color, 3.0)
	super()
