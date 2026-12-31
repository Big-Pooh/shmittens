extends EnemyBase

class_name Boss

# Shared boss behaviour (playtest 2: closer to bullet hell - you dodge readable patterns while
# keeping a steady aim; bosses drift slowly instead of jumping to your height).
#
# Phase 1 - armour: off-beat and held shots do OFFBEAT_ARMOR (50%); on-beat clicks and skills
#   do full damage.
# Phase 2 (below half health) - BEAT ARMOUR: ARMOR_PIPS pips around the boss. While any pip is
#   left, only PERFECT shots hurt (full damage); everything else just pings off. Each hit chips
#   the armour by CRACK[judgement] (PERFECT a whole pip; GOOD half - a whole one when assisted;
#   off-beat/held a little, so the beat is the key way through, not the only one). When the last
#   pip breaks the boss is STUNNED for STUN_BEATS beats: it stops firing and takes STUN_DAMAGE x
#   damage from everything. Then the armour comes back.
# Guaranteed reward on death: 5 cheese + a battery + a yarn.
# Patterns (all fixed geometry, no aiming randomness):
#   staff_note - the lead melody as bullets: each note flies straight left at a height set by
#                its pitch, like notes on a stave. You can hear where the gap will be.
#   arc        - an evenly spaced fan pointing left (not aimed).
#   spiral     - rotating arms; the angle advances every call.
#   wall       - a column of bullets across the screen with a gap that moves predictably.
#   ring       - all directions.
# SPELL CARDS (playtest 3, Touhou): a boss fight is a sequence of named cards (`cards`), each
# owning a share of the health bar and a timer. Damage can't spill into the next card, so a
# card can't be skipped by burst damage; each card opens with CARD_INTRO_BEATS beats where the
# boss is invulnerable and silent while its name shows. Clear a card before the timer runs out
# without being hit or bombing -> CAPTURED: bonus score + a battery + cheese. Timer out -> the
# card ends anyway (no bonus). Armoured cards use the BEAT ARMOUR rules above (phase 2).
# When a card ends, its bullets turn into cheese.
# Subclasses call build() in _init, set `cards`, and script attacks in on_beat(n) /
# on_lead_note() using `card` (the current card index).

signal health_changed(health: float, max_health: float)
signal phase_changed(phase: int)
signal armor_changed(pips: float, stunned: bool)
signal card_started(index: int, card_name: String, seconds: float)
signal card_ended(index: int, captured: bool)

const OFFBEAT_ARMOR = 0.5
const ASSIST_OFFBEAT_ARMOR = 0.75   # beginner care: with any assist, off-beat shots do 75%
const ASSIST_HEALTH_CUT = 0.15      # beginner care: boss health -15% per assist level
const ARMOR_PIPS = 5.0
const CRACK = {
	Conductor.Judgement.PERFECT: 1.0,
	Conductor.Judgement.GOOD: 0.5,
	Conductor.Judgement.MISS: 0.15,
	-1: 0.1,   # held fire
}
const SKILL_CRACK = 1.0
const STUN_BEATS = 8
const STUN_DAMAGE = 1.5
const STAFF_SPACING = 30.0   # pixels per scale step for staff notes
const CHORD_SPACING = 16.0   # pixels between the bullets of one chord
const DRIFT_RANGE = Vector2(170.0, 550.0)
const CARD_INTRO_BEATS = 2
const CAPTURE_SCORE = 3000
const SKILL_MIN_FRACTION = 0.05        # a spell always takes at least 5% of a boss's health
const ASSIST_SKILL_MIN_FRACTION = 0.08 # backlog 0.D4: with any assist, at least 8%
const SKILL_ARMOR_CRACK = 2.0
const BOMB_FRACTION = 0.04             # per charge spent on a bomb
const CARD_END_CHEESE = 6   # balance 2026-11-29: was 8 (a card-ending cast nearly paid for itself)

var boss_name = "BOSS"
var is_midboss = false   # one-card mid-level boss (no Princess cage, normal wave flow)
var phase = 1
var armor = 0.0          # pips left (phase 2)
var stunned_beats = 0
var spiral_angle = 0.0
var _note_count = 0
var hit_radius = 80.0
# Backlog 29: what hurts to touch is smaller than what can be shot. The shot circle (hit_radius)
# reaches past the flat bosses above and below, so contact uses an ellipse of CONTACT_SHARE of the
# drawn picture instead (half sizes in pixels, set in build()). See touches().
const CONTACT_SHARE = 0.8
const CONTACT_NEAR = 300.0   # this close to the ellipse (half a second at full speed), the HUD's one-time warning comes up
var contact_half = Vector2(60.0, 60.0)
# Backlog 0.D4: the share of its scripted health a planet boss keeps on NORMAL (set per boss in its
# _init; numbers and reasons in docs/AUDIT_LOG.md phase 27). HARD/TOUHOU, Endless, mid-bosses
# and the tutorial's practice boss keep the full scripted health.
var health_scale = 1.0
# spell cards: [{"name", "share" (of max health), "seconds", "armored"}]
var cards: Array = []
var card = -1
var card_floor = 0.0
var card_time = 0.0
var card_intro = 0
var card_clean = true
var card_timed_out = false   # the card that just ended ran out of time (HUD: "survived", not "failed")
var card_start_health = 0.0   # health when the current card started
var card_progress = 0.0       # bot stats (0.D4): share of the bar emptied when the card timed out (only set on a timeout)
var captures = 0
var spell_this_card = false   # a drawn spell hit during the current card (mech part on capture)
# Backlog 0.D5 step 3: staff-note readability. The stave lines (boss_stave.gd) trail behind the
# boss where its melody notes fly, while it has played one in the last STAVE_SHOW_BEATS beats;
# notes get a tint and a stem.
const STAVE_SHOW_BEATS = 8.0
const Stave = preload("res://scenes/enemies/bosses/boss_stave.gd")
var stave: Node2D
var _firing_notes = false   # inside staff_note: _spawn_shot marks the shots as notes
# Session stats (0.D5 step 3), while the boss plays its tune (cards without notes don't count):
# "seconds_boss_card" in all, "seconds_boss_row" with the cat within ROW_BAND px of the boss's row
# (the backlog's "parking level with the boss"), "seconds_boss_band" with the cat between the stave's
# outer lines where they are at the cat (where the notes reaching it fly).
const ROW_BAND = 60.0
# Backlog 0.D5 step 3b: the last wall fired in this card (see wall_gap_blocks). `wall_clock` is the
# stave's game-time clock when it was fired; -1 = no wall yet.
var wall_clock: float = -1.0
var wall_x: float = 0.0
var wall_speed: float = 0.0
var wall_gap_y: float = 0.0
var wall_gap_half: float = 0.0


