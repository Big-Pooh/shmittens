extends Visitor

class_name CheeseCourier

# SURPRISE VISITOR (backlog item 4, first slice): once per planet a mouse in a flying cheese wheel comes
# by with a CHEESE DELIVERY (not THE CHEESE SAUCER, planet 2's boss). It does no harm (the rules all
# visitors share: visitor.gd). Every tap ON THE BEAT that hits it (GOOD or PERFECT) knocks out one of its
# CARGO cheeses, and on the next beat it hops to the spot it has marked: chase it. The last cheese cracks
# it open: a battery and JACKPOT points. After STAY_BEATS beats, or when a boss comes, it flies off with
# what it has left; what you knocked out is yours.
# A spell's cheese is lost: a spell must never pay back more than it cost, and the last cheese is worth a
# battery.
# No randomness: which wave and which way it hops follow from the planet.

const CARGO = 5
const STAY_BEATS = 24
const HOP_EVERY = 4              # beats between hops while nobody hits it, on the "one"
const KNOCK_SCORE = 200
const JACKPOT = 2000
const SPOTS: Array[Vector2] = [   # each at least 190 px from the next, in front of most mice, off the banner lane
	Vector2(760, 170), Vector2(600, 430), Vector2(790, 470), Vector2(560, 560),
	Vector2(700, 410), Vector2(530, 180), Vector2(740, 230), Vector2(620, 480),
]
const TEXTURE = preload("res://Art/Generated/cheese_courier.png")
const CHEESE = preload("res://Art/Generated/cheese.png")
const PILOT = preload("res://Art/Generated/grunt.png")
const BANNER = "CHEESE DELIVERY!"
const HINT = "CHEESE DELIVERY!  Harmless. TAP on the beat to grab its cheese!"

var cargo: Array[Sprite2D] = []   # what it still carries
var spot: int = 0
var hop_due: bool = false
var hopped_at: int = 0            # beats_alive of the latest hop
var _marked: bool = false         # the next spot is shown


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
	courier._add_picture(TEXTURE, Vector2(120, 104), Vector2(0, 10))   # with the cheeses that hang below: they are what people aim at
	return courier


func _ready():
	super()
	for i in CARGO:
		var piece = Sprite2D.new()
		piece.texture = CHEESE
		piece.scale = Vector2.ONE * 1.6
		piece.position = Vector2((i - (CARGO - 1) / 2.0) * 23.0, 50.0 - absf(i - (CARGO - 1) / 2.0) * 4.0)
		add_child(piece)
		cargo.append(piece)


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
	_come_in()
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


# A faint ring where it hops next, so that the next tap can be aimed there.
func _process(_delta):
	queue_redraw()


func _draw():
	if not _marked or not here or is_dead:
		return
	_draw_mark(next_spot())


func _reeling() -> bool:
	return hop_due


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
	_tumble(PILOT)
	die()


func _on_leave() -> void:
	_pop("SO LONG!" if cargo.size() == CARGO else "MY CHEESE!")
