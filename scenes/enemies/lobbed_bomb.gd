extends EnemyShot

class_name LobbedBomb

# MICE THAT LEARN (backlog item 2, slice 3): a trained bomber doesn't drop its bomb, it throws it at the
# spot where the cat is. A red target marks that spot from the start: four brackets close on it with the
# beats and meet the disc on the downbeat, when the bomb lands and bursts into as many rice as a plain one (HARD: 12, not 11).
# Ticks on the disc show where they will fly: turned by half a gap, so that straight up, down, left and
# right (where a player steps off) lie between two of them.
# The flight follows the song's clock, because the burst does: at any time scale the bomb is on the target
# when it goes off. Its rice doesn't feed spell charges (game-balance: a ring that always bursts on a known
# spot was 9-15 charges a minute for SPREAD), and only every fourth can be grazed.

const TARGET_RADIUS = 34.0
const TARGET_WIDE = 110.0        # px the brackets start outside the disc
const BRACKET = PI / 6.0         # half the angle of each
const TICK_LENGTH = 12.0
const LOB_HEIGHT = 90.0          # px the arc rises over a straight line
const MIN_FLIGHT = 2.0           # beats: thrown later than that (a hitch), it takes another bar
const LATE = 0.25                # beats after its downbeat when it bursts without the signal
const GRAZE_EVERY = 4
const TARGET = Color(1.0, 0.3, 0.35, 0.95)
const TARGET_FILL = Color(1.0, 0.2, 0.3, 0.16)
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
	bomb.burst_ring = maxi(roundi(pieces / 4.0), 1) * 4   # (11 on HARD: one would fly straight at who steps aside)
	bomb.feeds = false
	bomb.thrown = Conductor.beat_position()
	bomb.burst_bar = next_bar()
	if bomb.burst_bar * Conductor.BEATS_PER_BAR - bomb.thrown < MIN_FLIGHT:
		bomb.burst_bar += 1
	bomb.lands = float(bomb.burst_bar * Conductor.BEATS_PER_BAR)
	return bomb


func _ready():
	super()
	if not Game.high_contrast:
		sprite.modulate = BOMB_TINT


# 0 = just thrown, 1 = on the target.
func flown() -> float:
	return clampf((Conductor.beat_position() - thrown) / maxf(lands - thrown, 0.1), 0.0, 1.0)


func point_at(share: float) -> Vector2:
	return from.lerp(target, share) + Vector2(0.0, -LOB_HEIGHT * 4.0 * share * (1.0 - share))


func ahead(seconds: float) -> Vector2:
	var beats = seconds / maxf(Conductor.seconds_per_beat, 0.1)
	return point_at(minf(flown() + beats / maxf(lands - thrown, 0.1), 1.0))


func ring_angles() -> Array:
	return super().map(func(angle): return angle + PI / burst_ring)


func _physics_process(delta):
	age += delta
	if not Conductor.playing and Conductor.time_override < 0.0:
		return   # the music stopped (a game over): it hangs where it is
	var beat = Conductor.beat_position()
	if beat < thrown - 1.0:
		queue_free()   # another song has begun, whose bars have nothing to do with this throw
		return
	if beat > lands + LATE:
		_burst(burst_bar)   # its downbeat was skipped (the clock caught up with the music)
		return
	var before = position
	position = point_at(flown())
	velocity = (position - before) / maxf(delta, 0.001)
	_last_beat_glow()
	_check_graze()
	queue_redraw()


# On the target, whatever the last physics frame made of it.
func _burst(n: int):
	if n < burst_bar or is_queued_for_deletion() or not is_inside_tree():
		return
	position = target
	var others = {}
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		others[shot] = true
	super(n)
	var i = 0
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		if not others.has(shot):
			shot.grazed = i % GRAZE_EVERY != 0
			i += 1


func _draw():
	var spot = target - position
	var color = HIGH_CONTRAST_LINE if Game.high_contrast else TARGET
	draw_circle(spot, TARGET_RADIUS, Color(color, TARGET_FILL.a) if Game.high_contrast else TARGET_FILL)
	draw_arc(spot, TARGET_RADIUS, 0.0, TAU, 40, TARGET_EDGE, 5.0)
	draw_arc(spot, TARGET_RADIUS, 0.0, TAU, 40, color, 2.5)
	for angle in ring_angles():
		var d = Vector2.from_angle(angle)
		draw_line(spot + d * TARGET_RADIUS, spot + d * (TARGET_RADIUS + TICK_LENGTH), color, 2.0)
	var outer = TARGET_RADIUS + TARGET_WIDE * (1.0 - flown())
	for i in 4:
		var middle = TAU * i / 4.0
		draw_arc(spot, outer, middle - BRACKET, middle + BRACKET, 10, TARGET_EDGE, 7.0)
		draw_arc(spot, outer, middle - BRACKET, middle + BRACKET, 10, color, 4.0)
	super()