func build(texture: Texture2D, sprite_scale: float, radius: float, health: float):
	var s = Sprite2D.new()
	s.name = "Sprite2D"
	s.texture = texture
	s.scale = Vector2.ONE * sprite_scale
	base_scale = s.scale
	add_child(s)
	var shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = radius
	hit_radius = radius
	shape.shape = circle
	add_child(shape)
	contact_half = texture.get_size() * sprite_scale * 0.5 * CONTACT_SHARE
	max_health = health
	score_value = 5000
	explosion_amount = 80


func _ready():
	max_health *= (1.0 - ASSIST_HEALTH_CUT * Game.assist) * Game.CHALLENGE_BOSS_HEALTH[Game.challenge]
	if normal_tuning():
		max_health *= health_scale
	super()
	add_to_group("bosses")
	health_changed.emit(health, max_health)
	# sprint 2: a bouncy entrance
	sprite.scale = base_scale * 0.3
	create_tween().tween_property(sprite, "scale", base_scale, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_flash(Color(2, 2, 2.5))
	Conductor.lead_note.connect(_on_lead_note)
	Conductor.eighth.connect(_on_eighth)
	if cards.is_empty():
		cards = [{"name": "", "share": 0.5, "seconds": 60.0, "armored": false},
				 {"name": "", "share": 0.5, "seconds": 60.0, "armored": true}]
	Game.player_hit.connect(func(_c, _s): card_clean = false)
	stave = Stave.new()
	stave.boss = self
	add_child(stave)
	var gestures = get_tree().current_scene.get_node_or_null("GestureInput")
	if gestures:
		gestures.bombed.connect(func(): card_clean = false)


func _process(delta):
	if is_dead:
		return
	if card == -1 and not entering:
		_start_card(0)
	elif card >= 0 and card_intro == 0:
		card_time -= delta
		track_row(delta)
		if card_time <= 0.0:
			_timeout()
	queue_redraw()


# Is `point` within `margin` pixels of the contact ellipse?
func _in_contact_shape(point: Vector2, margin: float) -> bool:
	return ((point - global_position) / (contact_half + Vector2.ONE * margin)).length_squared() < 1.0


# Does the boss hurt a cat whose hitbox (a circle of `radius`) is at `point`? The cat asks on every
# physics frame. Not while the boss flies in, nor while its first card's name shows: a cat that
# waited where the boss lands gets that time (1 to 2 beats, contact starts on a beat) to leave.
func touches(point: Vector2, radius: float) -> bool:
	if is_dead or entering or card < 0 or (card == 0 and card_intro > 0):
		return false
	return _in_contact_shape(point, radius)


# Is the cat about to touch the boss? Also true while it flies in, when there is still time to leave.
func is_close(point: Vector2) -> bool:
	return not is_dead and _in_contact_shape(point, CONTACT_NEAR)


# Session stats (0.D5 step 3, see ROW_BAND). Not in the tutorial; only while the cat is alive.
func track_row(delta: float) -> void:
	if Game.tutorial_mode or not Game.player_alive or not stave_active():
		return
	Game.track("seconds_boss_card", delta)
	if absf(Game.player_core.y - global_position.y) < ROW_BAND:
		Game.track("seconds_boss_row", delta)
	var center = stave.center_y_at(Game.player_core.x)
	if not is_nan(center) and absf(Game.player_core.y - center) < stave.half_height():
		Game.track("seconds_boss_band", delta)


# Backlog 0.D4/0.D5: a planet boss on NORMAL story (not HARD/TOUHOU, Endless, a mid-boss or the
# tutorial's practice boss). Only then does it use its re-fitted health and patterns.
func normal_tuning() -> bool:
	return not is_midboss and not tutorial_exempt() and not Game.endless_mode and Game.challenge == Game.Challenge.NORMAL


func is_last_card() -> bool:
	return card >= cards.size() - 1


func _start_card(index: int):
	card = index
	Game.level_cards_met += 1
	var used = 0.0
	for i in index + 1:
		used += cards[i].share
	card_floor = 0.0 if is_last_card() else max_health * (1.0 - used)
	# backlog 0.D2: assisted players used to get 1.25x timers; a timeout skips the card (the last
	# one defeats the boss), so longer timers only kept a struggling player under fire longer
	card_time = cards[index].seconds
	card_start_health = health
	card_progress = 0.0
	card_intro = CARD_INTRO_BEATS
	card_clean = true
	card_timed_out = false
	spell_this_card = false
	stunned_beats = 0
	if cards[index].armored:
		if phase == 1:
			phase = 2
			phase_changed.emit(phase)
			_flash(Color(3, 1, 1))
			Game.shake(10.0)
			on_phase_2()
		armor = ARMOR_PIPS
		armor_changed.emit(armor, false)
	else:
		armor = 0.0
	card_started.emit(index, cards[index].name, card_time)


func _end_card(captured: bool):
	var ended = card
	Game.hit_pause()
	Game.track("cards_captured" if captured else "cards_missed")
	if captured:
		captures += 1
		Game.level_cards_captured += 1
		Game.collect_card(cards[ended].name, boss_name, cards[ended].get("weak", ""), get_script().resource_path)
		Game.add_score(CAPTURE_SCORE)
		if spell_this_card:
			Game.add_mech_part("spell_capture")
		Sfx.play("jingle")
		Sfx.meow("capture")
		var scene = get_tree().current_scene
		scene.add_child.call_deferred(Pickup.create(Pickup.Type.BATTERY, global_position + Vector2(-70, 0)))
	_bullets_to_cheese()
	if stave:
		stave.clear()
	wall_clock = -1.0   # its wall turned into cheese with the rest
	card_ended.emit(ended, captured)
	if not is_last_card():
		_start_card(ended + 1)


func _timeout():
	card_timed_out = true
	var bar = card_start_health - card_floor
	card_progress = clampf((card_start_health - health) / bar, 0.0, 1.0) if bar > 0.0 else 0.0
	if is_last_card():
		_end_card(false)
		die()
		return
	health = card_floor
	health_changed.emit(health, max_health)
	_end_card(false)


func _bullets_to_cheese():
	var scene = get_tree().current_scene
	var n = 0
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		if n < CARD_END_CHEESE and Game.SCREEN.has_point(shot.global_position):
			scene.add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, shot.global_position))
			n += 1
		shot.queue_free()


