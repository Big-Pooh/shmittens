extends CanvasLayer

class_name SettingsMenu

# Settings panel used by the title screen and the pause menu. Changes apply immediately and are
# saved to user://settings.cfg (via Game). Works while the game is paused.

signal closed

var panel: PanelContainer
var music: HSlider
var sfx: HSlider
var fullscreen: CheckButton
var reduce: CheckButton
var relaxed: CheckButton
var meows: CheckButton
var contrast: CheckButton
var beat_ring: CheckButton
var calibrate: Button


func _ready():
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = PanelContainer.new()
	panel.position = Vector2(420, 24)   # tall enough for every option (sprint 5)
	panel.custom_minimum_size = Vector2(440, 0)
	add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var title = Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 34)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	music = _slider(box, "Music volume", Game.music_volume, func(v): Game.music_volume = v; _changed())
	sfx = _slider(box, "Sound effects volume", Game.sfx_volume, func(v): Game.sfx_volume = v; _changed())
	meows = _check(box, "Cat meows", Game.meows_enabled, func(on): Game.meows_enabled = on; _changed())
	contrast = _check(box, "High-contrast bullets (colour-blind friendly)", Game.high_contrast, func(on): Game.high_contrast = on; _changed())
	beat_ring = _check(box, "Beat ring around the cat + EARLY/LATE hints", Game.beat_ring, func(on): Game.beat_ring = on; _changed())
	# owner web playtest 2026-12-07 (beat vs shooting desync): measure this device's audio delay
	calibrate = Button.new()
	calibrate.text = "Tune the beat (tap along)..."
	calibrate.pressed.connect(func(): BeatCalibration.open(get_tree()))
	box.add_child(calibrate)
	var controls = Button.new()
	controls.text = "Controls (rebind keys)..."
	controls.pressed.connect(func(): get_tree().root.add_child(ControlsMenu.new()))
	box.add_child(controls)
	fullscreen = _check(box, "Fullscreen", Game.fullscreen, func(on): Game.fullscreen = on; _changed())
	reduce = _check(box, "Reduce effects (no screen shake, softer flashes)", Game.reduce_effects, func(on): Game.reduce_effects = on; _changed())
	relaxed = _check(box, "Relaxed mode (fewer, slower shots, +1 life, guardian bubble)", Game.relaxed_mode, func(on): _set_relaxed(on))
	relaxed.tooltip_text = "You can switch this any time; the extra life comes with your next try.\nA planet played with help ranks C at best, and the score of that run is saved as a best \"with help\"."
	var row = HBoxContainer.new()
	var label = Label.new()
	label.text = "Difficulty"
	row.add_child(label)
	difficulty = OptionButton.new()
	for d in DIFFICULTIES:
		difficulty.add_item("BULLET HELL" if d == "touhou" else d.to_upper())
	difficulty.item_selected.connect(_on_difficulty)
	row.add_child(difficulty)
	box.add_child(row)
	var back = Button.new()
	back.text = "Back"
	back.pressed.connect(close)
	box.add_child(back)
	panel.hide()


func _slider(box: VBoxContainer, text: String, value: float, on_change: Callable) -> HSlider:
	var label = Label.new()
	label.text = text
	box.add_child(label)
	var slider = HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = value
	slider.value_changed.connect(on_change)
	box.add_child(slider)
	return slider


func _check(box: VBoxContainer, text: String, value: bool, on_toggle: Callable) -> CheckButton:
	var check = CheckButton.new()
	check.text = text
	check.button_pressed = value
	check.toggled.connect(on_toggle)
	box.add_child(check)
	return check


func _set_relaxed(on: bool):
	Game.pick_difficulty("relaxed" if on else "normal")
	_sync_difficulty()
	_changed()


const DIFFICULTIES = ["relaxed", "normal", "hard", "touhou"]
var difficulty: OptionButton


func _on_difficulty(index: int):
	Game.pick_difficulty(DIFFICULTIES[index])
	_sync_difficulty()
	_changed()


func _sync_difficulty():
	var current = "relaxed" if Game.relaxed_mode else DIFFICULTIES[1 + Game.challenge]
	difficulty.select(DIFFICULTIES.find(current))
	difficulty.set_item_disabled(3, not Game.hard_cleared or Game.run != null)   # no BULLET HELL in a ZOOMIES RUN
	relaxed.set_pressed_no_signal(Game.relaxed_mode)


func _changed():
	Game.apply_settings()
	Game.save_settings()


func is_open() -> bool:
	return panel.visible


func menu_focus(_asked: bool) -> Control:
	return music


# Esc or B goes back one step. (Over the pause menu START still goes all the way back to the game.)
func _input(event: InputEvent) -> void:
	if is_open() and (event.is_action_pressed("ui_cancel") or (event.is_action_pressed("pause") and not get_tree().paused)):
		get_viewport().set_input_as_handled()
		close()


func open():
	music.set_value_no_signal(Game.music_volume)
	sfx.set_value_no_signal(Game.sfx_volume)
	fullscreen.set_pressed_no_signal(Game.fullscreen)
	meows.set_pressed_no_signal(Game.meows_enabled)
	reduce.set_pressed_no_signal(Game.reduce_effects)
	_sync_difficulty()
	# it listens to the music, which is paused under the pause menu
	calibrate.disabled = get_tree().paused or not Conductor.playing
	calibrate.text = "Tune the beat: from the title screen's Settings" if calibrate.disabled else "Tune the beat (tap along)..."
	calibrate.tooltip_text = "The music is paused here." if calibrate.disabled else ""
	panel.show()
	MenuFocus.opened(self)


func close():
	panel.hide()
	MenuFocus.closed(self)
	closed.emit()
