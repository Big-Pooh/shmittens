extends RunSummary

class_name DailySummary

# The end card of a DAILY RUN: as after a ZOOMIES RUN, plus the week's paw prints. R plays today's trip
# again.

static func create(is_best: bool) -> DailySummary:
	var card = DailySummary.new()
	card.new_best = is_best
	return card


func _fill():
	super()
	add_child(DayStrip.create(Game.run.date, Vector2(640, 676)))


func _best_text() -> String:
	return super() if new_best else "today's " + super()


func _new_day() -> bool:
	return Game.today() != Game.run.date


func _again_text() -> String:
	return "TODAY'S NEW TRIP" if _new_day() else "SAME TRIP AGAIN"


func _hint() -> String:
	return "It is past midnight: a new trip is waiting" if _new_day() else "The same trip all day, a new one tomorrow"
