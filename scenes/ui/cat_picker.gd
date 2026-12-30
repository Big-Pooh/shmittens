extends Control

class_name CatPicker

signal picked   # Game.cat has changed

# The title screen's choice of cat (backlog 14, scripts/cats.gd): an arrow on either side of the flying cat,
# and who she is on her left. The one on show is the one you play, except a locked one: a dark shape with
# what unlocks her, which changes nothing.

const LOCKED = Color(0.09, 0.05, 0.16)

var cat: Sprite2D        # the title's cat, wearing her hat
var shown: String        # an id of Cats.ALL
var start: Button        # the title's NEW GAME button
var who: Label
var what: Label


static func create(title_cat: Sprite2D, start_button: Button = null) -> CatPicker:
	var picker = CatPicker.new()
	picker.name = "CatPicker"
	picker.cat = title_cat
	picker.start = start_button
	return picker


func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in [["PreviousCat", "<", 500, -1], ["NextCat", ">", 736, 1]]:
		var arrow = Button.new()
		arrow.name = side[0]
		arrow.text = side[1]
		arrow.position = Vector2(side[2], 318)
		arrow.size = Vector2(44, 44)
		arrow.pressed.connect(step.bind(side[3]))
		arrow.gui_input.connect(_on_arrow_input)
		add_child(arrow)
	var left: Button = get_node("PreviousCat")
	var right: Button = get_node("NextCat")
	left.focus_neighbor_right = left.get_path_to(right)
	right.focus_neighbor_left = right.get_path_to(left)
	who = _line(26, UiTheme.GOLD, 268)
	what = _line(16, UiTheme.CREAM, 304)
	what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	show_cat(Game.cat)


func _line(font_size: int, color: Color, y: float) -> Label:
	var label = Label.new()
	label.position = Vector2(200, y)
	label.size = Vector2(285, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label


# After a mouse click SPACE belongs to START again, or it would press the arrow once more.
func _on_arrow_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed and start:
		start.grab_focus.call_deferred()


func step(by: int) -> void:
	show_cat(Cats.next(shown, by))
	if Game.cat_unlocked(shown):
		Game.set_cat(shown)
		Game.first_time("cat_" + shown)
		Sfx.meow("pet")
		picked.emit()


func show_cat(id: String) -> void:
	shown = id
	var data: Dictionary = Cats.ALL[id]
	var open: bool = Game.cat_unlocked(id)
	cat.texture = Cats.sheet(id)
	cat.modulate = Color.WHITE if open else LOCKED
	who.text = data.name if open else "???"
	what.text = data.text if open else "Beat planet %d to meet her" % data.unlock
	var new: Array = Cats.ALL.keys().filter(func(c): return c != Cats.DEFAULT and Game.cat_unlocked(c) and not Game.tips_seen.has("cat_" + c))
	if id == Cats.DEFAULT and not new.is_empty():
		what.text = "★ NEW CAT!  Press > to meet her"
