extends EnemyBase

class_name Weaver

# Weaver mouse (playtest 7 content): weaves up and down in a sine wave while drifting slowly
# left, and fires one small rice bullet on every second off-beat hi-hat (after beats 2 and 4), with the
# orange flash a beat before - a moving, rhythmic target that rewards aiming (or Fish). Each weaver's wave is phase-shifted so a group forms a ribbon.
# The wave belongs to the song, not to the mouse, so on landing it can be anywhere: it grows out of
# the slot over WEAVE_IN_BEATS instead of throwing the mouse up to 70 px in one frame (backlog 37).
# While assisted it fires half as often, once a bar (until backlog 20 it never fired then).
# TRAINED (MouseTricks): its bullets weave up and down as well (SnakeShot).

const WEAVE_AMPLITUDE = 70.0
const WEAVE_BEATS = 4.0          # one full weave every 4 beats
const WEAVE_IN_BEATS = 2.0       # from standing still in the slot to the full wave (longer while a spell is drawn)
const DRIFT_SPEED = 14.0
const SHOT_SPEED = 230.0
const SHOT_EVERY = 4             # 8ths between two shots: counted by the song, so a group fires together
const SHOT_STEP = 3              # ...on the "and" after beats 2 and 4

var base_y = 0.0
var phase_offset = 0.0
var weave_in = 0.0               # 0 = in the slot, 1 = the full wave
var warned_for: int = -1          # the 8th its last flash announced: it never fires without one


func _ready():
	super()
	Conductor.eighth.connect(_on_eighth)


func _behave(delta):
	if weave_in == 0.0:
		base_y = position.y
		phase_offset = position.x * 0.01
	position.x -= DRIFT_SPEED * delta
	if not Conductor.playing:
		return   # game over: without music the song's clock reads 0, and the wave would jump there
	weave_in = minf(weave_in + delta / (WEAVE_IN_BEATS * Conductor.seconds_per_beat), 1.0)
	var t = Conductor.beat_position() / WEAVE_BEATS * TAU + phase_offset
	position.y = base_y + sin(t) * WEAVE_AMPLITUDE * smoothstep(0.0, 1.0, weave_in)


func _on_eighth(n: int):
	if entering or is_dead or not is_inside_tree():
		return
	var every = SHOT_EVERY * (2 if Game.assist > 0 else 1)
	if (n + 2) % every == every - SHOT_EVERY + SHOT_STEP:
		warned_for = n + 2
		telegraph()
	elif n == warned_for:
		if trained:
			var rising = cos(Conductor.beat_position() / WEAVE_BEATS * TAU + phase_offset) < 0.0
			launch(SnakeShot.weave(global_position + Vector2(-24, 0), SHOT_SPEED * Game.shot_speed_factor(), -1.0 if rising else 1.0))
		else:
			fire_shot(Vector2.LEFT.rotated(randf_range(-0.15, 0.15)), SHOT_SPEED, EnemyShot.Kind.RICE)


func shot_source() -> String:
	return "weaver.snake" if trained else super()
