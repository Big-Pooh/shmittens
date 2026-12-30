extends EnemyBase

class_name CheeseSaucer

# SURPRISE VISITOR (backlog item 4, first slice): once per planet a mouse in a flying cheese wheel comes
# to see the fight. It does no harm: it never shoots and touching it costs nothing. Every hit ON THE BEAT
# (a GOOD or PERFECT tap, or a spell) knocks out one of its CARGO cheeses, and on the next beat it hops
# somewhere else: chase it. The last cheese cracks it open: a battery and JACKPOT points. After STAY_BEATS
# beats, or when the boss comes, it flies off with what it has left; what you knocked out is yours.
# Off-beat and held shots fly straight through, so it never shields the mice behind it.
# No randomness: which wave and which way it hops follow from the planet.

const CARGO = 5
const ARRIVE_BEAT = 4            # with the wave on a "one": it drops in on the next "one"
const STAY_BEATS = 24
const HOP_EVERY = 4              # beats between hops while nobody hits it
const KNOCK_GAP = 0.35           # beats: what arrives sooner after a knock belongs to the same tap
const KNOCK_SCORE = 200
const JACKPOT = 2000
const MAX_NAGS = 2               # "TAP ON THE BEAT!" at most this often per visit
const SPOTS: Array[Vector2] = [   # each at least 190 px from the next, in front of most mice
	Vector2(760, 170), Vector2(600, 330), Vector2(790, 470), Vector2(560, 560),
	Vector2(700, 360), Vector2(530, 180), Vector2(740, 260), Vector2(620, 480),
]
const TEXTURE = preload("res://Art/Generated/cheese_saucer.png")
const CHEESE = preload("res://Art/Generated/cheese.png")
const PILOT = preload("res://Art/Generated/grunt.png")
const HINT = "CHEESE SAUCER!  It does no harm. TAP ON THE BEAT to knock out its cheese!"

var cargo: Array[Sprite2D] = []   # what it still carries
var spot: int = 0
var here: bool = false            # arrived, and not on its way out
var leaving: bool = false
var hop_due: bool = false
var hopped_at: int = 0            # beats_alive of the latest hop
var knocked_at: float = -INF      # song position (beats) of the latest knock
var nags: int = 0
var _hop: Tween


# Does it visit this wave? Once per planet: not in the first waves, not beside a mid-boss, and not in the
# last wave, so that it has time before the boss. In Endless once per stage.
static func visits(level: Dictionary, wave: int, planet: int) -> bool:
	var open: Array = []
	for w in range(level.get("twist_from", 2) + 1, level.waves.size() - 1):
		if Levels.wave_shape(level.waves[w]) != "midboss":
			open.append(w)
	return not open.is_empty() and open[(planet * 3 + 1) % open.size()] == wave


static func create(planet: int) -> CheeseSaucer:
	var saucer = CheeseSaucer.new()
	saucer.spot = (planet * 3) % SPOTS.size()
	saucer.position = Vector2(SPOTS[saucer.spot].x, -90)
	saucer.max_health = 1
	saucer.drops = false
	var body = Sprite2D.new()
	body.name = "Sprite2D"
	body.texture = TEXTURE
	body.scale = Vector2.ONE * 3.0
	saucer.add_child(body)
	var shape = CollisionShape2D.new()
	var box = RectangleShape2D.new()
	box.size = Vector2(120, 78)
	shape.shape = box
	saucer.add_child(shape)
	return saucer


func _ready():
	super()
	add_to_group("visitors")
	remove_from_group("enemies")   # until it arrives: no spell or mouse talk finds it off the screen
	z_index = -1   # behind mice and bullets: it must never hide one
	for i in CARGO:
		var piece = Sprite2D.new()
		piece.texture = CHEESE
		piece.scale = Vector2.ONE * 1.6
		piece.position = Vector2((i - (CARGO - 1) / 2.0) * 23.0, 50.0 - absf(i - (CARGO - 1) / 2.0) * 4.0)
		add_child(piece)
		cargo.append(piece)


# No rank, help or crown: the same for everybody.
func tutorial_exempt() -> bool:
	return true


