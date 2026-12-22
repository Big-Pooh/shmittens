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
const HIGH_CONTRAST_COLOR = Color(1.6, 1.6, 0.4)   # colour-blind friendly bullets
const HIGH_CONTRAST_LINE = Color(1, 1, 0.5)        # stems and ticks in high contrast mode
const HIGH_CONTRAST_SCALE = 1.15
const PULSE_SWELL = 0.3     # boss bullets swell by up to 30% right after the beat
# A split orb glows warm and shows short ticks just outside its picture, one along each line its
# rice will fly (backlog item 23, designer: the warm tint alone barely shows on red wax or pink
# kettlebells). Pictures only: the hitbox stays the orb's.
const SPLIT_TINT = Color(1.3, 1.1, 0.7)
const SPLIT_TICK = Color(1.0, 0.95, 0.75, 0.9)
const SPLIT_TICK_GAP = 1.0      # px between the orb's picture at its biggest swell and a tick
const SPLIT_TICK_LENGTH = 7.0
const SPLIT_MIN_AGE = 0.2       # s: an orb never bursts on a hi-hat it was (almost) fired on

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
# >0: on the next off-beat hi-hat it splits into this many rice. Backlog item 23: callers set it
# AFTER the shot entered the tree (Boss.split_orbs gets the shot back from fire_shot, which has
# already added it), so _ready alone never saw it and split orbs flew on as plain orbs. The setter
# arms the split whenever it is set; _arm_split is safe to call twice.
var split: int = 0:
	set(value):
		split = value
		if is_inside_tree():
			_arm_split()
var _split_born: float = -1.0   # song time when the split was armed (see _split)
# Backlog H2 (Captain Frostbite's hail): >= 0 -> burst on the first DOWNBEAT of this bar or later
# instead of the next hi-hat, with no age gate (the bar is known when it is fired, so a frame
# hitch that emits the firing beat and the downbeat together can't make it skip a whole bar).
var split_bar: int = -1:
	set(value):
		split_bar = value
		if is_inside_tree() and split > 0:
			_arm_split()   # the hail's cool tint