func is_armored() -> bool:
	return phase == 2 and armor > 0.0 and stunned_beats == 0


func is_stunned() -> bool:
	return stunned_beats > 0


func _crack_for(judgement: int) -> float:
	var crack = CRACK.get(judgement, 0.1)
	if Game.assist > 0:
		# beginner care: GOOD cracks a whole pip, off-beat/held shots crack twice as fast
		crack = 1.0 if judgement == Conductor.Judgement.GOOD else crack * 2.0
	return crack


func take_hit(amount: float, _direction: Vector2, judgement: int = -1):
	if card_intro > 0:
		_ping()
		return
	if is_armored():
		_crack(_crack_for(judgement))
		if judgement == Conductor.Judgement.PERFECT:
			take_damage(amount, judgement)
		else:
			_ping()
		return
	var on_beat = judgement == Conductor.Judgement.GOOD or judgement == Conductor.Judgement.PERFECT
	var factor = 1.0 if on_beat else (ASSIST_OFFBEAT_ARMOR if Game.assist > 0 else OFFBEAT_ARMOR)
	if is_stunned():
		factor = STUN_DAMAGE
	take_damage(amount * factor, judgement)


# ECHO's shadow repeats a tap (PlayerShot.echo_of): as much damage as an on-beat hit does, but no crack. The
# tap itself has cracked the beat armour already.
func take_echo(amount: float, of: int) -> void:
	if card_intro > 0 or (is_armored() and of != Conductor.Judgement.PERFECT):
		_ping()
		return
	take_damage(amount * (STUN_DAMAGE if is_stunned() else 1.0))


# Spells (playtest 3: they barely scratched bosses): at least SKILL_MIN_FRACTION of the boss's
# health per cast; against beat armour they crack SKILL_ARMOR_CRACK pips (and do half damage);
# STUN_DAMAGE x while stunned.
const WEAK_MULTIPLIER = 2.0
const SPELL_NAMES = {"shockwave": "○ CIRCLE BURST", "laser": "― LINE SLASH", "lightning": "ϟ ZIGZAG BOLT"}


# The spell this card is weak to ("shockwave" / "laser" / "lightning"), or "".
func weak_spell() -> String:
	return cards[card].get("weak", "") if card >= 0 and card < cards.size() else ""


# The least share of max health a spell takes (more for assisted players, backlog 0.D4).
func skill_min_fraction() -> float:
	return ASSIST_SKILL_MIN_FRACTION if Game.assist > 0 else SKILL_MIN_FRACTION


func take_skill_damage(amount: float, spell: String = ""):
	if card_intro > 0:
		return
	Game.track("spell_hits_boss")
	spell_this_card = true
	amount = max(amount, max_health * skill_min_fraction())
	if spell != "" and spell == weak_spell():
		amount *= WEAK_MULTIPLIER   # each card shows which spell it's weak to
		Game.track("weak_hits")
	if is_armored():
		if spell == "lightning":
			# SPELL BREAK: ZIGZAG lightning shatters ALL the remaining beat armour and stuns
			Game.track("spell_breaks")
			_crack(armor)
		else:
			_crack(SKILL_ARMOR_CRACK)
		take_damage(amount * 0.5)
		return
	take_damage(amount * (STUN_DAMAGE if is_stunned() else 1.0))


# Catnip bomb: BOMB_FRACTION of max health per charge spent, cracks armour, fails the capture.
func take_bomb(charges: int):
	card_clean = false
	if card_intro > 0:
		return
	if is_armored():
		_crack(1.5 * charges)
	take_damage(max_health * BOMB_FRACTION * charges)


