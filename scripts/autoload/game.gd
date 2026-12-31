extends Node

# Global run state (autoload "Game"): score, lives, skill charges, cheese, gun level.

signal score_changed(score: int)
signal lives_changed(lives: int)
signal charges_changed(charges: int, cheese: int)
signal gun_level_changed(level: int)
signal weapon_changed(weapon: int)
signal dance_changed(active: bool)
signal overdrive_changed(state: int)   # 0 none, 1 ready (banked), 2 active
signal grazed(at: Vector2, on_beat: bool)
signal mech_parts_changed(parts: int)
signal mech_core_ready
signal mech_changed(active: bool)   # dance break between waves (see LevelRunner)
signal wave_changed(wave: int)
signal game_over
signal combo_changed(combo: int, multiplier: int)
signal hint(text: String)   # short gameplay suggestions shown as a banner
signal judged(judgement: int)
signal reward(kind: String)          # "battery" (combo milestone) / "yarn" (yarn count)
signal yarn_progress_changed(hits: int)   # 0..YARN_EVERY-1, for the HUD
signal level_changed(level: int)
signal shake_requested(strength: float)
signal fever_changed(active: bool)
signal second_wind_changed(active: bool)
# cause: "shot", "ram", "beam" (for stats). source (backlog 0.D5): what dealt it ("gunner",
# "frostbite.curtain", "dasher.beam"); only the bot runs use it for now.
signal player_hit(cause: String, source: String)

const START_LIVES = 3
const CHEESE_PER_CHARGE = 15   # balance 2026-11-29: was 10 (spells came too easily; 20 starved beginners)
const MAX_CHARGES = 3
const MAX_GUN_LEVEL = 5
# On-beat clicks in a row needed for score multiplier x1, x2, x3, x4
const COMBO_TIERS = [0, 5, 12, 24]
# Combo milestone (on-beat hits in a row): a battery every 24 = 6 bars (balance 2026-11-29: was 5,
# ~20 free charges a minute). Yarn has its own count since 2026-12-03, below.
const BATTERY_EVERY = 24
# Yarn (+1 gun level), backlog 0.D (2026-12-03): YARN_EVERY on-beat hits (8 bars), counted at most
# once per beat; an unprotected miss knocks the count back YARN_MISS_COST (1 bar), also at most once
# per beat. Before, yarn needed 32 hits IN A ROW: with honest combos (PR #5) only near-perfect
# players earned it. A player who never misses gets yarn as before (a double tap counts once).
# Deaths don't touch it (the gun level is their cost), a game over empties it, and nothing counts in
# a safe phase (see combo_paused).
const YARN_EVERY = 32
const YARN_MISS_COST = 4
const NO_BEAT = -1000000
var yarn_hits: int = 0
var _yarn_hit_beat: int = NO_BEAT
var _yarn_miss_beat: int = NO_BEAT
# Kills that weren't on-beat clicks drop 1 cheese every this many kills
const PLAIN_KILLS_PER_CHEESE = 4
# FEVER (rewards skilled players): every FEVER_EVERY on-beat hits in a row -> FEVER_BEATS beats
# of piercing, +50% damage shots and full music.
const FEVER_EVERY = 24   # balance 2026-11-29: was 16 (FEVER was on 30-45% of the time); 6 bars
const FEVER_BEATS = 8
const FEVER_DAMAGE = 1.5
var fever_beats = 0
var spell_power = 1.0   # Spell Chain multiplier for the skill being cast (set by GestureInput)

# Physics layer bits (match [layer_names] in project.godot)
const LAYER_PLAYER = 1
const LAYER_PLAYER_SHOT = 2
const LAYER_ENEMY = 4
const LAYER_ENEMY_SHOT = 8
const LAYER_PICKUP = 16

# Playfield in world/screen coordinates
const SCREEN = Rect2(0, 0, 1280, 720)

var score = 0
var lives = START_LIVES
var charges = 0
var cheese = 0
var gun_level = 1
# Weapons (playtest 2): switch any time with 1/2/3, Q/E or the mouse wheel. Gun level
# (yarn) powers whichever weapon is equipped. Kept across deaths and levels.
enum Weapon { SPREAD, LASER, FISH }
const WEAPON_NAMES = ["YARN SPREAD", "LASER POINTER", "FISH SEEKERS"]
const WEAPON_HINTS = ["point blank - eats bullets, beats shields & turrets", "aim it - strongest, pierces", "homing - easy, weaker"]
var weapon = Weapon.FISH   # playtest 3: Fish is the default; the others reward skill
var focus_override = false   # automated playthroughs hold "focus" with this
var dancing = false          # true during a dance break between waves
var player_ref: Node2D = null   # the cat (set by Shmitten; bullets use it for graze/aim)
var player_core = Vector2(-9999, -9999)   # cat hitbox centre, cached once per physics frame
var player_alive = false
# GRAZE (playtest 3, Touhou): a bullet passing very close counts once: GRAZE_SCORE points; on
# the beat it also builds toward cheese (1 per GRAZES_PER_CHEESE on-beat grazes).
const GRAZE_SCORE = 20
const GRAZES_PER_CHEESE = 3
var beat_grazes = 0
# In a run only this many grazes per wave or boss score: a turret never leaves, so a best score
# would go to whoever dodges the last one the longest.
# (Bots graze 15 times at most.)
const RUN_GRAZES_PER_WAVE = 20
const RUN_GRAZES_PER_BOSS = 60
var wave_grazes: int = 0
# CATNIP OVERDRIVE (playtest 3 idea): every OVERDRIVE_COMBO on-beat hits in a row banks one
# overdrive (max 1). Press F to unleash OVERDRIVE_SECONDS of a giant rainbow beam.
const OVERDRIVE_COMBO = 50
const OVERDRIVE_SECONDS = 5.0
var overdrive = 0   # 0 none, 1 ready, 2 active
# MECHA-MEOW (playtest 5): the rarest power-up. Earn MECH_PARTS_NEEDED parts by playing well -
# every boss spell card CAPTURED and every MECH_COMBO on-beat hits in a row give one part - and
# a golden MECH CORE drops; collect it to pilot the mech for Shmitten.MECH_SECONDS.
# Parts carry across planets (lost only on a game over).
# Playtest 6: 6 mechs in one run was not "very rare" -> 4 parts, combo parts every 75 hits,
# capture parts only for cards captured WITH a drawn spell, and at most one mech per planet
# (parts wait at 3/4 until the next planet).
const MECH_PARTS_NEEDED = 4
const MECH_COMBO = 75
var mech_parts = 0
var mech_used_this_level = false
var magnet_until = -1.0
# RANK (classic shmup dynamic difficulty, content pass): the stronger your gun, the tougher the
# mice - so skilled players get meatier fights while beginners (who lose gun levels when hit)
# barely notice. Applied to health when an enemy spawns. On NORMAL the steps follow the equipped
# weapon's power (weapon_rank_steps, 0.D5 step 2c).
const RANK_PER_GUN_LEVEL = 0.15        # mice: up to x1.6 at gun level 5
const BOSS_RANK_PER_GUN_LEVEL = 0.0    # balance 2026-11-29: was 0.075; the weaker laser scaling keeps boss times


# 0.D5 step 2b: while assisted on NORMAL (after a game over, and always on RELAXED), mice ignore this
# many rank levels, so a gun level handed back to a struggling player is not taken back as tougher
# mice (with Fish, Lv 2 was a 13% nerf in waves). HARD, BULLET HELL (never assisted) and Endless keep
# the full rank.
const ASSIST_RANK_RELIEF = 1
# 0.D5 step 2c: a weapon other than Fish was equipped on this planet (reset by set_level).
var other_weapon_this_level = false
# gun.gd, loaded on first use: preloading it from this autoload does not compile (gun.gd's own
# references to the autoloads cannot be resolved while Game itself is being compiled).
var _gun_script_cache: GDScript = null
# Beginner care: mice lose this share of health per assist level, up to ASSIST_HEALTH_CARE_MAX levels.
const ASSIST_HEALTH_CARE = 0.15
const ASSIST_HEALTH_CARE_MAX = 2


# Rank levels the mice count: the equipped weapon's power steps (below), minus the assisted
# relief, never below 0. Once another weapon or the mech has been used on this planet, the raw
# gun level counts (gun level - 1, the highest over the weapons), so holding Fish while a wave
# spawns and then switching cannot soften the mice for Laser or Spread.
func rank_steps() -> int:
	var steps: int = gun_level - 1
	if not other_weapon_this_level and not mech_used_this_level:
		steps = weapon_rank_steps(weapon, gun_level)
	if assist > 0 and challenge == Challenge.NORMAL and not endless_mode:
		steps -= ASSIST_RANK_RELIEF
	return maxi(steps, 0)


