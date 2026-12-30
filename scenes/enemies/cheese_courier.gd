extends EnemyBase

class_name CheeseCourier

# SURPRISE VISITOR (backlog item 4, first slice): once per planet a mouse in a flying cheese wheel comes
# by with a CHEESE DELIVERY (not THE CHEESE SAUCER, planet 2's boss). It does no harm: it never shoots and
# touching it costs nothing. Every tap ON THE BEAT that hits it (GOOD or PERFECT) knocks out one of its
# CARGO cheeses, and on the next beat it hops to the spot it has marked: chase it. The last cheese cracks
# it open: a battery and JACKPOT points. After STAY_BEATS beats, or when a boss comes, it flies off with
# what it has left; what you knocked out is yours.
#   - one beat = one cheese, however fast you tap, however many fish or pellets a tap throws and whenever
#     they arrive (tapped());
#   - off-beat and held shots fly straight through, so it never shields the mice behind it;
#   - a spell, the overdrive beam, the saber or a ball of yarn knocks out one per hop. A spell's cheese is
#     lost: a spell must never pay back more than it cost, and the last cheese is worth a battery.
# No randomness: which wave and which way it hops follow from the planet.

const CARGO = 5
const ARRIVE_BEAT = 4            # with the wave on a "one": it drops in on the next "one"
const STAY_BEATS = 24
const HOP_EVERY = 4              # beats between hops while nobody hits it, on the "one"
const AREA_GAP = 0.6             # beats between knocks by anything that isn't a tap
const KNOCK_SCORE = 200
const JACKPOT = 2000
const MAX_NAGS = 2               # "TAP ON THE BEAT!" at most this often per visit
const SPOTS: Array[Vector2] = [   # each at least 190 px from the next, in front of most mice, off the banner lane
	Vector2(760, 170), Vector2(600, 430), Vector2(790, 470), Vector2(560, 560),
	Vector2(700, 410), Vector2(530, 180), Vector2(740, 230), Vector2(620, 480),
]
const TEXTURE = preload("res://Art/Generated/cheese_courier.png")
const CHEESE = preload("res://Art/Generated/cheese.png")
const PILOT = preload("res://Art/Generated/grunt.png")
const BANNER = "CHEESE DELIVERY!"
const HINT = "CHEESE DELIVERY!  Harmless. TAP on the beat to grab its cheese!"
const GOLD = Color(1, 0.88, 0.4)

var cargo: Array[Sprite2D] = []   # what it still carries
var spot: int = 0
var here: bool = false            # arrived, and not on its way out
var leaving: bool = false
var hop_due: bool = false
var hopped_at: int = 0            # beats_alive of the latest hop
var knocked_at: float = -INF      # song position (beats) of the latest knock
var nags: int = 0
var _nagged_at: int = -100
var _used_taps: Dictionary = {}   # PlayerShot.tap: the beats whose tap knocked out a cheese
var _marked: bool = false         # the next spot is shown
var _hop: Tween


# Does it visit this wave? Once per planet: not in the first waves, not beside a mid-boss (nor right
# before one, if there is a choice), and not in the last wave, so that it has time before the boss.
static func visits(level: Dictionary, wave: int, planet: int) -> bool:
	var is_midboss = func(w): return Levels.wave_shape(level.waves[w]) == "midboss"
	var open: Array = range(level.get("twist_from", 2) + 1, level.waves.size() - 1).filter(func(w): return not is_midboss.call(w))
	var calm: Array = open.filter(func(w): return not is_midboss.call(w + 1))
	if not calm.is_empty():
		open = calm
	return not open.is_empty() and open[(planet * 3 + 1) % open.size()] == wave


static func create(route: int) -> CheeseCourier:
	var courier = CheeseCourier.new()
	courier.spot = (route * 3) % SPOTS.size()
	courier.position = Vector2(SPOTS[courier.spot].x, -90)
	courier.max_health = 1
	courier.drops = false
	var body = Sprite2D.new()
	body.name = "Sprite2D"
	body.texture = TEXTURE
	body.scale = Vector2.ONE * 3.0
	courier.add_child(body)
	var shape = CollisionShape2D.new()
	var box = RectangleShape2D.new()
	box.size = Vector2(120, 104)   # with the cheeses that hang below: they are what people aim at
	shape.shape = box
	shape.position.y = 10.0
	courier.add_child(shape)
	return courier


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


