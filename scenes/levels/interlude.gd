extends Node2D

class_name Interlude

# INTERLUDES (v0.12 playtest, MANDATORY: "funny interludes like in chicken invaders, still
# playable" + "give the player some chances to rest while travelling between planets").
# Between two planets the cat flies through a short silly scene: nothing can hurt her (safe
# phase), the music is calm, and there are goofy things to pop for bonus points.
# Six scenes take turns (backlog 5), so of a story's seven trips only the last repeats one. Every other
# scene plays by a rule of its own:
#   peekaboo - mice peek out of boxes; the box wiggles a beat before
#   popcorn  - kernels jump, highest on the beat; one that pops sets off its neighbours
#   bubbles  - a big bubble splits into two small ones
# Pop EVERYTHING for a big "PERFECT INTERLUDE" bonus. Deterministic (no randomness).

const BARS = 8
const BEATS = BARS * 4 - 4         # what a trip really lasts: the runner counts its first downbeat as a bar
const SPAWN_BEATS = BARS * 4 - 8   # the last beats stay empty so everything leaves the screen
const KINDS = ["cheese", "peekaboo", "conga", "popcorn", "laundry", "bubbles"]
const TITLES = {
	"cheese": "CHEESE METEOR SHOWER!",
	"conga": "MOUSE CONGA NIGHT!",
	"laundry": "SPACE LAUNDRY DAY!",
	"peekaboo": "HIDE AND SQUEAK!",
	"popcorn": "SPACE POPCORN!",
	"bubbles": "RUBBER DUCK BATH DAY!",
}
const SAFE_TEXT = "\nNothing can hurt you. Your combo waits for the next planet.\nPop everything for a big bonus!"
const SUBTITLES = {
	"cheese": "A cheese wheel storm! Shoot them for cheese." + SAFE_TEXT,
	"conga": "Sho's goons are on their night off. Pop the party animals!" + SAFE_TEXT,
	"laundry": "Someone's laundry escaped their ship. Pop the socks!" + SAFE_TEXT,
	"peekaboo": "Mice are hiding in the boxes. A box wiggles? Shoot whoever pops out!" + SAFE_TEXT,
	"popcorn": "Shoot the corn: one pop sets off the next. It's cheese flavour!" + SAFE_TEXT,
	"bubbles": "Pop the bubbles and free the ducks. Big ones split in two!" + SAFE_TEXT,
}
const ALL_BONUS = 5000
const CHEESE_WHEEL = preload("res://Art/Generated/cheese_wheel.png")
const SOCK = preload("res://Art/Generated/sock.png")
const DUCK = preload("res://Art/Generated/rubber_duck.png")
const GRUNT = preload("res://Art/Generated/grunt.png")
const PARTY_HAT = preload("res://Art/Generated/hat_party.png")
const BOX = preload("res://Art/Generated/cardboard_box.png")
const KERNEL = preload("res://Art/Generated/corn_kernel.png")
const POPCORN = preload("res://Art/Generated/popcorn.png")
const BUBBLE = preload("res://Art/Generated/bubble.png")

var kind = "cheese"
var beats = 0
var total = 0
var popped = 0
var finished = false
var targets: Array = []   # every target of this trip, popped or not


static func create(index: int) -> Interlude:
	var i = Interlude.new()
	i.kind = KINDS[index % KINDS.size()]
	return i


func _ready():
	name = "Interlude"
	Conductor.beat.connect(_on_beat)


func title() -> String:
	return TITLES[kind]


func subtitle() -> String:
	return SUBTITLES[kind]


func _on_beat(n: int):
	if finished or not is_inside_tree():
		return
	beats = n + 1   # 1 on the downbeat the trip begins with (its song starts with it)
	if kind == "peekaboo":
		_peekaboo_beat()   # (its boxes have to leave, too)
		return
	if beats > SPAWN_BEATS:
		return
	match kind:
		"cheese":
			# wheels tumble in diagonally; every 6th beat a rubber duck surfs by
			var x = 500.0 + float((beats * 263) % 760)
			var w = _spawn(CHEESE_WHEEL, Vector2(x, -40), Vector2(-90 - (beats % 3) * 30, 210), 3.2)
			w.spin = 3.0 if beats % 2 == 0 else -3.0
			w.cheese = 2
			w.quip = ["CHEESY!", "GOUDA SHOT!", "BRIE-LLIANT!", "NACHO CHEESE!"][beats % 4]
			if beats % 6 == 0:
				var d = _spawn(DUCK, Vector2(1340, 160 + (beats * 97) % 420), Vector2(-260, 0), 3.0)
				d.score_value = 1000
				d.quip = "QUACK?!  +1000"
		"conga":
			# a 14-mouse conga line in party hats, swaying through the screen
			if beats <= 14:
				var m = _spawn(GRUNT, Vector2(1340, 360), Vector2(-170, 0), 2.6)
				m.conga = true
				m.hat = PARTY_HAT
				m.score_value = 300
				m.quip = ["SQUEAK!", "PARTY FOUL!", "MY HAT!", "CONGA NO!", "WHEEE!"][beats % 5]
		"laundry":
			# socks flutter out of a passing laundry ship, one per beat, in a wave
			var y = 120.0 + float((beats * 151) % 480)
			var s = _spawn(SOCK, Vector2(1340, y), Vector2(-230, 40.0 * sin(beats)), 3.0)
			s.spin = 1.5 if beats % 2 == 0 else -1.5
			s.quip = ["SOCK'D!", "STINKY!", "LEFT SOCK!", "LOST ONE!", "PEE-YEW!"][beats % 5]
			if beats % 8 == 4:
				var m = _spawn(GRUNT, Vector2(1340, 620), Vector2(-150, 0), 2.6)
				m.score_value = 800
				m.quip = "MY SOCKS!!  (sorry)"
		"popcorn":
			_popcorn_beat()
		"bubbles":
			_bubbles_beat()