# 0.D5 step 2c: on NORMAL (and RELAXED), rank follows the weapon's power, not the raw gun level.
# A weapon climbs MAX_GUN_LEVEL - 1 rank steps from Lv 1 to Lv 5, spread in proportion to how much
# its damage per shot really grows (Gun.power in scenes/player/gun.gd). LASER and SPREAD grow every level, so they keep
# gun level - 1 (no change for them); FISH only adds a fish at Lv 3 and Lv 5 (FISH_COUNT), so its
# mice wait too: 0, 0, 2, 2, 4. Before, Fish Lv 2 met tougher mice with the same single fish (a 13%
# nerf in waves) and Lv 4 was weaker than Lv 3. HARD, BULLET HELL and Endless keep gun level - 1.
func weapon_rank_steps(w: int, level: int) -> int:
	level = clampi(level, 1, MAX_GUN_LEVEL)
	if challenge != Challenge.NORMAL or endless_mode:
		return level - 1
	var gun_script: GDScript = _gun_script()
	var low: float = gun_script.power(w, 1)
	var high: float = gun_script.power(w, MAX_GUN_LEVEL)
	if high <= low:
		return level - 1
	return roundi((MAX_GUN_LEVEL - 1) * (gun_script.power(w, level) - low) / (high - low))


func _gun_script() -> GDScript:
	if _gun_script_cache == null:
		_gun_script_cache = load("res://scenes/player/gun.gd")
	return _gun_script_cache


func rank_health(is_boss: bool) -> float:
	return 1.0 + (BOSS_RANK_PER_GUN_LEVEL if is_boss else RANK_PER_GUN_LEVEL) * rank_steps()


# PLANET CHALLENGES (replay goals, design review): per planet attempt we track hits taken, spell
# cards captured vs met, and which spell shapes were cast. Best results are saved per planet:
# planet_records["level1"] = {"rank": "A", "no_hit": true, "all_cards": false, "all_spells": true}
const PLANET_CHALLENGES = ["no_hit", "all_cards", "all_spells"]
const WHOLE_PLANET_CHALLENGES = ["no_hit", "all_cards"]   # not after a checkpoint retry (item 10)
const PLANET_CHALLENGE_NAMES = {"no_hit": "No hits", "all_cards": "Capture every card", "all_spells": "Use all 4 spells"}
var planet_records = {}
# SPELL CARD ALBUM (owner request): every captured boss card is collected.
# card_album[name] = {"name", "boss", "weak", "script", "captures"}; level_cards_won lists this
# planet's captures as [entry, is_new] for the end-of-planet card reveal.
var card_album = {}
# SPRINT 4: lifetime stats (every Game.track key, across sessions), achievements, hats
var lifetime = {}
var achievements = {}
var hats_unlocked = {}
var hat = "hat_party"
signal hat_changed(id: String)
# THE CATS (backlog 14, scripts/cats.gd): the one picked on the title screen.
var cat: String = Cats.DEFAULT
var level_cards_won: Array = []
var level_hits = 0
var level_cards_met = 0
var level_cards_captured = 0
# Items 10 + 19 (honest records). This attempt resumed at a checkpoint (after a game over past wave 1),
# so it can't earn the WHOLE_PLANET_CHALLENGES stars.
var level_from_checkpoint: bool = false
# A wave or the boss of this planet was played below HARD, in this attempt or before its checkpoint,
# or the planet began with help (its extra life and gun level would carry into HARD).
var level_below_hard: bool = false
var level_spells = {}   # CIRCLE spell: every pickup flies to the cat until play_time > this
var wave = 0
var combo = 0
# v0.12 playtest: "I lose my combo after a spell" -> misses can't break the combo while drawing
# or during the CAST GRACE after a cast. In a SAFE PHASE (cleared card, treat card, interlude), where
# the cat is also invulnerable, and up to the next fight it is PAUSED both ways (see combo_paused).
# Owner playtest 2026-11-30 ("casting a spell makes you lose your combo", again): the grace was
# 1.2 real seconds (under 2 beats at 92 BPM), too short to bring the hand back and find the beat.
# It is now counted in BEATS (Conductor.beat signals, so it pauses with the game and carries
# over a switch to boss music): it ends on the CAST_GRACE_BEATS-th beat after the next one
# (4-5 beats, always on a beat), or once the player is back on the beat - CAST_GRACE_HITS
# on-beat hits in a row on different beats (one lucky GOOD while still searching isn't enough).
# A hit taken while drawing or in the grace keeps CAST_HIT_COMBO_KEEP of the combo instead of 0.
# Only a real attempt starts the grace (see GestureInput.GRACE_MIN_*): a right-click tap doesn't.
const CAST_GRACE_BEATS = 4
const CAST_GRACE_HITS = 2
const CAST_HIT_COMBO_KEEP = 0.5
var combo_grace_beats = 0        # beat signals left in the cast grace (0 = no grace)
var combo_grace_hits = 0         # on-beat hits in a row during the grace
var _combo_grace_hit_beat = -1   # the beat of the last counted grace hit
var safe_phase = false
var plain_kills = 0
var level = 0
var wave_total = 0
# level to (re)start at when the main scene loads; kept across reset() so retry works
var start_level = 0
# Checkpoint: wave to resume from after a game over (waves.size() = the boss)
var start_wave = 0
# Assist (beginner care): each game over on the same level adds one, up to MAX_ASSIST.
# Effects: enemy shots ASSIST_SHOT_SLOWDOWN slower per level, +1 life per level (up to +2).
const MAX_ASSIST = 3
# backlog 0.D3: 0.12 -> 0.18, the only assisted lever that reaches waves (the noob bot's game overs
# are in waves, not at bosses). Capped so assist 3 keeps shots at 55% speed (was 64%), not 46%:
# slower shots stay on screen longer, so the cap keeps the field from filling up.
const ASSIST_SHOT_SLOWDOWN = 0.18
const ASSIST_SHOT_SLOWDOWN_MAX = 0.45
# backlog 0.D5 step 2: a game over used to reset the gun to level 1, so beginners fought every
# retry (and reached most bosses) at gun 1. On NORMAL a checkpoint retry now starts at the gun level
# the player had when that wave (or the boss) began, minus GAME_OVER_GUN_COST, and from planet 2 on
# never below RETRY_GUN_FLOOR. HARD / TOUHOU and Endless keep the full reset.
const GAME_OVER_GUN_COST = 1
const RETRY_GUN_FLOOR = 2
const RETRY_GUN_FLOOR_FROM_LEVEL = 1   # level index: the floor starts on planet 2
# backlog 0.D5 step 2d: fewer wave volleys while assisted (why: AUDIT_LOG phase 36). Grunt and
# shield-mouse formations rest on the last bar of each 4-bar phrase; gunners fire every other bar.
const ASSIST_PHRASE_BARS = 4
const ASSIST_REST_EVERY_BARS = 2
const SHOT_SPEED_FLOOR = 0.5   # assist x Second Wind never slows shots below half speed
const LEVEL_SHOT_SPEED = [1.0, 1.15, 1.3, 1.2, 1.2, 1.25, 1.25, 1.3]   # world 2 (sprint 6) added 4 planets
const LEVEL_COUNT = 8   # Levels.LEVELS.size() (playtest 4: + Flexor, Sho's planet)   # playtest 1: dodging felt too easy (was 0.8/0.9/1.0)
var assist = 0
# Item 18: how much of `assist` is there only because RELAXED is on (0 or 1). The rest was earned by
# game overs, and stays when RELAXED is switched off in the middle of a planet.
var relaxed_assist: int = 0
# RELAXED's level was just taken off by switching it off; switching it back on before the next game
# over or planet returns it (a mis-click must not cost a struggling player a level of help).
var relaxed_assist_returns: bool = false
# Item 18: help was on at some point of this planet / of the run this score belongs to. Switching it
# off late doesn't hide it: the planet ranks C and the score goes to the "with help" best. The score
# runs on from planet to planet, so its flag lasts until reset() starts a new score.
var level_had_help: bool = false
var score_had_help: bool = false
# gun level the next reset() starts at (set by a checkpoint retry, used once); 0 = the normal level 1
var retry_gun_level: int = 0
var resetting: bool = false   # true while reset() announces the fresh values (the HUD shows no level-up tip)
# per-level rank stats (time is measured by the level runner)
var level_judged = 0
var level_perfects = 0
var level_deaths = 0   # deaths in the current level attempt (early guardian)
# Second Wind (beginner care, reacts within a level): 2 deaths within SECOND_WIND_WINDOW seconds
# -> enemy shots SECOND_WIND_SLOWDOWN slower for SECOND_WIND_TIME seconds.
const SECOND_WIND_WINDOW = 45.0
const SECOND_WIND_TIME = 45.0
const SECOND_WIND_SLOWDOWN = 0.15
var play_time = 0.0
var recent_deaths = []
var second_wind_until = -1.0
var ranks = []   # rank letter per cleared level this run
# true while the tutorial runs (main.gd starts the Tutorial instead of a level)
var tutorial_mode = false
# Where the gamepad's right stick (pad_aim) or an automated playthrough aims (null = use the mouse)
var aim_override = null
var pad_aim: bool = false   # the stick has the aim, until the mouse moves; also from one cat to the next
var mouse_aimed: bool = false   # the mouse has moved since this cat came (Shmitten.aim_with_stick)

const AIM_MARGIN = 32.0   # px: the crosshair stays this far inside the screen (half its size on a downbeat)


