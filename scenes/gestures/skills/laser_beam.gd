extends Node2D

class_name LaserBeam

# Line gesture: a SLASH along the line you drew, extended across the whole screen (playtest 3:
# a beam from the cat at the stroke's angle missed whenever the line wobbled). Damages each
# enemy once and erases enemy shots on it. Empowered: +50% width, damage and duration.
# create() (from the cat) is kept for the tutorial/old callers.

const LENGTH = 1600.0
const WIDTH = 44.0
const DAMAGE = 8.0
const DURATION = 0.45
const ENEMY_RADIUS = 24.0
const COLOR = Color(1.0, 0.4, 0.9)

var source: Node2D
var both_ways = false   # slash: the line runs through the drawn stroke in both directions
# playtest 7 (design review): the full-screen slash beat every other spell -> a drawn slash is
# SLASH_HALF_LENGTH px each way from the middle of your line (600 px total).
const SLASH_HALF_LENGTH = 300.0
var direction = Vector2.RIGHT
var width = WIDTH
var damage = DAMAGE
var duration = DURATION
var time = 0.0
var already_hit = {}
# CROSS SLASH (a ZOOMIES RUN treat): a slash that waits, as a thin line, for this beat. -1 = cuts at once.
var on_beat: int = -1
var second_cut: bool = false   # softer on bosses than a slash of its own (see _cut)
const SECOND_BOSS_FRACTION = 0.025   # of a boss's health, half of what a spell takes at least
const WAIT_MAX = 2.0   # s: the music stopped or changed under it, so its beat never comes


static func create(from: Node2D, dir: Vector2, empowered: bool) -> LaserBeam:
	var beam = LaserBeam.new()
	beam.source = from
	beam.direction = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	var boost = 1.5 if empowered else 1.0
	beam.width = WIDTH * boost
	beam.damage = DAMAGE * boost * Game.spell_power
	beam.duration = DURATION * boost
	beam.global_position = from.global_position
	return beam


static func slash(start: Vector2, end: Vector2, empowered: bool) -> LaserBeam:
	var beam = LaserBeam.new()
	beam.source = null
	beam.both_ways = true
	var dir = end - start
	beam.direction = dir.normalized() if dir.length() > 0.01 else Vector2.RIGHT
	var boost = 1.5 if empowered else 1.0
	beam.width = WIDTH * boost
	beam.damage = DAMAGE * boost * Game.spell_power
	beam.duration = DURATION * boost
	beam.global_position = (start + end) / 2.0
	return beam


# The second cut of CROSS SLASH: through the middle of the first, at a right angle, on the next beat.
static func cross(start: Vector2, end: Vector2, empowered: bool) -> LaserBeam:
	var middle = (start + end) / 2.0
	var side = (end - start).orthogonal() / 2.0
	var beam = slash(middle - side, middle + side, empowered)
	beam.on_beat = Conductor.next_beat()
	beam.second_cut = true
	return beam


# Still waiting for its beat.
func _waits(delta: float) -> bool:
	if on_beat < 0:
		return false
	time += delta
	if time > WAIT_MAX or Game.safe_phase or Conductor.beat_position() < on_beat - 2.0:
		queue_free()
	elif Conductor.beat_position() >= on_beat:
		on_beat = -1
		time = 0.0
		Sfx.play("laser", -3.0)
		Game.shake(5.0)
		Game.track("cross_slashes")
		return false
	queue_redraw()
	return true


func _ready():
	z_index = 20
	rotation = direction.angle()


# Distance from point p to the beam's centre line (only in front of the cat).
func distance_to_beam(p: Vector2) -> float:
	var local = p - global_position
	var along = local.dot(direction)
	var reach = SLASH_HALF_LENGTH if both_ways else LENGTH
	if along < (-reach if both_ways else 0.0) or along > reach:
		return INF
	return absf(local.dot(direction.orthogonal()))


func _process(delta):
	if _waits(delta):
		return
	time += delta
	if is_instance_valid(source):
		global_position = source.global_position
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_dead or already_hit.has(enemy):
			continue
		if distance_to_beam(enemy.global_position) <= width / 2.0 + ENEMY_RADIUS:
			already_hit[enemy] = true
			_cut(enemy)
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		if distance_to_beam(shot.global_position) <= width / 2.0:
			shot.queue_free()
	queue_redraw()
	if time >= duration:
		queue_free()


# A boss takes the second cut as an on-beat hit, not as another spell: otherwise one charge would take
# 5% of its health, the weakness bonus and 2 armour pips twice (game-balance, designer and QA).
func _cut(enemy):
	if second_cut and enemy is Boss:
		enemy.take_hit(maxf(damage, enemy.max_health * SECOND_BOSS_FRACTION), Vector2.DOWN, Conductor.Judgement.GOOD)
	else:
		enemy.take_skill_damage(damage, "laser")


func _draw():
	if on_beat >= 0:
		draw_dashed_line(Vector2(-SLASH_HALF_LENGTH, 0), Vector2(SLASH_HALF_LENGTH, 0), Color(COLOR, 0.8), 3.0, 14.0)
		return
	var fade = 1.0 - clamp(time / duration, 0.0, 1.0)
	var flicker = 0.85 + 0.15 * sin(time * 80.0)
	var start = -SLASH_HALF_LENGTH if both_ways else 0.0
	var length = SLASH_HALF_LENGTH * 2.0 if both_ways else LENGTH
	draw_rect(Rect2(start, -width / 2.0, length, width), Color(COLOR, 0.5 * fade))
	draw_rect(Rect2(start, -width * 0.22 * flicker, length, width * 0.44 * flicker), Color(1, 1, 1, fade))