func take_damage(amount: float, judgement: int = -1):
	if is_dead or card_intro > 0:
		return
	if card >= 0 and not is_last_card():
		amount = min(amount, health - card_floor)   # damage never spills into the next card
	super(amount, judgement)
	health_changed.emit(max(health, 0.0), max_health)
	if not is_dead and card >= 0 and not is_last_card() and health <= card_floor + 0.001:
		_end_card(card_clean)
	elif is_dead and card >= 0:
		Game.track("cards_captured" if card_clean else "cards_missed")
		if card_clean:
			captures += 1
			Game.level_cards_captured += 1
			Game.collect_card(cards[card].name, boss_name, cards[card].get("weak", ""), get_script().resource_path)
			Game.add_score(CAPTURE_SCORE)
			if spell_this_card:
				Game.add_mech_part("spell_capture")
		card_ended.emit(card, card_clean)


func _crack(amount: float):
	var before = ceil(armor)
	armor = max(armor - amount, 0.0)
	if armor <= 0.0:
		stunned_beats = STUN_BEATS
		Game.hit_pause()
		Sfx.play("armor_break")
		Game.shake(14.0)
		_flash(Color(1, 3, 3))
		armor_changed.emit(0.0, true)
	elif ceil(armor) < before:
		Sfx.play("armor_crack", -4.0)
		armor_changed.emit(armor, false)


var _last_ping_msec = 0

func _ping():
	if Conductor.ticks_msec() - _last_ping_msec > 90:
		_last_ping_msec = Conductor.ticks_msec()
		Sfx.play("armor_ping", -12.0)


func _on_conductor_beat(n: int):
	if entering or is_dead or not is_inside_tree():
		return
	if card < 0:
		return
	if card_intro > 0:
		card_intro -= 1   # the card's name is showing: no attacks yet
		return
	mirror = 1.0 if (n / (Conductor.BEATS_PER_BAR * MusicPatterns.BARS)) % 2 == 0 else -1.0
	if n % 2 == 0 and stunned_beats == 0:
		# bounce on the kick drum
		sprite.scale = base_scale * 1.08
		create_tween().tween_property(sprite, "scale", base_scale, 0.15)
	if stunned_beats > 0:
		stunned_beats -= 1
		beats_alive += 1
		if stunned_beats == 0:
			armor = ARMOR_PIPS
			armor_changed.emit(armor, false)
		return
	super(n)


func _on_lead_note(pitch: int, length: int):
	if entering or is_dead or stunned_beats > 0 or card_intro > 0 or card < 0 or not is_inside_tree():
		return
	_note_count += 1
	if Game.assist >= 1 and _note_count % 2 == 0:
		return   # beginner care: only every other melody note after a game over
	on_lead_note(pitch, length)


# Override: what to fire on each lead-melody note (default: one staff note).
func on_lead_note(pitch: int, _length: int):
	staff_note(pitch, 200.0)


# The melody as a stave: a note flies straight left at a height set by its pitch
# (higher note = higher on screen). `count` > 1 stacks a chord (tight vertical pair/triple).
# `hop` (backlog H2, DJ Squeak): the note jumps an octave on the snare and back (EnemyShot.hop).
func staff_note(pitch: int, speed: float, count: int = 1, hop: bool = false):
	var outer = _tag("staff_note")
	var y = global_position.y - (pitch - (MusicPatterns.SCALE_STEPS - 1) / 2.0) * STAFF_SPACING
	var from_x = global_position.x - hit_radius * 0.6
	if wall_gap_blocks(from_x, y, speed * Game.shot_speed_factor(), count):
		if Game.assist >= 1:
			_note_count -= 1   # with help every other note is already silent: play the next one instead (rhythm)
		shot_tag = outer
		return
	if stave:
		stave.note_fired(speed * Game.shot_speed_factor(), y - global_position.y)
	_firing_notes = true
	_note_hop = octave_hop(pitch) if hop else 0.0
	for i in count:
		var at = Vector2(from_x, y + (i - (count - 1) / 2.0) * CHORD_SPACING)
		_spawn_shot(at, Vector2.LEFT, speed)
	_firing_notes = false
	_note_hop = 0.0
	shot_tag = outer


# Backlog 0.D5 step 3b: a wall's gap is the one way through it, so the boss rests a melody note that
# would fly in that gap. Notes are faster than walls: one fired in the first beat or two after a wall
# catches up with it, right where the cat has to squeeze through ("step above or below the lines" is
# no help there). True for a note leaving `from_x` at height `y` with `speed` px/s if it would catch
# the last wall inside its gap before WALL_CATCH_X: a little past the left edge, because a note about
# to catch the wall there still trails it closely through the gap where the cat is (game-balance:
# with 0, Big Cheese's beat-2 notes flew ~40 px behind his wall at x 200). The gap is the one wall()
# was asked for; its bullets sit on a grid, so the real hole is up to ~40 px wider on a side, and a
# note may still pass along those edges. All other notes are played as always.
const WALL_CATCH_X = -100.0

func wall_gap_blocks(from_x: float, y: float, speed: float, count: int = 1) -> bool:
	var chord_half = (count - 1) / 2.0 * CHORD_SPACING
	if wall_clock < 0.0 or stave == null or speed <= wall_speed or absf(y - wall_gap_y) - chord_half > wall_gap_half:
		return false
	var wall_now = wall_x - wall_speed * (stave.clock - wall_clock)
	var seconds = maxf(from_x - wall_now, 0.0) / (speed - wall_speed)
	return wall_now - wall_speed * seconds > WALL_CATCH_X


# Backlog H2: the leads are in a minor pentatonic over SCALE_STEPS (8) pitches, five to an octave,
# so pitches 0-2 have their octave up at 5-7 and 5-7 down at 0-2; 3 and 4 have none on the stave
# (they hold their line). Screen px to the note's other octave: negative = up.
const OCTAVE_STEPS = 5
var _note_hop: float = 0.0   # inside staff_note: the hop of the notes being fired