# Where the crosshair stands for aim_override. The stick aims Shmitten.PAD_AIM_DISTANCE ahead of the cat,
# often past the edge of the screen: then it is the last point on the screen along the shots' way (from:
# where they start). shake: how far the world is off right now; the crosshair doesn't shake with it.
func aim_on_screen(from: Vector2, shake := Vector2.ZERO) -> Vector2:
	var safe: Rect2 = SCREEN.grow(-AIM_MARGIN)
	var aim: Vector2 = aim_override - shake
	if safe.has_point(aim):
		return aim
	from = (from - shake).clamp(safe.position, safe.end)
	var way: Vector2 = aim - from
	var share: float = 1.0
	for i in 2:
		if way[i] != 0.0:
			share = minf(share, ((safe.end if way[i] > 0.0 else safe.position)[i] - from[i]) / way[i])
	return from + way * share


# ---- settings + saved progress (user://settings.cfg, shared with the Conductor's beat offset)
const SETTINGS_PATH = "user://settings.cfg"
var music_volume = 0.8
var sfx_volume = 0.8
var fullscreen = false
var reduce_effects = false   # accessibility: no screen shake, softer flashes
var relaxed_mode = false     # accessibility: always at least assist 1 (slower shots, +1 life, guardian)
var meows_enabled = true     # Settings -> "Cat meows"
var high_contrast = false    # Settings -> high-contrast bullets (colour-blind friendly)
# owner 2026-12-07 ("keeping the rhythm feels clunky"): a ring closes in on the cat and lands
# on each beat, plus EARLY/LATE on judged clicks. Settings -> Beat ring.
var beat_ring = true
var bindings = {}            # action -> physical keycode (rebinding, sprint 5)
var _default_keys = {}


# Current keyboard key of an action, for the controls menu.
func key_name(action: String) -> String:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			return OS.get_keycode_string(e.physical_keycode if e.physical_keycode != 0 else e.keycode)
	return "-"


func _remember_defaults():
	if not _default_keys.is_empty():
		return
	for action in InputMap.get_actions():
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				_default_keys[action] = e.physical_keycode
				break


func rebind(action: String, physical_keycode: int):
	_remember_defaults()
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			InputMap.action_erase_event(action, e)
	var ev = InputEventKey.new()
	ev.physical_keycode = physical_keycode
	InputMap.action_add_event(action, ev)
	bindings[action] = physical_keycode
	save_settings()


func apply_bindings():
	_remember_defaults()
	for action in bindings:
		if InputMap.has_action(action):
			for e in InputMap.action_get_events(action):
				if e is InputEventKey:
					InputMap.action_erase_event(action, e)
			var ev = InputEventKey.new()
			ev.physical_keycode = bindings[action]
			InputMap.action_add_event(action, ev)


func reset_bindings():
	_remember_defaults()
	for action in bindings.keys():
		if _default_keys.has(action):
			rebind(action, _default_keys[action])
	bindings.clear()
	save_settings()
# Challenge modes (playtest 4): 0 NORMAL, 1 HARD, 2 TOUHOU (unlocked by beating the story on HARD).
# HARD: faster, denser patterns, tougher bosses, no assists / guardian / second wind.
# TOUHOU: twice the bullets (a bit slower), bigger graze for triple points, 1 free bomb per life.
enum Challenge { NORMAL, HARD, TOUHOU }
const CHALLENGE_NAMES = ["NORMAL", "HARD", "BULLET HELL"]   # (never "Touhou": trademark)
const CHALLENGE_DENSITY = [1.0, 1.4, 2.0]
const CHALLENGE_SHOT_SPEED = [1.0, 1.15, 0.9]
const CHALLENGE_BOSS_HEALTH = [1.0, 1.6, 2.0]   # longer fights for players who chose them
var challenge = Challenge.NORMAL
var hard_cleared = false     # unlocks TOUHOU
var bomb_stock = 0           # TOUHOU: free bombs (1 per life)
# One-time tips (playtest 4: "I didn't know until the end how spell cards work")
var tips_seen = {}
# ONE NAME PER SPELL, used by the guide, banners, popups, card weaknesses and the tutorial.
const SPELL_TITLES = {"shockwave": "CIRCLE BURST", "laser": "LINE SLASH", "lightning": "ZIGZAG BOLT", "shield": "TRIANGLE SHIELD"}
const SPELL_ICONS = {"shockwave": "○", "laser": "―", "lightning": "ϟ", "shield": "△"}
# Feedback and bug reports (GTM: an in-game path for testers). Opened in the browser; nothing is
# sent automatically.
const FEEDBACK_URL = "https://github.com/Big-Pooh/shmittens/issues/new?template=playtest_feedback.yml"
const BUG_URL = "https://github.com/Big-Pooh/shmittens/issues/new?template=bug_report.yml"
const STEAM_URL = "https://github.com/Big-Pooh/shmittens"   # swap for the Steam page once it is live
# DEMO build (export feature "demo"): the story stops after world 1 with a wishlist screen.
var demo_override: bool = false   # tests play the demo without an export


func is_demo() -> bool:
	return demo_override or OS.has_feature("demo")


func open_feedback():
	track("feedback_opened")
	OS.shell_open(FEEDBACK_URL)


func open_bug_report():
	OS.shell_open(BUG_URL)
var skip_intro = false   # tests and simulations start games without the story
# Owner request 2026-12-07: a first-time player lands straight in the tutorial when the game
# opens (title screen auto-starts it once per session while the tutorial is not done).
# Tests turn this off so the title screen can be tested on its own.
var auto_start_tutorial = true
# Tap-to-calibrate the beat is offered once at the end of the tutorial (owner web playtest
# 2026-12-07); tests turn it off so the tutorial runs straight into level 1.
var offer_calibration = true
var tutorial_auto_started = false
# Button prompts follow the last input device (store page claims gamepad support; set by MenuFocus, as this
# node sleeps in the pause menu). Not the aim: pad_aim.
var using_pad = false


func _input(event):
	# (not when the cursor was only hidden, and not a nudge while the stick draws)
	if event is InputEventMouseMotion and event.relative != Vector2.ZERO and not (drawing and pad_aim):
		mouse_aimed = true
		if pad_aim:
			pad_aim = false
			aim_override = null   # the mouse takes over again


# A button prompt: btn("SPACE", "A") -> "A" when the last input came from a gamepad.
func btn(keyboard: String, pad: String) -> String:
	return pad if using_pad else keyboard
# BOMB (playtest 5: 11 bombs in one run crowded out drawing -> cut to about a quarter): one bomb
# per planet, and it needs at least BOMB_MIN_CHARGES charges. TOUHOU keeps its free bomb per life.
const BOMB_MIN_CHARGES = 2
var bomb_used_this_level = false


# Returns true the first time a tip is requested (and remembers it).
func first_time(tip: String) -> bool:
	if tips_seen.has(tip):
		return false
	tips_seen[tip] = true
	save_settings()
	return true
var difficulty_chosen = false   # false: the end of the tutorial, or the first START, asks (DifficultyPick)
var unlocked_level = 0       # highest story level the player may start
var story_complete = false   # unlocks Endless
var best_scores = {}         # "level1".."level8", "endless" -> best score without help
var best_scores_help = {}    # same keys: best score with help (assist), shown only while it beats best_scores
var best_rushes = {}         # BOSS RUSH: BossRush.key_for() (+ "_help") -> the splits of the fastest one, in seconds
# DAILY RUN: the days played, "2026-12-29" -> {"planets": 4 or 8 to draw from, "tries": n, "home": made it}
var daily_log = {}
var today_override: String = ""   # tests and screenshots: the date of the DAILY RUN
var endless_mode = false
# ZOOMIES RUN (backlog 13): the current run, or null in every other mode. The title screen ends it.
var run: ZoomiesRun = null
# false in simulations (tests/playthrough.gd): never write the player's real save/settings
var persist = true
var is_game_over = false
var drawing = false   # true while a skill gesture is being drawn (gun is disabled)


func reset():
	elite_counter = 0
	set_twist("")
	safe_phase = false
	combo_rests = false
	end_cast_grace()
	score = 0
	score_had_help = assist > 0
	lives = (run.start_lives if run else START_LIVES) + min(assist, 2)
	charges = 0
	cheese = 0
	gun_level = clampi(retry_gun_level, 1, MAX_GUN_LEVEL)
	retry_gun_level = 0
	_set_yarn_hits(0)
	_forget_yarn_beats()
	wave = 0
	combo = 0
	combo_stolen = 0
	plain_kills = 0
	fever_beats = 0
	recent_deaths.clear()
	second_wind_until = -1.0
	is_game_over = false
	drawing = false
	dancing = false
	beat_grazes = 0
	bomb_stock = 1 if is_touhou() else 0
	if overdrive == 2:
		overdrive = 1   # an overdrive cut short by a restart stays banked
	resetting = true
	combo_changed.emit(combo, multiplier())
	score_changed.emit(score)
	lives_changed.emit(lives)
	charges_changed.emit(charges, cheese)
	gun_level_changed.emit(gun_level)
	weapon_changed.emit(weapon)
	wave_changed.emit(wave)
	resetting = false


func add_score(points: int):
	score += points * multiplier()
	score_changed.emit(score)
	if score > session.get("best_run_score", 0.0):
		session["best_run_score"] = float(score)   # survives the score reset on retry/title


func add_cheese(amount: int = 1):
	cheese += amount
	var per_charge: int = cheese_per_charge()
	while cheese >= per_charge:
		cheese -= per_charge
		charges = min(charges + 1, MAX_CHARGES)
	# at max charges the meter stays full instead of being wasted
	if charges == MAX_CHARGES:
		cheese = min(cheese, per_charge)
	charges_changed.emit(charges, cheese)


