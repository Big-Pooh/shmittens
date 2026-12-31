extends RefCounted

class_name Crossfire

# CROSSFIRE (backlog 14, ECHO's trick with every weapon). On each beat two volleys fly: the cat's own tap,
# and the shadow of the tap before it (shadow_cat.gd). When both hurt the same mouse from two sides, a cross
# marks it, and goes off on the next 8th note (scenes/player/cross_mark.gd). So it pays to fly between taps.
#   two sides  the ways from the cat and from the shadow to the mouse differ by ANGLE or more, and they
#              stood at least APART from each other
#   once a beat, on the first mouse that both hit. A mouse that the first shot pops counts when the
#              second one flies through the spot (NEAR), or only tough mice could ever be crossed.
#   none       off the beat, with held fire, in the mech, or when a plate or a boss's armour stopped a shot
# The gun has one of these per scene (gun.gd); PlayerShot tells it what it hit.

const ANGLE = 0.3       # radians: 17 degrees
const APART = 100.0     # px
const HINT = "Fly up or down between taps: you and your shadow hit from TWO SIDES = CROSSFIRE!"
const HINT_AFTER = 12   # shadows, for whoever has not made one by chance
const NEAR = 36.0       # px: about a mouse
const KEEP_BEATS = 8    # a slow fish lands long before that

var volleys: Dictionary = {}   # beat -> {"damage", "judgement", "hit": {mouse id -> {echo? -> origin}},
                               #          "popped": [[where, its origin, echo?]], "done"}
var last_beat: int = Game.NO_BEAT   # of the latest crossfire
var in_a_row: int = 0               # crossfires on beats in a row


static func two_sides(a: Vector2, b: Vector2, mouse: Vector2) -> bool:
	return a.distance_to(b) >= APART and absf((mouse - a).angle_to(mouse - b)) >= ANGLE


# A volley that can cross flies on this beat. Her own: damage is what the cross will do, and it is only as
# good as the worse of the two taps.
func add(beat: int, shots: Array[PlayerShot], judgement: int, damage: float = 0.0) -> void:
	for old in volleys.keys():
		if beat - old > KEEP_BEATS:
			volleys.erase(old)
	var volley: Dictionary = volleys.get_or_add(beat, {"damage": 0.0, "judgement": judgement, "hit": {}, "popped": [], "done": false})
	volley.damage = maxf(volley.damage, damage)
	if judgement != Conductor.Judgement.PERFECT:
		volley.judgement = judgement
	for shot in shots:
		shot.crossfire = self
		shot.cross_beat = beat


# This shot has just hurt this mouse.
func hit(shot: PlayerShot, mouse: EnemyBase) -> void:
	var volley: Dictionary = volleys.get(shot.cross_beat, {})
	if volley.is_empty() or volley.done:
		return
	var is_echo: bool = shot.echo_of >= 0
	var from: Dictionary = volley.hit.get_or_add(mouse.get_instance_id(), {})
	from[is_echo] = shot.origin
	if from.has(not is_echo) and two_sides(from[true], from[false], mouse.global_position):
		_cross(volley, shot, mouse.global_position, from[false], from[true], mouse)
	elif mouse.is_dead:
		volley.popped.append([mouse.global_position, shot.origin, is_echo])


# Every physics frame of a shot that can cross: does it fly through a spot where the other side popped a mouse?
func fly(shot: PlayerShot, step: Vector2) -> void:
	var volley: Dictionary = volleys.get(shot.cross_beat, {})
	if volley.is_empty() or volley.done:
		return
	var is_echo: bool = shot.echo_of >= 0
	for popped in volley.popped:
		if popped[2] == is_echo or not two_sides(popped[1], shot.origin, popped[0]):
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(popped[0], shot.global_position - step, shot.global_position)
		if closest.distance_to(popped[0]) <= NEAR:
			_cross(volley, shot, popped[0], popped[1] if is_echo else shot.origin, shot.origin if is_echo else popped[1])
			return


func _cross(volley: Dictionary, shot: PlayerShot, at: Vector2, cat: Vector2, shadow: Vector2, mouse: EnemyBase = null) -> void:
	volley.done = true
	in_a_row = in_a_row + 1 if shot.cross_beat == last_beat + 1 else 1
	last_beat = shot.cross_beat
	Game.track("crossfires")
	teach()
	var mark = CrossMark.create(at, cat, shadow, volley.damage, volley.judgement, in_a_row, mouse)
	shot.get_tree().current_scene.add_child.call_deferred(mark)   # (we are inside a physics callback)


# Once ever: at the first crossfire, or after a while without one.
static func teach() -> void:
	if not Game.combo_paused() and Game.first_time("crossfire"):
		Game.hint.emit(HINT)


func clear() -> void:
	volleys.clear()
	last_beat = Game.NO_BEAT
	in_a_row = 0