static func octave_hop(pitch: int) -> float:
	if pitch + OCTAVE_STEPS < MusicPatterns.SCALE_STEPS:
		return -OCTAVE_STEPS * STAFF_SPACING
	if pitch - OCTAVE_STEPS >= 0:
		return OCTAVE_STEPS * STAFF_SPACING
	return 0.0


# Half the height of the band staff notes fly in (the lowest and highest pitch, from the boss's row).
func staff_half_height() -> float:
	return (MusicPatterns.SCALE_STEPS - 1) / 2.0 * STAFF_SPACING


# The boss is playing its tune: a melody note in the last STAVE_SHOW_BEATS beats (game time).
func stave_active() -> bool:
	return stave != null and is_inside_tree() and stave.playing()


# Backlog H1 (owner playtest 2026-11-30): each boss family's bullets wear its own look
# (EnemyShot.SKINS), keyed by the boss's script name. Looks only: kinds, hitboxes, speeds and
# counts are the same as before. Every boss script has an entry (a test checks it).
const SHOT_THEMES = {
	"mecha_tank": "gear", "tanky_jr": "gear",
	"mothership": "cheese", "saucer_scout": "cheese", "big_cheese": "cheese",
	"rat_king": "royal", "royal_guard": "royal",
	"sho": "gym", "sho_max": "gym",
	"frostbite": "ice",
	"dj_squeak": "disco",
}


func shot_skin() -> String:
	return SHOT_THEMES.get(source_name(), "")


# backlog 0.D5: the pattern helper that is firing ("curtain"), for the bot death causes. The
# outermost helper names the shots (a flower's rings are "flower"); "other" = fired directly.
var shot_tag: String = ""


func _tag(pattern: String) -> String:
	var outer: String = shot_tag
	if outer == "":
		shot_tag = pattern
	return outer


func shot_source() -> String:
	return "%s.%s" % [source_name(), shot_tag if shot_tag != "" else "other"]


# Evenly spaced fan around `center_degrees` (180 = straight left). Not aimed.
# Bullet counts scale with the challenge mode (HARD x1.4, TOUHOU x2).
static func dense(n: int) -> int:
	return int(round(n * Game.density()))


func arc(count: int, spread_degrees: float, speed: float, center_degrees: float = 180.0):
	var outer = _tag("arc")
	center_degrees = 180.0 + (center_degrees - 180.0) * mirror   # flips every 4-bar phrase
	if Game.density() > 1.0:
		spread_degrees /= Game.density()
		count = dense(count)
	if Game.assist >= 1:
		count = max(count - Game.assist, 3)
		spread_degrees *= 1.2
	for i in count:
		var angle = deg_to_rad(center_degrees + (i - (count - 1) / 2.0) * spread_degrees)
		fire_shot(Vector2.from_angle(angle), speed)
	shot_tag = outer


# Rotating arms: each call fires one shot per arm and turns the spiral by step_degrees.
func spiral(arms: int, speed: float, step_degrees: float, kind: int = EnemyShot.Kind.RICE):
	var outer = _tag("spiral")
	arms = dense(arms)
	if Game.assist >= 2 and arms > 1:
		arms -= 1
	for i in arms:
		fire_shot(Vector2.from_angle(spiral_angle + TAU * i / arms), speed, kind)
	spiral_angle += deg_to_rad(step_degrees)
	shot_tag = outer


# A column of bullets across the screen at the boss's front, leaving a gap of gap_size pixels
# centred on gap_y. Bullets travel straight left.
func wall(gap_y: float, gap_size: float, speed: float, spacing: float = 46.0):
	var outer = _tag("wall")
	spacing /= sqrt(Game.density())
	if Game.assist > 0:
		gap_size *= 1.25
	var x = global_position.x - hit_radius
	var y = 70.0
	while y < 660.0:
		if absf(y - gap_y) > gap_size / 2.0:
			_spawn_shot(Vector2(x, y), Vector2.LEFT, speed)
		y += spacing
	if stave:
		wall_clock = stave.clock
		wall_x = x
		wall_speed = speed * Game.shot_speed_factor()
		wall_gap_y = gap_y
		wall_gap_half = gap_size / 2.0
	shot_tag = outer


# Aimed spread (only used by endless-mode extras now).
func fan(count: int, spread_degrees: float, speed: float):
	var outer = _tag("fan")
	if Game.assist >= 2:
		count = max(count - 2, 3)
	var base = (player_position() - global_position).angle()
	for i in count:
		var angle = base + deg_to_rad((i - (count - 1) / 2.0) * spread_degrees)
		fire_shot(Vector2.from_angle(angle), speed)
	shot_tag = outer


func ring(count: int, speed: float, offset_angle: float = 0.0, kind: int = 0):
	var outer = _tag("ring")
	count = ring_count(count)
	for i in count:
		fire_shot(Vector2.from_angle(offset_angle + TAU * i / count), speed, kind)
	shot_tag = outer


# Bullets in a ring for this challenge and assist (also The Big Cheese's wheel).
static func ring_count(count: int) -> int:
	count = dense(count)
	if Game.assist >= 2:
		count = maxi(count - 4, 6)
	return count


# Touhou-style helpers -------------------------------------------------------------------
# A "flower": `petals` rings fired at once at slightly different speeds, so the burst opens
# into layered petals. Kind ORB/RICE/CANDY.
func flower(petals: int, count: int, speed: float, kind: int = EnemyShot.Kind.RICE, offset: float = 0.0):
	var outer = _tag("flower")
	if Game.assist >= 1:
		petals = max(petals - 1, 1)
	for p in petals:
		ring(count, speed * (1.0 - 0.18 * p), offset + p * PI / count, kind)
	shot_tag = outer


