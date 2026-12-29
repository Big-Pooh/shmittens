extends Node2D

class_name LiveWire

# LIVE WIRE (a ZOOMIES RUN treat): the zigzag you drew stays up and zaps every mouse near it on each of
# the next BEATS beats. The bolt itself (ChainLightning) strikes first, when the spell is cast.

const BEATS = 8
const DAMAGE = 2.0
const REACH = ChainLightning.STRIKE_RADIUS
const COLOR = ChainLightning.COLOR
const POINT_GAP = 36.0   # px between the points it is drawn with

var stroke = PackedVector2Array()
var damage = DAMAGE
var beats_left = BEATS
var born_beat = 0
var zaps: Array = []     # [from, to] of the latest beat


static func create(points: PackedVector2Array, empowered: bool) -> LiveWire:
	var wire = LiveWire.new()
	wire.damage = DAMAGE * (1.5 if empowered else 1.0) * Game.spell_power
	for p in points:
		if wire.stroke.is_empty() or p.distance_to(wire.stroke[-1]) >= POINT_GAP:
			wire.stroke.append(p)
	if wire.stroke[-1] != points[-1]:
		wire.stroke.append(points[-1])
	return wire


func _ready():
	z_index = 6
	# cast a moment before a beat: that beat is the bolt's own
	born_beat = int(round(Conductor.beat_position()))
	Conductor.beat.connect(_on_beat)


func _on_beat(n: int):
	if n == born_beat or not is_inside_tree() or is_queued_for_deletion():
		return
	born_beat = -1
	zaps.clear()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_dead or ChainLightning.distance_to_stroke(enemy.global_position, stroke) > REACH:
			continue
		zaps.append([_closest(enemy.global_position), enemy.global_position])
		if enemy is Boss:
			enemy.take_hit(damage, Vector2.DOWN)   # (a spell takes at least 5% of a boss: not on every beat)
		else:
			enemy.take_skill_damage(damage, "lightning")
	if not zaps.is_empty():
		Sfx.play("lightning", -12.0)
		Game.track("wire_zaps", zaps.size())
	beats_left -= 1
	if beats_left <= 0:
		queue_free()


func _closest(p: Vector2) -> Vector2:
	var best = stroke[0]
	for i in stroke.size() - 1:
		var q = Geometry2D.get_closest_point_to_segment(p, stroke[i], stroke[i + 1])
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


func _process(_delta):
	queue_redraw()


# Bright on the beat, then a faint crackle; thinner as its beats run out.
func _draw():
	var lit = 1.0 - Conductor.beat_phase()
	var left = float(beats_left) / BEATS
	var jag = PackedVector2Array()
	for p in stroke:
		jag.append(p + Vector2(randf_range(-4, 4), randf_range(-4, 4)))
	if jag.size() < 2:
		return
	draw_polyline(jag, Color(COLOR, 0.25 + 0.6 * lit), 2.0 + 5.0 * left)
	draw_polyline(jag, Color(1, 1, 1, 0.2 + 0.7 * lit), 1.5)
	if lit > 0.5:
		for zap in zaps:
			draw_line(zap[0], zap[1], Color(COLOR, lit), 4.0)
			draw_line(zap[0], zap[1], Color(1, 1, 1, lit), 1.5)