func flex():
	pass   # (GAINS DAY is for the mice)


func on_beat(_n: int):
	if offbeat_repeat or leaving:
		return
	if beats_alive == ARRIVE_BEAT:
		_arrive()
	elif here and beats_alive >= ARRIVE_BEAT + STAY_BEATS:
		leave()
	elif here and (hop_due or beats_alive - hopped_at >= HOP_EVERY):
		_hop_on()


func _arrive() -> void:
	here = true
	add_to_group("enemies")
	hopped_at = beats_alive
	_fly_to(SPOTS[spot], 1.0)
	Sfx.play_in_key("saucer", -8.0)
	Game.track("saucers_met")
	Game.hint.emit(HINT if Game.first_time("saucer") else "CHEESE SAUCER!")


func _hop_on() -> void:
	hop_due = false
	hopped_at = beats_alive
	spot = (spot + 1) % SPOTS.size()
	_fly_to(SPOTS[spot], 0.5)


func _fly_to(to: Vector2, beats: float) -> void:
	if _hop and _hop.is_valid():
		_hop.kill()
	_hop = create_tween()
	_hop.tween_property(self, "position", to, Conductor.seconds_per_beat * beats).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# Shots that can't knock anything out fly through (PlayerShot asks).
func lets_through(judgement: int) -> bool:
	return not here or is_dead or _just_knocked() or not judgement in [Conductor.Judgement.GOOD, Conductor.Judgement.PERFECT]


func _just_knocked() -> bool:
	return absf(Conductor.beat_position() - knocked_at) < KNOCK_GAP


# A shot flew through: say what works instead, now and then.
func shot_passed(judgement: int) -> void:
	if here and not is_dead and not _just_knocked() and judgement != Conductor.Judgement.GOOD and judgement != Conductor.Judgement.PERFECT:
		_nag()


var _nagged_at: int = -100

func _nag() -> void:
	if nags >= MAX_NAGS or beats_alive - _nagged_at < 8:
		return
	nags += 1
	_nagged_at = beats_alive
	Interlude.pop_text(get_tree().current_scene, "TAP ON THE BEAT!", global_position + Vector2(-50, -20))


func take_hit(_amount: float, _direction: Vector2, judgement: int = -1):
	if not lets_through(judgement):
		_knock()


func take_skill_damage(_amount: float, _spell: String = ""):
	if here and not is_dead and not _just_knocked():
		_knock()


func take_damage(_amount: float, _judgement: int = -1):
	pass   # it has no health, only cheese


func _knock() -> void:
	knocked_at = Conductor.beat_position()
	hop_due = true
	var piece: Sprite2D = cargo.pop_back()
	var at: Vector2 = piece.global_position
	piece.queue_free()
	Game.add_score(KNOCK_SCORE)
	Game.track("saucer_knocks")
	get_tree().current_scene.add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, at))
	if cargo.is_empty():
		_crack_open()
		return
	Sfx.play_in_key("chain_%d" % (CARGO - cargo.size()), -6.0)   # up the scale, one step per cheese
	_flash()


func _crack_open() -> void:
	score_value = JACKPOT
	explosion_amount = 40
	Game.track("saucers_cracked")
	Sfx.play("jingle", -4.0)
	Interlude.pop_text(get_tree().current_scene, "JACKPOT!  +%d" % JACKPOT, global_position + Vector2(-20, -60))   # (clear of the poof)
	get_tree().current_scene.add_child.call_deferred(Pickup.create(Pickup.Type.BATTERY, global_position))
	_eject_pilot()
	die()


# The pilot tumbles off the screen, unharmed.
func _eject_pilot() -> void:
	var pilot = Sprite2D.new()
	pilot.texture = PILOT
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


# Time is up, or the boss is coming.
func leave() -> void:
	if leaving or is_dead:
		return
	leaving = true
	if here:
		Interlude.pop_text(get_tree().current_scene, "SO LONG!" if cargo.size() == CARGO else "MY CHEESE!", global_position)
	here = false
	remove_from_group("enemies")
	_fly_to(Vector2(position.x + 120.0, -120.0), 1.5)
	_hop.tween_callback(queue_free)
