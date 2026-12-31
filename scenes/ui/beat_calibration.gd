extends CanvasLayer

class_name BeatCalibration

# Tap-to-calibrate (owner web playtest 2026-12-07: "a desync between the beat and shooting").
# Every set of speakers, headphones and browser plays the music a little late; this measures by
# how much. The player listens to the music already playing and taps SPACE (or A, or a click) on
# the drum: WARMUP taps to lock in, then TAPS counted ones. The median of the counted taps' beat
# errors becomes the Beat offset (the pause-menu slider's setting, -200..+200 ms).
# The screen is dimmed almost black and nothing flashes on the beat, on purpose: tapping to a
# picture would calibrate the picture, not the sound.
# Offered once at the end of the tutorial (Tutorial._finish_later) and from Settings at any time.
# It needs the music running, so under the pause menu (music paused) Settings points to the title.

signal closed

const WARMUP = 2           # first taps are usually late: not counted
const TAPS = 8
const UNEVEN = 0.09        # s: a tap further than this from the median is "off"
const MAX_UNEVEN = 2       # more off taps than this: ask to try again instead of guessing
const MAX_MEDIAN_BEATS = 0.4   # a median further than 0.4 beat = tapping between the beats
								# (78 BPM: 310 ms, so Bluetooth's 150-200 ms still calibrates)
const MIN_GAP_BEATS = 0.5  # a second tap within half a beat is a double tap: ignored
const STEP_MS = 5.0        # the pause-menu slider's step
const OFFERED_KEY = "calibration_offered"
const ANSWER_GUARD_MSEC = 1500   # extra taps right after the last one don't answer the result

static var open_count = 0   # > 0 while an overlay is up (the gun's held fire waits)

var errors: Array = []     # counted taps only
var warmups = 0
var result = {}
var first_time = false     # offered by the tutorial (different title)
var _last_tap_beat = -100.0
var _finished_msec = 0
var _closed = false
var _title: Label
var _info: Label
var _count: Label
var _detail: Label
var _buttons: Array[Button] = []
var _use: Button
var _again: Button


# The new offset from the counted taps' beat errors (seconds, measured with current_ms applied).
# {ok, reason ("", "uneven", "between"), offset_ms, median_ms}.
static func offset_from_taps(tap_errors: Array, current_ms: float, seconds_per_beat := 0.77) -> Dictionary:
	var sorted = tap_errors.duplicate()
	sorted.sort()
	var n = sorted.size()
	if n == 0:
		return {"ok": false, "reason": "uneven", "offset_ms": current_ms, "median_ms": 0.0}
	var median = sorted[n / 2] if n % 2 == 1 else (sorted[n / 2 - 1] + sorted[n / 2]) / 2.0
	var off = 0
	for e in tap_errors:
		if absf(e - median) > UNEVEN:
			off += 1
	var reason = ""
	if absf(median) > MAX_MEDIAN_BEATS * seconds_per_beat:
		reason = "between"   # e.g. tapping the hi-hat: half a beat off is not a latency
	elif off > MAX_UNEVEN:
		reason = "uneven"
	var target = clampf(current_ms + median * 1000.0, -200.0, 200.0)
	return {"ok": reason == "", "reason": reason, "offset_ms": snappedf(target, STEP_MS), "median_ms": median * 1000.0}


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


static func open(tree: SceneTree, offered := false) -> BeatCalibration:
	var calibration = BeatCalibration.new()
	calibration.first_time = offered
	tree.root.add_child(calibration)
	return calibration


func _enter_tree():
	open_count += 1


func _exit_tree():
	open_count -= 1
	if not _closed:   # freed some other way: whoever waits for it still goes on
		_closed = true
		closed.emit()


