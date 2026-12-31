extends Node2D

# Fires toward the mouse.
# - Pressing SPACE (the "shoot" action; the mouse aims) fires immediately and is judged:
#     PERFECT x2 damage, GOOD x1.5, off-beat x0.8 (and the combo resets).
# - Holding SPACE fires automatically on every 8th note (twice per beat): HELD_DAMAGE, not
#   judged, no combo - an easy fallback that keeps the groove (playtest 2: once per beat felt
#   "chunky").
# Three weapons (Game.Weapon), switched with 1/2/3, Q/E or the mouse wheel. Gun level 1-5
# (yarn) powers the equipped weapon. Playtest 3: Fish made aiming pointless and Spread was a
# trap, so each weapon now has its own job:
#   FISH   (default) - FISH_COUNT[level] homing fish at FISH_DAMAGE. Effortless; lowest damage.
#   LASER  - one fast piercing bolt, LASER_BASE + LASER_PER_LEVEL per level (~1.7-2.3x Fish held).
#            The reward for aiming while you dodge.
#   SPREAD - a close-range shotgun: 2 + level pellets, full damage up close, falling off with
#            distance (see PlayerShot), short range, and pellets ERASE enemy bullets they touch.
# F unleashes a banked CATNIP OVERDRIVE (see OverdriveBeam).

const SPREAD_DEGREES = 11.0
const CLICK_DAMAGE = 1.0
const HELD_DAMAGE = 0.6
const LASER_BASE = 0.8
const LASER_PER_LEVEL = 0.25   # balance 2026-11-29: was 0.4 (laser was ~3.4x fish on-beat, the comment above says 1.2-1.6x)
# playtest 5: "obliterating playthroughs with fish" -> weaker (0.5 -> 0.35), fewer at Lv2/4,
# and they turn slower (PlayerShot.FISH_TURN_RATE), so aiming the laser clearly pays more.
const FISH_COUNT = [0, 1, 1, 2, 2, 3]
const FISH_DAMAGE = 0.35
const ASSIST_FISH_BONUS = 1.5   # beginner care: fish hit harder after a game over / in Relaxed
const LASER_CRIT = 1.5   # playtest 4: a PERFECT laser shot is a critical hit
const JUDGEMENT_DAMAGE = {
	Conductor.Judgement.MISS: 0.8,   # balance 2026-11-29: was 1.0 (mashing out-damaged rhythm play); 0.6 starved beginners
	Conductor.Judgement.GOOD: 1.5,
	Conductor.Judgement.PERFECT: 2.0,
}
# a held shot is skipped if the player clicked this close to it (no double shots)
const CLICK_SUPPRESS_MSEC = 150
const SOUNDS = ["shoot", "shoot_laser", "shoot_fish"]   # per Game.Weapon

@onready var player: Shmitten = get_parent()

var last_click_msec = -100000
var last_half = -1


# PAWFRAME MK-IX (MECHA-MEOW) weapons, real-robot style: every shot is one heavy piercing
# BEAM RIFLE bolt (MECH_RIFLE x damage); on every bar the BEAM SABER slashes a SABER_RADIUS arc in
# front of the mech, hitting each mouse for SABER_DAMAGE and cutting the bullets it touches.
const MECH_RIFLE = 3.0
const SABER_RADIUS = 190.0
const SABER_ARC = 1.4   # radians either side of the aim
const SABER_DAMAGE = 6.0


func _ready():
	Conductor.beat.connect(_on_beat)
	Conductor.bar.connect(_on_bar)
	Conductor.track_started.connect(func(_track): _big_one_beat = -1; _shadow_beat = Game.NO_BEAT; _crossfire.clear())   # beats count from 0 again


func _on_bar(_n: int):
	if not is_inside_tree() or not player.is_mech() or not player.can_shoot():
		return
	saber_slash()


# Returns how many mice the slash hit.
func saber_slash() -> int:
	var aim = aim_now()
	var facing = (aim - global_position).angle()
	var hits = 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var to = e.global_position - global_position
		if not e.is_dead and to.length() <= SABER_RADIUS + 30.0 and absf(angle_difference(facing, to.angle())) <= SABER_ARC:
			e.take_hit(SABER_DAMAGE, to.normalized(), Conductor.Judgement.GOOD)
			hits += 1
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		var to = shot.global_position - global_position
		if to.length() <= SABER_RADIUS and absf(angle_difference(facing, to.angle())) <= SABER_ARC:
			shot.queue_free()
	saber_fx = {"facing": facing, "time": 0.25}
	queue_redraw()
	Sfx.play("laser", -4.0)
	Game.track("saber_slashes")
	return hits


