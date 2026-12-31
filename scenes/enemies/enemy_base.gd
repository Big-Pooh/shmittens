extends Area2D

class_name EnemyBase

# Shared enemy behaviour: health, hit flash, score, drops, death, and the common movement frame:
#   - if slot_position is set, the enemy first flies there (entry), then
#   - _behave(delta) runs every physics frame and on_beat(n) on every music beat.
# Subclasses override _behave / on_beat. Enemy scenes put a Sprite2D named "Sprite2D" and a
# CollisionShape2D under the root.

signal died(enemy: EnemyBase)

@export var max_health = 3
@export var score_value = 100
# Drops are decided by the shot that kills (no randomness):
#   PERFECT click -> 2 cheese, GOOD click -> 1 cheese,
#   anything else (off-beat, held fire, skills) -> every Nth such kill drops 1 cheese (Game).
@export var drops = true
var death_sound: String = "explode"

const ENTRY_SPEED = 420.0

@onready var sprite: Sprite2D = $Sprite2D

var slot_position = Vector2.INF   # where to fly in to; INF = no entry phase
var entering = false
var beats_alive = 0               # beats since the entry finished
# set-piece entry (FormationEntries): "" = fly straight to the slot
var entry_kind: String = ""
var entry_from: Vector2 = Vector2.ZERO
var entry_ctrl: Vector2 = Vector2.ZERO
var entry_phase: float = 0.0
var entry_t: float = 0.0
var entry_seconds: float = 1.0
# live formation move after landing (FormationMoves): "" = none
var form_kind: String = ""
var form_vec: Vector2 = Vector2.ZERO
var form_phase: float = 0.0
var form_steps: int = 0
var form_limit: float = 0.0       # pincer: how far the rows may close in
var form_clock: Dictionary = {}   # shared by the whole group
var _move_tween: Tween
var _move_applied: Vector2 = Vector2.ZERO
var _move_target: Vector2 = Vector2.ZERO
var last_hit_judgement = -1       # Conductor.Judgement of the latest hit, -1 = not a judged click

var health: float
var is_dead = false


func _ready():
	add_to_group("enemies")
	collision_layer = Game.LAYER_ENEMY
	collision_mask = 0
	if not tutorial_exempt() and not is_spare:
		max_health *= Game.rank_health(self is Boss)
		if not self is Boss:
			max_health *= 1.0 - Game.ASSIST_HEALTH_CARE * mini(Game.assist, Game.ASSIST_HEALTH_CARE_MAX)   # beginner care after a game over
	if not tutorial_exempt() and not self is Boss and not is_spare and Game.elite_every() > 0:
		Game.elite_counter += 1
		if Game.elite_counter % Game.elite_every() == 0:
			_make_elite()
	if (self is ShieldMouse or self is Turret) and not tutorial_exempt():
		Game.suggest_spread()
	health = max_health
	entering = slot_position != Vector2.INF
	Conductor.beat.connect(_on_conductor_beat)
	Conductor.beat.connect(_anim_beat)
	if Game.twist == "double_time" and not self is Boss:
		Conductor.eighth.connect(_double_time_eighth)
	_load_anim_frames()
	if trained and sprite:
		band = MouseTricks.make_band(sprite)
		sprite.add_child(band)
		if entry_kind == "":
			announce_trick()   # set-piece entries take a bar or more: when they land


# MICE THAT LEARN (MouseTricks): this mouse knows its second trick and wears the red headband. Set before
# it enters the tree; every kind listed in MouseTricks.HINTS acts on it.
var trained: bool = false
var band: Sprite2D


# The banner that says what the headband means, as the mouse comes in (splitters: later, see there).
func announce_trick() -> void:
	MouseTricks.announce(source_name())


# A trained mouse's little pop-up ("PSYCH!"). A whole group at once says it once.
static var _said: Dictionary = {}   # text -> the frame it was last said in

