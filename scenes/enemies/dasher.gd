extends EnemyBase

class_name Dasher

# Dasher mouse: waits at the right, sliding on each beat to line up with the cat's height.
# After about a bar it flashes on beat 3, shows its line for 2 beats, then charges on the downbeat.
# TRAINED (MouseTricks): that charge is a feint, and its warning is dashed. It lunges and skids to a stop on the downbeat, jumps to
# the cat's row on the next beat with a solid line, up as long as the first, and then really charges.

const DASH_SPEED = 900.0
const MAX_ALIGN_PER_BEAT = 90.0
const FEINT_LUNGE = 70.0
const FEINT_ALIGN = 220.0   # how far it can jump to the cat's new row (one beat's slide: 90)

var dashing = false
var locked = false   # warned + line fixed; charges on the next downbeat
var feint_beat = -1  # trained: beats since the feint (-1 = not yet)
var second_warn = 2  # beats the second line is up
var rest_x = 0.0     # where it stood before the feint
var bluff_line: EnemyBeam
static var _psych_frame = -1   # a whole group feinting = one "PSYCH!"


func _behave(delta):
	if dashing:
		position.x -= DASH_SPEED * delta


func on_beat(n: int):
	if dashing:
		return
	var phase = n % Conductor.BEATS_PER_BAR
	if feint_beat >= 0:
		if not offbeat_repeat:   # a double-time bar must not shorten the second warning
			_after_feint()
		return
	if locked and phase == 0:
		if trained:
			_feint()
		else:
			dashing = true
		return
	if locked:
		return
	var target_y = _slide_to_cat(MAX_ALIGN_PER_BEAT)
	# after at least ~a bar: warn on beat 3, lock the line, charge on the next downbeat (2 beats)
	var warn = Game.warning_beats(2)
	if beats_alive >= Conductor.BEATS_PER_BAR - 2 and phase == Conductor.BEATS_PER_BAR - warn:
		locked = true
		var line = _show_line(position.x, target_y, warn)
		if trained:
			line.bluff = true
			bluff_line = line


func _slide_to_cat(reach: float) -> float:
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return position.y
	var target_y = position.y + clampf(player.global_position.y - position.y, -reach, reach)
	create_tween().tween_property(self, "position:y", target_y, 0.12)
	return target_y


func _show_line(x: float, y: float, warn: int) -> EnemyBeam:
	telegraph()
	var beam = EnemyBeam.create(x - 40, y, Conductor.seconds_per_beat * warn, 0.0)
	beam.source = source_name() + ".beam"
	get_tree().current_scene.add_child(beam)
	return beam


func _feint() -> void:
	feint_beat = 0
	if is_instance_valid(bluff_line):
		bluff_line.queue_free()   # while drawing, lines run on slowed time and beats don't
	rest_x = position.x
	var spb = Conductor.seconds_per_beat
	var tween = create_tween()
	tween.tween_property(self, "position:x", rest_x - FEINT_LUNGE, spb * 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "position:x", rest_x, spb * 0.5).set_trans(Tween.TRANS_SINE)
	if _psych_frame != Engine.get_process_frames():
		_psych_frame = Engine.get_process_frames()
		_say("PSYCH!")


func _after_feint() -> void:
	feint_beat += 1
	if feint_beat == 1:
		second_warn = Game.warning_beats(2)
		_show_line(rest_x, _slide_to_cat(FEINT_ALIGN), second_warn)
	elif feint_beat == 1 + second_warn:
		dashing = true


func _say(text: String) -> void:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", MouseTricks.BAND_COLOR)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.position = Vector2(-38, -62)
	label.z_index = 45   # over the other mice, like the other pop-ups
	add_child(label)
	var tween = label.create_tween()
	tween.tween_property(label, "position:y", -76.0, Conductor.seconds_per_beat * 0.9)
	tween.tween_callback(label.queue_free)