func _ready():
	layer = 120
	add_to_group("overlay_menus")
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim = ColorRect.new()
	dim.color = Color(0, 0, 0, 0.92)   # hides the beat ring and pulses: listen, don't watch
	dim.size = Vector2(1280, 720)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var panel = PanelContainer.new()
	panel.position = Vector2(350, 190)
	panel.custom_minimum_size = Vector2(580, 0)
	add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	_title = _label(box, "QUICK SOUND CHECK (optional)" if first_time else "TUNE THE BEAT", 32)
	_info = _label(box, "", 18)
	_count = _label(box, "", 28)
	_detail = _label(box, "", 14)
	_detail.modulate = Color(1, 1, 1, 0.7)
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_use = _button(row, "Keep it (%s)" % Game.btn("SPACE", "A"), apply)
	_again = _button(row, "Try again", restart)
	_button(row, "Skip (%s)" % Game.btn("Esc", "B"), close)
	restart()


func _label(box: VBoxContainer, text: String, size: int) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(label)
	return label


func _button(row: HBoxContainer, text: String, action: Callable) -> Button:
	var button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE   # SPACE taps, it never presses a button
	button.pressed.connect(action)
	row.add_child(button)
	_buttons.append(button)
	return button


func restart():
	errors.clear()
	warmups = 0
	result = {}
	_last_tap_beat = -100.0
	_use.hide()
	_again.hide()
	_detail.text = ""
	if not Conductor.playing or get_tree().paused:
		_info.text = "The music has to be playing: use Settings on the title screen."
		_count.text = ""
		return
	_info.text = "A quick check so your shots match the music on your speakers.\nListen, and tap %s (or click) on each big BOOM of the drum.\nNo need to watch the screen. Not now? %s skips; it's in Settings any time." % [Game.btn("SPACE", "A"), Game.btn("Esc", "B")]
	_count.text = "Get ready..."


func _input(event):
	if event is InputEventMouseMotion:
		return
	if event is InputEventMouseButton and _over_button():
		return   # the button under the mouse handles the click
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		close()
	elif event.is_action_pressed("shoot") or event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		if result.is_empty():
			tap()
		elif Time.get_ticks_msec() - _finished_msec > ANSWER_GUARD_MSEC:
			# pads have no mouse: the tap button answers (keep it, or try again)
			if result.ok:
				apply()
			else:
				restart()
	get_viewport().set_input_as_handled()   # a modal overlay: nothing reaches the game underneath


func _over_button() -> bool:
	for button in _buttons:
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
	if warmups < WARMUP:
		warmups += 1
		_count.text = "Warming up... %d" % warmups
		return
	errors.append(error)
	_count.text = "%d / %d" % [errors.size(), TAPS]
	if errors.size() >= TAPS:
		_finish()


func _finish():
	result = offset_from_taps(errors, Conductor.offset_ms, Conductor.seconds_per_beat)
	_finished_msec = Time.get_ticks_msec()
	_again.show()
	match result.reason:
		"between":
			_count.text = "Hmm"
			_info.text = "Those taps landed between the beats, so nothing changed.\nTry again (%s), tapping on each big BOOM of the drum." % Game.btn("SPACE", "A")
			return
		"uneven":
			_count.text = "Hmm"
			_info.text = "Those taps were a bit scattered, so nothing changed.\nTry again (%s), tapping on each big BOOM of the drum." % Game.btn("SPACE", "A")
			return
	_count.text = "Done!"
	var late = int(round(result.median_ms))
	if absi(late) < 10:
		_info.text = "Your timing already matches the music. Nothing to change."
	elif late > 0:
		_info.text = "Your speakers play the music about %d ms late.\nShots will now be judged to match what you hear." % late
	else:
		_info.text = "You tap about %d ms ahead of the music.\nShots will now be judged to match." % -late
	_detail.text = "Beat offset %+d ms -> %+d ms (pause menu slider)" % [int(Conductor.offset_ms), int(result.offset_ms)]
	_use.show()


func apply():
	if result.get("ok", false):
		Conductor.set_offset_ms(result.offset_ms)
	close()


func close():
	if _closed:
		return
	_closed = true
	closed.emit()
	queue_free()
