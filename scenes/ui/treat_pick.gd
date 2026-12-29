extends CanvasLayer

class_name TreatPick

# ZOOMIES RUN: pick 1 of 3 treats before each planet (main.gd opens it, the level runner waits).
# 1/2/3 or a click picks at once; A/D (or the gamepad) chooses one and SPACE (or A) takes it.
# Nothing can be taken in the first GUARD seconds. After that SPACE still does nothing until one is
# chosen with A/D: the player is tapping the beat with the mouse aimed at the boss when this opens, so
# a mouse over a card must not count as a choice.

signal picked(treat: String)

const GUARD = 1.5
const CARD = Vector2(300, 250)
const GAP = 30.0

var offers: Array[String] = []
var cards: Array[Button] = []
var icons: Array[TextureRect] = []
var chosen: int = -1
var time: float = 0.0
var done: bool = false
var status: Label   # lives and score


static func create(treats: Array[String]) -> TreatPick:
	var pick = TreatPick.new()
	pick.offers = treats
	return pick


func _ready():
	layer = 20
	var bg = ColorRect.new()
	bg.color = Color(0.06, 0.04, 0.14, 0.4)   # the boss still pops behind it
	bg.size = Game.SCREEN.size   # (it also keeps the mouse from drawing spells underneath)
	add_child(bg)
	create_tween().tween_property(bg, "color:a", 0.93, GUARD)
	var first: bool = Game.run.stop < 0
	add_child(line("ZOOMIES RUN!" if first else "PLANET %d OF %d CLEAR!" % [Game.run.stop + 1, ZoomiesRun.STOPS], 44, UiTheme.GOLD, 26))
	var rules: String = "%d planets, %d waves and a boss on each.  Lose all %d lives and the run is over!" % [ZoomiesRun.STOPS, ZoomiesRun.WAVES_PER_STOP, Game.lives]
	status = line(rules if first else _status(), 20, Color(0.9, 0.9, 1), 84)
	add_child(status)
	var route = RunRoute.create(Game.run, Vector2(640, 160))
	route.cleared = Game.run.stop + 1
	add_child(route)
	add_child(line("PICK A TREAT FOR THIS RUN", 26, UiTheme.PINK_LIGHT, 244))
	for i in offers.size():
		_add_card(i)
	var keys: String = "/".join(range(1, offers.size() + 1).map(func(n): return str(n)))
	add_child(line("press %s or click   ·   or choose with A / D and take it with SPACE" % keys if not Game.using_pad else "choose with the stick or the D-pad and take it with A", 18, Color(0.75, 0.75, 0.9), 566))
	add_owned(self, 606)


func _add_card(i: int):
	var info: Dictionary = ZoomiesRun.TREATS[offers[i]]
	var total: float = offers.size() * CARD.x + (offers.size() - 1) * GAP
	var card = Button.new()
	card.name = "Treat%d" % (i + 1)
	card.focus_mode = Control.FOCUS_NONE   # a tap of SPACE meant for the beat must not press it
	card.position = Vector2(640 - total / 2.0 + i * (CARD.x + GAP), 296)
	card.size = CARD
	card.pivot_offset = CARD / 2.0
	card.pressed.connect(take.bind(i))
	add_child(card)
	cards.append(card)
	var icon = TextureRect.new()
	icon.texture = ZoomiesRun.icon(offers[i])
	icon.position = Vector2(CARD.x / 2.0 - 48, 14)
	icon.size = Vector2(96, 96)
	icon.pivot_offset = Vector2(48, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icons.append(icon)
	var title = line("%d  %s" % [i + 1, info.name], 22, UiTheme.CREAM, 122, CARD.x)
	var text = line(ZoomiesRun.describe(offers[i]), 17, UiTheme.INK, 158, CARD.x - 36)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.position.x = 18
	text.custom_minimum_size = Vector2(CARD.x - 36, 72)
	text.set_deferred("size", text.custom_minimum_size)   # (until it wraps it is one long line)
	text.add_theme_constant_override("outline_size", 0)
	var parts: Array = [icon, title, text]
	if info.has("spell"):   # the shape to draw, and the charge that comes with it
		var shape = line(Game.SPELL_ICONS[info.spell], 40, GestureInput.SKILL_COLORS[info.spell], 32, 100.0)
		shape.add_theme_constant_override("outline_size", 10)
		var charge = line("+1 spell\ncharge", 15, UiTheme.CREAM, 40, 100.0)
		charge.position.x = CARD.x - 100.0
		parts += [shape, charge]
	for part in parts:
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(part)


func _status() -> String:
	return "%d lives left      score %06d" % [Game.lives, Game.score]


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


# The treats of this run so far, as a row of icons with their names (also on the end card).
static func add_owned(to: Node, y: float) -> void:
	var row = HBoxContainer.new()
	row.name = "Owned"
	row.position = Vector2(0, y)
	row.size = Vector2(1280, 40)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	for treat in Game.run.treats:
		var icon = TextureRect.new()
		icon.texture = ZoomiesRun.icon(treat)
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(icon)
		var label = Label.new()
		label.text = ZoomiesRun.TREATS[treat].name + "   "
		label.add_theme_font_size_override("font_size", 16)
		row.add_child(label)
	to.add_child(row)


func choose(i: int):
	if done or i == chosen:
		return
	chosen = i
	for k in cards.size():
		cards[k].scale = Vector2.ONE * (1.06 if k == i else 1.0)
		cards[k].z_index = int(k == i)


func take(i: int):
	if done or time < GUARD or i < 0 or i >= offers.size():
		return
	done = true
	Sfx.play("power_up")
	picked.emit(offers[i])
	queue_free()


func _process(delta: float):
	time += delta
	if Game.run.stop >= 0 and not done:
		status.text = _status()   # the last card's bonus comes just after the boss goes down
	var beat: int = int(floor(Conductor.beat_position())) % Conductor.BEATS_PER_BAR
	for i in icons.size():   # the treats hop on the beat: 1, 2, 3, then all together
		var hop: float = 0.14 * (1.0 - Conductor.beat_phase()) if beat == i or beat == 3 else 0.0
		icons[i].scale = Vector2(1.0, 1.0 + hop)
	if time < GUARD:
		return
	var step: int = int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		choose(posmod(chosen + step, offers.size()) if chosen >= 0 else (0 if step > 0 else offers.size() - 1))


# Before the game sees them: 1/2/3 would also switch weapons, SPACE would shoot, and X, F or the
# gamepad's drawing trigger would waste a bomb, an overdrive or a spell on nothing.
func _input(event: InputEvent):
	for i in 3:
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			get_viewport().set_input_as_handled()
			take(i)
			return
	if event.is_action_pressed("shoot"):
		get_viewport().set_input_as_handled()
		take(chosen)
	elif event.is_action_pressed("bomb") or event.is_action_pressed("overdrive") or (event is InputEventJoypadMotion and event.is_action_pressed("draw")):
		get_viewport().set_input_as_handled()
