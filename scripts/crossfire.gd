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
const NEAR = 36.0       # px: about a mouse
const KEEP_BEATS = 8    # a slow fish lands long before that
const HINT = "Fly up or down, then TAP when an X marks a mouse: CROSSFIRE!"
const HINT_AFTER = 24   # shadows, for whoever has not made one by chance; again after three times as many


# The two volleys that fly on one beat.
class Volley:
	var damage: float = 0.0     # what the cross will do
	var tap: int = Conductor.Judgement.MISS    # her tap on this beat (the better of two)
	var echo: int = Conductor.Judgement.MISS   # the tap that the shadow repeats
	var tap_hits: Dictionary = {}    # mouse id -> where the shot that hurt it was fired
	var echo_hits: Dictionary = {}
	var popped: Array[Popped] = []
	var done: bool = false


class Popped:
	var at: Vector2
	var origin: Vector2   # of the shot
	var by_echo: bool


var volleys: Dictionary = {}   # beat -> Volley
var last_beat: int = Game.NO_BEAT   # of the latest crossfire
var in_a_row: int = 0               # crossfires on beats in a row


static func two_sides(a: Vector2, b: Vector2, mouse: Vector2) -> bool:
	return a.distance_to(b) >= APART and absf((mouse - a).angle_to(mouse - b)) >= ANGLE


# Her own tap on this beat; damage is what a crossfire with it does.
func add_tap(beat: int, shots: Array[PlayerShot], judgement: int, damage: float) -> void:
	var volley: Volley = _volley(beat, shots)
	volley.damage = maxf(volley.damage, damage)
	volley.tap = maxi(volley.tap, judgement)


# The shadow's shots on this beat, which repeat a tap judged like that.
func add_echo(beat: int, shots: Array[PlayerShot], judgement: int) -> void:
	_volley(beat, shots).echo = judgement


func _volley(beat: int, shots: Array[PlayerShot]) -> Volley:
	for old in volleys.keys():
		if beat - old > KEEP_BEATS:
			volleys.erase(old)
	for shot in shots:
		shot.crossfire = self
		shot.cross_beat = beat
	if not volleys.has(beat):
		volleys[beat] = Volley.new()
	return volleys[beat]


# This shot has just hurt this mouse.
func hit(shot: PlayerShot, mouse: EnemyBase) -> void:
	var volley: Volley = volleys.get(shot.cross_beat)
	if volley == null or volley.done:
		return
	var is_echo: bool = shot.echo_of >= 0
	var id: int = mouse.get_instance_id()
	(volley.echo_hits if is_echo else volley.tap_hits)[id] = shot.origin
	if volley.tap_hits.has(id) and volley.echo_hits.has(id) and two_sides(volley.tap_hits[id], volley.echo_hits[id], mouse.global_position):
		_cross(volley, shot, mouse.global_position, volley.tap_hits[id], volley.echo_hits[id], mouse)
	elif mouse.is_dead:
		var popped = Popped.new()
		popped.at = mouse.global_position
		popped.origin = shot.origin
		popped.by_echo = is_echo
		volley.popped.append(popped)


# Every physics frame of a shot that can cross: does it fly through a spot where the other side popped a mouse?
func fly(shot: PlayerShot, step: Vector2) -> void:
	var volley: Volley = volleys.get(shot.cross_beat)
	if volley == null or volley.done:
		return
	var is_echo: bool = shot.echo_of >= 0
	for popped in volley.popped:
		if popped.by_echo == is_echo or not two_sides(popped.origin, shot.origin, popped.at):
			continue
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(popped.at, shot.global_position - step, shot.global_position)
		if closest.distance_to(popped.at) <= NEAR:
			_cross(volley, shot, popped.at, popped.origin if is_echo else shot.origin, shot.origin if is_echo else popped.origin)
			return


func _cross(volley: Volley, shot: PlayerShot, at: Vector2, cat: Vector2, shadow: Vector2, mouse: EnemyBase = null) -> void:
	volley.done = true
	if shot.cross_beat > last_beat:   # (a slow fish may land after the next beat's crossfire)
		in_a_row = in_a_row + 1 if shot.cross_beat == last_beat + 1 else 1
		last_beat = shot.cross_beat
	Game.track("crossfires")
	teach("crossfire")
	Game.first_time("crossfire_done")
	var mark = CrossMark.create(at, cat, shadow, volley.damage, mini(volley.tap, volley.echo), in_a_row, mouse)
	shot.get_tree().current_scene.add_child.call_deferred(mark)   # (we are inside a physics callback)


# At the first crossfire, or after a while without one (gun.gd). Each tip is shown once ever.
static func teach(tip: String) -> void:
	if not Game.combo_paused() and Game.first_time(tip):
		Game.hint.emit(HINT)


func clear() -> void:
	volleys.clear()
	last_beat = Game.NO_BEAT
	in_a_row = 0