const HAIL_TINT = Color(0.8, 1.05, 1.4)
# Backlog H2 (owner playtest 2026-11-30: "the DJ boss fires musical-note patterns"): DJ Squeak's
# melody notes jump an octave and back, landing ON the snare. `hop` is the distance to the note's
# other octave in px (negative = up the screen, 0 = it never hops); both octaves are pitches of the
# same stave, so a note never leaves its lines. A hop starts on the "and" before a snare (eighth
# n % 4 == 1) and glides, eased, by the MUSIC clock, so it lands on the snare at any time scale
# (slow motion while drawing) and after a hitch. It is skipped:
#   - in the calm bars (PlanetTwists.CALM_BARS: intro and bridge, no snare there), and in the first
#     A section (HOP_BEAT4_BARS) on the beat-2 snare: half as many hops before the song builds up;
#   - within HOP_MIN_AGE of being fired, and when the note is within HOP_NEAR_CAT px to the right of
#     the cat (or already past it): a note never jumps onto the cat without warning (first-time player);
#   - when the "and" was already half gone (a hitch emitted it late): no jump in one frame;
#   - while the player has help (Game.assist): a note at its octave goes home once, then stays.
const HOP_MIN_AGE = 0.2
const HOP_NEAR_CAT = 220.0
const HOP_BEAT4_BARS = Vector2i(4, 12)   # [first, end) loop bars: the first A section (tools/gen_audio.py SECTIONS)
var hop: float = 0.0
var _hop_home: bool = true      # on its own line (false: at its octave)
var _hop_born: float = -1.0
var _glide_start: int = -1      # eighth the hop in progress started on (it lands on the next one); -1 = none
var _glide_total: float = 0.0   # px of the hop in progress
var _glide_done: float = 0.0    # px of it already moved
# Backlog H2 (The Big Cheese): a bullet on the rim of a rolling cheese wheel (BigCheese.wheel).
# The wheel's centre rolls left at wheel_velocity (physics time, with the beat pulse); the rim turns
# a quarter turn a beat by the MUSIC clock (WHEEL_SPIN), so after WHEEL_BEATS beats every bullet is
# exactly where the wheel breaks; it opens from WHEEL_OPEN of its radius in the first half beat (it
# rolls out of the boss). On the eighth `wheel_break` (a clap) it leaves the rim and flies off at
# `wheel_out`, the velocity of its whole wedge, so each wedge flies away as one slice.
# `velocity` is kept as the rim's real velocity while rolling (the bots read it).
const WHEEL_SPIN = -PI / 2.0   # rad a beat: rolling left turns the wheel anticlockwise on screen
const WHEEL_BEATS = 3          # beats from the launch (a downbeat) to the break (the clap on beat 4)
const WHEEL_OPEN = 0.45
const WHEEL_CUT = Color(0.55, 0.08, 0.06, 0.75)   # the cut lines between wedges: dark red wax
var wheel_break: int = -1          # eighth it breaks on; -1 = not on a wheel
var wheel_center: Vector2
var wheel_velocity: Vector2
var wheel_radius: float = 0.0
var wheel_angle: float = 0.0       # its angle on the rim at the launch
var wheel_beat: float = 0.0        # the launch beat
var wheel_out: Vector2             # its wedge's velocity after the break
var wheel_cut: float = NAN         # not NAN: draws the cut at this angle from its own (one per wedge)
var windy = false      # SUMMIT WINDS (PlanetTwists): the gust pushes it up or down
# Backlog 0.D5 step 3: a boss melody note (Boss.staff_note) is tinted lilac like the stave lines
# and drawn with a stem and a flag, so it reads as a note flying straight along its line.
var note = false
const NOTE_TINT = Color(0.8, 0.9, 1.25)
const NOTE_STEM = Color(0.85, 0.78, 1.0, 0.95)
const CHEVRON = Color(1, 1, 1, 0.95)
const CHEVRON_EDGE = Color(0.12, 0.05, 0.2, 0.9)
# Backlog H1 (owner playtest 2026-11-30: "the ice boss fires icicles"): a boss's bullets wear its
# family's look (`skin`, set by Boss.shot_skin() before the shot enters the tree). Only the picture
# changes: each themed sprite has the same size and rough shape as the plain one of its kind, so
# the kind's HIT_RADIUS, speed, count and graze are exactly as before. Melody notes and the high
# contrast mode keep the plain look. Made by tools/gen_boss_shots.py.
const SKINS = {
	"gear": {Kind.CANDY: preload("res://Art/Generated/shot_gear_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_gear_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_gear_orb.png")},
	"cheese": {Kind.CANDY: preload("res://Art/Generated/shot_cheese_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_cheese_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_cheese_orb.png")},
	"royal": {Kind.CANDY: preload("res://Art/Generated/shot_royal_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_royal_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_royal_orb.png")},
	"gym": {Kind.CANDY: preload("res://Art/Generated/shot_gym_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_gym_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_gym_orb.png")},
	"ice": {Kind.CANDY: preload("res://Art/Generated/shot_ice_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_ice_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_ice_orb.png")},
	"disco": {Kind.CANDY: preload("res://Art/Generated/shot_disco_candy.png"), Kind.RICE: preload("res://Art/Generated/shot_disco_rice.png"), Kind.ORB: preload("res://Art/Generated/shot_disco_orb.png")},
}
# Round themed bullets that TICK with the beat (rhythm review): each beat they turn one step of
# their own symmetry (a gear by one tooth, a record by a quarter of its label), eased with the
# same p^3 as the beat swell, so every beat ends on the same outline. Radians per beat; the sign
# is the direction. Rice already points where it flies, so it never turns.
const SKIN_STEP = {
	"gear": {Kind.CANDY: TAU / 6.0, Kind.ORB: -TAU / 8.0},
	"gym": {Kind.CANDY: TAU / 4.0},
	"ice": {Kind.CANDY: TAU / 4.0},
	"disco": {Kind.ORB: TAU / 4.0},
}
var skin: String = ""
var step: float = 0.0     # radians per beat the picture turns (0 = it doesn't)
var _beats: int = 0       # beats seen while flying (frame_phase wrapped)
var _last_phase: float = 0.0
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
	if themed():
		sprite.texture = SKINS[skin][kind]
		step = SKIN_STEP[skin].get(kind, 0.0) if SKIN_STEP.has(skin) else 0.0
		_last_phase = Conductor.frame_phase
	else:
		sprite.texture = TEXTURES[kind]
	sprite.scale = Vector2.ONE * SPRITE_SCALE
	if Game.high_contrast:
		# colour-blind friendly: every enemy bullet bright yellow-white, slightly bigger
		sprite.self_modulate = HIGH_CONTRAST_COLOR
		sprite.scale *= HIGH_CONTRAST_SCALE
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
	_arm_split()
	if hop != 0.0:
		Conductor.eighth.connect(_hop)
		_hop_born = Conductor.song_time()


