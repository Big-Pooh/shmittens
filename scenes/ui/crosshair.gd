extends CanvasLayer

# Replaces the mouse cursor with a crosshair sprite that pulses on every beat and shows
# PERFECT / GOOD / MISS for each judged click. With a gamepad it stands where the right stick aims, and
# at the pen while the stick draws (backlog 41).

const TEXTURE = preload("res://Art/Generated/crosshair.png")
const BASE_SCALE = 3.0
const BEAT_SCALE = 3.7
const DOWNBEAT_SCALE = 4.2
const PULSE_TIME = 0.15   # seconds, also in slow motion
const JUDGEMENT_TEXT = {
	Conductor.Judgement.PERFECT: ["PERFECT", Color(1, 0.82, 0.25)],
	Conductor.Judgement.GOOD: ["GOOD", Color(0.6, 1, 0.7)],
	Conductor.Judgement.MISS: ["MISS", Color(1, 0.4, 0.4)],
}
const PROTECTED_MISS_TEXT = "miss (kept)"
const PROTECTED_MISS_COLOR = Color(0.7, 0.72, 0.8)

var sprite: Sprite2D
@onready var gestures: GestureInput = get_node_or_null("../GestureInput")


func _ready():
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1   # after the cat and the pen have moved
	sprite = Sprite2D.new()
	sprite.texture = TEXTURE
	sprite.scale = Vector2.ONE * BASE_SCALE
	add_child(sprite)
	set_captured(true)
	Game.judged.connect(_show_judgement)


func _process(_delta):
	sprite.position = aim_position()
	sprite.scale = Vector2.ONE * pulse_scale()
	sprite.self_modulate.a = _alpha()


# The stick parks the crosshair in places where a mouse only passes: it must not hide the beat bar, and over
# cards it points at nothing (the selected one stands out by itself).
const BEAT_BAR = Rect2(410, 650, 460, 70)

func _alpha() -> float:
	if not Game.pad_aim:
		return 1.0
	if CardPick.open_count > 0 or not get_tree().get_nodes_in_group(MenuFocus.GROUP).is_empty():
		return 0.0
	return 0.35 if BEAT_BAR.has_point(sprite.position) else 1.0


func aim_position() -> Vector2:
	var mouse: Vector2 = get_viewport().get_mouse_position()
	if Game.drawing:
		return gestures.pad_pen if gestures and gestures.pad_drawing else mouse
	if Game.aim_override == null:
		return mouse
	var cat: Node2D = Game.player_ref if is_instance_valid(Game.player_ref) else null
	return Game.aim_on_screen(cat.get_node("Gun").global_position if cat else Game.aim_override, get_parent().position)


# Biggest on the beat (more on the downbeat), back to BASE_SCALE after PULSE_TIME.
func pulse_scale() -> float:
	var left = maxf(1.0 - Conductor.beat_age() / PULSE_TIME, 0.0)
	var downbeat = int(floor(Conductor.beat_position())) % Conductor.BEATS_PER_BAR == 0
	return lerpf(BASE_SCALE, DOWNBEAT_SCALE if downbeat else BEAT_SCALE, left)


const MAX_POPUPS = 2
var popups: Array = []


func _show_judgement(judgement: int):
	var main = get_tree().current_scene
	if main and "transition_card" in main and main.transition_card and is_instance_valid(main.transition_card):
		return   # not on top of the planet map card
	popups = popups.filter(func(p): return is_instance_valid(p))
	while popups.size() >= MAX_POPUPS:
		popups.pop_front().queue_free()
	var label = Label.new()
	label.text = JUDGEMENT_TEXT[judgement][0]
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", JUDGEMENT_TEXT[judgement][1])
	if judgement == Conductor.Judgement.MISS and Game.combo > 0 and Game.combo_protected():
		# owner playtest 2026-11-30: a miss that can't break the combo (drawing / cast grace /
		# safe phase) is a soft grey "miss", not the red MISS that reads as "combo lost"
		label.text = PROTECTED_MISS_TEXT
		label.add_theme_color_override("font_color", PROTECTED_MISS_COLOR)
	# owner 2026-12-07: say WHICH way the click was off, so the player can correct. It uses the
	# error of the judged click itself (not a fresh clock reading), so the hint always agrees
	# with the judgement.
	if Game.beat_ring and judgement != Conductor.Judgement.PERFECT and label.text != PROTECTED_MISS_TEXT:
		label.text += "  " + timing_hint(Conductor.last_error)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	# PERFECT / GOOD / MISS appear in one fixed spot just above the beat bar (rhythm-game
	# convention) - never on the score, the boss bar or the speech bubbles. Newest on top.
	label.position = Vector2(640 - 50, 628 - 26 * popups.size())
	popups.append(label)
	add_child(label)
	# real time, like the beat it talks about: in slow motion it would hang there for 2 seconds
	var tween = create_tween().set_parallel().set_ignore_time_scale()
	tween.tween_property(label, "position:y", label.position.y - 10, 0.45)
	tween.tween_property(label, "modulate:a", 0.0, 0.45).set_delay(0.15)
	tween.chain().tween_callback(label.queue_free)


# "EARLY" when the click came before the nearest beat, "LATE" after it.
static func timing_hint(error: float) -> String:
	return "EARLY" if error < 0.0 else "LATE"


# While playing, hide the system cursor and keep it inside the window.
func set_captured(captured: bool):
	sprite.visible = captured
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN if captured else Input.MOUSE_MODE_VISIBLE


func _exit_tree():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