func add_charge(amount: int = 1):
	charges = min(charges + amount, MAX_CHARGES)
	charges_changed.emit(charges, cheese)


func cheese_per_charge() -> int:
	return ZoomiesRun.NOSE_CHEESE_PER_CHARGE if has_treat("nose") else CHEESE_PER_CHARGE


# ---- ZOOMIES RUN (backlog 13, scripts/zoomies_run.gd)
func has_treat(id: String) -> bool:
	return run != null and run.has(id)


# The run mode can be played once world 1 is cleared.
func run_unlocked() -> bool:
	return unlocked_level >= ZoomiesRun.UNLOCK_LEVEL


# The lengths of BOSS RUSH open to the player: world 1's bosses, and all eight once planet 8 is beaten.
func rush_sizes() -> Array:
	var beaten_all: bool = planet_records.has("level%d" % Levels.count()) and not is_demo()
	return BossRush.SIZES if beaten_all else BossRush.SIZES.slice(0, 1)


# A new run, ready for main.tscn to load.
func begin_run(run_seed: int) -> void:
	_begin(ZoomiesRun.create(run_seed, mini(unlocked_level + 1, Levels.playable_count())))
	track("zoomies_runs")


func begin_rush(bosses: int) -> void:
	_begin(BossRush.of_size(bosses))
	track("boss_rushes")


# The date on this computer: a DAILY RUN changes at the player's own midnight.
func today() -> String:
	return today_override if today_override != "" else Time.get_date_string_from_system()


# How many planets a day's trip is drawn from; the first try of the day settles it.
func daily_planets(day: String) -> int:
	return mini(daily_log[day].planets if daily_log.has(day) else rush_sizes()[-1], Levels.playable_count())


func begin_daily(day: String = today()) -> void:
	_begin(DailyRun.of_day(day, daily_planets(day)))
	if not daily_log.has(day):
		daily_log[day] = {"planets": daily_planets(day), "tries": 0, "home": false}
	track("daily_runs")


# R after a run, or restarting from the pause menu: a ZOOMIES RUN goes somewhere else, a DAILY RUN is
# today's trip again (after midnight: the new day's), a rush has as many bosses.
func begin_next_run() -> void:
	if run is BossRush:
		begin_rush(run.size())
	elif run is DailyRun:
		begin_daily()
	else:
		begin_run(randi())


# A DAILY RUN was played to its end, or left on the way.
func _log_daily() -> void:
	var day: Dictionary = daily_log[run.date]
	day.tries += 1
	if run.finished and not day.home:
		day.home = true
		track("daily_days_home")
	forget_old_days()


# Keeps the last KEEP_DAYS days played and their scores. Counted in days played, not from today: a try
# with the computer's clock set wrong must not wipe the others. The day just played always stays.
func forget_old_days() -> void:
	var days: Array = daily_log.keys().filter(func(day): return day != run.date)
	days.sort()
	for old in days.slice(0, maxi(days.size() + 1 - DailyRun.KEEP_DAYS, 0)):
		daily_log.erase(old)
		for scores in [best_scores, best_scores_help]:
			scores.erase(DailyRun.key_for(old, false))
			scores.erase(DailyRun.key_for(old, true))


# A DAILY RUN left on the way still counts: its score is one of today's.
func keep_left_daily() -> void:
	if run is DailyRun and run.stop >= 0:
		bank_run()


# Nothing banked in another mode comes along.
func _begin(new_run: ZoomiesRun) -> void:
	keep_left_daily()
	run = new_run
	endless_mode = false
	tutorial_mode = false
	start_level = run.planets[0]
	start_wave = 0
	ranks.clear()
	clear_assist()
	forget_banked()
	run.hard = challenge == Challenge.HARD


# The title screen: whatever was being played is over.
func end_run() -> void:
	forget_banked()
	ranks.clear()   # (the ending has shown them)
	if run == null:
		return
	run = null
	start_level = 0


# Every new game starts with nothing banked (backlog 33). Not on a retry after a game over in the
# story: that keeps the overdrive. No signals: every caller loads a scene next, and the HUD reads the
# values as it is built.
func forget_banked() -> void:
	overdrive = 0
	mech_parts = 0
	_steady_ready_at = -1.0
	_fever_rest = 0


func take_treat(id: String) -> void:
	if run == null:
		return
	run.treats.append(id)
	track("treat_" + id)
	if id == "milk":
		lives += ZoomiesRun.MILK_LIVES
		lives_changed.emit(lives)
	elif id == "nose":
		add_cheese(0)   # the meter is shorter now: it may already be full
	elif id == "yarn":
		add_gun_level(ZoomiesRun.YARN_LEVELS)
	elif ZoomiesRun.TREATS[id].has("spell"):
		add_charge()   # to try it at once


# Called when a planet of the run begins (after set_level).
func start_run_planet() -> void:
	if run.stop == 0:
		run.hard = challenge == Challenge.HARD   # still free to choose while the rules or the first card are up
	add_gun_level(maxi(run.gun_floor() - gun_level, 0))
	fill_run_charges()
	if has_treat("stash"):
		if overdrive == 1:
			add_charge()   # one is still banked: a spell instead
		else:
			set_overdrive(1)   # (also while the last one still burns: that one ends without touching it)


# At the start of every planet and every boss: SPELL SNACK, or the one charge of a BOSS RUSH.
func fill_run_charges() -> void:
	if run:
		add_charge(maxi(run.charge_floor() - charges, 0))


# The end of a run: the bonus for the lives left (only for a finished one) and the best score. Once per
# run, also when the player leaves before the end card. Returns true for a new best.
func bank_run() -> bool:
	if run == null or run.banked:
		return false
	run.banked = true
	if run is BossRush:
		return run.finished and _record_rush()
	if run.finished:
		score += lives * ZoomiesRun.LIFE_BONUS
		score_changed.emit(score)
		track(run.stat_key() + "_finished")
	if not run is DailyRun:
		return record_score(run.score_key())
	_log_daily()
	var is_best: bool = record_score(run.score_key())
	if not is_best:
		save_settings()   # (the day counts without a best too)
	return is_best


# A finished BOSS RUSH: true for a new best time. As with scores (item 18), a time made with help is kept
# on its own and is only a best if it beats the one without.
func _record_rush() -> bool:
	track("rushes_finished")
	var key: String = run.score_key()
	var old: float = rush_seconds(key, run_had_help())
	if old > 0.0 and run.clock >= old:
		return false
	run.gained = maxf(old - run.clock, 0.0)
	best_rushes[key + ("_help" if run_had_help() else "")] = run.splits.duplicate()
	save_settings()
	return true


# The splits to race against: of the fastest rush, one with help only if asked for. [] = none yet.
func best_rush(key: String, with_help: bool) -> Array:
	var clean: Array = best_rushes.get(key, [])
	var helped: Array = best_rushes.get(key + "_help", []) if with_help else []
	return helped if clean.is_empty() or (not helped.is_empty() and helped[-1] < clean[-1]) else clean


func rush_seconds(key: String, with_help: bool = true) -> float:
	var best: Array = best_rush(key, with_help)
	return best[-1] if not best.is_empty() else 0.0


# "2:10.4", "1:58.0 with help", both when the one with help is faster, or "-".
func rush_best_text(key: String, separator: String = " / ") -> String:
	var clean: float = rush_seconds(key, false)
	var fastest: float = rush_seconds(key)
	var parts: Array = []
	if clean > 0.0:
		parts.append(BossRush.time_text(clean))
	if fastest > 0.0 and fastest != clean:
		parts.append(BossRush.time_text(fastest) + " with help")
	return separator.join(parts) if not parts.is_empty() else "-"


# STEADY PAWS: true when this miss is forgiven (one every PAWS_SECONDS of play; a nervous second tap in
# the same beat is the same miss).
var _steady_ready_at: float = -1.0
var _steady_beat: int = NO_BEAT

func _steady_paws() -> bool:
	if combo < ZoomiesRun.PAWS_MIN_COMBO or not has_treat("paws"):
		return false
	var beat_index = int(round(Conductor.beat_position()))
	if beat_index == _steady_beat:
		return true
	if play_time < _steady_ready_at:
		return false
	_steady_beat = beat_index
	_steady_ready_at = play_time + ZoomiesRun.PAWS_SECONDS
	return true


# Returns false if there was no charge to spend.
func use_charge() -> bool:
	if charges <= 0:
		return false
	charges -= 1
	charges_changed.emit(charges, cheese)
	return true


# ---- session stats (playtest 3): what actually happened in a real play session, saved on
# your machine only (user://sessions/<start time>.json) so playtests can be analysed.
var session = {}
var session_file = ""

func track(key: String, amount: float = 1.0):
	session[key] = session.get(key, 0.0) + amount
	lifetime[key] = lifetime.get(key, 0.0) + amount
	# sprint 7 perf: per-frame timing stats never unlock anything; other checks are throttled
	if key.begins_with("seconds_") or key == "focus_seconds":
		return
	var now = Conductor.ticks_msec()
	if not _checking and (now - _last_check_msec > 500 or key in INSTANT_KEYS):
		_checking = true
		_last_check_msec = now
		if not Progression.check(self).is_empty():
			save_settings()
		_checking = false


