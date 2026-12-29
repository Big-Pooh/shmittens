extends CardPick

class_name TreatPick

# ZOOMIES RUN and DAILY RUN: pick 1 of 3 treats before each planet (main.gd opens it, the level runner waits).

var status: Label   # lives and score


static func create(treats: Array[String]) -> TreatPick:
	var pick = TreatPick.new()
	pick.offers = treats
	return pick


func _ready():
	layer = 20
	add_background()   # (the boss still pops behind it)
	var first: bool = Game.run.stop < 0
	add_child(line(Game.run.title() + "!" if first else "PLANET %d OF %d CLEAR!" % [Game.run.stop + 1, Game.run.stops], 44, UiTheme.GOLD, 26))
	var rules: String = "%d planets, %d waves and a boss on each.  Lose all %d lives and the run is over!" % [Game.run.stops, ZoomiesRun.WAVES_PER_STOP, Game.lives]
	status = line(rules if first else _status(), 20, Color(0.9, 0.9, 1), 84)
	add_child(status)
	var route = RunRoute.create(Game.run, Vector2(640, 160))
	route.cleared = Game.run.stop + 1
	add_child(route)
	add_child(line("PICK A TREAT FOR THIS RUN", 26, UiTheme.PINK_LIGHT, 244))
	for treat in offers:
		_add_treat(treat)
	add_key_help(566)
	add_owned(self, 606)
	if first and Game.run is DailyRun:   # (R comes here without the title's card)
		add_child(line(ZoomiesRun.describe(Game.run.gift), 16, Color(0.9, 0.9, 1), 650))


func _add_treat(treat: String):
	var info: Dictionary = ZoomiesRun.TREATS[treat]
	var card = add_card(ZoomiesRun.icon(treat), info.name, ZoomiesRun.describe(treat))
	if info.has("spell"):   # the shape to draw, and the charge that comes with it
		var shape = line(Game.SPELL_ICONS[info.spell], 40, GestureInput.SKILL_COLORS[info.spell], 32, 100.0)
		shape.add_theme_constant_override("outline_size", 10)
		add_to_card(card, shape)
		var charge = line("+1 spell\ncharge", 15, UiTheme.CREAM, 40, 100.0)
		charge.position.x = CARD.x - 100.0
		add_to_card(card, charge)


func _status() -> String:
	return "%d lives left      score %06d" % [Game.lives, Game.score]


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
		label.text = ZoomiesRun.TREATS[treat].name + (" (today's treat)" if Game.run is DailyRun and treat == Game.run.gift else "") + "   "
		label.add_theme_font_size_override("font_size", 16)
		row.add_child(label)
	to.add_child(row)


func _process(delta: float):
	super(delta)
	if Game.run.stop >= 0 and not done:
		status.text = _status()   # the last card's bonus comes just after the boss goes down
