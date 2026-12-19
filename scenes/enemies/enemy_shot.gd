extends Area2D

class_name EnemyShot

# Enemy bullets. Playtest 3 ("Touhou-like"): three readable kinds and bullets that change
# mid-flight.
#   CANDY - the standard round bullet.
#   RICE  - a small grain that points where it flies; tight streams and spirals.
#   ORB   - a big, slow bubble (bigger hitbox, easy to see).
# Freeze-and-scatter: stop after `stop_after` seconds, hold for `stop_for`, then fly off at
# `then_speed` - aimed at the cat (then_aim) or turned by `then_turn` radians.
# GRAZE: passing within GRAZE_RADIUS of the cat's core without hitting it counts once per bullet
# (Game.graze: points, and cheese when it happens on the beat).

enum Kind { CANDY, RICE, ORB }
const TEXTURES = {
	Kind.CANDY: preload("res://Art/Generated/enemy_shot.png"),
	Kind.RICE: preload("res://Art/Generated/shot_rice.png"),
	Kind.ORB: preload("res://Art/Generated/shot_orb.png"),
}
const TEXTURE = preload("res://Art/Generated/enemy_shot.png")
const SPRITE_SCALE = 2.2   # v0.12 playtest: bullets crowded the screen (was 3.0)
const HIT_RADIUS = {Kind.CANDY: 5.0, Kind.RICE: 4.0, Kind.ORB: 9.0}
const GRAZE_RADIUS = 30.0
const BOUNDS = Rect2(-40, -40, 1360, 800)   # Game.SCREEN grown by 40 (precomputed)

var velocity: Vector2
var volley = ""   # shots fired together share this (simulated players read a volley as one pattern)
var source: String = ""   # backlog 0.D5: what fired it ("gunner", "frostbite.curtain"), for the bot death causes
var kind = Kind.CANDY
var stop_after = -1.0
var stop_for = 0.0
var then_speed = 0.0
var then_aim = false
var then_turn = 0.0
var age = 0.0
var grazed = false
# Boss bullets PULSE with the music (playtest 5: "tie patterns to the music"): they surge right
# after every beat and glide before the next (average speed unchanged), and swell on the beat.
var pulse = false
# Beat-Bomber bombs: burst_ring > 0 -> on the next downbeat the bomb bursts into that many rice.
var burst_ring = 0
# Pattern-diversity pass (danmaku building blocks, generic - no franchise patterns copied):
var curve = 0.0        # radians/s the bullet's heading turns (curving "butterfly" streams)
var accel = 0.0        # px/s^2 along its heading (slow start, then fast: "galaxy" spirals)
var max_speed = 380.0
var bounces = 0        # times it bounces off the top/bottom edge
var split = 0          # >0: on the next off-beat hi-hat it splits into this many rice
var windy = false      # SUMMIT WINDS (PlanetTwists): the gust pushes it up or down
# Backlog 0.D5 step 3: a boss melody note (Boss.staff_note) is tinted lilac like the stave lines
# and drawn with a stem and a flag, so it reads as a note flying straight along its line.
var note = false
const NOTE_TINT = Color(0.8, 0.9, 1.25)
const NOTE_STEM = Color(0.85, 0.78, 1.0, 0.95)
# Backlog H1 (owner playtest 2026-11-30: "the ice boss fires icicles"): a boss's bullets wear its
# family's look (`skin`, set by Boss.shot_skin() before the shot enters the tree). Only the picture
# changes: each themed sprite has the same size and rough shape as the plain one of its kind, so
# the kind's HIT_RADIUS, speed, count and graze are exactly as before. Melody notes and the high
# contrast mode keep the plain look. Made by tools/gen_boss_shots.py.
const SKINS = {
	"gear": [preload("res://Art/Generated/shot_gear_candy.png"), preload("res://Art/Generated/shot_gear_rice.png"), preload("res://Art/Generated/shot_gear_orb.png")],
	"cheese": [preload("res://Art/Generated/shot_cheese_candy.png"), preload("res://Art/Generated/shot_cheese_rice.png"), preload("res://Art/Generated/shot_cheese_orb.png")],
	"royal": [preload("res://Art/Generated/shot_royal_candy.png"), preload("res://Art/Generated/shot_royal_rice.png"), preload("res://Art/Generated/shot_royal_orb.png")],
	"gym": [preload("res://Art/Generated/shot_gym_candy.png"), preload("res://Art/Generated/shot_gym_rice.png"), preload("res://Art/Generated/shot_gym_orb.png")],
	"ice": [preload("res://Art/Generated/shot_ice_candy.png"), preload("res://Art/Generated/shot_ice_rice.png"), preload("res://Art/Generated/shot_ice_orb.png")],
	"disco": [preload("res://Art/Generated/shot_disco_candy.png"), preload("res://Art/Generated/shot_disco_rice.png"), preload("res://Art/Generated/shot_disco_orb.png")],
}
# Round themed bullets that turn (radians per second; rice already points where it flies). They
# turn in the same beat surge as pulsing bullets move, so gears and records tick with the music.
const SKIN_SPIN = {
	"gear": [3.0, 0.0, -2.0],
	"gym": [4.0, 0.0, 0.0],
	"ice": [1.5, 0.0, 0.0],
	"disco": [0.0, 0.0, 4.0],
}
var skin: String = ""
var spin = 0.0
var sprite: Sprite2D