var saber_fx = {}


func _draw():
	if saber_fx.is_empty():
		return
	var a = saber_fx.time / 0.25
	var f = saber_fx.facing
	draw_arc(Vector2.ZERO, SABER_RADIUS * 0.85, f - SABER_ARC, f + SABER_ARC, 32, Color(1, 0.55, 0.85, a), 14.0)
	draw_arc(Vector2.ZERO, SABER_RADIUS * 0.85, f - SABER_ARC, f + SABER_ARC, 32, Color(1, 1, 1, a), 4.0)


func _unhandled_input(event):
	if event.is_action_pressed("shoot"):
		click()
	elif event.is_action_pressed("weapon_next"):
		Game.cycle_weapon(1)
	elif event.is_action_pressed("weapon_prev"):
		Game.cycle_weapon(-1)
	elif event.is_action_pressed("weapon_1"):
		Game.set_weapon(Game.Weapon.SPREAD)
	elif event.is_action_pressed("weapon_2"):
		Game.set_weapon(Game.Weapon.LASER)
	elif event.is_action_pressed("weapon_3"):
		Game.set_weapon(Game.Weapon.FISH)
	elif event.is_action_pressed("overdrive"):
		unleash_overdrive()
	elif event is InputEventMouseButton and event.pressed and not Game.drawing:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			Game.cycle_weapon(-1)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			Game.cycle_weapon(1)


# The off-beat 8th notes (the on-beat ones come from the Conductor's beat signal).
func _process(delta):
	if not Game.drawing:
		_aim_point = aim_now()
	if not saber_fx.is_empty():
		saber_fx.time -= delta
		queue_redraw()
		if saber_fx.time <= 0.0:
			saber_fx = {}
	if not Conductor.playing:
		return
	if player.can_shoot():
		Game.track("seconds_" + ["spread", "laser", "fish"][Game.weapon], delta)
	var half = int(floor(Conductor.beat_position() * 2.0))
	if half != last_half:
		last_half = half
		if half % 2 == 1:
			pulse()


func _on_beat(_n: int):
	if not is_inside_tree():
		return
	pulse()


# One held-fire tick.
func pulse():
	if BeatCalibration.open_count > 0 or CardPick.open_count > 0:
		return   # SPACE taps the beat-calibration overlay or takes a card, it doesn't shoot
	if Input.is_action_pressed("shoot") and Conductor.ticks_msec() - last_click_msec > CLICK_SUPPRESS_MSEC:
		fire(HELD_DAMAGE)
		if player.can_shoot() and not player.is_mech():
			_held_in_a_row += 1
		if _held_in_a_row == HOLD_HINT_AFTER and Game.cat_data().echo > 0.0 and Game.first_time("shadow_held"):
			Game.hint.emit(HOLD_HINT % Game.btn("SPACE", "A"))


func unleash_overdrive() -> bool:
	if Game.overdrive != 1 or not player.can_shoot() or not get_tree().get_nodes_in_group("overdrive_beams").is_empty():
		return false   # (CATNIP STASH can bank one while the last still burns)
	get_tree().current_scene.add_child(OverdriveBeam.create(player))
	return true


# A deliberate click: judged on the beat.
func click():
	if not player.can_shoot():
		return
	last_click_msec = Conductor.ticks_msec()
	_held_in_a_row = 0
	var judgement = Conductor.judge()
	Game.register_judgement(judgement)
	fire(CLICK_DAMAGE * JUDGEMENT_DAMAGE[judgement], judgement)
	if judgement != Conductor.Judgement.MISS:
		_leave_shadow(judgement)
	if judgement == Conductor.Judgement.PERFECT:
		Sfx.play("perfect", -10.0)
		if Game.has_treat("one"):
			_throw_big_one()


# THE BIG ONE (a ZOOMIES RUN treat): once per bar, a PERFECT shot on its first beat.
var _big_one_beat: int = -1

func _throw_big_one():
	var beat_index = int(round(Conductor.beat_position()))
	if beat_index % Conductor.BEATS_PER_BAR != 0 or beat_index == _big_one_beat:
		return
	_big_one_beat = beat_index
	var aim = aim_now()
	get_tree().current_scene.add_child(YarnBall.create(global_position, aim - global_position))