# Freeze-and-scatter: a ring that flies out, stops dead on the next beat, holds for a beat,
# then every bullet re-aims at the cat (with `then_turn` radians of fan per bullet).
func freeze_ring(count: int, speed: float, then_speed: float, kind: int = EnemyShot.Kind.ORB, offset: float = 0.0):
	var outer = _tag("freeze_ring")
	count = dense(count)
	if Game.assist >= 1:
		count = max(count - 4, 4)
	var spb = Conductor.seconds_per_beat
	for i in count:
		var shot = fire_shot(Vector2.from_angle(offset + TAU * i / count), speed, kind)
		shot.freeze(spb * 0.9, spb, then_speed, true, (i - (count - 1) / 2.0) * 0.06)
	shot_tag = outer


# ROSE (playtest 4: "closer to Touhou"): a ring whose bullet speeds follow a rose curve,
# so it blooms into `petals` petals as it expands.
func rose(count: int, speed: float, petals: int, offset: float = 0.0, kind: int = EnemyShot.Kind.RICE):
	var outer = _tag("rose")
	count = rose_count(count)
	for i in count:
		var a = offset + TAU * i / count
		fire_shot(Vector2.from_angle(a), speed * _petal(petals, a), kind)
	shot_tag = outer


# Bullets in a rose for this challenge and assist (also Sho's dumbbells).
static func rose_count(count: int) -> int:
	count = dense(count)
	if Game.assist >= 1:
		count = maxi(count - 6, 8)
	return count


# The share of a rose's speed that a bullet at angle `a` flies with.
static func _petal(petals: int, a: float) -> float:
	return 0.45 + 0.55 * absf(cos(petals * a / 2.0))


# DUMBBELLS (backlog H2, Sho's signature): rose()'s bullets, two neighbours at a time joined into a
# dumbbell (dumbbell.gd) that flies between their two directions at their mean speed, its plates
# `reach` px from the middle. An odd bullet left over flies as in the rose. `juggled`: neighbours turn
# in opposite directions (Sho MAX). With help the dumbbells are shorter by as much as they fly slower:
# they turn with the music, so a slow one would sweep a wider lane (game-balance).
func dumbbells(count: int, speed: float, petals: int, offset: float, kind: int, reach: float, juggled: bool = false) -> void:
	var outer = _tag("dumbbells")
	reach *= 1.0 - Game.assist_slowdown()
	count = rose_count(count)
	for i in range(0, count, 2):
		var a = offset + TAU * i / count
		if i + 1 >= count:
			fire_shot(Vector2.from_angle(a), speed * _petal(petals, a), kind)
			break
		var b = offset + TAU * (i + 1) / count
		var out = Vector2.from_angle((a + b) / 2.0)
		var mean = speed * (_petal(petals, a) + _petal(petals, b)) / 2.0
		var plates = [fire_shot(out, mean, kind), fire_shot(out, mean, kind)]
		Dumbbell.join(plates[0], plates[1], plates[0].position, plates[0].velocity, reach, -mirror if juggled and i % 4 == 2 else mirror)
	shot_tag = outer


# Once ever, ahead of any waiting banner (HUD), from the bar before the first dumbbells on. Called on
# every beat of a card that throws them: a card can begin in the middle of a bar.
const DUMBBELL_HINT = "DODGE THE DUMBBELLS!  they flip on every beat - keep outside their rings"

func hint_dumbbells(bar: int) -> void:
	if (signature_bar(bar) or signature_bar(bar + 1)) and not Game.tutorial_mode and Game.first_time("dumbbells"):
		Game.hint.emit(DUMBBELL_HINT)


# The bars a boss plays its signature pattern in (backlog H2: it builds with the song). Not in the
# calm bars (intro, bridge), and in the first A section only on even bars.
const FIRST_A = EnemyShot.HOP_BEAT4_BARS   # [first, end) loop bars

static func signature_bar(bar: int) -> bool:
	if PlanetTwists.calm_bar(bar):
		return false
	var loop_bar = bar % MusicPatterns.BARS
	return bar % 2 == 0 or loop_bar < FIRST_A.x or loop_bar >= FIRST_A.y


# CURTAIN ("rain"): bullets drop from the top edge across the screen in columns, with a
# gentle sideways drift; `gap_x` leaves a safe column you can sit in.
# Backlog 0.D5 step 1: assisted players also get a thinner curtain (and pincer): one column fewer
# per assist level, never below CURTAIN_ASSIST_MIN_COLUMNS. Wider spacing alone could narrow the
# safe hole (fewer columns fall inside the fixed gap), so when assisted the cut reaches at least one
# column spacing either side of gap_x (see _safe_half_gap): the hole is then 2-3 spacings wide
# instead of 2, so it never gets narrower. Both levers count: at assist 1 most of the relief is the
# wider hole (PR #19 lab). This holds for bosses firing from their slot (x 1060); far left of it the
# hole would stop growing with assist.
const CURTAIN_ASSIST_MIN_COLUMNS = 7
const ASSIST_GAP_WIDEN = 1.25   # assisted: the fixed cut around gap_x is 25% wider


# Half-width of the cut around gap_x: `base_half` unassisted; assisted, the wider cut and at least
# one column spacing (x1.01, so the strict < also cuts a column sitting exactly one spacing away).
static func _safe_half_gap(base_half: float, width: float, columns: int) -> float:
	if Game.assist <= 0:
		return base_half
	return maxf(base_half * ASSIST_GAP_WIDEN, width / columns * 1.01)

func curtain(columns: int, speed: float, gap_x: float, kind: int = EnemyShot.Kind.ORB, drift: float = 0.0):
	var outer = _tag("curtain")
	columns = curtain_columns(columns)
	var width = global_position.x - 140.0
	var half_gap = _safe_half_gap(75.0, width, columns)
	for i in columns:
		var x = 60.0 + width * (i + 0.5) / columns
		if absf(x - gap_x) < half_gap:
			continue
		_spawn_shot(Vector2(x, 24.0), Vector2(drift, 1.0).normalized(), speed, kind)
	shot_tag = outer