# Arms (or, with split 0, disarms) the burst. Safe to call more than once.
func _arm_split() -> void:
	if sprite == null:
		return   # not ready yet: _ready arms it
	var armed = Conductor.eighth.is_connected(_split)
	if split <= 0:
		if armed:
			Conductor.eighth.disconnect(_split)
			sprite.modulate = Color.WHITE
			queue_redraw()
		return
	sprite.modulate = HAIL_TINT if split_bar >= 0 else SPLIT_TINT
	if not armed:
		Conductor.eighth.connect(_split)
		_split_born = Conductor.song_time()
	queue_redraw()


# The directions of the rice a split orb bursts into (also drawn as its ticks).
func split_angles() -> PackedFloat32Array:
	var base = velocity.angle()
	var angles = PackedFloat32Array()
	for i in split:
		angles.append(base + TAU * i / split + PI / split)
	return angles


# Radius where a split orb's ticks start: just outside its picture at the biggest beat swell.
func _split_tick_inner() -> float:
	var r = TEXTURES[Kind.ORB].get_width() / 2.0 * SPRITE_SCALE * (1.0 + PULSE_SWELL)
	if Game.high_contrast:
		r *= HIGH_CONTRAST_SCALE
	return r + SPLIT_TICK_GAP


# The shot wears its boss's look (backlog H1): not for melody notes or in high contrast mode.
func themed() -> bool:
	return SKINS.has(skin) and not note and not Game.high_contrast


# On the first off-beat hi-hat at least SPLIT_MIN_AGE after it was fired (with split_bar: on that
# bar's downbeat, see split_bar). The age counts song time too (rhythm review): in the slow motion while
# drawing a spell, `age` grows at 0.3x, and the orb would skip its "and" and burst a whole beat late.
func _split(n: int):
	if split <= 0 or not is_inside_tree() or is_queued_for_deletion():
		return
	if split_bar >= 0:
		if n % (Conductor.BEATS_PER_BAR * 2) != 0 or n / (Conductor.BEATS_PER_BAR * 2) < split_bar:
			return
	elif n % 2 == 0 or (age < SPLIT_MIN_AGE and Conductor.song_time() - _split_born < SPLIT_MIN_AGE):
		return
	for angle in split_angles():
		var shot = EnemyShot.create(global_position, Vector2.from_angle(angle), 160.0 * Game.shot_speed_factor(), Kind.RICE)
		shot.pulse = true
		shot.source = source
		# one burst reads as one pattern (the bots roll "noticed?" per volley)
		shot.volley = volley + ":split" if volley != "" else ""
		shot.skin = skin
		get_tree().current_scene.add_child(shot)
	queue_free()


