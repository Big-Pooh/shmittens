extends CardPick

class_name DailyPick

# The title's DAILY RUN: today's trip, the treat of the day, today's best and the week's paw prints.
# SPACE, 1 or a click on PLAY starts it (picked emits the date), Esc goes back.

var trip: DailyRun


static func create(day: String) -> DailyPick:
	var pick = DailyPick.new()
	pick.name = "DailyPick"
	pick.can_cancel = true
	pick.trip = DailyRun.of_day(day, Game.daily_planets(day))
	pick.offers.append(day)
	return pick


func _ready():
	layer = 60   # over the title's menu
	add_to_group("overlay_menus")
	time = GUARD - 0.4   # nobody is tapping a beat here: only a double click must not fall through
	add_background()
	add_child(line("DAILY RUN", 44, UiTheme.GOLD, 40))
	add_child(line(DailyRun.day_text(trip.date), 24, UiTheme.PINK_LIGHT, 100))
	add_child(line("%d planets, %d lives.  The same trip all day, a new one tomorrow. Try it as often as you like!" % [trip.stops, trip.start_lives + int(Game.relaxed_mode)], 20, Color(0.9, 0.9, 1), 140))
	add_child(RunRoute.create(trip, Vector2(640, 212)))
	_add_gift()
	var on_hard: bool = Game.challenge == Game.Challenge.HARD
	var key: String = DailyRun.key_for(trip.date, on_hard)
	var where: String = " on HARD" if on_hard else ""
	add_child(line("today's best%s:  %s" % [where, Game.best_score_text(key)] if Game.best_score(key) > 0 else "no score%s yet today" % where, 22, UiTheme.CREAM, 432))
	var play = Button.new()
	play.name = "Play"
	play.text = "PLAY (%s)" % Game.btn("SPACE", "A")
	play.focus_mode = Control.FOCUS_NONE
	play.position = Vector2(520, 478)
	play.size = Vector2(240, 54)
	play.pressed.connect(take.bind(0))
	add_child(play)
	cards.append(play)
	chosen = 0   # there is only one thing to take
	add_child(line("%s goes back" % Game.btn("Esc", "START"), 16, Color(0.75, 0.75, 0.9), 540))
	add_child(DayStrip.create(trip.date, Vector2(640, 612)))
	add_child(line("gold paw: you finished the trip      pink paw: you played", 15, Color(0.75, 0.75, 0.9), 664))


func _add_gift():
	var info: Dictionary = ZoomiesRun.TREATS[trip.gift]
	var box = Panel.new()
	box.position = Vector2(350, 290)
	box.size = Vector2(580, 124)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	var icon = TextureRect.new()
	icon.texture = ZoomiesRun.icon(trip.gift)
	icon.position = Vector2(20, 14)
	icon.size = Vector2(96, 96)
	icon.pivot_offset = Vector2(48, 96)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icons.append(icon)
	box.add_child(icon)
	for t in [["TREAT OF THE DAY, on top of the ones you pick", 15, UiTheme.PINK_LIGHT, 12], [info.name, 24, UiTheme.GOLD, 32], [ZoomiesRun.describe(trip.gift), 17, UiTheme.CREAM, 66]]:
		var label = line(t[0], t[1], t[2], t[3], 430)
		label.position.x = 132
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.custom_minimum_size = Vector2(430, 0)
		label.set_deferred("size", Vector2(430, 0))   # (until it wraps it is one long line)
		box.add_child(label)
	if info.has("spell"):   # the shape to draw
		var shape = line(Game.SPELL_ICONS[info.spell], 40, GestureInput.SKILL_COLORS[info.spell], 4, 80.0)
		shape.position.x = 490
		shape.add_theme_constant_override("outline_size", 10)
		box.add_child(shape)


func _process(delta: float):
	super(delta)
	icons[0].scale.y = 1.0 + 0.14 * (1.0 - Conductor.beat_phase())   # the only picture hops on every beat


func _input(event: InputEvent):
	if not menu_key(event):
		super(event)
