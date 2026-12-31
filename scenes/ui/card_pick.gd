extends CanvasLayer

class_name CardPick

# A full-screen choice between cards (TreatPick, DifficultyPick): 1/2/3 or a click picks at once; A/D
# (or the gamepad) chooses one and SPACE (or A) takes it. Nothing can be taken in the first GUARD
# seconds. After that SPACE still does nothing until one is chosen with A/D: the player may be tapping
# the beat with the mouse anywhere when this opens, so a mouse over a card must not count as a choice.

signal picked(id: String)
signal cancelled

const GUARD = 1.5
const CARD = Vector2(300, 250)
const GAP = 30.0

static var open_count: int = 0   # > 0 while one is up (the gun's held fire waits)

var offers: Array[String] = []   # ids, one per card
var cards: Array[Button] = []
var icons: Array[TextureRect] = []
var chosen: int = -1
var time: float = 0.0
var done: bool = false
var can_cancel: bool = false   # on the title, Esc goes back to the menu


func _enter_tree():
	open_count += 1


func _exit_tree():
	open_count -= 1


# Darkens what is behind, slowly, and keeps the mouse from drawing spells there.
func add_background():
	var bg = ColorRect.new()
	bg.color = Color(0.06, 0.04, 0.14, 0.4)
	bg.size = Game.SCREEN.size
	add_child(bg)
	create_tween().tween_property(bg, "color:a", 0.93, GUARD)


# The next card of the row (call it once per offer, in order).
func add_card(texture: Texture2D, title: String, text: String, width: float = CARD.x) -> Button:
	var i: int = cards.size()
	var total: float = offers.size() * width + (offers.size() - 1) * GAP
	var card = Button.new()
	card.name = "Card%d" % (i + 1)
	card.focus_mode = Control.FOCUS_NONE   # a tap of SPACE meant for the beat must not press it
	card.position = Vector2(640 - total / 2.0 + i * (width + GAP), 296)
	card.size = Vector2(width, CARD.y)
	card.pivot_offset = card.size / 2.0
	card.pressed.connect(take.bind(i))
	add_child(card)
	cards.append(card)
	var icon = TextureRect.new()
	icon.texture = texture
	icon.position = Vector2(width / 2.0 - 48, 14)
	icon.size = Vector2(96, 96)
	icon.pivot_offset = Vector2(48, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icons.append(icon)
	add_to_card(card, icon)
	add_to_card(card, line("%d  %s" % [i + 1, title], 22, UiTheme.CREAM, 122, width))
	var label = line(text, 17, UiTheme.INK, 158, width - 36)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position.x = 18
	label.custom_minimum_size = Vector2(width - 36, 72)
	label.set_deferred("size", label.custom_minimum_size)   # (until it wraps it is one long line)
	label.add_theme_constant_override("outline_size", 0)
	add_to_card(card, label)
	return card


# Clicks go through the parts of a card to the card itself.
func add_to_card(card: Button, part: Control):
	part.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(part)


func add_key_help(y: float):
	var keys: String = "/".join(range(1, offers.size() + 1).map(func(n): return str(n)))
	add_child(line("press %s or click   ·   or choose with A / D and take it with SPACE" % keys if not Game.using_pad else "choose with the stick or the D-pad and take it with A", 18, Color(0.75, 0.75, 0.9), y))


# A centred line of text.
static func line(text: String, size: int, color: Color, y: float, width: float = 1280.0) -> Label:
	var label = Label.new()
	label.text = text
	label.position = Vector2(0, y)
	label.size = Vector2(width, 0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", UiTheme.INK)
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func choose(i: int):
	if done or i == chosen:
		return
	chosen = i
	for k in cards.size():
		cards[k].scale = Vector2.ONE * (1.06 if k == i else 1.0)
		cards[k].z_index = int(k == i)
		if k == i:
			cards[k].add_theme_stylebox_override("normal", UiTheme.box(UiTheme.LILAC, UiTheme.GOLD, 5))
		else:
			cards[k].remove_theme_stylebox_override("normal")


func take(i: int):
	if done or time < GUARD or i < 0 or i >= offers.size():
		return
	done = true
	Sfx.play("power_up")
	picked.emit(offers[i])
	queue_free()


func _process(delta: float):
	time += delta
	var beat: int = int(floor(Conductor.beat_position())) % Conductor.BEATS_PER_BAR
	for i in icons.size():   # the pictures hop on the beat: 1, 2, 3, then all together
		var hop: float = 0.14 * (1.0 - Conductor.beat_phase()) if beat == i or beat == 3 else 0.0
		icons[i].scale = Vector2(1.0, 1.0 + hop)
	for card in cards:   # see-through while nothing can be taken yet
		card.modulate.a = 0.5 if time < GUARD else 1.0
	if time < GUARD:
		return
	var step: int = int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		choose(posmod(chosen + step, offers.size()) if chosen >= 0 else (0 if step > 0 else offers.size() - 1))


# For cards over a menu: Esc (START, B) cancels (if it may), ENTER takes the chosen card, and Tab goes nowhere, as
# these would reach the menu behind the cards. True when the event was one of them.
func menu_key(event: InputEvent) -> bool:
	if can_cancel and not done and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		done = true
		cancelled.emit()
		queue_free()
		return true
	for action in ["ui_focus_next", "ui_focus_prev", "ui_accept"]:
		if event.is_action_pressed(action) and not event.is_action_pressed("shoot"):
			get_viewport().set_input_as_handled()
			if action == "ui_accept":
				take(chosen)
			return true
	return false


# Before the game sees them: 1/2/3 would also switch weapons, SPACE would shoot, and X, F or the
# gamepad's drawing trigger would waste a bomb, an overdrive or a spell on nothing.
func _input(event: InputEvent):
	for i in 3:
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			get_viewport().set_input_as_handled()
			take(i)
			return
	if offers.size() > 3 and event is InputEventKey and event.pressed and event.physical_keycode == KEY_4:   # (no action has it)
		get_viewport().set_input_as_handled()
		take(3)
	elif event.is_action_pressed("shoot"):
		get_viewport().set_input_as_handled()
		take(chosen)
	elif event.is_action_pressed("bomb") or event.is_action_pressed("overdrive") or (event is InputEventJoypadMotion and event.is_action_pressed("draw")):
		get_viewport().set_input_as_handled()
