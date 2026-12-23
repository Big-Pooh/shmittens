extends Node2D



var sprite: = Sprite2D.new()
var tex: Array[Texture2D] = []
var home: = Vector2.ZERO
var size: = 4.0
var alive: = true
var hop: = 0.0
var hurt: = 0.0
var glow: = 0.0
var tint: = Color.WHITE
var sway: = 1.0
var spin: = 0.0
var arrive: = 1.0
var from: = Vector2.ZERO
var arrive_time: = 0.5


func setup(textures: Array, at: Vector2, px: float, start: Vector2, seconds: float) -> void:
	for t in textures:
		tex.append(load("res://Art/Generated/%s.png" % t))
	home = at
	size = px
	from = start
	arrive = 0.0
	arrive_time = seconds
	sprite.texture = tex[0]
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	position = start


func step(delta: float, beat: float) -> void:
	hop = move_toward(hop, 0.0, delta * 3.2)
	hurt = move_toward(hurt, 0.0, delta * 3.0)
	glow = move_toward(glow, 0.0, delta * 5.0)
	arrive = move_toward(arrive, 1.0, delta / arrive_time)
	var phase = beat - floorf(beat)
	var bounce = pow(1.0 - phase, 2.5)
	var k = 1.0 - pow(1.0 - arrive, 3.0)
	position = from.lerp(home, k) + Vector2(sin(beat * PI) * 5.0 * sway, -absf(sin(beat * PI)) * 7.0)
	position += Vector2(hurt * 34.0, -sin(hop * PI) * 34.0)
	sprite.texture = tex[posmod(int(floorf(beat)), tex.size())] if tex.size() > 1 else tex[0]
	var squash = 0.1 * bounce + 0.25 * hop
	sprite.scale = Vector2(size * (1.0 + squash * 0.6), size * (1.0 - squash * 0.5))
	sprite.rotation = spin + sin(beat * PI) * 0.05 * sway + hurt * 0.35
	var w = 1.0 + glow * 2.5
	sprite.modulate = Color(tint.r * w, tint.g * w, tint.b * w, tint.a)
