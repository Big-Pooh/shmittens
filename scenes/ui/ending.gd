extends Control

# Rescue ending: the cat and the Queen together, final score. Click, any key or gamepad button -> title.

const TITLE_SCENE = "res://scenes/ui/title.tscn"
const QUEEN = preload("res://Art/Generated/queen.png")
const GOLD = Color(1, 0.82, 0.25)
const MIN_SECONDS = 2.5   # players still tap the beat when this opens

var cat: Sprite2D
var queen: Sprite2D
var time = 0.0
var can_leave = false
var first: Button   # WISHLIST, in the demo


func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_filter = Control.MOUSE_FILTER_IGNORE   # a full-screen Control keeps clicks from _unhandled_input
	Engine.time_scale = 1.0
	Conductor.play("level1", 4)
	var stars = Node2D.new()
	stars.set_script(preload("res://scenes/levels/starfield.gd"))
	add_child(stars)
	if Game.is_demo():
		add_child(_label("THE PRINCESS IS FREE!", 72, GOLD, 120))
		add_child(_label("...but Sho escaped with the Star of Pisitania. The chase continues in the full game!", 24, Color(0.9, 0.9, 1), 220))
	else:
		add_child(_label("THE STAR SHINES AGAIN!", 72, GOLD, 120))
		add_child(_label("%s, Pip, Nori, Kiwi and the Princess brought the Star of Pisitania home." % Game.cat_data().called, 24, Color(0.9, 0.9, 1), 220))
		add_child(_label("Sho has been sentenced to 1000 hours of cardio.", 20, Color(1, 0.75, 0.85), 470))
	# the last planet's captured spell cards, small, under the heroes
	var won = Game.level_cards_won.slice(0, 6)
	for i in won.size():
		var v = SpellCardView.make(won[i][0], won[i][1])
		v.scale = Vector2(0.55, 0.55)
		v.position = Vector2(640 - won.size() * 36.0 + i * 72.0, 268)
		Game.let_mouse_through(v)
		add_child(v)
	var score_y = 470 if Game.is_demo() else 520   # the demo has more lines below
	add_child(_label("FINAL SCORE  %06d" % Game.score, 34, GOLD, score_y))
	if not Game.ranks.is_empty():
		add_child(_label("RANKS   " + "  ".join(Game.ranks.map(func(r): return r)), 26, Color(0.9, 0.9, 1), score_y + 50))
	if Game.is_demo():
		add_child(_label("Thanks for playing the DEMO! Sho will be back - wishlist Shmittens! to follow the full journey.", 20, Color(1, 0.85, 0.6), 600))
		var row = HBoxContainer.new()
		row.position = Vector2(470, 640)
		row.add_theme_constant_override("separation", 16)
		add_child(row)
		for b in [["WISHLIST", func(): OS.shell_open(Game.STEAM_URL)], ["FEEDBACK", func(): Game.open_feedback()]]:
			var btn = Button.new()
			btn.text = b[0]
			btn.custom_minimum_size = Vector2(160, 40)
			btn.pressed.connect(b[1])
			row.add_child(btn)
			if first == null:
				first = btn
		add_child(_label(Game.btn("click anywhere else or press any key to return to the title", "D-pad: choose a button   ·   B: back to the title"), 16, Color(0.7, 0.7, 0.8), 688))
	else:
		add_child(_label("Thanks for playing!  -  %s to return to the title" % Game.btn("click", "press A"), 18, Color(0.7, 0.7, 0.8), 640))
	cat = Sprite2D.new()
	cat.texture = Game.cat_sheet()
	cat.hframes = 10
	cat.vframes = 5
	cat.scale = Vector2(3, 3)
	cat.position = Vector2(560, 390)
	add_child(cat)
	queen = Sprite2D.new()
	queen.texture = QUEEN
	queen.scale = Vector2(6, 6)
	queen.flip_h = true
	queen.position = Vector2(730, 390)
	add_child(queen)
	await get_tree().create_timer(MIN_SECONDS).timeout
	can_leave = true


func _label(text: String, size: int, color: Color, y: float) -> Label:
	var label = Label.new()
	label.text = text
	label.position = Vector2(0, y)
	label.size = Vector2(1280, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	return label


func _process(delta):
	time += delta
	cat.frame = int(time * 12.0) % 10
	cat.position.y = 390 + sin(time * 2.0) * 8.0
	queen.position.y = 390 + sin(time * 2.0 + 1.0) * 8.0


# Only once the player reaches for a button: A is still being tapped on the beat when this opens.
func menu_focus(asked: bool) -> Control:
	return first if asked and can_leave else null


func _unhandled_input(event):
	if first and MenuFocus.is_direction(event):
		return   # looking for a button, not leaving
	if get_viewport().gui_get_focus_owner() and event.is_action("ui_accept"):
		return   # pressing it (the button acts when it is let go)
	if first and event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		return   # a tap for the beat: B leaves, so the demo's last screen isn't skipped by accident
	var click = event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]   # not the wheel
	if can_leave and (click or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo():
		get_tree().change_scene_to_file(TITLE_SCENE)
