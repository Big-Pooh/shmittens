extends EnemyBase

class_name Visitor

# SURPRISE VISITORS (backlog 4): somebody comes by in the middle of a wave, once each per planet: the cheese
# courier (cheese_courier.gd) and the combo thief (combo_thief.gd). What they share:
#   - they are not one of the wave's mice: they hold no wave open, don't shoot, and touching them costs no life;
#   - only taps ON THE BEAT count against them: one per beat, however fast you tap, however many fish or
#     pellets a tap throws and whenever they arrive (tapped()). Off-beat and held shots fly straight through,
#     so a visitor never shields the mice behind it;
#   - a spell, the overdrive beam, the saber or a ball of yarn counts once until the visitor's next move;
#   - no rank, help or crown changes them.
# In group "visitors" always, in "enemies" only while there is something to hit.

const ARRIVE_BEAT = 4            # with the wave on a "one": it comes in on the next "one"
const AREA_GAP = 0.6             # beats between hits by anything that isn't a tap
const MAX_NAGS = 2               # "TAP ON THE BEAT!" at most this often per visit
const GOLD = Color(1, 0.88, 0.4)

var here: bool = false            # arrived, and not on its way out
var leaving: bool = false
var knocked_at: float = -INF      # song position (beats) of the latest hit
var nags: int = 0
var _nagged_at: int = -100
var _used_taps: Dictionary = {}   # PlayerShot.tap: the beats whose tap has hit
var _hop: Tween


func _ready():
	super()
	add_to_group("visitors")
	remove_from_group("enemies")   # until it arrives: no spell or mouse talk finds it off the screen
	z_index = -1   # behind mice and bullets: it must never hide one


# Override: a hit that counts. by_tap: false for spells.
func _knock(_by_tap: bool = true) -> void:
	pass


# Override: still busy with the latest hit: spells, beams and the like don't count.
func _reeling() -> bool:
	return false


# Override: what it does as it goes (time is up, or a boss is coming).
func _on_leave() -> void:
	pass


# Override: a tip is up for this many beats, and nothing may happen to the reader (LevelRunner.hold_break).
func hold(_beats: int) -> void:
	pass


# The same for everybody.
func tutorial_exempt() -> bool:
	return true


func flex():
	pass   # (GAINS DAY is for the mice)


func _add_picture(texture: Texture2D, hit_box: Vector2, offset: Vector2 = Vector2.ZERO) -> void:
	max_health = 1
	drops = false
	var body = Sprite2D.new()
	body.name = "Sprite2D"
	body.texture = texture
	body.scale = Vector2.ONE * 3.0
	add_child(body)
	var shape = CollisionShape2D.new()
	var box = RectangleShape2D.new()
	box.size = hit_box
	shape.shape = box
	shape.position = offset
	add_child(shape)


func _come_in() -> void:
	here = true
	add_to_group("enemies")


func _fly_to(to: Vector2, beats: float, ease_kind: Tween.TransitionType = Tween.TRANS_BACK) -> void:
	if _hop and _hop.is_valid():
		_hop.kill()
	_hop = create_tween()
	_hop.tween_property(self, "position", to, Conductor.seconds_per_beat * beats).set_trans(ease_kind).set_ease(Tween.EASE_OUT)


# A dashed ring: where it goes next, so that the next tap can be aimed there.
func _draw_mark(to: Vector2) -> void:
	_draw_dashes(to_local(to), 46.0, Color(GOLD, 0.55), 3.0)


func _draw_dashes(at: Vector2, radius: float, color: Color, width: float) -> void:
	for i in 10:
		draw_arc(at, radius, TAU * i / 10.0, TAU * (i + 0.55) / 10.0, 5, color, width)


# Would this shot count? Fish seek it only then.
func wants(shot: PlayerShot) -> bool:
	return shot.judgement in [Conductor.Judgement.GOOD, Conductor.Judgement.PERFECT] and here and not is_dead and not _used_taps.has(shot.tap)


# A shot reached it. False: it flies through.
func tapped(shot: PlayerShot) -> bool:
	if wants(shot):
		_used_taps[shot.tap] = true
		_knock()
		return true
	if here and not is_dead and not shot.from_bowl and shot.echo_of < 0:
		if shot.judgement == -1:
			_nag("LET GO, THEN TAP!")
		elif shot.judgement == Conductor.Judgement.MISS:
			_nag("TAP ON THE BEAT!")
	return false


# A shot that can't work flew through: say what does, now and then.
func _nag(text: String) -> void:
	if nags >= MAX_NAGS or beats_alive - _nagged_at < 8:
		return
	nags += 1
	_nagged_at = beats_alive
	_pop(text, Vector2(-50, -20))


func _pop(text: String, offset: Vector2 = Vector2.ZERO, color: Color = Color(1, 0.7, 0.88), size: int = 20) -> void:
	Interlude.pop_text(get_tree().current_scene, text, global_position + offset, color, size)


# On the beat, but no tap: the overdrive beam, the saber, a ball of yarn.
func take_hit(_amount: float, _direction: Vector2, judgement: int = -1):
	if judgement in [Conductor.Judgement.GOOD, Conductor.Judgement.PERFECT]:
		_area_knock(true)


func take_skill_damage(_amount: float, _spell: String = ""):
	_area_knock(false)


func _area_knock(by_tap: bool) -> void:
	if here and not is_dead and not _reeling() and Conductor.beat_position() - knocked_at >= AREA_GAP:
		_knock(by_tap)


func take_damage(_amount: float, _judgement: int = -1):
	pass   # it has no health


# Somebody tumbles off the screen, unharmed.
func _tumble(texture: Texture2D) -> void:
	var pilot = Sprite2D.new()
	pilot.texture = texture
	pilot.scale = Vector2.ONE * 2.4
	pilot.position = global_position
	pilot.z_index = z_index
	get_tree().current_scene.add_child.call_deferred(pilot)
	pilot.ready.connect(func():
		var fall = pilot.create_tween().set_parallel()
		fall.tween_property(pilot, "position:x", pilot.position.x + 160.0, 1.1)
		fall.tween_property(pilot, "position:y", 800.0, 1.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		fall.tween_property(pilot, "rotation", TAU * 2.0, 1.1)
		fall.chain().tween_callback(pilot.queue_free))


# Time is up, or a boss is coming.
func leave() -> void:
	if leaving or is_dead:
		return
	leaving = true
	if here:
		_on_leave()
	here = false
	remove_from_group("enemies")
	_fly_to(_way_out(), 1.5)
	_hop.tween_callback(queue_free)


func _way_out() -> Vector2:
	return Vector2(position.x + 120.0, -120.0)