# A melody note's octave jump (see `hop`): starts on the "and" before a snare.
func _hop(n: int) -> void:
	if hop == 0.0 or _glide_start >= 0 or n % 4 != 1 or not is_inside_tree() or is_queued_for_deletion():
		return
	if Game.assist > 0:
		if _hop_home:
			hop = 0.0   # help is on: no more hops
			queue_redraw()
			return
	elif not hop_due(n + 1):
		return
	if age < HOP_MIN_AGE and Conductor.song_time() - _hop_born < HOP_MIN_AGE:
		return
	if Game.player_alive and position.x - Game.player_core.x < HOP_NEAR_CAT:
		return
	if Conductor.beat_position() * 2.0 - n > 0.5:
		return   # emitted late (a hitch): never a jump in one frame
	_glide_start = n
	_glide_total = hop
	_glide_done = 0.0


# Unassisted, a hop lands on the snare `snare` (an eighth) only outside the calm bars, and in the
# first A section only on the beat-4 snare.
static func hop_due(snare: int) -> bool:
	var loop_bar = (snare / (Conductor.BEATS_PER_BAR * 2)) % MusicPatterns.BARS
	if PlanetTwists.calm_bar(loop_bar):
		return false
	if loop_bar >= HOP_BEAT4_BARS.x and loop_bar < HOP_BEAT4_BARS.y:
		return snare % (Conductor.BEATS_PER_BAR * 2) == 6
	return true


# The hop in progress, eased by the music clock: it lands exactly on the snare.
func _glide_step() -> void:
	var k = Conductor.beat_position() * 2.0 - _glide_start
	if k < -1.0:
		k = 1.0   # the song restarted under it: land at once
	k = clampf(k, 0.0, 1.0)
	var target = _glide_total * (0.5 - 0.5 * cos(PI * k))
	position.y += target - _glide_done
	_glide_done = target
	if k >= 1.0:
		_glide_start = -1
		_hop_home = not _hop_home
		hop = -hop   # the next one takes it back
		if Game.assist > 0 and _hop_home:
			hop = 0.0
		queue_redraw()   # the chevron points at the next jump


# Puts the shot on a rolling wheel (see wheel_break). Call after it entered the tree.
func ride_wheel(center: Vector2, center_velocity: Vector2, radius: float, angle: float, launch_beat: int, out: Vector2, cut: float = NAN) -> void:
	wheel_center = center
	wheel_velocity = center_velocity
	wheel_radius = radius
	wheel_angle = angle
	wheel_beat = float(launch_beat)
	wheel_break = (launch_beat + WHEEL_BEATS) * 2
	wheel_out = out
	wheel_cut = cut
	_roll(0.0)
	if wheel_break >= 0 and not Conductor.eighth.is_connected(_wheel_eighth):
		Conductor.eighth.connect(_wheel_eighth)


# Beats rolled since the launch, by the music clock, held between 0 and WHEEL_BEATS.
func _wheel_turns() -> float:
	return clampf(Conductor.beat_position() - wheel_beat, 0.0, WHEEL_BEATS)


func _wheel_rim_angle() -> float:
	return wheel_angle + WHEEL_SPIN * _wheel_turns()


func _roll(delta: float) -> void:
	var gone = Conductor.beat_position() - wheel_beat
	if gone > WHEEL_BEATS + 1.0 or gone < -1.0:
		_break_wheel()   # the break was missed (a long hitch, or the song restarted under it)
		return
	if pulse:
		var p = 1.0 - Conductor.frame_phase
		wheel_center += wheel_velocity * (0.7 + 0.9 * p * p) * delta
	else:
		wheel_center += wheel_velocity * delta
	var turns = _wheel_turns()
	var radius = wheel_radius * minf(WHEEL_OPEN + (1.0 - WHEEL_OPEN) * turns * 2.0, 1.0)
	var a = _wheel_rim_angle()
	position = wheel_center + Vector2.from_angle(a) * radius
	var spin = WHEEL_SPIN / maxf(Conductor.seconds_per_beat, 0.01)
	velocity = wheel_velocity + Vector2.from_angle(a + PI / 2.0) * radius * spin
	if not is_nan(wheel_cut):
		queue_redraw()


