extends Control

class_name BeatBar

# Rhythm guide at the bottom centre: markers slide in from both sides and meet the centre
# ring exactly on each beat. The ring flashes on the beat. Drawn with _draw (no textures).
# Before a planet's first wave the ring shows a 3-2-1-GO count-in (LevelRunner.count_in).

const LOOKAHEAD_BEATS = 3.0
const GOLD = Color(1, 0.82, 0.25)

const FLASH_TIME = 0.2   # seconds the ring stays lit after a beat, also in slow motion
# Backlog 0.G count-in ("3", "2", "1", "GO!"), shown in the centre ring for most of one beat.
const COUNT_BEATS = 0.9
var count_text = ""
var count_at = -100.0   # Conductor.beat_position() when the count appeared


func _ready():
	custom_minimum_size = Vector2(440, 44)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Conductor.track_started.connect(func(_t): clear_count())


func show_count(n: int):
	count_text = "GO!" if n <= 0 else str(n)
	count_at = Conductor.beat_position()


func clear_count():
	count_text = ""
	count_at = -100.0


func _count_age() -> float:
	return Conductor.beat_position() - count_at


# 1 on the beat, 0 once FLASH_TIME is over.
func flash() -> float:
	return maxf(1.0 - Conductor.beat_age() / FLASH_TIME, 0.0)


func _process(_delta):
	if count_text != "":
		var age = _count_age()
		if age < 0.0 or age >= COUNT_BEATS:
			clear_count()   # never shown again later (a new track restarts beat_position at 0)
	queue_redraw()


func _draw():
	var center = size / 2.0
	var half = size.x / 2.0 - 10.0
	draw_line(Vector2(10, center.y), Vector2(size.x - 10, center.y), Color(1, 1, 1, 0.15), 2.0)
	if count_text != "":
		_draw_count(center)   # under the markers, so they still visibly meet the ring
	var position_beats = Conductor.beat_position()
	var next = ceil(position_beats)
	for i in int(LOOKAHEAD_BEATS) + 1:
		var beats_away = next + i - position_beats
		if beats_away > LOOKAHEAD_BEATS:
			continue
		var x = half * beats_away / LOOKAHEAD_BEATS
		var alpha = 1.0 - beats_away / LOOKAHEAD_BEATS
		var downbeat = int(next + i) % Conductor.BEATS_PER_BAR == 0
		var height = 26.0 if downbeat else 18.0
		if downbeat and Game.has_treat("one"):
			height = 36.0   # THE BIG ONE is thrown on these
		var color = Color(GOLD, alpha) if downbeat else Color(1, 1, 1, alpha)
		for side in [-1, 1]:
			draw_rect(Rect2(center.x + side * x - 3, center.y - height / 2, 6, height), color)
	var lit = flash()
	var ring_color = GOLD.lerp(Color.WHITE, lit)
	draw_arc(center, 14.0 + lit * 6.0, 0, TAU, 32, ring_color, 3.0)


# The count-in: a dark disc with the number (or GO!) that fades out over the beat.
const COUNT_RADIUS = 30.0
const COUNT_FONT = 30
const GO_FONT = 24
const COUNT_LABEL_WIDTH = 90.0

func _draw_count(center: Vector2):
	var age = _count_age()
	if age < 0.0 or age >= COUNT_BEATS:
		return
	var fade = 1.0 - age / COUNT_BEATS
	draw_circle(center, COUNT_RADIUS, Color(0.1, 0.07, 0.2, 0.6 * fade))
	draw_arc(center, COUNT_RADIUS, 0, TAU, 40, Color(GOLD, fade), 3.0)
	var font = ThemeDB.fallback_font
	var font_size = GO_FONT if count_text == "GO!" else COUNT_FONT
	var baseline = Vector2(center.x - COUNT_LABEL_WIDTH / 2.0, center.y + font_size * 0.36)
	draw_string_outline(font, baseline, count_text, HORIZONTAL_ALIGNMENT_CENTER, COUNT_LABEL_WIDTH, font_size, 6, Color(0, 0, 0, fade))
	draw_string(font, baseline, count_text, HORIZONTAL_ALIGNMENT_CENTER, COUNT_LABEL_WIDTH, font_size, Color(1, 1, 1, fade).lerp(Color(GOLD, fade), 0.35))
