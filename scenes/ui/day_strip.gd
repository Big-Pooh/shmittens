extends Node2D

class_name DayStrip

# The last seven days of the DAILY RUN, today on the right: a gold paw print for a day you made it home,
# a pink one for a day you played, a dot for the others. Position = the middle of the row of paws.

const DAYS = 7
const STEP = 58.0
const HOME = Color(1, 0.82, 0.35)
const PLAYED = Color(1, 0.6, 0.8)

var day: String   # the last day of the strip


static func create(last_day: String, at: Vector2) -> DayStrip:
	var strip = DayStrip.new()
	strip.day = last_day
	strip.position = at
	return strip


# "home", "played" or "", from the first day of the strip to the last.
func marks() -> Array:
	return range(DAYS).map(func(i):
		var entry: Dictionary = Game.daily_log.get(DailyRun.days_before(day, DAYS - 1 - i), {})
		return "home" if entry.get("home", false) else ("played" if entry.get("tries", 0) > 0 else ""))


func _draw():
	var font = ThemeDB.fallback_font
	var paws: Array = marks()
	for i in DAYS:
		var at = Vector2((i - (DAYS - 1) / 2.0) * STEP, 0)
		if i == DAYS - 1:
			draw_arc(at, 21.0, 0, TAU, 40, Color(1, 1, 1, 0.55), 2.0, true)
		if paws[i] == "":
			draw_circle(at, 3.5, Color(1, 1, 1, 0.3))
		else:
			_paw(at, HOME if paws[i] == "home" else PLAYED)
		var number: int = DailyRun.day_number(DailyRun.days_before(day, DAYS - 1 - i))
		var letter: String = "TODAY" if i == DAYS - 1 and day == Game.today() else DailyRun.WEEKDAYS[posmod(number + 4, 7)].left(3)   # (1970 began on a Thursday)
		draw_string(font, at + Vector2(-30, 36), letter, HORIZONTAL_ALIGNMENT_CENTER, 60, 12, Color(0.8, 0.78, 0.9))


func _paw(at: Vector2, color: Color):
	draw_circle(at + Vector2(0, 5), 7.5, color, true, -1.0, true)
	for toe in [Vector2(-9, -2), Vector2(-3.5, -8), Vector2(3.5, -8), Vector2(9, -2)]:
		draw_circle(at + toe, 3.4, color, true, -1.0, true)