func on_beat(n: int):
	if offbeat_repeat or leaving:
		return
	if beats_alive == ARRIVE_BEAT:
		_arrive()
	elif not here:
		return
	elif beats_alive >= ARRIVE_BEAT + STAY_BEATS:
		leave()
	elif hop_due or (n % HOP_EVERY == 0 and beats_alive - hopped_at >= 2):
		_hop_on()
	elif n % HOP_EVERY == HOP_EVERY - 1:
		_marked = beats_alive + 1 < ARRIVE_BEAT + STAY_BEATS and beats_alive + 1 - hopped_at >= 2


func _arrive() -> void:
	here = true
	add_to_group("enemies")
	hopped_at = beats_alive
	_fly_to(SPOTS[spot], 1.0)
	Sfx.play_in_key("courier", -8.0)
	Game.track("couriers_met")
	Game.hint.emit(HINT if Game.first_time("courier") else BANNER)


func next_spot() -> Vector2:
	return SPOTS[(spot + 1) % SPOTS.size()]


func _hop_on() -> void:
	if hop_due:
		knocked_at = Conductor.beat_position()   # the beam, still on this spot, waits until it is gone
	hop_due = false
	_marked = false
	hopped_at = beats_alive
	var to: Vector2 = next_spot()
	spot = (spot + 1) % SPOTS.size()
	_fly_to(to, 0.5)


func _fly_to(to: Vector2, beats: float) -> void:
	if _hop and _hop.is_valid():
		_hop.kill()
	_hop = create_tween()
	_hop.tween_property(self, "position", to, Conductor.seconds_per_beat * beats).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# A faint ring where it hops next, so that the next tap can be aimed there.
func _process(_delta):
	queue_redraw()


func _draw():
	if not _marked or not here or is_dead:
		return
	var at: Vector2 = to_local(next_spot())
	for i in 10:
		draw_arc(at, 46.0, TAU * i / 10.0, TAU * (i + 0.55) / 10.0, 5, Color(GOLD, 0.55), 3.0)


# Can this shot knock out a cheese? Fish seek it only then.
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
	Interlude.pop_text(get_tree().current_scene, text, global_position + Vector2(-50, -20))


# On the beat, but no tap: the overdrive beam, the saber, a ball of yarn.
func take_hit(_amount: float, _direction: Vector2, judgement: int = -1):
	if judgement in [Conductor.Judgement.GOOD, Conductor.Judgement.PERFECT]:
		_area_knock(true)


func take_skill_damage(_amount: float, _spell: String = ""):
	_area_knock(false)


func _area_knock(gives_cheese: bool) -> void:
	if here and not is_dead and not hop_due and Conductor.beat_position() - knocked_at >= AREA_GAP:
		_knock(gives_cheese)


func take_damage(_amount: float, _judgement: int = -1):
	pass   # it has no health, only cheese


func _knock(gives_cheese: bool = true) -> void:
	knocked_at = Conductor.beat_position()
	hop_due = true
	_marked = true
	var piece: Sprite2D = cargo.pop_back()
	if gives_cheese:
		get_tree().current_scene.add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, piece.global_position))
	piece.queue_free()
	Game.add_score(KNOCK_SCORE)
	Game.track("courier_knocks")
	if cargo.is_empty():
		_crack_open()
		return
	Sfx.play_in_key("chain_%d" % (CARGO - cargo.size()), -6.0)   # up the song's chord, one step per cheese
	_flash()


func _crack_open() -> void:
	score_value = JACKPOT
	explosion_amount = 40
	Game.track("couriers_cracked")
	Sfx.play_in_key("jingle", -4.0)
	# (above the poof; the points as they are counted, with the combo's multiplier)
	Interlude.pop_text(get_tree().current_scene, "JACKPOT!  +%d  +1 SPELL" % (JACKPOT * Game.multiplier()), global_position + Vector2(-110, -60), GOLD, 26)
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


# Time is up, or a boss is coming.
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