var _last_check_msec = -100000
# events that should unlock immediately (rare, milestone-like)
const INSTANT_KEYS = ["levels_cleared", "story_completes", "hard_completes", "cards_collected_new", "mechs", "overdrives_used", "no_hit_planets", "spell_breaks", "pets", "daily_days_home"]


var _checking = false

func cat_unlocked(id: String) -> bool:
	return unlocked_level >= Cats.ALL[id].unlock


func set_cat(id: String) -> void:
	if id == cat or not cat_unlocked(id):
		return
	cat = id
	save_settings()


# The cat in play (a line of Cats.ALL). The tutorial is about Shmitten.
func cat_data() -> Dictionary:
	return Cats.ALL[cat_in_play()]


func cat_in_play() -> String:
	return Cats.DEFAULT if tutorial_mode else cat


func cat_sheet() -> Texture2D:
	return Cats.sheet(cat_in_play())


func set_hat(id: String):
	if Progression.hat_unlocked(self, id):
		hat = id
		hat_changed.emit(id)
		save_settings()


# Anything drawn over a fight must let the mouse through: spells are drawn and weapons switched in
# _unhandled_input, and a panel or a progress bar swallows clicks, strokes and the wheel by default.
func let_mouse_through(node: Node) -> void:
	if node is Control:
		node.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED


# A small toast in the top-right (achievements, hat unlocks); works on any screen.
func toast(title: String, body: String = "", jingle: bool = true, seconds: float = 3.5):
	if not is_inside_tree():
		return
	var layer = CanvasLayer.new()
	layer.layer = 120
	var panel = PanelContainer.new()
	panel.position = Vector2(860, 470 - 70 * _toasts)   # lower right, clear of the boss bar
	panel.custom_minimum_size = Vector2(400, 0)
	var box = VBoxContainer.new()
	panel.add_child(box)
	var t = Label.new()
	t.text = title
	t.add_theme_color_override("font_color", Color(1, 0.82, 0.35))
	box.add_child(t)
	if body != "":
		var b = Label.new()
		b.text = body
		b.add_theme_font_size_override("font_size", 14)
		box.add_child(b)
	let_mouse_through(panel)
	layer.add_child(panel)
	get_tree().root.add_child.call_deferred(layer)
	_toasts += 1
	if jingle:
		Sfx.play("jingle", -6.0)
	var tw = panel.create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): layer.queue_free(); _toasts = max(_toasts - 1, 0))


var _toasts = 0


func save_session(reason: String):
	if not persist or session.is_empty():
		return
	if session_file == "":
		DirAccess.make_dir_recursive_absolute("user://sessions")
		session_file = "user://sessions/%s.json" % Time.get_datetime_string_from_system().replace(":", "-")
	var data = session.duplicate()
	data["last_event"] = reason
	data["level"] = level + 1
	data["score"] = score
	data["relaxed_mode"] = relaxed_mode
	# backlog 0.D5 step 3: while bosses played notes, the share of time level with the boss and
	# between the stave lines (Boss.track_row)
	if data.get("seconds_boss_card", 0.0) > 0.0:
		data["boss_row_share"] = snappedf(data.get("seconds_boss_row", 0.0) / data.seconds_boss_card, 0.01)
		data["boss_band_share"] = snappedf(data.get("seconds_boss_band", 0.0) / data.seconds_boss_card, 0.01)
	var f = FileAccess.open(session_file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data, "  "))


func add_mech_part(reason: String):
	if level < 2 and not endless_mode:
		return   # playtest 7: the mech is a planet-3+ reward (one new system at a time)
	if mech_used_this_level and mech_parts >= MECH_PARTS_NEEDED - 1:
		return   # one mech per planet: the last part waits for the next planet
	mech_parts += 1
	track("mech_parts")
	track("mech_part_" + reason)
	if mech_parts >= MECH_PARTS_NEEDED:
		mech_parts = 0
		mech_used_this_level = true
		track("mech_cores")
		mech_core_ready.emit()
	mech_parts_changed.emit(mech_parts)


# Spread pellets EAT bullets: every BULLETS_PER_CHEESE eaten bullets = 1 cheese (spell fuel).
const BULLETS_PER_CHEESE = 3
var bullets_eaten = 0

func eat_bullet():
	bullets_eaten += 1
	track("bullets_eaten")
	if bullets_eaten % BULLETS_PER_CHEESE == 0:
		add_cheese(1)


# HIT-PAUSE (presentation pass): freeze the action for a moment on big impacts (armour
# shattered, a spell card ending). The music clock runs on real time, so the beat never slips.
const HIT_PAUSE = 0.05

# It starts when the frame of the impact is over (timers run last in a frame). That frame's delta is already
# made: with the slow time scale set in the middle of it, everything that works out real time as
# delta / Engine.time_scale took it for a third of a second (a crossfire's burst was over before it was drawn).
func hit_pause(seconds: float = HIT_PAUSE):
	if is_inside_tree():
		get_tree().create_timer(0.0, true, false, true).timeout.connect(_start_hit_pause.bind(seconds))


func _start_hit_pause(seconds: float):
	if drawing or reduce_effects or Engine.time_scale < 0.99:
		return
	Engine.time_scale = 0.05
	get_tree().create_timer(seconds, true, false, true).timeout.connect(func(): if not drawing: Engine.time_scale = 1.0)
	track("hit_pauses")


func set_overdrive(state: int):
	overdrive = state
	overdrive_changed.emit(state)


func graze(at: Vector2):
	var on_beat = Conductor.judge() != Conductor.Judgement.MISS
	wave_grazes += 1
	if run == null or wave_grazes <= (RUN_GRAZES_PER_BOSS if wave < 0 else RUN_GRAZES_PER_WAVE):
		add_score(GRAZE_SCORE * (3 if is_touhou() else 1))
	track("grazes")
	if on_beat:
		beat_grazes += 1
		track("beat_grazes")
		if beat_grazes % GRAZES_PER_CHEESE == 0:
			add_cheese(1)
	grazed.emit(at, on_beat)


func _on_node_added(node: Node):
	# controls placed directly under a CanvasLayer don't inherit the window theme: give it to them
	if node is Control and node.theme == null and node.get_parent() is CanvasLayer:
		node.theme = get_tree().root.theme
	if node is BaseButton:
		node.mouse_entered.connect(func(): Sfx.play("perfect", -20.0))
		node.focus_entered.connect(func(): Sfx.play("perfect", -22.0))
		node.pressed.connect(func(): Sfx.play("pickup", -10.0))


func set_dancing(on: bool):
	if on == dancing:
		return
	dancing = on
	dance_changed.emit(on)


func set_weapon(w: int):
	w = posmod(w, WEAPON_NAMES.size())
	if w == weapon:
		return
	weapon = w
	if w != Weapon.FISH:
		other_weapon_this_level = true   # rank counts the raw gun level for the rest of the planet
	weapon_changed.emit(weapon)
	Sfx.play("weapon_switch", -8.0)


func cycle_weapon(step: int):
	set_weapon(weapon + step)


func add_gun_level(amount: int = 1):
	gun_level = clamp(gun_level + amount, 1, MAX_GUN_LEVEL)
	gun_level_changed.emit(gun_level)


func multiplier() -> int:
	var tier = 0
	for i in COMBO_TIERS.size():
		if combo >= COMBO_TIERS[i]:
			tier = i
	return tier + 1


# How many of this planet's judged taps were PERFECT, in whole percent (the clear card and the rank).
# Held fire is not judged.
func level_perfect_percent() -> int:
	return 100 * level_perfects / maxi(level_judged, 1)


# At GO: the taps of the intro were a warm-up.
func start_rank_count() -> void:
	level_judged = 0
	level_perfects = 0


# Called for every judged click. On-beat (GOOD/PERFECT) grows the combo, MISS resets it.
# The music gets a layer per multiplier tier: x1 drums+bass, x2 +arp, x3/x4 +lead.
func register_judgement(judgement: int):
	# not combo_protected(): with the beats after a spell left out too, scribbling fake spells while mashing
	# made an S out of one PERFECT tap (QA)
	if not combo_paused():
		level_judged += 1
		if judgement == Conductor.Judgement.PERFECT:
			level_perfects += 1
	if judgement == Conductor.Judgement.PERFECT:
		track("perfects")
	if combo_paused():
		judged.emit(judgement)
		return
	if judgement == Conductor.Judgement.MISS:
		if combo_protected():
			combo_grace_hits = 0   # a miss while searching: the "back on the beat" count restarts
			_combo_grace_hit_beat = -1
			judged.emit(judgement)
			return   # combo kept (drawing / cast grace)
		if _steady_paws():
			_steadied = true   # the popup says "miss (kept)", like every other protected miss
			judged.emit(judgement)
			_steadied = false
			return
		if combo > 0:
			track("combo_break_miss")
		combo = 0
		_charge_yarn_miss()
	else:
		_count_grace_hit()
		_count_yarn_hit()
		combo += 1
		if combo_stolen == 0 or combo > _combo_paid:   # (not twice for climbing back while he has the rest)
			_pay_milestones(combo)
	judged.emit(judgement)
	combo_changed.emit(combo, multiplier())
	Conductor.set_layers(music_layers())


