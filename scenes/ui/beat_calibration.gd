extends CanvasLayer

class_name BeatCalibration

# Tap-to-calibrate (owner web playtest 2026-12-07: "a desync between the beat and shooting").
# Every set of speakers, headphones and browser hears the music a little late; this measures by
# how much. The player listens to the music already playing and taps SPACE (or A, or a click) on
# TAPS kicks; the median of their beat errors becomes the Beat offset (the same setting as the
# pause-menu slider, -200..+200 ms). Nothing flashes on the beat on purpose: tapping to a picture
# would calibrate the picture, not the sound.
# Offered once at the end of the tutorial (Tutorial.finish) and from Settings at any time. It needs
# the music running, so from the pause menu (music paused) it points to the title screen instead.

signal closed

const TAPS = 8
const UNEVEN = 0.09        # s: a tap further than this from the median is "off"
const MAX_UNEVEN = 2       # more off taps than this: ask to try again instead of guessing
const MIN_GAP_BEATS = 0.5  # a second tap within half a beat is a double tap: ignored
const STEP_MS = 5.0        # the pause-menu slider's step
const OFFERED_KEY = "calibration_offered"
const ANSWER_GUARD_MSEC = 600   # a stray extra tap right after the 8th doesn't answer the result

static var open_count = 0   # > 0 while an overlay is up (the gun's held fire waits)

var errors: Array = []
var result = {}
var _last_tap_beat = -100.0
var _finished_msec = 0
var _info: Label
var _count: Label
var _use: Button
var _again: Button


# The new offset from the taps' beat errors (seconds, measured with current_ms applied).
# {ok, offset_ms, median_ms}: ok = false when the taps were too uneven to trust.
static func offset_from_taps(tap_errors: Array, current_ms: float) -> Dictionary:
	var sorted = tap_errors.duplicate()
	sorted.sort()
	var n = sorted.size()
	if n == 0:
		return {"ok": false, "offset_ms": current_ms, "median_ms": 0.0}
	var median = sorted[n / 2] if n % 2 == 1 else (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
	var off = 0
	for e in tap_errors:
		if absf(e - median) > UNEVEN:
			off += 1
	var target = clampf(current_ms + median * 1000.0, -200.0, 200.0)
	return {"ok": off <= MAX_UNEVEN, "offset_ms": snappedf(target, STEP_MS), "median_ms": median * 1000.0}


# Once per player: asked at the end of the tutorial.
static func should_offer() -> bool:
	if not Game.offer_calibration:
		return false
	var config = ConfigFile.new()
	config.load(Conductor.SETTINGS_PATH)
	return not config.get_value("audio", OFFERED_KEY, false)


static func mark_offered():
	var config = ConfigFile.new()
	config.load(Conductor.SETTINGS_PATH)
	config.set_value("audio", OFFERED_KEY, true)
	config.save(Conductor.SETTINGS_PATH)


static func open(tree: SceneTree) -> BeatCalibration:
	var calibration = BeatCalibration.new()
	tree.root.add_child(calibration)
	return calibration


func _ready():
	layer = 120
	open_count += 1
	add_to_group("overlay_menus")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.size = Vector2(1280, 720)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel = PanelContainer.new()
	panel.position = Vector2(370, 200)
	panel.custom_minimum_size = Vector2(540, 0)
	add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title = Label.new()
	title.text = "TUNE THE BEAT"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_info)
	_count = Label.new()
	_count.add_theme_font_size_override("font_size", 28)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_count)
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_use = _button(row, "Use it (%s)" % Game.btn("SPACE", "A"), apply)
	_again = _button(row, "Try again", restart)
	_button(row, "Skip (Esc)", close)
	restart()


func _button(row: HBoxContainer, text: String, action: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE   # SPACE taps, it never presses a button
	button.pressed.connect(action)
	row.add_child(button)
	return button


func restart():
	errors.clear()
	result = {}
	_last_tap_beat = -100.0
	_use.hide()
	_again.hide()
	if not Conductor.playing or get_tree().paused:
		_info.text = "The music has to be playing: tune the beat from Settings on the title screen."
		_count.text = ""
		return
	_info.text = "Every speaker and headphone plays the music a little late.\nListen to the drums and tap %s on every kick, %d times.\n(Don't watch the screen: just listen.)" % [Game.btn("SPACE", "A"), TAPS]
	_count.text = "0 / %d" % TAPS


func _input(event):
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
	elif event is InputEventKey and event.physical_keycode == KEY_ENTER and event.pressed and not result.is_empty():
		if result.ok:
			apply()
		else:
			restart()
	elif event.is_action_pressed("shoot") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _over_button()):
		if result.is_empty():
			tap()
		elif Time.get_ticks_msec() - _finished_msec > ANSWER_GUARD_MSEC:
			# pads have no mouse: the tap button answers (use it, or try again)
			if result.ok:
				apply()
			else:
				restart()
	elif not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()   # a modal overlay: keys don't reach the game underneath


func _over_button() -> bool:
	for button in [_use, _again]:
		if button.visible and button.get_global_rect().has_point(button.get_global_mouse_position()):
			return true
	return false


# One tap: its beat error (offset applied, the same clock that judges shots).
func tap(error: float = NAN) -> void:
	if not result.is_empty() or (is_nan(error) and (not Conductor.playing or get_tree().paused)):
		return
	if is_nan(error):
		var at = Conductor.beat_position()
		if at - _last_tap_beat < MIN_GAP_BEATS:
			return
		_last_tap_beat = at
		error = Conductor.beat_error()
	errors.append(error)
	_count.text = "%d / %d" % [errors.size(), TAPS]
	if errors.size() >= TAPS:
		_finish()


func _finish():
	result = offset_from_taps(errors, Conductor.offset_ms)
	_finished_msec = Time.get_ticks_msec()
	_again.show()
	if not result.ok:
		_info.text = "Your taps were a bit uneven, so nothing changed.\nTry again (%s): just tap along with the kick drum." % Game.btn("SPACE", "A")
		return
	var median = int(round(result.median_ms))
	var feel = "right on the beat" if absi(median) < 10 else ("%d ms late" % median if median > 0 else "%d ms early" % -median)
	_info.text = "You tap %s on this device.\nBeat offset: %+d ms -> %+d ms" % [feel, int(Conductor.offset_ms), int(result.offset_ms)]
	_use.show()


func apply():
	if result.get("ok", false):
		Conductor.set_offset_ms(result.offset_ms)
	close()


func close():
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


func _exit_tree():
	open_count -= 1
