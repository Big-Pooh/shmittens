extends CanvasLayer

class_name PauseMenu

# Esc pauses the game: Resume, a beat-offset slider (latency calibration, saved by the
# Conductor) and Quit to title. Runs while the tree is paused.
# It opens by itself when another window or browser tab comes to the front (backlog 40).

const TITLE_SCENE = "res://scenes/ui/title.tscn"

var panel: PanelContainer
var offset_label: Label
var offset_slider: HSlider
var settings: SettingsMenu
var resume: Button
var quit: Button
var restart: Button   # BOSS RUSH and DAILY RUN only
var away: Label       # says why the game paused by itself
# The click that brings the window back must not press what happens to be under it ("Quit to title"):
# the first press is ignored until this time (msec) and this frame (the first one back can be slow).
const CLICK_GUARD_MSEC = 250
const CLICK_GUARD_FRAMES = 3
const AWAY = 1_000_000_000
# A is also the shoot button, tapped on every beat: until this many beats after START no button is
# selected for it, so the next tap can't resume.
const PAD_GUARD_BEATS = 1.5
var _opened_msec: int = 0
var _click_guard_until: int = 0
var _click_guard_frame: int = 0


func _ready():
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	panel.hide()
	settings = SettingsMenu.new()
	add_child(settings)


func _build():
	panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(400, 0)
	add_child(panel)
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	var title = Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	away = Label.new()
	away.text = "Paused while you were away"
	away.add_theme_font_size_override("font_size", 18)
	away.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(away)
	resume = Button.new()
	resume.pressed.connect(toggle)
	box.add_child(resume)
	offset_label = Label.new()
	offset_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(offset_label)
	offset_slider = HSlider.new()
	offset_slider.min_value = -200
	offset_slider.max_value = 200
	offset_slider.step = 5
	offset_slider.value_changed.connect(set_beat_offset)
	# on the way from Resume to Settings the stick would change it: only the D-pad does
	offset_slider.gui_input.connect(func(e): if e is InputEventJoypadMotion and (e.is_action("ui_left") or e.is_action("ui_right")): offset_slider.accept_event())
	box.add_child(offset_slider)
	var hint = Label.new()
	hint.text = "If on-beat shots feel early, move right; if late, move left.\nOr let the game set it: Title screen > Settings > Tune the beat."
	hint.add_theme_font_size_override("font_size", 14)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	var settings_button = Button.new()
	settings_button.text = "Settings"
	settings_button.pressed.connect(func(): settings.open())
	box.add_child(settings_button)
	var feedback = Button.new()
	feedback.text = "Send feedback"
	feedback.pressed.connect(func(): Game.open_feedback())
	box.add_child(feedback)
	var bug = Button.new()
	bug.text = "Report a bug"
	bug.pressed.connect(func(): Game.open_bug_report())
	box.add_child(bug)
	restart = Button.new()
	restart.text = "Restart the rush"
	restart.pressed.connect(restart_run)
	box.add_child(restart)
	quit = Button.new()
	quit.text = "Quit to title"
	quit.pressed.connect(quit_to_title)
	box.add_child(quit)


# The mice, their bullets and the song used to go on without the player (backlog 40).
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_click_guard_until = Time.get_ticks_msec() + AWAY   # until the window is back
		if can_open_itself():
			toggle()
			away.show()
			_center()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_click_guard_until = Time.get_ticks_msec() + CLICK_GUARD_MSEC
		_click_guard_frame = Engine.get_process_frames() + CLICK_GUARD_FRAMES


# Not over a game over or an end card (nothing runs there), nor under the sound check (it covers this
# menu, and needs the music), nor for bots and the movie writer.
func can_open_itself() -> bool:
	if not is_node_ready() or get_tree().paused or Game.is_game_over or Conductor.sim_clock or OS.has_feature("movie"):
		return false
	return BeatCalibration.open_count == 0 and get_tree().current_scene != null and not _end_card_up()


func _end_card_up() -> bool:
	var scene: Node = get_tree().current_scene
	return scene != null and is_instance_valid(scene.get("run_summary"))


# Before the buttons see it, here and on the end cards.
func _input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]):
		return
	if Time.get_ticks_msec() < _click_guard_until or Engine.get_process_frames() < _click_guard_frame:
		_click_guard_until = 0   # one click only, in case no FOCUS_IN ever comes
		_click_guard_frame = 0
		if is_open() or _end_card_up():
			get_viewport().set_input_as_handled()


func _unhandled_input(event):
	if (event.is_action_pressed("pause") or (is_open() and event.is_action_pressed("ui_cancel"))) and not Game.is_game_over:
		toggle()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return panel.visible


func menu_focus(_asked: bool) -> Control:
	var early: bool = Time.get_ticks_msec() - _opened_msec < PAD_GUARD_BEATS * Conductor.seconds_per_beat * 1000.0
	return null if early and Game.using_pad else resume


func toggle():
	var paused = not get_tree().paused
	get_tree().paused = paused
	panel.visible = paused
	away.hide()
	if paused:
		Conductor.hold()
		_opened_msec = Time.get_ticks_msec()
		resume.text = "Resume (%s)" % Game.btn("Esc", "START")
		MenuFocus.opened(self)
	if not paused:
		settings.close()
		MenuFocus.closed(self)
	if paused:
		var same_again: bool = Game.run is BossRush or Game.run is DailyRun
		restart.visible = same_again and not Game.run.finished
		restart.text = "Restart today's run" if Game.run is DailyRun else "Restart the rush"
		quit.text = "Quit to title (ends this run)" if Game.run else "Quit to title"
		if Game.run is DailyRun:
			quit.text = "Quit to title (keeps your score)"
		offset_slider.set_value_no_signal(Conductor.offset_ms)
		_update_label()
		_center()
	var crosshair = get_tree().current_scene.get_node_or_null("Crosshair")
	if crosshair:
		crosshair.set_captured(not paused)


# In the middle of the screen: its height depends on what it shows.
func _center():
	panel.reset_size()
	panel.position = ((Game.SCREEN.size - panel.size) / 2.0).round()


func set_beat_offset(value: float):
	Conductor.set_offset_ms(value)
	_update_label()


func _update_label():
	offset_label.text = "Beat offset: %+d ms" % int(Conductor.offset_ms)


func restart_run():
	get_tree().paused = false
	get_tree().current_scene.retry()


func quit_to_title():
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)
