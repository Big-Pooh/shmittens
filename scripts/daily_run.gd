extends ZoomiesRun

class_name DailyRun

# DAILY RUN (backlog 15): one trip a day, the same one all day and for everybody with the same planets
# open. It is a ZOOMIES RUN (Game.run holds it) with everything drawn from the date:
#   - PLANETS planets instead of four, so it takes about ten minutes;
#   - a TREAT OF THE DAY: one of the treats that change how you play, yours from the start;
#   - as many tries as you like, against today's best score.
# Trips use world 1's four planets, or all eight once planet 8 is beaten. The first try of a day settles
# which (Game.daily_log): beating planet 8 at noon must not change the trip your score belongs to.
# The days played are kept for the paw prints (scenes/ui/day_strip.gd). Nothing is lost by missing one.

const PLANETS = 3
const DAILY_LIVES = 6
const GUN = 2                # the first planet's gun level: a short trip has less time to grow one
const KEEP_DAYS = 30         # only the last days played are kept (Game.forget_old_days)
const KEY = "daily_"         # + the date: its key in Game.best_scores
const WEEKDAYS = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
const MONTHS = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]

var date: String = ""        # "2026-12-29"
var gift: String = ""        # the treat of the day


# open_planets: 4 or 8 (Game.daily_planets).
static func of_day(day: String, open_planets: int) -> DailyRun:
	var trip = DailyRun.new()
	trip.date = day
	trip.start_lives = DAILY_LIVES
	trip._draw_trip(hash(["daily", day_number(day)]), PLANETS, open_planets)
	var gifts: Array = TREATS.keys().filter(func(t): return TREATS[t].has("play"))
	trip.gift = gifts[posmod(day_number(day), gifts.size())]   # in turns: never the same two days running
	trip.treats.append(trip.gift)
	return trip


# In turns, so that a new day is a new trip: with four planets to choose from, another one stays out each
# day; with eight, one of planets 1-2, one of 3-5 and one of 6-8, in 18 trips of which two in a row
# share at most the middle planet.
func _pick_planet(i: int, open_planets: int, _rng: RandomNumberGenerator) -> int:
	if open_planets <= PLANETS + 1:
		return i + int(i >= posmod(day_number(date), PLANETS + 1))
	var n: int = posmod(day_number(date) * 7, 18)
	return [n % 2, 2 + (n / 2) % 3, 5 + n / 6][i]


func title() -> String:
	return "DAILY RUN"


func stat_key() -> String:
	return "daily"


func gun_floor() -> int:
	return stop + GUN


# The treat of the day may need a spell to show what it does.
func charge_floor() -> int:
	return maxi(super(), 1)


func score_key() -> String:
	return key_for(date, hard)


static func key_for(day: String, on_hard: bool) -> String:
	return KEY + day + ("_hard" if on_hard else "")


# Days since 1970, so that days can be counted.
static func day_number(day: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(day)) / 86400


static func days_before(day: String, days: int) -> String:
	return Time.get_date_string_from_unix_time((day_number(day) - days) * 86400)


# "TUESDAY, 29 DECEMBER"
static func day_text(day: String) -> String:
	var d: Dictionary = Time.get_datetime_dict_from_datetime_string(day, true)
	return "%s, %d %s" % [WEEKDAYS[d.weekday], d.day, MONTHS[d.month - 1]]