# ECHO (scripts/cats.gd): an on-beat tap leaves a shadow that fires it again on the next beat. One a beat,
# so a double tap makes no second one. The mech has none.
const SHADOW_HINT = "Your SHADOW stays behind and shoots at your cursor on the next beat!"
const HOLD_HINT = "TAP %s on the beat!  Holding it makes no shadow"
const HOLD_HINT_AFTER = 16   # held shots in a row: 8 beats
var _held_in_a_row: int = 0
var _aim_point: Vector2 = Vector2.ZERO   # the last aim that was not a spell being drawn
var _shadow: ShadowCat = null            # the latest one
var _shadow_beat: int = Game.NO_BEAT
var _crossfire: Crossfire = Crossfire.new()
var _shadows_fired: int = 0

func _leave_shadow(judgement: int) -> void:
	var share: float = Game.cat_data().echo
	var beat_index: int = roundi(Conductor.beat_position())
	if share <= 0.0 or player.is_mech():
		return
	var damage: float = share * _clawed(CLICK_DAMAGE * JUDGEMENT_DAMAGE[judgement])
	if beat_index == _shadow_beat:
		if is_instance_valid(_shadow) and damage > _shadow.damage:   # a GOOD, then a PERFECT: the better one counts
			_shadow.damage = damage
			_shadow.judgement = judgement
		return
	_shadow_beat = beat_index
	if not Game.combo_paused() and Game.first_time("shadow"):
		Game.hint.emit(SHADOW_HINT)
	_shadow = ShadowCat.create(player, beat_index, damage, judgement)
	get_tree().current_scene.add_child(_shadow)


# The shadow's shots, on its beat.
func shadow_volley(shadow: ShadowCat, at: Vector2) -> void:
	var direction: Vector2 = _aim_point - at if Game.drawing and _aim_point.distance_to(at) >= 1.0 else _aim_from(at)
	var shots: Array[PlayerShot] = _volley(at, direction, shadow.weapon, shadow.gun_level, shadow.damage, -1, shadow.judgement == Conductor.Judgement.PERFECT)
	_crossfire.add_echo(shadow.tap + 1, shots, shadow.judgement)
	for shot in shots:
		shot.echo_of = shadow.judgement
		shot.tap = shadow.tap
		get_tree().current_scene.add_child(shot)
	_shadows_fired += 1
	if _shadows_fired >= Crossfire.HINT_AFTER:
		Crossfire.teach("crossfire")
	if _shadows_fired >= 3 * Crossfire.HINT_AFTER and not Game.tips_seen.has("crossfire_done"):
		Crossfire.teach("crossfire_again")
	Sfx.play(SOUNDS[shadow.weapon], -16.0)


# Where a tap on the beat and this shadow's shot would meet in a mouse from two sides; INF: nowhere.
func crossing(shadow: ShadowCat) -> Vector2:
	if Game.cat_data().cross <= 0.0 or player.is_mech() or not player.can_shoot():
		return Vector2.INF
	var shadow_at: Vector2 = shadow.global_position + position
	var mouse: EnemyBase = _mouse_for(global_position, Game.weapon)
	if mouse == null or mouse != _mouse_for(shadow_at, shadow.weapon) or not Crossfire.two_sides(global_position, shadow_at, mouse.global_position):
		return Vector2.INF
	return mouse.global_position


# The mouse that a shot from here goes for: a fish the nearest one, the others the one at the crosshair, if
# the straight way there touches it.
const AT_CROSSHAIR = 60.0        # px
const AT_CROSSHAIR_BOSS = 110.0
const OFF_LINE = 26.0            # px from the middle of the mouse
const OFF_LINE_BOSS = 80.0

func _mouse_for(from: Vector2, weapon: int) -> EnemyBase:
	var fish: bool = weapon == Game.Weapon.FISH
	var to: Vector2 = from if fish else aim_now()
	var line: Vector2 = from.direction_to(to)
	var best: EnemyBase = null
	var best_d: float = INF
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy.is_dead or enemy is Visitor or enemy is InterludeTarget:
			continue
		var d: float = enemy.global_position.distance_to(to)
		var reach: float = PlayerShot.FISH_SEEK_RANGE if fish else (AT_CROSSHAIR_BOSS if enemy is Boss else AT_CROSSHAIR)
		if weapon == Game.Weapon.SPREAD and enemy.global_position.distance_to(from) > PlayerShot.BOLT_RANGE:
			continue
		if not fish and absf(line.cross(enemy.global_position - from)) > (OFF_LINE_BOSS if enemy is Boss else OFF_LINE):
			continue
		if d < best_d and d <= reach:
			best_d = d
			best = enemy
	return best