# What the combo earns as it reaches this many hits.
func _pay_milestones(at: int) -> void:
	if at % BATTERY_EVERY == 0:
		reward.emit("battery")
	if _starts_fever(at):
		fever_beats = FEVER_BEATS
		fever_changed.emit(true)
	if at % MECH_COMBO == 0:
		add_mech_part("combo")
	if at % OVERDRIVE_COMBO == 0 and overdrive == 0:
		set_overdrive(1)
		track("overdrives_earned")


# THE COMBO THIEF (backlog 4, combo_thief.gd) takes half the combo, as a hit in mid-spell does, and gives it
# back in parts as he is hit. A miss or a lost life costs only what the player still holds.
const THIEF_SHARE = 0.5
var combo_stolen: int = 0    # in his sack
var _combo_paid: int = 0     # the combo he took it from: its milestones are paid

func steal_combo() -> int:
	_combo_paid = combo
	combo_stolen = int(combo * THIEF_SHARE)
	combo -= combo_stolen
	combo_changed.emit(combo, multiplier())
	Conductor.set_layers(music_layers())
	return combo_stolen


# He is gone, with whatever is left in his sack.
func forget_stolen_combo() -> void:
	combo_stolen = 0
	Conductor.set_layers(music_layers())


# A part of it comes back. Milestones it jumps over are paid, unless they were before the theft.
func return_combo(amount: int) -> void:
	amount = mini(amount, combo_stolen)
	if amount <= 0:
		return
	combo_stolen -= amount
	var paid: int = maxi(combo, _combo_paid)
	combo += amount
	for at in range(paid + 1, combo + 1):
		_pay_milestones(at)
	_combo_paid = maxi(paid, combo)
	combo_changed.emit(combo, multiplier())
	Conductor.set_layers(music_layers())


# QUICK FEVER (a treat): twice as often, with a rest in between so FEVER never becomes permanent.
var _fever_rest: int = 0   # beats

func _starts_fever(at: int) -> bool:
	if not has_treat("fever"):
		return at % FEVER_EVERY == 0
	if at % ZoomiesRun.FEVER_EVERY != 0 or _fever_rest > 0:
		return false
	_fever_rest = ZoomiesRun.FEVER_REST_BEATS
	return true


# v0.12 playtest: "I never used the spread gun" -> when armoured mice / turrets show up and
# Spread isn't equipped, suggest it (at most every SPREAD_HINT_EVERY s, while it hasn't been used).
const SPREAD_HINT_EVERY = 25.0
var _last_spread_hint = -100.0

func suggest_spread():
	if weapon == Weapon.SPREAD or tutorial_mode or lifetime.get("seconds_spread", 0.0) > 120.0:
		return
	var now = Conductor.ticks_msec() / 1000.0
	if now - _last_spread_hint < SPREAD_HINT_EVERY:
		return
	_last_spread_hint = now
	hint.emit("ARMOURED MICE!  press %s for SPREAD - it gets past shields & cracks turrets" % btn("1", "LB"))


# ELITE MICE (v0.12 playtest: "mobs are not getting stronger"): from planet 2 on, every Nth
# mouse spawns as a crowned ELITE (x2 health, x3 points, pops into a little bullet ring).
# N shrinks every planet: planet 2 every 8th ... planet 8 every 3rd. Deterministic.
var elite_counter = 0

func elite_every() -> int:
	var n = max(3, 9 - level) if level >= 1 else 0
	if twist == "decree" and n > 0:
		n = max(2, n / 2)   # Ratopolis' ROYAL DECREE: crowns twice as often
	return n


# PLANET TWISTS (see scripts/planet_twists.gd): the active planet rule, "" = none.
signal twist_changed(id: String)
var twist: String = ""
var twist_flow: int = 0           # SEWER CURRENT / SUMMIT WINDS: +1 down, -1 up, 0 calm
var twist_flip_soon = false       # the flow changes on the next bar (HUD warning)
var twist_double = false          # DOUBLE TIME: this bar is a double-time bar
var twist_double_next = false     # DOUBLE TIME: the next bar is one (HUD warning)
var planet_game_overs = 0         # game overs on planet_game_overs_level (twist beginner care)
var planet_game_overs_level = -1
var _flex_ping_frame = -1         # GAINS DAY: one ping per frame however many mice flex

func set_twist(id: String):
	if id == twist:
		return
	twist = id
	twist_flow = 0
	twist_flip_soon = false
	twist_double = false
	twist_double_next = false
	if PlanetTwists.has_flow(id):
		twist_flow = 1
	twist_changed.emit(id)


# Called when a drawn spell ends (cast, or a real attempt that fizzled or was cancelled): misses
# can't break the combo for the next few beats, or until the player is back on the beat.
func start_cast_grace(beats: int = CAST_GRACE_BEATS):
	if is_game_over:
		return
	combo_grace_beats = beats + 1   # the next beat signal may be only a moment away
	combo_grace_hits = 0
	_combo_grace_hit_beat = -1


func end_cast_grace():
	combo_grace_beats = 0
	combo_grace_hits = 0


func in_cast_grace() -> bool:
	return combo_grace_beats > 0


func _count_grace_hit():
	if not in_cast_grace():
		return
	var beat_index = int(round(Conductor.beat_position()))
	if beat_index == _combo_grace_hit_beat:
		return   # two clicks in one beat window count once
	_combo_grace_hit_beat = beat_index
	combo_grace_hits += 1
	if combo_grace_hits >= CAST_GRACE_HITS:
		end_cast_grace()   # back on the beat: the grace has done its job


func _count_yarn_hit() -> void:
	var beat_index = int(round(Conductor.beat_position()))
	if beat_index == _yarn_hit_beat:
		return   # a double tap around one beat counts once
	_yarn_hit_beat = beat_index
	if yarn_hits + 1 >= YARN_EVERY:
		_set_yarn_hits(0)
		reward.emit("yarn")
	else:
		_set_yarn_hits(yarn_hits + 1)


func _charge_yarn_miss() -> void:
	var beat_index = int(round(Conductor.beat_position()))
	if beat_index == _yarn_miss_beat:
		return   # a flam or a nervous double click costs once per beat, like a hit counts once
	_yarn_miss_beat = beat_index
	_set_yarn_hits(yarn_hits - YARN_MISS_COST)


# A new track (boss, next planet, Endless stage) restarts beat numbering at 0.
func _forget_yarn_beats(_track := "") -> void:
	_yarn_hit_beat = NO_BEAT
	_yarn_miss_beat = NO_BEAT
	_steady_beat = NO_BEAT


func _set_yarn_hits(value: int) -> void:
	value = maxi(value, 0)
	if value != yarn_hits:
		yarn_hits = value
		yarn_progress_changed.emit(yarn_hits)


# True while a MISS can't break the combo (the HUD and the judgement popup show this).
var _steadied: bool = false

func combo_protected() -> bool:
	return drawing or combo_paused() or in_cast_grace() or _steadied


# Where nothing can break the combo, nothing may build it either: 8 bars of mashing in an interlude were
# worth 100 combo, 4 batteries and an overdrive (audit 2026-12-27, finding 4). So it is PAUSED from the
# start of a safe phase until the next fight begins (GO, or a BOSS RUSH boss flying in): the intro in
# between has nothing to shoot, and a mashing player would lose the saved combo there. Taps still shoot,
# score and dance. The yarn count, FEVER and the music's layers rest with it.
var combo_rests: bool = false   # set by LevelRunner; outlasts safe_phase

func combo_paused() -> bool:
	return safe_phase or combo_rests


# The fight begins: the combo runs again, with a few beats to find the (maybe new) song's beat.
func resume_combo() -> void:
	if not combo_rests:
		return
	combo_rests = false
	start_cast_grace()
	if is_fever():
		fever_changed.emit(true)   # what was left of it is back
	Conductor.set_layers(music_layers())


# The music's layers for this combo: drums + bass, one more per multiplier tier, all of them in FEVER.
# Calm while the combo is paused. The COMBO THIEF has the melody in his sack, too.
func music_layers() -> int:
	if combo_paused():
		return 2
	if is_fever():
		return 4
	return mini(multiplier() + 1, 3 if combo_stolen > 0 else 4)


func reset_combo():
	combo = 0
	combo_changed.emit(combo, multiplier())
	Conductor.set_layers(2)


# Returns true when this non-rhythm kill earns a cheese (every PLAIN_KILLS_PER_CHEESE-th).
func register_plain_kill() -> bool:
	plain_kills += 1
	return plain_kills % PLAIN_KILLS_PER_CHEESE == 0


# from_checkpoint: a retry that resumes past wave 1, so what happened before it still counts.
func set_level(value: int, total_waves: int, from_checkpoint: bool = false):
	set_twist("")
	level = value
	level_judged = 0
	level_perfects = 0
	level_deaths = 0
	level_had_help = assist > 0
	level_from_checkpoint = from_checkpoint
	if not from_checkpoint:
		level_below_hard = assist > 0
		level_spells = {}   # a retry keeps the spells cast before it
	wave_total = total_waves
	wave = 0
	level_hits = 0
	level_cards_met = 0
	level_cards_captured = 0
	level_cards_won = []
	bomb_used_this_level = false
	mech_used_this_level = false
	other_weapon_this_level = weapon != Weapon.FISH
	level_changed.emit(level)
	wave_changed.emit(wave)


