extends RunSummary

class_name DailySummary

# The end card of a DAILY RUN: as after a ZOOMIES RUN, plus the week's paw prints. R plays today's trip
# again (the texts change if midnight passes while the card is up).

var strip: DayStrip
var midnight_seen: bool = false


static func create(is_best: bool) -> DailySummary:
	var card = DailySummary.new()
	card.new_best = is_best
	return card


func _fill():
	super()
	strip = DayStrip.create(Game.run.date, Vector2(640, 676))
	add_child(strip)
	midnight_seen = _new_day()


func _process(delta: float):
	super(delta)
	if _new_day() and not midnight_seen:
		midnight_seen = true
		again_button.text = _again_label()
		tip.text = _tip()
		strip.queue_redraw()


func _best_text() -> String:
	return super() if new_best else "today's " + super()


func _new_day() -> bool:
	return Game.today() != Game.run.date


func _again_text() -> String:
	return "TODAY'S NEW TRIP" if _new_day() else "SAME TRIP AGAIN"


func _hint() -> String:
	if _new_day():
		return "It is past midnight: a new trip is waiting"
	return "%s paw for today!   The same trip all day, a new one tomorrow" % ("Gold" if Game.daily_log[Game.run.date].home else "Pink")