# ---- HIDE AND SQUEAK: six boxes float in, wiggle, and a beat later somebody peeks out of them.
const BOX_SPOTS = [Vector2(690, 180), Vector2(910, 150), Vector2(1130, 230), Vector2(700, 560), Vector2(920, 500), Vector2(1140, 570)]   # (clear of the title text)
const BOX_SCALE = 4.0
const PEEKS = {5: [1], 7: [4], 9: [2], 11: [3], 13: [0, 5], 15: [1, 4], 17: [2, 3], 21: [0, 1, 2, 3, 4, 5]}   # beat -> boxes; always on 1 or 3 of a bar
const PEEK_BEATS = 4
const FINALE_BEAT = 21        # everybody at once, in party hats...
const FINALE_BEATS = 6        # ...and they stay a little longer
const ONE_HIT = 0.1          # any shot pops it, one held fish too: they are only there for a moment
const DUCK_BEAT = 9           # wrong box
const BOXES_LEAVE_BEAT = 27

var boxes: Array[Sprite2D] = []
var peeking: Dictionary = {}   # box -> who looks out of it


func _peekaboo_beat() -> void:
	var spb = Conductor.seconds_per_beat
	if boxes.is_empty():
		for i in BOX_SPOTS.size():
			var box = Sprite2D.new()
			box.texture = BOX
			box.scale = Vector2.ONE * BOX_SCALE
			box.position = Vector2(1400 + i * 40, BOX_SPOTS[i].y)
			box.z_index = 1   # in front of whoever hides in it
			add_child(box)
			boxes.append(box)
			box.create_tween().tween_property(box, "position", BOX_SPOTS[i], spb * 3.0).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in PEEKS.get(beats + 1, []):
		_wiggle(boxes[i], spb)
	for i in PEEKS.get(beats, []):
		_peek(i, spb)
	if beats == BOXES_LEAVE_BEAT:
		for box in boxes:
			box.create_tween().tween_property(box, "position:x", -200.0, spb * 1.8).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)


func _wiggle(box: Sprite2D, spb: float) -> void:
	Sfx.play("dance", -2.0)
	var tw = box.create_tween()
	for angle in [0.16, -0.16, 0.12, 0.0]:
		tw.tween_property(box, "rotation", angle, spb * 0.25)


func _peek(i: int, spb: float) -> void:
	if is_instance_valid(peeking.get(i)):
		peeking[i].queue_free()   # (drawing a spell slows the mice, but not the music)
	var finale = beats == FINALE_BEAT
	var duck = beats == DUCK_BEAT
	var m = _spawn(DUCK if duck else GRUNT, BOX_SPOTS[i], Vector2.ZERO, 3.0 if duck else 2.6)
	peeking[i] = m
	m.peek_seconds = spb * peek_beats(beats)
	m.max_health = ONE_HIT
	m.score_value = 1000 if duck else 500
	m.quip = "QUACK?!  +1000" if duck else ["FOUND ME!", "NO PEEKING!", "AWW, NUTS!", "WHO TOLD YOU?", "MY BOX!", "I WAS SO QUIET!"][i]
	if finale:
		m.hat = PARTY_HAT


# How long the mice of that beat look out: until just before their box is needed again, if it is.
static func peek_beats(beat: int) -> int:
	return FINALE_BEATS if beat == FINALE_BEAT else mini(PEEK_BEATS, FINALE_BEAT - 1 - beat)


# ---- SPACE POPCORN: every other beat three kernels jump up from below. They are highest two beats
# later, on the beat, and gone two beats after that.
const CORN_RISE_BEATS = 2.0
const CORN_FROM_Y = 760.0
const CORN_TOP_Y = {1: 200.0, 3: 300.0}   # beat of the bar -> how high the middle kernel gets
const CORN_TOP_Y_TEXT = 470.0         # ...while the title is up: below it
const CORN_CHEESE = 1                 # 36 in all; the cheese wheels bring 48, but far more of them get away
const CHAIN_RADIUS = 190.0            # its two neighbours, and any other jump that is just crossing
const CHAIN_BEATS = 0.25