# Columns a curtain or pincer fires for this challenge and assist (HARD/TOUHOU never have assist).
static func curtain_columns(columns: int) -> int:
	columns = dense(columns)
	if Game.assist > 0:
		columns = maxi(columns - Game.assist, mini(columns, CURTAIN_ASSIST_MIN_COLUMNS))
	return columns


# SUN: a spiral that reverses its spin every bar, drawing a zigzag lattice.
var spin_dir = 1.0
var _sun_bar = -1

func sun(arms: int, speed: float, step_degrees: float, bar: int, kind: int = EnemyShot.Kind.RICE):
	var outer = _tag("sun")
	if bar != _sun_bar:
		_sun_bar = bar
		spin_dir = -spin_dir
	arms = dense(arms)
	if Game.assist >= 2 and arms > 1:
		arms -= 1
	for i in arms:
		fire_shot(Vector2.from_angle(spiral_angle + TAU * i / arms), speed, kind)
	spiral_angle += deg_to_rad(step_degrees) * spin_dir
	shot_tag = outer


# AIMED: `count` bullets in a tight fan straight at the cat (the classic "move or die" stream).
func aimed(count: int, speed: float, spread_degrees: float = 6.0, kind: int = EnemyShot.Kind.CANDY):
	var outer = _tag("aimed")
	var base = (player_position() - global_position).angle()
	for i in count:
		fire_shot(Vector2.from_angle(base + deg_to_rad((i - (count - 1) / 2.0) * spread_degrees)), speed, kind)
	shot_tag = outer


# --- pattern-diversity pass (generic danmaku archetypes) ---------------------------------
# BUTTERFLY: two mirrored fans of rice that curve in opposite directions, opening like wings.
func butterfly(count: int, speed: float, curve_rad: float):
	var outer = _tag("butterfly")
	count = dense(count)
	for side in [-1.0, 1.0]:
		for i in count:
			var a = PI + side * deg_to_rad(15.0 + i * 12.0)
			var shot = fire_shot(Vector2.from_angle(a), speed, EnemyShot.Kind.RICE)
			shot.curve = -side * curve_rad
	shot_tag = outer


# GALAXY: a spiral that starts crawling and then accelerates outward.
func galaxy(arms: int, accel: float, step_degrees: float):
	var outer = _tag("galaxy")
	arms = dense(arms)
	if Game.assist >= 2 and arms > 1:
		arms -= 1
	for i in arms:
		var shot = fire_shot(Vector2.from_angle(spiral_angle + TAU * i / arms), 40.0, EnemyShot.Kind.RICE)
		shot.accel = accel
		shot.max_speed = 300.0 * Game.shot_speed_factor()
	spiral_angle += deg_to_rad(step_degrees) * mirror
	shot_tag = outer


# BOUNCE FAN: a wide fan toward the top and bottom edges that bounces once - the screen edges
# become part of the pattern.
func bounce_fan(count: int, speed: float):
	var outer = _tag("bounce_fan")
	count = dense(count)
	for i in count:
		var a = PI + deg_to_rad(lerp(-70.0, 70.0, float(i) / max(count - 1, 1)))
		var shot = fire_shot(Vector2.from_angle(a), speed, EnemyShot.Kind.CANDY)
		shot.bounces = 1
	shot_tag = outer


# SPLIT ORBS: slow orbs that burst into a small cross of rice on the next off-beat hi-hat.
# Returns the orbs (Frostbite's hail adjusts them; `tag` names them for the bot death causes).
func split_orbs(count: int, speed: float, pieces: int = 4, tag: String = "split_orbs") -> Array[EnemyShot]:
	var outer = _tag(tag)
	count = dense(count)
	if Game.assist >= 1:
		pieces = 3
	var orbs: Array[EnemyShot] = []
	for i in count:
		var shot = fire_shot(Vector2.from_angle(PI + deg_to_rad((i - (count - 1) / 2.0) * 22.0)), speed, EnemyShot.Kind.ORB)
		shot.split = pieces
		orbs.append(shot)
	shot_tag = outer
	return orbs


# SNAKE: one rice bullet aimed at the cat with a sinusoidal wobble - called on every hi-hat it
# draws a wriggling stream that follows you (step = the call counter).
func snake(step: int, speed: float, wobble_degrees: float = 18.0):
	var outer = _tag("snake")
	var aim = (player_position() - global_position).angle()
	fire_shot(Vector2.from_angle(aim + deg_to_rad(sin(step * 0.8) * wobble_degrees)), speed, EnemyShot.Kind.RICE)
	shot_tag = outer


# SEARCHLIGHT: a short fan of `count` bullets whose centre sweeps up and down over a bar
# (angle from `phase` 0..1) - a moving beam made of bullets.
func searchlight(phase: float, count: int, speed: float):
	var outer = _tag("searchlight")
	var center = PI + sin(phase * TAU) * deg_to_rad(55.0)
	for i in dense(count):
		fire_shot(Vector2.from_angle(center + deg_to_rad((i - (count - 1) / 2.0) * 3.0)), speed, EnemyShot.Kind.CANDY)
	shot_tag = outer


