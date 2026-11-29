extends Node2D

class_name TwistFx

# PLANET TWISTS made visible: while Drainia's SEWER CURRENT or Mount Flexmore's SUMMIT WINDS is on,
# faint streaks stream across the play field in the flow direction (down or up), so the push on
# the cat / the bullets is readable before you feel it. Drawn behind everything but the backdrop.

const STREAKS = 26
const SPEED = 260.0   # px/s on screen (faster than the real push, so the direction reads at a glance)
const LENGTH = 34.0

var _streaks: Array[Vector2] = []
var _shown = 0.0           # 0..1 fade
var _twist = ""            # last active twist and direction (kept while fading out)
var _flow = 1


func _ready():
	z_index = -40
	for i in STREAKS:
		_streaks.append(Vector2(fmod(i * 197.0, Game.SCREEN.size.x), fmod(i * 131.0, Game.SCREEN.size.y)))


func _active() -> bool:
	if not PlanetTwists.has_flow(Game.twist) or Game.twist_flow == 0 or Game.safe_phase:
		return false
	return not (Game.twist == "current" and Game.dancing)   # the current rests in dance breaks


func _process(delta):
	var active = _active()
	if active:
		_twist = Game.twist
		_flow = Game.twist_flow
	var target = 1.0 if active else 0.0
	_shown = move_toward(_shown, target, delta * 2.0)
	if _shown <= 0.0:
		if visible:
			visible = false
		return
	visible = true
	var dy = _flow * SPEED * delta
	for i in _streaks.size():
		var p = _streaks[i]
		p.y = fposmod(p.y + dy, Game.SCREEN.size.y)
		_streaks[i] = p
	queue_redraw()


func _draw():
	var color = Color(0.6, 1.0, 0.8) if _twist == "current" else Color(0.9, 0.95, 1.0)
	color.a = (0.12 if Game.reduce_effects else 0.22) * _shown
	var lines = PackedVector2Array()
	for p in _streaks:
		lines.append(p)
		lines.append(p - Vector2(0, LENGTH * _flow))
	draw_multiline(lines, color, 3.0)
