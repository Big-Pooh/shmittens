extends Node2D

class_name RunRoute

# The trip of a ZOOMIES RUN or a DAILY RUN: its planets in a row, the ones behind you ticked, and the cat by the
# next one. Drawn on the treat card, the end card and the title's DAILY RUN card. Position = the middle of the row.

const STEP = 210.0
const RADIUS = 24.0
const CAT_SHEET = preload("res://Art/Popo-AnimationSheet.png")

var run: ZoomiesRun
var cleared: int = 0   # stops behind you
var cat: Sprite2D
var time: float = 0.0


static func create(trip: ZoomiesRun, at: Vector2) -> RunRoute:
	var route = RunRoute.new()
	route.run = trip
	route.position = at
	route.cleared = trip.stops if trip.finished else maxi(trip.stop, 0)
	return route


func _x(i: int) -> float:
	return (i - (run.stops - 1) / 2.0) * STEP


func _ready():
	cat = Sprite2D.new()
	cat.texture = CAT_SHEET
	cat.hframes = 10
	cat.vframes = 5
	cat.position = Vector2(_x(mini(cleared, run.stops - 1)) - 46.0, -14.0)
	if cleared == run.stops:
		cat.position.x += 100.0   # past the last one: home
	add_child(cat)


func _process(delta: float):
	time += delta
	cat.frame = int(time * 12.0) % 10


func _draw():
	var font = ThemeDB.fallback_font
	for i in run.stops - 1:
		draw_dashed_line(Vector2(_x(i) + 36.0, 0), Vector2(_x(i + 1) - 36.0, 0), Color(1, 1, 1, 0.45), 3.0, 10.0)
	for i in run.stops:
		var level: Dictionary = Levels.LEVELS[run.planets[i]]
		var at = Vector2(_x(i), 0)
		var color: Color = level.get("planet_color", Color(0.6, 0.6, 0.8))
		if i > cleared:
			color = color.darkened(0.4)
		draw_circle(at, RADIUS, color)
		draw_circle(at + Vector2(-6, -6), RADIUS * 0.65, color.lightened(0.15))
		if i < cleared:
			draw_string(font, at + Vector2(-9, 9), "✓", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color.WHITE)
		draw_string(font, at + Vector2(-100, 46), level.title, HORIZONTAL_ALIGNMENT_CENTER, 200, 15,
			Color.WHITE if i == cleared else Color(0.75, 0.72, 0.85))
