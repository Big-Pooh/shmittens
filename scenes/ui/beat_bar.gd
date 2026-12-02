extends Control

class_name BeatBar

# Rhythm guide at the bottom centre: markers slide in from both sides and meet the centre
# ring exactly on each beat. The ring flashes on the beat. Drawn with _draw (no textures).
# Before a planet's first wave the ring shows a 3-2-1-GO count-in (LevelRunner.count_in).

const LOOKAHEAD_BEATS = 3.0
const GOLD = Color(1, 0.82, 0.25)

var flash = 0.0
# Backlog 0.G count-in ("3", "2", "1", "GO!"), shown in the centre ring for most of one beat.
const COUNT_BEATS = 0.9
var count_text = ""
var count_at = -100.0   # Conductor.beat_position() when the count appeared


func _ready():
	custom_minimum_size = Vector2(440, 44)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Conductor.beat.connect(func(_n): flash = 1.0)


func show_count(n: int):
	count_text = "GO!" if n <= 0 else str(n)
	count_at = Conductor.beat_position()
	flash = 1.0


func _count_age() -> float:
	return Conductor.beat_position() - count_at


func _process(delta):
	flash = max(flash - delta * 5.0, 0.0)
	queue_redraw()


func _draw():
	var center = size / 2.0
	var half = size.x / 2.0 - 10.0
	draw_line(Vector2(10, center.y), Vector2(size.x - 10, center.y), Color(1, 1, 1, 0.15), 2.0)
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
		var color = Color(GOLD, alpha) if downbeat else Color(1, 1, 1, alpha)
		for side in [-1, 1]:
			draw_rect(Rect2(center.x + side * x - 3, center.y - height / 2, 6, height), color)
	var ring_color = GOLD.lerp(Color.WHITE, flash)
	var age = _count_age()
	if count_text != "" and age >= 0.0 and age < COUNT_BEATS:
		# a bigger, filled ring with the count in it; it pops on the beat and fades out
		var fade = 1.0 - age / COUNT_BEATS
		var radius = 22.0 + flash * 4.0
		draw_circle(center, radius, Color(0.1, 0.07, 0.2, 0.85 * fade))
		draw_arc(center, radius, 0, TAU, 40, Color(GOLD, fade), 3.0)
		var font = ThemeDB.fallback_font
		var font_size = (18 if count_text == "GO!" else 26) + int(round(flash * 4.0))
		var baseline = Vector2(center.x - 40.0, center.y + font_size * 0.36)
		draw_string_outline(font, baseline, count_text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, font_size, 6, Color(0, 0, 0, fade))
		draw_string(font, baseline, count_text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, font_size, Color(1, 1, 1, fade).lerp(Color(GOLD, fade), 0.35))
		return
	draw_arc(center, 14.0 + flash * 6.0, 0, TAU, 32, ring_color, 3.0)