func _wheel_eighth(n: int) -> void:
	if wheel_break >= 0 and n >= wheel_break:
		_break_wheel()


func _break_wheel() -> void:
	if wheel_break < 0:
		return
	wheel_break = -1
	velocity = wheel_out
	if Conductor.eighth.is_connected(_wheel_eighth):
		Conductor.eighth.disconnect(_wheel_eighth)
	queue_redraw()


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


# Drawn behind the bullet sprite (pictures only; the hitbox never changes):
# - a split orb's ticks along its burst lines (redrawn by _face when its heading turns);
# - a note's stem and flag (the hitbox is the round head only).
func _draw():
	if split > 0:
		var tick = HIGH_CONTRAST_LINE if Game.high_contrast else SPLIT_TICK
		var inner = _split_tick_inner()
		for angle in split_angles():
			var d = Vector2.from_angle(angle - rotation)
			draw_line(d * inner, d * (inner + SPLIT_TICK_LENGTH), tick, 2.0)
	if wheel_break >= 0 and not is_nan(wheel_cut):
		# the cut between this wedge and the next: from the wheel's centre to just inside the rim
		var hub = wheel_center - position
		var rim = (position - wheel_center).length()
		var d = Vector2.from_angle(_wheel_rim_angle() + wheel_cut)
		draw_line(hub, hub + d * rim * 0.85, HIGH_CONTRAST_LINE if Game.high_contrast else WHEEL_CUT, 3.0)
	if not note:
		return
	var color = HIGH_CONTRAST_LINE if Game.high_contrast else NOTE_STEM
	draw_line(Vector2(7, 1), Vector2(7, -16), color, 2.0)
	draw_line(Vector2(7, -16), Vector2(12, -11), color, 2.0)
	if hop != 0.0:
		# a chevron on the side the note will jump to next (backlog H2), clear of the head at its
		# biggest swell; white with a dark edge so it reads on the disco backdrop
		var s = signf(hop)
		var chevron = PackedVector2Array([Vector2(-11, 16.0 * s), Vector2(-4, 23.0 * s), Vector2(3, 16.0 * s)])
		draw_polyline(chevron, CHEVRON_EDGE, 5.0)
		draw_polyline(chevron, HIGH_CONTRAST_LINE if Game.high_contrast else CHEVRON, 3.0)


# One symmetry step per beat, fast right after the beat and settling before the next (p^3, like
# the swell). The picture only: the shot's own rotation, position and hitbox never change.
func _tick():
	var phase: float = Conductor.frame_phase
	if phase < _last_phase:
		_beats += 1
	_last_phase = phase
	var p = 1.0 - phase
	sprite.rotation = step * (_beats + 1.0 - p * p * p)


func _face():
	if kind == Kind.RICE and velocity.length() > 1.0:
		rotation = velocity.angle()
	if split > 0:
		queue_redraw()   # the ticks follow the heading (curve, bounce, wind, freeze re-aim)


func _physics_process(delta):
	age += delta
	if step != 0.0:
		_tick()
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
	if _glide_start >= 0:
		_glide_step()
	if wheel_break >= 0:
		_roll(delta)
		if wheel_break >= 0:
			if pulse:
				var q = 1.0 - Conductor.frame_phase
				sprite.scale = Vector2.ONE * SPRITE_SCALE * (HIGH_CONTRAST_SCALE if Game.high_contrast else 1.0) * (1.0 + PULSE_SWELL * q * q * q)
			_check_graze()
			return
	if pulse:
		var p = 1.0 - Conductor.frame_phase
		position += velocity * (0.7 + 0.9 * p * p) * delta
		# (high contrast keeps its bigger bullets: the swell used to reset them to normal size)
		sprite.scale = Vector2.ONE * SPRITE_SCALE * (HIGH_CONTRAST_SCALE if Game.high_contrast else 1.0) * (1.0 + PULSE_SWELL * p * p * p)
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