# Endless: its next stage is the next planet, with a new bomb like in the story. A mech only once per
# round of planets: one a stage gave a strong player 14 in half an hour (game-balance), and it is meant
# to be rare. The rest of set_level() stays out: the wave count and the early guardian last for the
# whole game.
func set_stage(value: int) -> void:
	level = value
	bomb_used_this_level = false
	if value == 0:
		mech_used_this_level = false
	level_changed.emit(level)


# Enemy shot speed multiplier: gentler early levels, slower with assist.
func shot_speed_factor() -> float:
	var base = LEVEL_SHOT_SPEED[clamp(level, 0, LEVEL_SHOT_SPEED.size() - 1)]
	var wind = 1.0 - SECOND_WIND_SLOWDOWN if second_wind_active() else 1.0
	# 0.D3 panel: assist and Second Wind stack; never below half the planet's speed (RELAXED 0.9 aside)
	var help = maxf((1.0 - assist_slowdown()) * wind, SHOT_SPEED_FLOOR)
	return base * help * CHALLENGE_SHOT_SPEED[challenge]


# Every-bar wave shooters skip every other bar while assisted (turrets in every mode, as before).
# story_only (gunners, 0.D5 step 2d): not in Endless, like the rank relief.
func assisted_rest_bar(bar: int, story_only := false) -> bool:
	if story_only and not wave_volley_care():
		return false
	return assist > 0 and bar % ASSIST_REST_EVERY_BARS == ASSIST_REST_EVERY_BARS - 1


# 0.D5 step 2d: fewer grunt and gunner volleys while assisted on NORMAL/RELAXED story (not Endless).
func wave_volley_care() -> bool:
	return assist > 0 and not endless_mode


# Share of enemy shot speed taken off by assist (0 when not assisted).
func assist_slowdown() -> float:
	return minf(ASSIST_SHOT_SLOWDOWN * assist, ASSIST_SHOT_SLOWDOWN_MAX)


# How many bullets patterns fire (1.0 normal, more on HARD/TOUHOU).
func density() -> float:
	return CHALLENGE_DENSITY[challenge]


func is_touhou() -> bool:
	return challenge == Challenge.TOUHOU


# Sets the difficulty: "relaxed", "normal", "hard" or "touhou". Also used in the middle of a planet
# (pause menu): help earned by game overs stays on RELAXED / NORMAL; HARD and TOUHOU have none.
func set_difficulty(name: String):
	set_relaxed(name == "relaxed")
	challenge = {"hard": Challenge.HARD, "touhou": Challenge.TOUHOU}.get(name, Challenge.NORMAL)
	if challenge == Challenge.TOUHOU and (not hard_cleared or run != null):   # no BULLET HELL in a run
		challenge = Challenge.HARD
	if challenge != Challenge.NORMAL:
		clear_assist()


# The player's own answer (the cards, Settings, or T after a game over): remembered, never asked again.
func pick_difficulty(name: String):
	set_difficulty(name)
	difficulty_chosen = true
	save_settings()


# Switches RELAXED on or off, also in the middle of a planet. On: at least one level of help, and
# NORMAL challenge. Off: takes back only the help RELAXED itself added (item 18).
func set_relaxed(on: bool):
	relaxed_mode = on
	if on:
		challenge = Challenge.NORMAL
		if assist == 0 or relaxed_assist_returns:
			assist = mini(assist + 1, MAX_ASSIST)
			relaxed_assist = 1
		relaxed_assist_returns = false
	elif relaxed_assist > 0:
		assist = maxi(assist - relaxed_assist, 0)
		relaxed_assist = 0
		relaxed_assist_returns = true


func second_wind_active() -> bool:
	return play_time < second_wind_until


func _process(delta):
	if get_tree().paused:
		return
	var was = second_wind_active()
	play_time += delta
	if assist > 0:   # counted in play, not in the pause menu: ticking RELAXED on and off there is free
		level_had_help = true
		score_had_help = true
	if run and challenge != Challenge.HARD:
		run.hard = false
	if challenge == Challenge.NORMAL and wave != 0:   # wave 0 = the planet's intro: still free to choose
		level_below_hard = true
	if was and not second_wind_active():
		second_wind_changed.emit(false)


# Called on retry after a game over on the same level.
func add_assist():
	if challenge != Challenge.NORMAL:
		return   # HARD / TOUHOU: no help
	relaxed_assist_returns = false
	var earned: int = mini(assist - relaxed_assist + 1, MAX_ASSIST)
	assist = min(assist + 1, MAX_ASSIST)
	relaxed_assist = maxi(assist - earned, 0)   # at the cap, game overs fill RELAXED's share too


# The gun level a game over counts from: the level its checkpoint (wave or boss) began with, but no
# more than the level before the last hit, so dying on purpose never beats limping on (game-balance).
func game_over_gun(checkpoint_gun: int, gun_at_game_over: int) -> int:
	return mini(checkpoint_gun, gun_at_game_over + 1 + GAME_OVER_GUN_COST)


# Gun level for a checkpoint retry after a game over at planet index level_index, given game_over_gun().
# See GAME_OVER_GUN_COST.
func retry_gun(checkpoint_gun: int, level_index: int) -> int:
	if challenge != Challenge.NORMAL or endless_mode:
		return 1
	var lowest = RETRY_GUN_FLOOR if level_index >= RETRY_GUN_FLOOR_FROM_LEVEL else 1
	return clampi(maxi(checkpoint_gun - GAME_OVER_GUN_COST, lowest), 1, MAX_GUN_LEVEL)


# New game: no assist.
func clear_assist():
	relaxed_assist_returns = false
	relaxed_assist = 1 if relaxed_mode else 0
	assist = relaxed_assist


# Next level: struggling players keep a little help (one level less); others stay at 0.
func carry_assist():
	relaxed_assist_returns = false
	var earned: int = maxi(assist - relaxed_assist - 1, 0)
	assist = max(assist - 1, 1 if relaxed_mode else 0)
	relaxed_assist = assist - earned if relaxed_mode else 0


# Extra warning beats for beams/dashes while assisted.
func warning_beats(base: int) -> int:
	return base + (1 if assist > 0 else 0)


# Screen shake (pixels); the main scene applies it.
func shake(strength: float):
	if reduce_effects:
		return
	shake_requested.emit(strength)


func is_fever() -> bool:
	return fever_beats > 0 and not combo_paused()


func _ready():
	add_child(MenuFocus.new())
	Conductor.beat.connect(_on_beat)
	Conductor.track_started.connect(_forget_yarn_beats)
	# sprint 3: the pastel UI theme everywhere + soft menu sounds on every button
	UiTheme.add_symbols()
	get_tree().root.theme = UiTheme.make()
	get_tree().node_added.connect(_on_node_added)
	load_settings()
	apply_settings()


func load_settings():
	var c = ConfigFile.new()
	if c.load(SETTINGS_PATH) != OK:
		return
	music_volume = c.get_value("audio", "music_volume", music_volume)
	sfx_volume = c.get_value("audio", "sfx_volume", sfx_volume)
	fullscreen = c.get_value("video", "fullscreen", fullscreen)
	reduce_effects = c.get_value("access", "reduce_effects", reduce_effects)
	relaxed_mode = c.get_value("access", "relaxed_mode", relaxed_mode)
	meows_enabled = c.get_value("audio", "meows", meows_enabled)
	high_contrast = c.get_value("access", "high_contrast", high_contrast)
	beat_ring = c.get_value("access", "beat_ring", beat_ring)
	bindings = c.get_value("controls", "bindings", bindings)
	apply_bindings()
	challenge = c.get_value("access", "challenge", challenge)
	hard_cleared = c.get_value("progress", "hard_cleared", hard_cleared)
	planet_records = c.get_value("progress", "planet_records", planet_records)
	card_album = c.get_value("progress", "card_album", card_album)
	lifetime = c.get_value("progress", "lifetime", lifetime)
	achievements = c.get_value("progress", "achievements", achievements)
	hats_unlocked = c.get_value("progress", "hats_unlocked", hats_unlocked)
	hat = c.get_value("progress", "hat", hat)
	cat = c.get_value("progress", "cat", cat)
	tips_seen = c.get_value("progress", "tips_seen", tips_seen)
	difficulty_chosen = c.get_value("access", "difficulty_chosen", difficulty_chosen)
	unlocked_level = c.get_value("progress", "unlocked_level", unlocked_level)
	if not Cats.ALL.has(cat) or not cat_unlocked(cat):
		cat = Cats.DEFAULT
	story_complete = c.get_value("progress", "story_complete", story_complete)
	best_scores = c.get_value("progress", "best_scores", best_scores)
	best_scores_help = c.get_value("progress", "best_scores_help", best_scores_help)
	best_rushes = c.get_value("progress", "best_rushes", best_rushes)
	daily_log = c.get_value("progress", "daily_log", daily_log)


