extends Node2D

class_name TwistFx

# PLANET TWISTS made visible: while Drainia's SEWER CURRENT or Mount Flexmore's SUMMIT WINDS is on,
# faint streaks stream across the play field in the flow direction (down or up), so the push on
# the cat / the bullets is readable before you feel it. Drawn behind everything but the backdrop.

const STREAKS = 26
const SPEED = 260.0   # px/s on screen (faster than the real push, so the direction reads at a glance)
const LENGTH = 34.0

var _streaks: Array = []   # Vector2 positions
var _shown = 0.0           # 0..1 fade


func _ready():
	z_index = -40
	for i in STREAKS:
		_streaks.append(Vector2(fmod(i * 197.0, Game.SCREEN.size.x), fmod(i * 131.0, Game.SCREEN.size.y)))


func _active() -> bool:
	return (Game.twist == "current" or Game.twist == "winds") and Game.twist_flow != 0 and not Game.safe_phase


func _process(delta):
	var target = 1.0 if _active() else 0.0
	_shown = move_toward(_shown, target, delta * 2.0)
	if _shown <= 0.0:
		if visible:
			visible = false
		return
	visible = true
	var dy = (Game.twist_flow if Game.twist_flow != 0 else 1) * SPEED * delta
	for i in _streaks.size():
		var p = _streaks[i]
		p.y = fposmod(p.y + dy, Game.SCREEN.size.y)
		_streaks[i] = p
	queue_redraw()


func _draw():
	var color = Color(0.6, 1.0, 0.8) if Game.twist == "current" else Color(0.9, 0.95, 1.0)
	color.a = (0.12 if Game.reduce_effects else 0.22) * _shown
	var dir = 1.0 if Game.twist_flow >= 0 else -1.0
	for p in _streaks:
		draw_line(p, p - Vector2(0, LENGTH * dir), color, 3.0)