func _say(text: String) -> void:
	if _said.get(text, -1) == Engine.get_process_frames():
		return
	_said[text] = Engine.get_process_frames()
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", MouseTricks.BAND_COLOR)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.position = Vector2(-38, -62)
	label.z_index = 45   # over the other mice, like the other pop-ups
	add_child(label)
	var tween = label.create_tween()
	tween.tween_property(label, "position:y", -76.0, Conductor.seconds_per_beat * 0.9)
	tween.tween_callback(label.queue_free)


# SPRINT 2 animation: every character has a blink/bob frame (<sprite>_b.png); frames swap on
# every beat so the whole cast bobs to the music.
var _frame_a: Texture2D
var _frame_b: Texture2D

func _load_anim_frames():
	if sprite == null or sprite.texture == null:
		return
	_frame_a = sprite.texture
	var alt = _frame_a.resource_path.replace(".png", "_b.png")
	if alt != _frame_a.resource_path and ResourceLoader.exists(alt):
		_frame_b = load(alt)


var _base_scale = Vector2.ZERO

func _anim_beat(n: int):
	if is_dead or not is_inside_tree() or sprite == null:
		return
	if _frame_b != null:
		sprite.texture = _frame_b if n % 2 == 1 else _frame_a
	if band:
		band.texture = MouseTricks.BAND_B if n % 2 == 1 else MouseTricks.BAND
	# v0.12 playtest: "it didn't look like they're dancing" -> squash & stretch + a side-to-side
	# sway on every beat (bosses get a gentler version)
	if _base_scale == Vector2.ZERO:
		_base_scale = sprite.scale
	var k = 0.06 if self is Boss else 0.16
	sprite.scale = _base_scale * Vector2(1.0 + k, 1.0 - k)
	sprite.rotation = (0.05 if self is Boss else 0.16) * (1 if n % 2 == 0 else -1)
	var tw = create_tween().set_parallel()
	tw.tween_property(sprite, "scale", _base_scale, Conductor.seconds_per_beat * 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(sprite, "rotation", 0.0, Conductor.seconds_per_beat * 0.9).set_trans(Tween.TRANS_SINE)


func tutorial_exempt() -> bool:
	return Game.tutorial_mode


func _physics_process(delta):
	if is_dead:
		return
	if entering:
		if entry_kind != "":
			if FormationEntries.step(self, delta):
				position = slot_position
				entering = false
			return
		position = position.move_toward(slot_position, ENTRY_SPEED * delta)
		if position.is_equal_approx(slot_position):
			entering = false
		return
	_behave(delta)
	if is_off_screen_left():
		queue_free()


func _on_conductor_beat(n: int):
	if entering or is_dead or not is_inside_tree():
		return
	beats_alive += 1
	if beats_alive == 1 and trained and entry_kind != "":
		announce_trick()
	if beats_alive == 1 and entry_kind != "":
		telegraph()   # after a set-piece entry the first beat is always a warning, never a shot
		return
	if Game.twist == "gains" and not self is Boss and beats_alive == PlanetTwists.gains_beats():
		flex()
	_finish_move()   # a move still running (slow motion) lands before this beat's own step
	on_beat(n)
	if is_dead:
		return
	var move = FormationMoves.move_for_beat(self, n)
	if move != Vector2.ZERO:
		_play_move(move)


# Plays a formation move on the off-beat, added on top of the mouse's own movement.
func _play_move(delta: Vector2):
	_finish_move()
	_move_applied = Vector2.ZERO
	_move_target = delta
	var spb = Conductor.seconds_per_beat
	_move_tween = create_tween()
	_move_tween.tween_interval(spb * 0.5)
	_move_tween.tween_method(_apply_move, Vector2.ZERO, delta, spb * FormationMoves.MOVE_SHARE).set_trans(Tween.TRANS_SINE)


func _finish_move():
	if _move_tween and _move_tween.is_valid():
		_move_tween.kill()
		position += _move_target - _move_applied
		_move_applied = _move_target


func _apply_move(v: Vector2):
	position += v - _move_applied
	_move_applied = v


# NEON NIBBLE's DOUBLE TIME: in a double-time bar the mice also attack on every off-beat 8th
# (that beat's attack again; offbeat_repeat tells subclasses to skip steps and telegraphs).
var offbeat_repeat = false
var is_spare = false   # Mousetronica's ASSEMBLY LINE spare mice (PlanetTwists.create_spare)

func _double_time_eighth(n: int):
	# (beats_alive: mice that just landed attack on no off-beat before their first warning)
	if n % 2 == 0 or not Game.twist_double or entering or beats_alive < 2 or is_dead or not is_inside_tree():
		return
	offbeat_repeat = true
	on_beat(n / 2)
	offbeat_repeat = false


# FLEXOR's GAINS DAY: a mouse left alive for 2 bars flexes once and gets tougher.
var flexed = false

func flex():
	if flexed or is_dead:
		return
	flexed = true
	var bonus = max_health * PlanetTwists.GAINS_HEALTH
	max_health += bonus
	health += bonus
	if _base_scale == Vector2.ZERO and sprite:
		_base_scale = sprite.scale
	_base_scale *= 1.2
	if sprite:
		sprite.scale = _base_scale
		sprite.self_modulate = sprite.self_modulate * Color(1.15, 0.85, 0.85)
	_flash(Color(2.5, 1.0, 0.6))
	if Game._flex_ping_frame != Engine.get_physics_frames():
		Game._flex_ping_frame = Engine.get_physics_frames()   # a whole formation flexing = one ping
		Sfx.play("armor_ping", -12.0)
	Game.track("flexes")


# Override: per-frame movement after the entry.
func _behave(_delta: float):
	pass


# Override: what to do on each beat (n = beat number since the track started).
func on_beat(_n: int):
	pass


# Called by player shots with the shot's travel direction and timing judgement
# (shield mice use both; -1 = held/auto shot).
func take_hit(amount: float, _direction: Vector2, judgement: int = -1):
	take_damage(amount, judgement)


# Skills call this (bosses override it for beat armour).
# spell: "shockwave" (circle), "laser" (line), "lightning" (zigzag), "" (bomb / other)
func take_skill_damage(amount: float, _spell: String = ""):
	Game.track("spell_hits")
	take_damage(amount)


func take_damage(amount: float, judgement: int = -1):
	if is_dead:
		return
	last_hit_judgement = judgement
	health -= amount
	if health <= 0:
		die()
	else:
		Sfx.play("hit", -6.0)
		_flash()


func die():
	if is_dead:
		return
	is_dead = true
	Game.add_score(score_value)
	Sfx.play(death_sound, -4.0)
	if is_elite:
		Game.track("elites")
		_elite_burst.call_deferred()
	_explode()
	_drop()
	died.emit(self)
	set_deferred("monitorable", false)
	var tween = create_tween().set_parallel()
	tween.tween_property(sprite, "scale", sprite.scale * 1.6, 0.18)
	tween.tween_property(sprite, "modulate", Color(1.6, 0.9, 1.4, 0.0), 0.18)
	tween.chain().tween_callback(queue_free)


var is_elite = false
const CROWN = preload("res://Art/Generated/hat_crown.png")

func _make_elite():
	is_elite = true
	max_health *= 2.0
	score_value *= 3
	if sprite:
		sprite.self_modulate = Color(1.25, 0.92, 1.2)
		var crown = Sprite2D.new()
		crown.texture = CROWN
		crown.position = Vector2(0, -sprite.texture.get_height() / 2.0 - 2)
		sprite.add_child(crown)


func _elite_burst():
	if not is_inside_tree() or Game.assist >= 2 or Game.safe_phase:
		return
	for i in 6:
		var shot = EnemyShot.create(global_position, Vector2.from_angle(TAU * i / 6.0 + 0.3), 120.0 * Game.shot_speed_factor(), EnemyShot.Kind.RICE)
		shot.source = source_name() + ".elite"
		PlanetTwists.apply_to_shot(shot)
		get_tree().current_scene.add_child(shot)


# Debris burst; bosses raise explosion_amount.
var explosion_amount = 14

func _explode():
	var particles = CPUParticles2D.new()
	particles.position = global_position
	particles.one_shot = true
	particles.explosiveness = 1.0
	particles.amount = explosion_amount
	particles.lifetime = 0.5
	particles.spread = 180.0
	particles.gravity = Vector2.ZERO
	particles.initial_velocity_min = 80.0
	particles.initial_velocity_max = 260.0 + explosion_amount * 2.0
	particles.scale_amount_min = 3.0
	particles.scale_amount_max = 6.0
	# v0.12 playtest: a big PINK POOF cloud (puffs + sparkles) instead of debris
	var ramp = Gradient.new()
	ramp.set_color(0, Color(1, 0.85, 0.95))
	ramp.add_point(0.5, Color(1, 0.55, 0.8, 0.9))
	ramp.set_color(1, Color(1, 0.7, 0.9, 0))
	particles.color_ramp = ramp
	particles.emitting = true
	get_tree().current_scene.add_child.call_deferred(particles)
	get_tree().current_scene.add_child.call_deferred(PinkPoof.create(global_position, 1.0 + explosion_amount / 40.0))
	get_tree().create_timer(1.0).timeout.connect(particles.queue_free)


func _flash(color := Color(3, 3, 3)):
	if Game.reduce_effects:
		color = Color(1.5, 1.5, 1.5)
	sprite.modulate = color
	create_tween().tween_property(sprite, "modulate", Color.WHITE, 0.12)


# Visual warning one beat before an attack.
func telegraph():
	if offbeat_repeat:
		return
	_flash(Color(2.5, 1.2, 0.4))


func _drop():
	if not drops:
		return
	var cheese = 0
	match last_hit_judgement:
		Conductor.Judgement.PERFECT:
			cheese = 2
		Conductor.Judgement.GOOD:
			cheese = 1
		_:
			cheese = 1 if Game.register_plain_kill() else 0
	for i in cheese:
		# deferred: we may be inside a physics callback here
		var pickup = Pickup.create(Pickup.Type.CHEESE, global_position + Vector2(i * 18, i * -14))
		get_tree().current_scene.add_child.call_deferred(pickup)


func fire_shot(direction: Vector2, speed: float = 320.0, kind: int = 0) -> EnemyShot:
	return launch(EnemyShot.create(global_position + direction.normalized() * 24, direction, speed * Game.shot_speed_factor(), kind))


# Sends off a shot made by this enemy, under its name and with the planet's twist (not on a bomb that is
# aimed at a spot).
func launch(shot: EnemyShot, twisted: bool = true) -> EnemyShot:
	shot.volley = "%d:%d" % [get_instance_id(), Engine.get_physics_frames()]
	shot.source = shot_source()
	shot.skin = shot_skin()
	if twisted and not self is Boss:
		PlanetTwists.apply_to_shot(shot)
	get_tree().current_scene.add_child(shot)
	Sfx.play("enemy_shoot", -10.0)
	return shot


# backlog 0.D5: names for the bot death causes. source_name() is the enemy's script ("gunner",
# "frostbite"); shot_source() is what its shots are called (bosses add the pattern).
var _source_name: String = ""

# Backlog H1: the look this enemy's bullets wear (EnemyShot.SKINS); mice keep the plain bullets.
func shot_skin() -> String:
	return ""


func source_name() -> String:
	if _source_name == "":
		_source_name = get_script().resource_path.get_file().get_basename()
	return _source_name


func shot_source() -> String:
	return source_name()


func is_off_screen_left() -> bool:
	return global_position.x < Game.SCREEN.position.x - 80