func save_settings():
	if not persist:
		return
	var c = ConfigFile.new()
	c.load(SETTINGS_PATH)   # keep other sections (beat offset, tutorial)
	c.set_value("audio", "music_volume", music_volume)
	c.set_value("audio", "sfx_volume", sfx_volume)
	c.set_value("video", "fullscreen", fullscreen)
	c.set_value("access", "reduce_effects", reduce_effects)
	c.set_value("access", "relaxed_mode", relaxed_mode)
	c.set_value("audio", "meows", meows_enabled)
	c.set_value("access", "high_contrast", high_contrast)
	c.set_value("access", "beat_ring", beat_ring)
	c.set_value("controls", "bindings", bindings)
	c.set_value("access", "challenge", challenge)
	c.set_value("progress", "hard_cleared", hard_cleared)
	c.set_value("progress", "planet_records", planet_records)
	c.set_value("progress", "card_album", card_album)
	c.set_value("progress", "lifetime", lifetime)
	c.set_value("progress", "achievements", achievements)
	c.set_value("progress", "hats_unlocked", hats_unlocked)
	c.set_value("progress", "hat", hat)
	c.set_value("progress", "cat", cat)
	c.set_value("progress", "tips_seen", tips_seen)
	c.set_value("access", "difficulty_chosen", difficulty_chosen)
	c.set_value("progress", "unlocked_level", unlocked_level)
	c.set_value("progress", "story_complete", story_complete)
	c.set_value("progress", "best_scores", best_scores)
	c.set_value("progress", "best_scores_help", best_scores_help)
	c.set_value("progress", "best_rushes", best_rushes)
	c.set_value("progress", "daily_log", daily_log)
	c.save(SETTINGS_PATH)


func apply_settings():
	for bus_name in ["Music", "SFX"]:
		var bus = AudioServer.get_bus_index(bus_name)
		if bus >= 0:
			var volume = music_volume if bus_name == "Music" else sfx_volume
			AudioServer.set_bus_volume_db(bus, linear_to_db(max(volume, 0.0001)))
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


# Adds a captured boss card to the album (and to this planet's reveal).
func collect_card(card_name: String, boss_name: String, weak: String, script_path: String):
	var is_new = not card_album.has(card_name)
	var entry = card_album.get(card_name, {"name": card_name, "boss": boss_name, "weak": weak, "script": script_path, "captures": 0})
	entry.captures += 1
	card_album[card_name] = entry
	level_cards_won.append([entry.duplicate(), is_new])
	track("cards_collected_new" if is_new else "cards_collected_again")
	save_settings()


# Every spell card in the game (bosses and mid-bosses), for the album.
static func all_cards() -> Array:
	var out = []
	for path in ["res://scenes/enemies/bosses/mecha_tank.gd", "res://scenes/enemies/bosses/tanky_jr.gd", "res://scenes/enemies/bosses/mothership.gd", "res://scenes/enemies/bosses/saucer_scout.gd", "res://scenes/enemies/bosses/rat_king.gd", "res://scenes/enemies/bosses/royal_guard.gd", "res://scenes/enemies/bosses/sho.gd",
			"res://scenes/enemies/bosses/big_cheese.gd", "res://scenes/enemies/bosses/dj_squeak.gd", "res://scenes/enemies/bosses/frostbite.gd", "res://scenes/enemies/bosses/sho_max.gd"]:
		var b = load(path).new()
		for c in b.cards:
			out.append({"name": c.name, "boss": b.boss_name, "weak": c.get("weak", ""), "script": path, "captures": 0})
		b.free()
	return out


# This attempt's challenge results.
func challenge_results() -> Dictionary:
	var results: Dictionary = {
		"no_hit": level_hits == 0,
		"all_cards": level_cards_met > 0 and level_cards_captured >= level_cards_met,
		"all_spells": level_spells.size() >= 4,
	}
	if level_from_checkpoint:
		for c in WHOLE_PLANET_CHALLENGES:
			results[c] = false
	return results


# Every wave and the boss of this planet were played on HARD or BULLET HELL (item 19).
func planet_on_hard() -> bool:
	return challenge != Challenge.NORMAL and not level_below_hard


# Merges this attempt into the planet's saved record (best rank, any challenge ever completed).
func record_planet(level_index: int, rank: String):
	var key = "level%d" % (level_index + 1)
	var rec = planet_records.get(key, {"rank": "", "no_hit": false, "all_cards": false, "all_spells": false})
	var order = ["", "C", "B", "A", "S"]
	if order.find(rank) > order.find(rec.rank):
		rec.rank = rank
	var now = challenge_results()
	for c in PLANET_CHALLENGES:
		rec[c] = rec[c] or now[c]
	if level_index == Levels.count() - 1 and not planet_records.has(key):
		toast("BOSS RUSH: ALL %d BOSSES!" % BossRush.SIZES[1], "The long one is open, on the title screen", true, 7.0)
	planet_records[key] = rec
	if now.no_hit:
		track("no_hit_planets")
	track("challenges_done", float(now.values().count(true)))


func stars(level_index: int) -> int:
	var rec = planet_records.get("level%d" % (level_index + 1), {})
	return PLANET_CHALLENGES.filter(func(c): return rec.get(c, false)).size()


# A story level was cleared: unlock the next one and keep the best score.
func record_level_clear(level_index: int):
	var had_run: bool = run_unlocked()
	var locked_cats: Array = Cats.ALL.keys().filter(func(id): return not cat_unlocked(id))
	unlocked_level = max(unlocked_level, min(level_index + 1, LEVEL_COUNT - 1))
	if run_unlocked() and not had_run:
		toast("3 NEW MODES!  On the title screen", "ZOOMIES RUN: %d planets, %d lives, pick treats\nDAILY RUN: a new short trip every day\nBOSS RUSH: %d bosses in a row, beat the clock" % [ZoomiesRun.STOPS, ZoomiesRun.LIVES, BossRush.SIZES[0]], true, 7.0)
	for id in locked_cats.filter(cat_unlocked):
		toast("NEW CAT: %s!" % Cats.ALL[id].name, Cats.ALL[id].news, true, 7.0)
	record_score("level%d" % (level_index + 1))
	save_settings()


# Help (assist) is on now, or was on earlier: on this planet / in the run this score belongs to.
func planet_had_help() -> bool:
	return assist > 0 or level_had_help


func run_had_help() -> bool:
	if run:   # RELAXED picked in the pause menu, just before leaving, changed nothing in the run yet
		return score_had_help
	return assist > 0 or score_had_help


# Item 18: a score made with help (RELAXED, or after a game over) never replaces a best made without
# it. It is kept on its own, and only counts as a best if it beats both.
func record_score(key: String) -> bool:
	var with_help: bool = run_had_help()
	if score <= (best_score(key) if with_help else int(best_scores.get(key, 0))):
		return false
	if with_help:
		best_scores_help[key] = score
	else:
		best_scores[key] = score
	save_settings()
	return true


# The highest score, with or without help.
func best_score(key: String) -> int:
	return maxi(best_scores.get(key, 0), best_scores_help.get(key, 0))


func best_is_with_help(key: String) -> bool:
	return best_scores_help.get(key, 0) > best_scores.get(key, 0)


# "5000", "9000 with help", or both when the score with help is the higher one.
func best_score_text(key: String, separator: String = " / ") -> String:
	var clean: int = best_scores.get(key, 0)
	var helped: int = best_scores_help.get(key, 0)
	if not best_is_with_help(key):
		return str(clean)
	var text: String = "%d with help" % helped
	return text if clean == 0 else str(clean) + separator + text


func _on_beat(_n: int):
	if combo_grace_beats > 0:
		combo_grace_beats -= 1
		if combo_grace_beats == 0:
			end_cast_grace()
	if combo_paused():
		return
	_fever_rest = maxi(_fever_rest - 1, 0)
	if fever_beats > 0:
		fever_beats -= 1
		if fever_beats == 0:
			fever_changed.emit(false)
			Conductor.set_layers(music_layers())


func set_wave(value: int):
	wave = value
	wave_grazes = 0
	wave_changed.emit(wave)


# Called when the cat is hit. Returns the lives left.
func lose_life() -> int:
	level_deaths += 1
	recent_deaths.append(play_time)
	recent_deaths = recent_deaths.filter(func(t): return play_time - t <= SECOND_WIND_WINDOW)
	if recent_deaths.size() >= 2 and challenge == Challenge.NORMAL:
		var was_active = second_wind_active()
		second_wind_until = play_time + SECOND_WIND_TIME
		if not was_active:
			second_wind_changed.emit(true)
	lives = max(lives - 1, 0)
	lives_changed.emit(lives)
	if not has_treat("yarn"):
		add_gun_level(-1)
	if combo > 0 and lives > 0 and (drawing or in_cast_grace()):
		# hit mid-spell (or while finding the beat again after one): keep half the combo
		track("combo_halved_hit_cast")
		combo = int(combo * CAST_HIT_COMBO_KEEP)
		combo_changed.emit(combo, multiplier())
		Conductor.set_layers(music_layers())
	else:
		if combo > 0:
			track("combo_break_hit")
		reset_combo()
	if is_touhou():
		bomb_stock = 1   # a fresh bomb with every life
	if lives == 0:
		mech_parts = 0   # a game over loses the collected mech parts
		mech_parts_changed.emit(mech_parts)
	if lives == 0 and not is_game_over:
		is_game_over = true
		# planet twists' beginner care counts game overs on THIS planet (not the carried assist)
		if run == null and not endless_mode:
			planet_game_overs = planet_game_overs + 1 if planet_game_overs_level == level else 1
			planet_game_overs_level = level
		game_over.emit()
	return lives