static func create(at: Vector2, direction: Vector2, speed: float, shot_kind: Kind = Kind.CANDY) -> EnemyShot:
	var shot = EnemyShot.new()
	shot.position = at
	shot.velocity = direction.normalized() * speed
	shot.kind = shot_kind
	return shot


# Freeze-and-scatter setup (returns self for chaining).
func freeze(after: float, hold: float, speed: float, aim: bool = true, turn: float = 0.0) -> EnemyShot:
	stop_after = after
	stop_for = hold
	then_speed = speed
	then_aim = aim
	then_turn = turn
	return self


func _ready():
	add_to_group("enemy_shots")
	collision_layer = Game.LAYER_ENEMY_SHOT
	collision_mask = 0
	monitoring = false   # the cat's hitbox detects bullets; bullets never need to scan (perf)
	sprite = Sprite2D.new()
	sprite.texture = TEXTURES[kind]
	sprite.scale = Vector2.ONE * SPRITE_SCALE
	if themed():
		sprite.texture = SKINS[skin][kind]
		spin = SKIN_SPIN.get(skin, [0.0, 0.0, 0.0])[kind]
	if Game.high_contrast:
		# colour-blind friendly: every enemy bullet bright yellow-white, slightly bigger
		sprite.self_modulate = Color(1.6, 1.6, 0.4)
		sprite.scale *= 1.15
	elif note:
		sprite.self_modulate = NOTE_TINT
	add_child(sprite)
	var shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = HIT_RADIUS[kind]   # smaller than the sprite: near-misses that look like misses are misses
	shape.shape = circle
	add_child(shape)
	_face()
	if burst_ring > 0:
		sprite.modulate = Color(0.6, 0.55, 0.8)
		Conductor.bar.connect(_burst)
	if split > 0:
		sprite.modulate = Color(1.3, 1.1, 0.7)
		Conductor.eighth.connect(_split)


# The shot wears its boss's look (backlog H1): not for melody notes or in high contrast mode.
func themed() -> bool:
	return SKINS.has(skin) and not note and not Game.high_contrast


func _split(n: int):
	if n % 2 == 0 or age < 0.2 or not is_inside_tree() or is_queued_for_deletion():
		return
	var base = velocity.angle()
	for i in split:
		var shot = EnemyShot.create(global_position, Vector2.from_angle(base + TAU * i / split + PI / split), 160.0 * Game.shot_speed_factor(), Kind.RICE)
		shot.pulse = true
		shot.source = source
		shot.skin = skin
		get_tree().current_scene.add_child(shot)
	queue_free()


func _burst(_n: int):
	if not is_inside_tree() or is_queued_for_deletion():
		return
	for i in burst_ring:
		var shot = EnemyShot.create(global_position, Vector2.from_angle(TAU * i / burst_ring), 170.0 * Game.shot_speed_factor(), Kind.RICE)
		shot.pulse = true
		shot.source = source
		shot.skin = skin
		get_tree().current_scene.add_child(shot)
	Game.shake(4.0)
	queue_free()


# A note's stem and flag (drawn behind the bullet sprite; the hitbox is the round head only).
func _draw():
	if not note:
		return
	var color = Color(1, 1, 0.5) if Game.high_contrast else NOTE_STEM
	draw_line(Vector2(7, 1), Vector2(7, -16), color, 2.0)
	draw_line(Vector2(7, -16), Vector2(12, -11), color, 2.0)


func _face():
	if kind == Kind.RICE and velocity.length() > 1.0:
		rotation = velocity.angle()


func _physics_process(delta):
	age += delta
	if spin != 0.0:
		var p = 1.0 - Conductor.frame_phase if pulse else 0.5
		sprite.rotation += spin * (0.7 + 0.9 * p * p) * delta
	if stop_after >= 0.0 and age >= stop_after:
		if age < stop_after + stop_for:
			# frozen: shiver a little so it reads as "about to go"
			sprite.position = Vector2(randf_range(-1, 1), randf_range(-1, 1))
			_check_graze()
			return
		sprite.position = Vector2.ZERO
		var dir = velocity.normalized() if velocity.length() > 1.0 else Vector2.LEFT
		if then_aim:
			var player = Game.player_ref
			if player and is_instance_valid(player):
				dir = (player.global_position - global_position).normalized()
		velocity = dir.rotated(then_turn) * then_speed * Game.shot_speed_factor()
		stop_after = -1.0
		_face()
	if curve != 0.0:
		velocity = velocity.rotated(curve * delta)
		_face()
	if accel != 0.0 and velocity.length() < max_speed:
		velocity += velocity.normalized() * accel * delta
	if windy and Game.twist == "winds":
		velocity.y += Game.twist_flow * PlanetTwists.WIND * delta
		_face()
	if bounces > 0 and ((position.y < 16.0 and velocity.y < 0.0) or (position.y > 704.0 and velocity.y > 0.0)):
		velocity.y = -velocity.y
		bounces -= 1
		_face()
	if pulse:
		var p = 1.0 - Conductor.frame_phase
		position += velocity * (0.7 + 0.9 * p * p) * delta
		sprite.scale = Vector2.ONE * SPRITE_SCALE * (1.0 + 0.3 * p * p * p)
	else:
		position += velocity * delta
	_check_graze()
	if not BOUNDS.has_point(position):
		queue_free()


func _check_graze():
	if grazed or not Game.player_alive:
		return
	var r = GRAZE_RADIUS * (1.3 if Game.challenge == 2 else 1.0)
	if position.distance_squared_to(Game.player_core) < r * r:
		grazed = true
		Game.graze(global_position)
