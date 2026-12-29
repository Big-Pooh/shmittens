extends Node2D

class_name YarnBall

# THE BIG ONE (a ZOOMIES RUN treat, see gun.gd): a giant ball of yarn that rolls through everything.
# It hits each mouse once (as a GOOD hit, so plates and beat armour feel it) and erases enemy bullets.

const TEXTURE = preload("res://Art/Generated/yarn.png")
const SPEED = 620.0
const RADIUS = 46.0
const DAMAGE = 5.0
const MOUSE_RADIUS = 20.0

var velocity: Vector2 = Vector2.RIGHT * SPEED
var already_hit: Dictionary = {}
var sprite: Sprite2D


static func create(at: Vector2, direction: Vector2) -> YarnBall:
	var ball = YarnBall.new()
	ball.position = at
	ball.velocity = (direction.normalized() if direction.length() > 1.0 else Vector2.RIGHT) * SPEED
	return ball


func _ready():
	z_index = 15
	sprite = Sprite2D.new()
	sprite.texture = TEXTURE
	sprite.scale = Vector2.ONE * (RADIUS * 2.0 / TEXTURE.get_width())
	add_child(sprite)
	Sfx.play_in_key("chain_1", -8.0)
	Game.track("big_ones")


func _physics_process(delta):
	position += velocity * delta
	sprite.rotation += SPEED / RADIUS * delta * (1.0 if velocity.x >= 0.0 else -1.0)
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_dead or already_hit.has(enemy):
			continue
		var reach = RADIUS + (enemy.hit_radius if enemy is Boss else MOUSE_RADIUS)
		if enemy.global_position.distance_squared_to(global_position) <= reach * reach:
			already_hit[enemy] = true
			enemy.take_hit(DAMAGE, velocity, Conductor.Judgement.GOOD)
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		if shot.global_position.distance_squared_to(global_position) <= RADIUS * RADIUS:
			shot.queue_free()
	if not Game.SCREEN.grow(RADIUS + 20.0).has_point(position):
		queue_free()
