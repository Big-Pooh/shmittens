extends CanvasLayer

class_name RunSummary

# The end card of a ZOOMIES RUN, finished or not: the trip, the score, the treats.
# R (or a click on the button) starts a new run, Esc goes to the title.

signal again
signal leave

const GUARD = 1.0       # the player may still be pressing things
const PAD_GUARD = 2.5   # A is also the shoot button, tapped on every beat

var new_best: bool = false
var time: float = 0.0
var done: bool = false
var tip: Label
var again_button: Button


static func create(is_best: bool) -> RunSummary:
	var card = RunSummary.new()
	card.new_best = is_best
	return card


func _ready():
	layer = 20
	var bg = ColorRect.new()
	bg.color = Color(0.06, 0.04, 0.14, 0.93)
	bg.size = Game.SCREEN.size
	add_child(bg)
	_fill()
	_add_buttons()
	tip = TreatPick.line(_tip(), 17, Color(0.75, 0.75, 0.9), 630)
	add_child(tip)


# What the card says about the run, above the buttons.
func _fill():
	var run: ZoomiesRun = Game.run
	var stop: int = maxi(run.stop, 0)
	var won: bool = run.finished
	add_child(TreatPick.line("YOU RAN THE WHOLE TRIP!" if won else "OUT OF LIVES!", 48, UiTheme.GOLD, 60))
	var where: String = "%d lives left:  +%d" % [Game.lives, Game.lives * ZoomiesRun.LIFE_BONUS] if won else "You got to %s of planet %d of %d" % ["the boss" if Game.wave < 0 else "wave %d" % maxi(Game.wave, 1), stop + 1, run.stops]
	add_child(TreatPick.line(where, 22, Color(0.9, 0.9, 1), 130))
	add_child(RunRoute.create(run, Vector2(640, 220)))
	add_child(TreatPick.line("SCORE  %06d" % Game.score, 40, UiTheme.GOLD, 320))
	add_child(TreatPick.line(_best_text(), 22, UiTheme.PINK_LIGHT, 376))
	add_child(TreatPick.line("YOUR TREATS", 18, Color(0.75, 0.75, 0.9), 430))
	TreatPick.add_owned(self, 458)


func _best_text() -> String:
	if new_best:
		return "NEW BEST WITH HELP!" if Game.run_had_help() else "NEW BEST!"
	return "best " + Game.best_score_text(Game.run.score_key())


func _add_buttons():
	var row = HBoxContainer.new()
	row.position = Vector2(0, 556)
	row.size = Vector2(1280, 52)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	add_child(row)
	for b in [["NewRun", _again_label(), again], ["Leave", "TITLE (%s)" % Game.btn("Esc", "START"), leave]]:
		var button = Button.new()
		button.name = b[0]
		button.text = b[1]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(240, 48)
		button.pressed.connect(_go.bind(b[2]))
		row.add_child(button)
		if b[0] == "NewRun":
			again_button = button


func _again_label() -> String:
	return "%s (%s)" % [_again_text(), Game.btn("R", "A")]


func _again_text() -> String:
	return "NEW RUN"


func _tip() -> String:
	var text: String = _hint()
	if not Game.run.finished and Game.challenge == Game.Challenge.NORMAL and not Game.relaxed_mode:
		text += "      Too tough?  Try RELAXED in SETTINGS on the title screen"
	return text


func _hint() -> String:
	return "Every run draws new waves and treats"


func _process(delta: float):
	time += delta


func _go(where: Signal):
	if done or time < GUARD:
		return
	done = true
	where.emit()


func _input(event: InputEvent):
	var pad_a: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A
	if event.is_action_pressed("restart") or (pad_a and time >= PAD_GUARD):
		get_viewport().set_input_as_handled()
		_go(again)
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_go(leave)
	elif event.is_action_pressed("shoot"):
		get_viewport().set_input_as_handled()