func _popcorn_beat() -> void:
	if beats % 2 == 0:
		return
	var rise = Conductor.seconds_per_beat * CORN_RISE_BEATS
	var x = 560.0 + float((beats * 263) % 600)
	var top: float = CORN_TOP_Y_TEXT if beats <= 8 else CORN_TOP_Y[(beats - 1) % 4 + 1]
	for k in 3:
		var height = CORN_FROM_Y - top - absf(k - 1) * 60.0
		var c = _spawn(KERNEL, Vector2(x + (k - 1) * 90.0, CORN_FROM_Y), Vector2((k - 1) * 14.0, -2.0 * height / rise), 3.6)
		c.fall = 2.0 * height / (rise * rise)
		c.spin = [-4.0, 3.0, 4.0][k]
		c.cheese = CORN_CHEESE
		c.score_value = 200
		c.death_sound = "pop"
		c.small_puff = true
		c.turns_into = POPCORN
		if k == 1:
			c.quip = ["POP!", "A-MAIZE-ING!", "POPPITY POP!", "BUTTER UP!", "CORNY!"][beats % 5]
		c.died.connect(_chain_pop)


# The heat of one pop sets off the kernels next to it, a 16th note later.
func _chain_pop(from: EnemyBase) -> void:
	var at = from.global_position
	get_tree().create_timer(CHAIN_BEATS * Conductor.seconds_per_beat, false).timeout.connect(func():
		if not is_inside_tree() or finished:
			return
		for t in get_tree().get_nodes_in_group("interlude"):
			if not t.is_dead and t.global_position.distance_to(at) <= CHAIN_RADIUS:
				t.take_damage(t.health))


# ---- RUBBER DUCK BATH DAY: ducks float up in big bubbles. A big bubble leaves two small ones.
const LAST_BUBBLE_BEAT = 19          # later ones would have no time to rise
const BUBBLE_RISE = 150.0

func _bubbles_beat() -> void:
	if beats % 2 == 0 or beats > LAST_BUBBLE_BEAT:
		return
	var b = _bubble(Vector2(540.0 + float((beats * 187) % 620), 790.0), Vector2(0, -BUBBLE_RISE), 4.4)
	b.sway = 34.0
	b.inside = DUCK
	b.turns_into = DUCK
	b.score_value = 400
	b.quip = ["QUACK!", "SQUEAKY CLEAN!", "FREEDOM!", "RUB-A-DUB!"][(beats / 2) % 4]
	b.died.connect(_split_bubble)


func _split_bubble(from: EnemyBase) -> void:
	if finished:
		return
	for side in [-1, 1]:
		_bubble(from.global_position + Vector2(side * 30, 0), Vector2(side * 300.0, -BUBBLE_RISE * 0.7), 2.4).slows = true


func _bubble(at: Vector2, vel: Vector2, k: float) -> InterludeTarget:
	var b = _spawn(BUBBLE, at, vel, k)
	b.death_sound = "pop"
	b.small_puff = true
	b.max_health = ONE_HIT
	b.score_value = 250
	return b


func _spawn(tex: Texture2D, at: Vector2, vel: Vector2, k: float) -> InterludeTarget:
	var t = InterludeTarget.make(tex, at, vel, k)
	total += 1
	targets.append(t)
	t.died.connect(func(_e): popped += 1)
	get_tree().current_scene.add_child.call_deferred(t)   # (a bubble splits inside a physics callback)
	return t


# Called when the interlude ends: bonus if everything was popped, then tidy up.
func finish() -> bool:
	finished = true
	var perfect = total > 0 and popped >= total
	if perfect:
		Game.add_score(ALL_BONUS)
		Game.track("perfect_interludes")
	for t in targets:   # (not the group: a bubble's halves may still be on their way into the tree)
		if is_instance_valid(t):
			t.queue_free()
	queue_free()
	return perfect


const POP_TEXT_MIN_Y = 72.0    # below the score and the combo...
const POP_TEXT_MAX_Y = 600.0   # ...and above the weapon's name

static func pop_text(parent: Node, text: String, at: Vector2, color := Color(1, 0.7, 0.88), size: int = 20):
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.25, 0.1, 0.25))
	l.add_theme_constant_override("outline_size", 5)
	l.position = Vector2(at.x - 40, clampf(at.y - 40, POP_TEXT_MIN_Y, POP_TEXT_MAX_Y))
	l.z_index = 40
	parent.add_child.call_deferred(l)
	var tw = l.create_tween()
	tw.tween_property(l, "position:y", clampf(at.y - 90, POP_TEXT_MIN_Y, POP_TEXT_MAX_Y - 30.0), 0.8)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.tween_callback(l.queue_free)
