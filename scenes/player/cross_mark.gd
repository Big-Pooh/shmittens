extends Node2D

class_name CrossMark

# The cross of a CROSSFIRE (scripts/crossfire.gd): two strokes over the mouse, along the ways the cat's shot
# and her shadow's came. It follows the mouse and goes off on the next 8th note, so its pop is in the music:
# it hurts that mouse, and every other one within RADIUS. Like an echo it cracks no beat armour.

const RADIUS = 100.0
const FADE = 0.28       # s
const WAIT_MAX = 1.0    # s: the music stopped, its 8th note never comes
const NOTES = 4         # chain_1..4: crossfires in a row climb the song's chord

var mouse: EnemyBase = null   # (null: popped before the second shot came)
var ways: Array[Vector2] = []   # hers, the shadow's
var damage: float = 0.0
var judgement: int = 0
var in_a_row: int = 1
var gone_off: bool = false
var time: float = 0.0


static func create(at: Vector2, cat: Vector2, shadow: Vector2, dmg: float, judged: int, row: int = 1, on: EnemyBase = null) -> CrossMark:
	var mark = CrossMark.new()
	mark.mouse = on
	mark.position = at
	mark.ways.assign([cat.direction_to(at), shadow.direction_to(at)])
	mark.damage = dmg
	mark.judgement = judged
	mark.in_a_row = row
	return mark


func _ready():
	z_index = 40
	add_to_group("cross_marks")
	Conductor.eighth.connect(_on_eighth)
	Conductor.track_started.connect(_on_track)


func _on_track(_track: String):
	queue_free()


func _on_eighth(_n: int):
	if gone_off or not is_inside_tree() or is_queued_for_deletion():
		return
	if Game.is_game_over:
		queue_free()
		return
	gone_off = true
	time = 0.0
	_follow()
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_dead or enemy is Visitor or enemy is InterludeTarget:
			continue
		if enemy.global_position.distance_to(global_position) <= RADIUS:
			if enemy is Boss:
				enemy.take_echo(damage, judgement)
			else:
				enemy.take_damage(damage)   # (around plates, as an echo; what it pops pays cheese as held fire does)
	Sfx.play_in_key("chain_%d" % mini(in_a_row, NOTES), -8.0)
	_popup()
	queue_redraw()


func _follow():
	if is_instance_valid(mouse) and not mouse.is_dead:
		position = mouse.global_position


func _process(delta: float):
	time += delta / maxf(Engine.time_scale, 0.01)
	if time >= (FADE if gone_off else WAIT_MAX):
		queue_free()
		return
	if not gone_off:
		_follow()
	queue_redraw()


func _popup():
	var label = Label.new()
	label.text = "CROSSFIRE!" if in_a_row == 1 else "CROSSFIRE x%d!" % in_a_row
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color(0.9, 0.75, 1.0))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.position = (global_position + Vector2(-60, -74)).clamp(Vector2(10, 60), Vector2(1100, 640))
	label.z_index = 45
	get_tree().current_scene.add_child(label)
	var tween = label.create_tween().set_ignore_time_scale()
	tween.tween_property(label, "position:y", label.position.y - 24, 0.45)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.45).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.tween_callback(label.queue_free)


# Waiting: thin strokes. Going off: they shoot out to RADIUS and fade.
func _draw():
	var left: float = 1.0 - time / FADE if gone_off else 1.0
	var reach: float = lerpf(RADIUS, 40.0, left * left) if gone_off else 30.0
	var colors: Array[Color] = [UiTheme.GOLD, ShadowCat.COLOR]
	for i in ways.size():
		var arm: Vector2 = ways[i] * reach
		draw_line(-arm, arm, Color(colors[i], 0.85 * left), 16.0 * left if gone_off else 3.0)
		if gone_off and not Game.reduce_effects:
			draw_line(-arm, arm, Color(1, 1, 1, 0.9 * left), 6.0 * left)
