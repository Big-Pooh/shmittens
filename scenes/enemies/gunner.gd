extends EnemyBase

class_name Gunner

# Gunner mouse: hovers at its slot and fires an aimed 3-shot spread at the cat on every downbeat
# (every 4 beats), flashing orange on the beat before as a warning. Drifts left each bar.
# While assisted it fires every other bar (0.D5 step 2d), and only warns before a bar it fires on.
# TRAINED (MouseTricks): the same 3 bullets one by one on the off-beats of that bar, each aimed anew
# (and on MOUNT FLEXMORE into the wind, which blows a plain fan past a cat that stands still).
# In a DOUBLE TIME bar, where the others fire their fan twice, it fires 6, one on every 8th.

const SHOT_SPEED = 340.0
const DRIFT_PER_BAR = 10.0
const BOB_AMPLITUDE = 6.0

const BURST_STEPS = [1, 3, 5]          # 8ths of the bar: the off-beats after 1, 2 and 3
const BURST_STEPS_DOUBLE = [2, 4, 6]   # and the beats between them, in a double-time bar

var bob_time = 0.0
var burst_bar: int = -1   # trained: the bar whose downbeat opened a burst


func _ready():
	super()
	bob_time = randf() * TAU
	if trained:
		Conductor.eighth.connect(_on_burst_eighth)


func _behave(delta):
	bob_time += delta
	sprite.position.y = sin(bob_time * 2.0) * BOB_AMPLITUDE


func on_beat(n: int):
	var bar := n / Conductor.BEATS_PER_BAR
	match n % Conductor.BEATS_PER_BAR:
		3:
			if not Game.assisted_rest_bar(bar + 1, true):
				telegraph()
		0:
			if not offbeat_repeat:   # NEON NIBBLE double time: one drift per bar, not two
				create_tween().tween_property(self, "position:x", position.x - DRIFT_PER_BAR, 0.1)
			if Game.assisted_rest_bar(bar, true):
				return   # beginner care: a quiet bar after a game over / in Relaxed
			if trained:
				burst_bar = bar
				return
			var aim = _aim()
			for offset in [-0.18, 0.0, 0.18]:
				fire_shot(Vector2.from_angle(aim + offset), SHOT_SPEED)


func _aim() -> float:
	var player = get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return PI
	var to_cat: Vector2 = player.global_position - global_position
	if trained and Game.twist == "winds":
		var seconds: float = to_cat.length() / (SHOT_SPEED * Game.shot_speed_factor())
		to_cat.y -= 0.5 * PlanetTwists.WIND * Game.twist_flow * seconds * seconds
	return to_cat.angle()


# (After a hitch the last bar's 8ths can come after this bar's downbeat, so the bar number decides.)
func _on_burst_eighth(n: int) -> void:
	var steps := 2 * Conductor.BEATS_PER_BAR
	if n / steps != burst_bar or is_dead or not is_inside_tree():
		return
	var step := n % steps
	if BURST_STEPS.has(step) or (Game.twist_double and BURST_STEPS_DOUBLE.has(step)):
		fire_shot(Vector2.from_angle(_aim()), SHOT_SPEED)


func shot_source() -> String:
	return "gunner.burst" if trained else super()
