extends EnemyBase

class_name Bomber

# Beat-Bomber mouse (content pass): floats along under a balloon and, every other bar, drops a
# slow cartoon bomb. The bomb BURSTS on the next downbeat into a ring of rice - you hear it
# coming, so get clear before the "one".
# TRAINED (MouseTricks): it throws the bomb at the spot where the cat is, marked by a red target
# (LobbedBomb). It lands and bursts there on the same "one".

const DRIFT = 20.0
const RING = 8

var second: bool = false   # trained: throws on the other bar (MouseTricks)


func _behave(delta):
	position.x -= DRIFT * delta


func on_beat(n: int):
	if second:
		n -= Conductor.BEATS_PER_BAR
	if n < 0 or n % 8 != 0:
		return
	if Game.assist > 0 and (n / 8) % 2 == 1:
		return
	if trained:
		var player = Game.player_ref
		var spot: Vector2 = player.global_position if player and is_instance_valid(player) else Vector2(200, 360)
		launch(LobbedBomb.throw_at(global_position + Vector2(-10, 20), spot, Boss.dense(RING)), false)
		return
	var bomb = EnemyShot.create(global_position + Vector2(-10, 20), Vector2(-0.6, 1.0), 70.0 * Game.shot_speed_factor(), EnemyShot.Kind.ORB)
	bomb.burst_ring = Boss.dense(RING)
	bomb.source = shot_source()
	PlanetTwists.apply_to_shot(bomb)
	get_tree().current_scene.add_child(bomb)
	Sfx.play("enemy_shoot", -8.0)


func shot_source() -> String:
	return "bomber.lob" if trained else super()
