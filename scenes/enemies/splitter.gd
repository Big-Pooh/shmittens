extends EnemyBase

class_name Splitter

# Splitter mouse (content pass): bobs in place and fires one aimed shot every other bar. When it
# pops it splits into MINIS smaller, quicker mice that zip diagonally across the screen - shoot
# them or dodge them. Minis don't split again.
# TRAINED (MouseTricks): its minis are trained too. They stop beside the pop; on the first beat one aims
# at the cat behind a solid line, and on the next it dashes along it (with help: a beat later). The other
# does the same a beat behind, so stepping aside once is not enough.

const SPLIT_SCENE = preload("res://scenes/enemies/splitter.tscn")
const MINIS = 2
const MINI_SPEED = 140.0
const MINI_BRAKE = 260.0         # px/s2: a trained mini stops after about 40 px
const MINI_DASH_SPEED = 520.0

var is_mini = false
var mini_velocity = Vector2.ZERO
var bob = 0.0
var dash_line: Line2D            # trained mini: where it is about to dash
var dash_beat: int = -1          # ...on which of its beats
var aim_beat: int = 1            # which of its beats it aims on
var dash_direction: Vector2 = Vector2.LEFT


func _behave(delta):
	if is_mini:
		if trained and dash_beat < 0:
			mini_velocity = mini_velocity.move_toward(Vector2.ZERO, MINI_BRAKE * delta)
		position += mini_velocity * delta
		return
	bob += delta
	position.y += sin(bob * 2.5) * 0.4


func on_beat(n: int):
	if is_mini:
		if trained and not offbeat_repeat:
			_mini_beat()
		return
	if n % 8 == 2 and Game.assist == 0 or n % 16 == 2:
		var player = Game.player_ref
		if player and is_instance_valid(player):
			fire_shot(player.global_position - global_position, 220.0)


# The banner waits for the first hit: on the way in it would be gone long before the first pop.
func announce_trick() -> void:
	pass


func take_damage(amount: float, judgement: int = -1):
	if trained and not is_mini and not is_dead:
		MouseTricks.announce(source_name())
	super(amount, judgement)


func _mini_beat() -> void:
	if dash_beat < 0:
		if beats_alive < aim_beat:
			return
		var player = Game.player_ref
		if player and is_instance_valid(player):
			dash_direction = (player.global_position - global_position).normalized()
		mini_velocity = Vector2.ZERO
		dash_beat = beats_alive + Game.warning_beats(1)
		telegraph()
		_show_dash_line()
		Conductor.track_started.connect(_on_track_started)
	elif beats_alive == dash_beat:
		_drop_dash_line()
		mini_velocity = dash_direction * MINI_DASH_SPEED


# A new song (the boss's) starts with a beat right away: it doesn't count as the beat of warning.
func _on_track_started(_track: String) -> void:
	if beats_alive < dash_beat:
		dash_beat += 1


func _show_dash_line() -> void:
	dash_line = Line2D.new()
	dash_line.top_level = true   # (the mini is scaled down, the line isn't)
	dash_line.points = [global_position, global_position + dash_direction * 1500.0]
	dash_line.width = 3.0
	dash_line.default_color = EnemyBeam.COLOR
	dash_line.z_index = 15
	add_child(dash_line)
	var blink = dash_line.create_tween().set_loops()   # as EnemyBeam's line
	blink.tween_property(dash_line, "modulate:a", 0.25, 0.0).set_delay(1.0 / 12.0)
	blink.tween_property(dash_line, "modulate:a", 0.7, 0.0).set_delay(1.0 / 12.0)


func _drop_dash_line() -> void:
	if is_instance_valid(dash_line):
		dash_line.queue_free()
	dash_line = null


func die():
	_drop_dash_line()
	if not is_dead and not is_mini:
		if trained:
			MouseTricks.announce(source_name())   # (popped by ramming the cat, never hit)
		for i in (1 if Game.assist > 0 else MINIS):   # beginner care: one mini when assisted
			var m = SPLIT_SCENE.instantiate()
			m.is_mini = true
			m.trained = trained
			m.aim_beat = 1 + i
			m.drops = false
			m.max_health = 1
			m.score_value = 50
			m.position = global_position + Vector2(0, -20 + 40 * i)
			m.mini_velocity = Vector2(-1.0, -0.6 + 1.2 * i).normalized() * MINI_SPEED
			m.scale = Vector2(0.6, 0.6)
			get_tree().current_scene.add_child.call_deferred(m)
	super()


func is_off_screen_left() -> bool:
	if dash_beat >= 0 and global_position.x > Game.SCREEN.end.x + 80:
		return true   # dashed at a cat on its right (others may have popped out there, on their way in)
	return global_position.x < -80 or global_position.y < -80 or global_position.y > 800
