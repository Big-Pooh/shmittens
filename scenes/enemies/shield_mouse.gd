extends Grunt

class_name ShieldMouse

# A grunt carrying a plate in front. Off-beat and held shots travelling rightwards within
# +/-BLOCK_ANGLE of straight on are blocked. Ways through: on-beat clicks (GOOD/PERFECT smash
# through the plate - the key way), shots from a steep angle (cat above/below), and skills.
# TRAINED (MouseTricks): a STEEL plate that a GOOD hit doesn't get through, it only cracks it. A second
# GOOD hit, one PERFECT or anything heavy breaks it (and hits the mouse). Then the plate is gone for
# good, off-beat shots hurt too, and the angry mouse marches faster (not while assisted). The other
# ways past a plate stay.

const BLOCK_ANGLE = deg_to_rad(60.0)

const STEEL = preload("res://Art/Generated/shield_plate_steel.png")
const STEEL_CRACKED = preload("res://Art/Generated/shield_plate_cracked.png")
const HEAVY_HIT = 4.5          # on the beat, a giant ball of yarn or the mech's rifle and saber: straight through
const ANGRY_STEP = 1.5
# The fish of one click arrive one by one: together they are one hit. Well under the gap between a late
# GOOD and an early one on the next beat, which are two (0.21 beats with help, 0.48 without).
const SAME_VOLLEY_BEATS = 0.2

@onready var plate: Sprite2D = $Plate

var steel: bool = false        # the plate of a trained mouse is still up
var cracked_at: float = -1.0   # song time of the crack, -1 = whole


func _ready():
	super()
	if trained:
		steel = true
		plate.texture = STEEL


func take_hit(amount: float, direction: Vector2, judgement: int = -1):
	if is_blocking(direction, judgement):
		_clink()
		return
	if steel and not _hit_by_pellet and _from_the_front(direction):
		if judgement != Conductor.Judgement.PERFECT and amount < HEAVY_HIT:
			if cracked_at < 0.0:
				_crack()
				return
			if absf(Conductor.song_time() - cracked_at) < SAME_VOLLEY_BEATS * Conductor.seconds_per_beat:
				_clink()
				return
		_break_plate()
		take_damage(amount, judgement)
		if not is_dead:
			_say("HEY!")
		return
	take_damage(amount, judgement)


# The plate stopped a shot.
func _clink() -> void:
	Sfx.play("hit", -14.0)
	plate.modulate = Color(2, 2, 3)
	create_tween().tween_property(plate, "modulate", Color.WHITE, 0.1)


func _crack() -> void:
	cracked_at = Conductor.song_time()
	plate.texture = STEEL_CRACKED
	Sfx.play("armor_crack", -8.0)
	plate.modulate = Color(3, 3, 3)
	create_tween().tween_property(plate, "modulate", Color.WHITE, 0.15)


func _break_plate() -> void:
	steel = false
	if Game.assist == 0:
		step_distance *= ANGRY_STEP
	Sfx.play("armor_break", -12.0)
	Game.track("plates_broken")
	# the plate flies off
	var tween = create_tween().set_parallel()
	tween.tween_property(plate, "position:x", plate.position.x - 40.0, 0.3)
	tween.tween_property(plate, "rotation", -2.5, 0.3)
	tween.tween_property(plate, "modulate:a", 0.0, 0.3)


# ZIGZAG lightning is the armour breaker (playtest 7): x3 against shield mice.
func take_skill_damage(amount: float, spell: String = ""):
	super(amount * (3.0 if spell == "lightning" else 1.0), spell)


# SPREAD's job (go-live: it was 3.5% of weapon time): pellets slip around the plate
# (never blocked) and hit shield mice 1.5x harder.
var _hit_by_pellet = false


func is_blocking(direction: Vector2, judgement: int = -1) -> bool:
	if _hit_by_pellet:
		return false
	if judgement == Conductor.Judgement.GOOD or judgement == Conductor.Judgement.PERFECT:
		return false
	if trained and not steel:
		return false
	return _from_the_front(direction)


func _from_the_front(direction: Vector2) -> bool:
	return absf(direction.angle_to(Vector2.RIGHT)) <= BLOCK_ANGLE


func _behave(delta):
	super(delta)
	plate.position.y = sprite.position.y