# PINCER: bullets drop from the top and rise from the bottom in matching columns, closing on
# the middle; `gap_x` leaves a safe column. Assisted: thinner like a curtain (backlog 0.D5 step 1).
func pincer(columns: int, speed: float, gap_x: float):
	var outer = _tag("pincer")
	columns = curtain_columns(columns)
	var width = global_position.x - 180.0
	var half_gap = _safe_half_gap(90.0, width, columns)
	for i in columns:
		var x = 80.0 + width * (i + 0.5) / columns
		if absf(x - gap_x) < half_gap:
			continue
		_spawn_shot(Vector2(x, 24.0), Vector2.DOWN, speed, EnemyShot.Kind.RICE)
		_spawn_shot(Vector2(x, 696.0), Vector2.UP, speed, EnemyShot.Kind.RICE)
	shot_tag = outer


# A few loose random shots toward the left half of the screen (spice, not the main pattern).
func spray(count: int, speed: float, kind: int = EnemyShot.Kind.CANDY):
	var outer = _tag("spray")
	if Game.assist >= 1:
		count = max(count / 2, 1)
	for i in dense(count):
		fire_shot(Vector2.from_angle(PI + randf_range(-0.9, 0.9)), speed * randf_range(0.7, 1.2), kind)
	shot_tag = outer


# Music ties (playtest 5): every boss bullet pulses with the beat; the boss bounces on the
# kick drum; in armoured cards the spiral streams on the off-beat hi-hats; and patterns
# mirror every 4-bar phrase (one loop of the song): `mirror` is +1 / -1.
var mirror = 1.0
var base_scale = Vector2.ONE


func fire_shot(direction: Vector2, speed: float = 320.0, kind: int = 0) -> EnemyShot:
	var shot = super(direction, speed, kind)
	shot.pulse = true
	return shot


func _on_eighth(n: int):
	if entering or is_dead or card < 0 or card_intro > 0 or stunned_beats > 0 or not is_inside_tree():
		return
	if n % 2 == 1:
		on_hat(n)


# Override: what to fire on the off-beat hi-hat. Default: armoured cards stream one rice
# bullet along the spiral, turning the spiral into a continuous rhythmic stream.
func on_hat(_n: int):
	if cards[card].armored and Game.assist < 2:
		spiral(1, 140.0, 13.0 * mirror)


func _spawn_shot(at: Vector2, direction: Vector2, speed: float, kind: int = 0):
	var shot = EnemyShot.create(at, direction, speed * Game.shot_speed_factor(), kind)
	shot.pulse = true
	shot.volley = "%d:%d" % [get_instance_id(), Engine.get_physics_frames()]
	shot.source = shot_source()
	shot.note = _firing_notes
	shot.hop = _note_hop
	shot.skin = shot_skin()
	get_tree().current_scene.add_child(shot)


# Slow, predictable vertical drift (keeps the boss easy to aim at).
func drift_to(y: float, seconds: float):
	create_tween().tween_property(self, "position:y", clamp(y, DRIFT_RANGE.x, DRIFT_RANGE.y), seconds).set_trans(Tween.TRANS_SINE)


# Override for a phase-2 entrance.
func on_phase_2():
	pass


func _draw():
	if is_dead:
		return
	if card_intro > 0:
		# invulnerable while the card's name shows: a soft white halo
		draw_arc(Vector2.ZERO, hit_radius + 10.0, 0, TAU, 48, Color(1, 1, 1, 0.5), 4.0)
	if not is_armored() and not is_stunned():
		return
	if stunned_beats > 0:
		# dizzy stars while stunned
		var t = Time.get_ticks_msec() / 1000.0
		for i in 3:
			var p = Vector2.from_angle(t * 4.0 + TAU * i / 3.0) * Vector2(50, 16) + Vector2(0, -hit_radius - 10)
			draw_circle(p, 6.0, Color(1, 0.9, 0.3))
		return
	# beat armour: one glowing pip per remaining point, around the boss, pulsing on the beat
	var pips = int(ceil(armor))
	var pulse = 0.6 + 0.4 * (1.0 - Conductor.beat_phase())
	for i in int(ARMOR_PIPS):
		var a = -PI / 2.0 + TAU * i / ARMOR_PIPS
		var p = Vector2.from_angle(a) * (hit_radius + 18.0)
		if i < pips:
			draw_circle(p, 11.0, Color(1, 0.85, 0.3, pulse))
			draw_circle(p, 6.0, Color(1, 1, 1, pulse))
		else:
			draw_arc(p, 9.0, 0, TAU, 12, Color(1, 1, 1, 0.25), 2.0)
	draw_arc(Vector2.ZERO, hit_radius + 18.0, 0, TAU, 48, Color(1, 0.85, 0.3, 0.35 * pulse), 3.0)


func die():
	if not is_dead:
		Game.shake(18.0)
		Sfx.meow("boss_defeat")
	super()


func is_off_screen_left() -> bool:
	return false


func _drop():
	var rewards = [Pickup.Type.YARN, Pickup.Type.BATTERY]
	for i in 5:
		rewards.append(Pickup.Type.CHEESE)
	for i in rewards.size():
		var offset = Vector2.from_angle(TAU * i / rewards.size()) * 50.0
		get_tree().current_scene.add_child.call_deferred(Pickup.create(rewards[i], global_position + offset))


func player_position() -> Vector2:
	var player = get_tree().get_first_node_in_group("player") as Node2D
	return player.global_position if player else global_position + Vector2.LEFT * 500


# Spawns helper enemies that fly in from the boss.
func summon(scene: PackedScene, slots: Array, health: float):
	for i in slots.size():
		var add = scene.instantiate()
		add.position = global_position
		add.slot_position = slots[i]
		add.max_health = health
		if add is Grunt:
			add.fire_slot = i
			# beginner care: boss-launched grunts don't shoot while assisted
			add.fire_slots = 1_000_000 if Game.assist > 0 else 4
			add.marching = Game.assist == 0   # ...and don't march into the cat
		get_tree().current_scene.add_child.call_deferred(add)