func aim_now() -> Vector2:
	return Game.aim_override if Game.aim_override != null else get_global_mouse_position()


func _aim_from(at: Vector2) -> Vector2:
	var aim: Vector2 = aim_now()
	return aim - at if aim.distance_to(at) >= 1.0 else Vector2.RIGHT


# SHARP CLAWS (a treat) counts for the cat, her mech and her shadow.
func _clawed(damage: float) -> float:
	return damage * (ZoomiesRun.CLAWS_DAMAGE if Game.has_treat("claws") else 1.0)


func fire(damage: float = CLICK_DAMAGE, judgement: int = -1):
	if not player.can_shoot():
		return
	damage = _clawed(damage)
	var direction = _aim_from(global_position)
	var scene = get_tree().current_scene
	if player.is_mech():
		var rifle = PlayerShot.create(global_position + direction.normalized() * 40.0, direction, damage * MECH_RIFLE * (1.0 + 0.2 * (Game.gun_level - 1)), judgement, PlayerShot.Kind.LASER)
		rifle.scale = Vector2(1.6, 1.6)
		scene.add_child(rifle)
		Sfx.play("shoot_laser", -3.0)
		return
	var shots: Array[PlayerShot] = _volley(global_position, direction, Game.weapon, Game.gun_level, damage * Game.cat_data().tap, judgement, judgement == Conductor.Judgement.PERFECT)
	if Game.cat_data().cross > 0.0 and judgement > Conductor.Judgement.MISS:
		# (SPREAD: one pellet's worth. Up close its many pellets are strong enough.)
		var whole: float = shots[0].damage * (1 if Game.weapon == Game.Weapon.SPREAD else shots.size())
		_crossfire.add_tap(shots[0].tap, shots, judgement, whole * Game.cat_data().cross)
	for shot in shots:
		scene.add_child(shot)
	Sfx.play(SOUNDS[Game.weapon], -4.0 if judgement == Conductor.Judgement.PERFECT else -8.0)


# One shot of a weapon: everything it throws, not yet in the scene. crit: it was a PERFECT tap (LASER).
func _volley(at: Vector2, direction: Vector2, weapon: int, gun_level: int, damage: float, judgement: int, crit: bool) -> Array[PlayerShot]:
	var shots: Array[PlayerShot] = []
	var base_angle: float = direction.angle()
	gun_level = clampi(gun_level, 1, Game.MAX_GUN_LEVEL)
	match weapon:
		Game.Weapon.LASER:
			var bolt = PlayerShot.create(at, direction, damage * power(Game.Weapon.LASER, gun_level) * (LASER_CRIT if crit else 1.0), judgement, PlayerShot.Kind.LASER)
			bolt.crit = crit
			shots.append(bolt)
		Game.Weapon.FISH:
			var count = FISH_COUNT[gun_level]
			for i in count:
				var offset = deg_to_rad((i - (count - 1) / 2.0) * 25.0)
				var fish_damage = FISH_DAMAGE * (ASSIST_FISH_BONUS if Game.assist > 0 else 1.0)
				shots.append(PlayerShot.create(at, Vector2.from_angle(base_angle + offset), damage * fish_damage, judgement, PlayerShot.Kind.FISH))
		_:
			var streams = 2 + gun_level
			for i in streams:
				var offset = deg_to_rad((i - (streams - 1) / 2.0) * SPREAD_DEGREES)
				shots.append(PlayerShot.create(at, Vector2.from_angle(base_angle + offset), damage, judgement))
	return shots


# Damage one fire() deals at this gun level when every shot connects, before the judgement, crit,
# falloff and assist bonuses (Game.weapon_rank_steps: rank follows this, 0.D5 step 2c).
# LASER's number is a damage multiplier and SPREAD's counts pellets at CLICK_DAMAGE: compare levels of
# one weapon with it, not weapons with each other.
static func power(w: int, level: int) -> float:
	level = clampi(level, 1, Game.MAX_GUN_LEVEL)
	match w:
		Game.Weapon.LASER:
			return LASER_BASE + LASER_PER_LEVEL * (level - 1)
		Game.Weapon.FISH:
			return FISH_DAMAGE * FISH_COUNT[level]
	return CLICK_DAMAGE * (2 + level)


# How many projectiles one fire() makes with the current weapon (tests, HUD).
static func shots_per_fire() -> int:
	match Game.weapon:
		Game.Weapon.LASER:
			return 1
		Game.Weapon.FISH:
			return FISH_COUNT[clamp(Game.gun_level, 1, 5)]
	return 2 + Game.gun_level
