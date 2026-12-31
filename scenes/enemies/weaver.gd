extends EnemyBase

class_name Weaver

# Weaver mouse (playtest 7 content): weaves up and down in a sine wave while drifting slowly
# left, and fires one small rice bullet on every second off-beat hi-hat (after beats 2 and 4). It glows
# orange from the beat before until it fires. A moving, rhythmic target that rewards aiming (or Fish).
# Each weaver's wave is phase-shifted so a group forms a ribbon.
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
const SNAKE_TILT = 0.08          # rad: how far off straight a trained one's bullets fly
const WARN = Color(1.7, 0.6, 0.25)   # (the short flash of the other mice barely shows on its cream fur)
var warned_for: int = -1          # the 8th its last warning announced: it never fires without one
var warned_at: float = 0.0        # ...and the beat it really came on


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
		warned_at = Conductor.beat_position()
		_glow()
	elif n == warned_for and Conductor.beat_position() - warned_at > 0.5:   # (a hitch can send both at once)
		if trained:
			var rising = cos(Conductor.beat_position() / WEAVE_BEATS * TAU + phase_offset) < 0.0
			var flight = Vector2.LEFT.rotated(randf_range(-SNAKE_TILT, SNAKE_TILT)) * SHOT_SPEED * Game.shot_speed_factor()
			launch(SnakeShot.weave(global_position + Vector2(-24, 0), flight, -1.0 if rising else 1.0))
		else:
			fire_shot(Vector2.LEFT.rotated(randf_range(-0.15, 0.15)), SHOT_SPEED, EnemyShot.Kind.RICE)


# Orange for the whole beat before the shot (a beat of the song, also while a spell is drawn).
func _glow() -> void:
	sprite.modulate = WARN
	create_tween().set_ignore_time_scale(true).tween_property(sprite, "modulate", Color.WHITE, Conductor.seconds_per_beat).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUART)


func shot_source() -> String:
	return "weaver.snake" if trained else super()
