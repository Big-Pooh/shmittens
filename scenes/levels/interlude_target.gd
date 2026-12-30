extends EnemyBase

class_name InterludeTarget

# A harmless, silly target in an INTERLUDE (cheese wheels, conga dancers, flying socks...).
# It never shoots; popping it gives points (and cheese for cheese wheels).

var vel = Vector2.ZERO
var spin = 0.0
var conga = false      # follows a wavy conga path
var base_y = 0.0
var cheese = 0
var quip = ""
var hat: Texture2D
var fall = 0.0                 # popcorn: pulled down again (px/s²)
var sway = 0.0                 # big bubbles: px to either side
var slows = false              # small bubbles: thrown apart, then they only float up
var peek_seconds = 0.0         # hide and squeak: how long it looks out of its box
var inside: Texture2D          # drawn in the middle of it (a duck in a bubble)
var small_puff = false         # corn and bubbles: so that what comes out of them shows
var turns_into: Texture2D      # what flies off when it pops: harmless, only to look at
var age = 0.0
var base_x = 0.0


static func make(tex: Texture2D, at: Vector2, velocity: Vector2, k_scale: float = 3.0) -> InterludeTarget:
	var e = InterludeTarget.new()
	var sp = Sprite2D.new()
	sp.name = "Sprite2D"
	sp.texture = tex
	sp.scale = Vector2.ONE * k_scale
	e.add_child(sp)
	var cs = CollisionShape2D.new()
	var sh = CircleShape2D.new()
	sh.radius = max(tex.get_width(), tex.get_height()) * k_scale * 0.45
	cs.shape = sh
	e.add_child(cs)
	e.position = at
	e.vel = velocity
	e.max_health = 1
	e.score_value = 250
	e.drops = false
	return e


func tutorial_exempt() -> bool:
	return true   # no rank / elite scaling: interludes are a breather


func _ready():
	super()
	add_to_group("interlude")
	base_x = position.x
	base_y = position.y
	if inside:
		var i = Sprite2D.new()
		i.texture = inside
		i.scale = Vector2.ONE * 0.65
		sprite.add_child(i)
	if hat:
		var h = Sprite2D.new()
		h.texture = hat
		h.position = Vector2(-2, -sprite.texture.get_height() / 2.0 - 2)
		sprite.add_child(h)


func _anim_beat(n: int):
	if spin == 0.0:
		super(n)


func _behave(delta):
	age += delta
	vel.y += fall * delta
	if slows:
		vel.x *= exp(-2.5 * delta)
	position += vel * delta
	if slows:
		position.x = clampf(position.x, 40.0, 1240.0)
	if sway != 0.0:
		position.x = base_x + sin(age * TAU / (4.0 * Conductor.seconds_per_beat)) * sway   # once a bar
	if peek_seconds > 0.0:
		_peek()
	if conga:
		position.y = base_y + sin(position.x * 0.011) * 130.0
	if spin != 0.0:
		sprite.rotation += spin * delta
	if position.y > 800 or position.y < -120:
		queue_free()


# Up out of the box in a moment, a look around, and down again.
const PEEK_HEIGHT = 62.0
const PEEK_MOVE_SECONDS = 0.12

func _peek():
	var out = minf(age, peek_seconds - age) / PEEK_MOVE_SECONDS
	position.y = base_y - PEEK_HEIGHT * smoothstep(0.0, 1.0, out)
	if age >= peek_seconds:
		Interlude.pop_text(get_tree().current_scene, "HEE HEE!", global_position, Color(0.8, 0.8, 0.95))
		queue_free()


func _explode():
	if small_puff:
		get_tree().current_scene.add_child.call_deferred(PinkPoof.create(global_position, 0.45))
	else:
		super()


# The popcorn or the freed duck: tumbles away and fades.
func _fly_off():
	var s = Sprite2D.new()
	s.texture = turns_into
	s.scale = Vector2.ONE * 3.0
	s.position = global_position
	s.z_index = 21   # in front of the puff (PinkPoof: 20)
	get_tree().current_scene.add_child.call_deferred(s)
	var tw = s.create_tween().set_parallel()
	tw.tween_property(s, "position", s.position + Vector2(-60, -110), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "rotation", -1.2, 0.9)
	tw.tween_property(s, "modulate:a", 0.0, 0.4).set_delay(0.5)
	tw.chain().tween_callback(s.queue_free)


func die():
	if is_dead:
		return
	if turns_into:
		_fly_off()
	for i in cheese:
		get_tree().current_scene.add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, global_position + Vector2(i * 16, -i * 12)))
	if quip != "":
		Interlude.pop_text(get_tree().current_scene, quip, global_position)
	super()
