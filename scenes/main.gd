extends Node2D

# Runs a play session: starts the current level, shows level/wave/boss messages, hands out
# combo rewards, frees the Queen after the final boss, shows game over (R retry level,
# Esc title) and moves to the ending after the last level.

const REWARD_TYPES = {"battery": Pickup.Type.BATTERY, "yarn": Pickup.Type.YARN}
const TITLE_SCENE = "res://scenes/ui/title.tscn"
const ENDING_SCENE = "res://scenes/ui/ending.tscn"
const QUEEN_CAGE_POSITION = Vector2(1190, 130)
const ENDING_DELAY = 3.5

@onready var hud: Hud = $HUD
@onready var crosshair = $Crosshair
@onready var level_runner: LevelRunner = $LevelRunner
@onready var player: Shmitten = $Shmitten

var queen_cage: QueenCage
var shake_strength = 0.0
var _game_over_msec: int = 0
var game_over_checkpoint = 0   # saved before the runner stops
var game_over_gun: int = 1     # gun level when that checkpoint began (0.D5 step 2)
var kept_gun: int = 0          # > 0: this scene is a retry that started above gun level 1 (banner, once)
# Dance break rewards: each on-beat tap = DANCE_SCORE points + 1 cheese (max DANCE_CHEESE per break)
const DANCE_SCORE = 50
const DANCE_CHEESE = 4
var dance_hits = 0
var _dance_beat: int = -1000   # the last beat that scored in a run
var transition_card: TransitionCard
var companions: Companions
var backdrop: PlanetBackdrop
var banter: Banter


func _ready():
	Game.reset()
	kept_gun = Game.gun_level if Game.gun_level > 1 else 0   # only a checkpoint retry starts above 1
	Game.game_over.connect(_on_game_over)
	Game.reward.connect(_on_reward)
	Game.judged.connect(_on_judged)
	Game.grazed.connect(_on_grazed)
	Game.mech_core_ready.connect(_on_mech_core)
	banter = Banter.new()
	banter.name = "Banter"
	add_child(banter)
	backdrop = PlanetBackdrop.new()
	backdrop.name = "PlanetBackdrop"
	add_child(backdrop)
	move_child(backdrop, 0)
	backdrop.set_level(Game.start_level)
	var twist_fx = TwistFx.new()
	twist_fx.name = "TwistFx"
	add_child(twist_fx)
	move_child(twist_fx, 1)   # right above the backdrop
	companions = Companions.new()
	companions.name = "Companions"
	add_child(companions)
	Game.dance_changed.connect(func(on): if on: dance_hits = 0)
	Game.shake_requested.connect(func(s): shake_strength = max(shake_strength, s))
	level_runner.level_started.connect(_on_level_started)
	level_runner.wave_started.connect(func(_i, _total): hud.hide_message(); banter.wave_chatter())
	level_runner.count_in.connect(hud.count_in)
	hud.break_tip_opened.connect(level_runner.hold_break)
	level_runner.boss_incoming.connect(_on_boss_incoming)
	level_runner.boss_spawned.connect(_on_boss_spawned)
	level_runner.level_cleared.connect(_on_level_cleared)
	level_runner.all_levels_cleared.connect(_on_all_levels_cleared)
	level_runner.interlude_started.connect(_on_interlude_started)
	level_runner.interlude_ended.connect(func(perfect): if perfect: hud.flash_text("PERFECT INTERLUDE!  +%d" % Interlude.ALL_BONUS, Color(1, 0.85, 0.4)))
	level_runner.stage_started.connect(func(index, bomb_back):
		backdrop.set_level(index)
		var bomb: String = "  NEW BOMB (needs %d charges)" % Game.BOMB_MIN_CHARGES if bomb_back else ""
		hud.queue_banner("WELCOME TO %s!%s" % [Levels.LEVELS[index].title, bomb], Color(0.6, 1, 0.75), 26, Conductor.seconds_per_beat * 3.0 - 0.25))   # (+ the fade: 3 beats)
	level_runner.halfway_1up.connect(func(): hud.flash_text("HALFWAY THERE!  +1 LIFE", Color(0.6, 1, 0.7)); Sfx.play("power_up"))
	if Game.tutorial_mode:
		var tutorial = Tutorial.new()
		tutorial.name = "Tutorial"
		add_child(tutorial)
	elif Game.run is BossRush:
		level_runner.start_rush()
		var best: String = Game.rush_best_text(Game.run.score_key())
		hud.show_message("BOSS RUSH!\n%d bosses in a row, %d lives for all of them\nThe clock stops between bosses.  %s" % [Game.run.size(), Game.lives, "Your best: " + best if best != "-" else "Be quick!"])
	elif Game.run:
		level_runner.start_run()
		_offer_treat()
	elif Game.endless_mode:
		level_runner.start_endless()
	else:
		level_runner.start_level(Game.start_level, Game.start_wave)


# Screen shake: the whole world node jitters (HUD layers stay still), decaying quickly.
func _process(delta):
	if shake_strength > 0.1:
		position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake_strength
		shake_strength = lerp(shake_strength, 0.0, min(delta * 12.0, 1.0))
	elif position != Vector2.ZERO:
		position = Vector2.ZERO
		shake_strength = 0.0


func _exit_tree():
	if Game.run and Game.run.finished:
		Game.bank_run()   # left between the last boss and the end card
	Game.keep_left_daily()
	Game.save_session("left_game")
	Engine.time_scale = 1.0
	Game.drawing = false
	Conductor.set_muffled(false)   # leaving in the middle of a drawing kept the music muffled


func _on_level_started(index: int):
	backdrop.set_level(index)
	if transition_card and is_instance_valid(transition_card):
		transition_card.close()
		transition_card = null
	if Game.endless_mode:
		hud.show_message("ENDLESS\nbest %s" % Game.best_score_text("endless"))
		return
	if Game.run is BossRush:
		return   # the boss's warning comes at once
	if Game.run:
		hud.show_message("PLANET %d OF %d - %s\n%d waves and a boss\nYour gun: Lv %d" % [Game.run.stop + 1, Game.run.stops, Levels.LEVELS[index].title, ZoomiesRun.WAVES_PER_STOP, Game.gun_level])
		return
	var level = Levels.LEVELS[index]
	# 0.D5 step 2: a retry gives back the gun level its checkpoint began with, minus one
	var gun = ("\nYour gun: Lv %d" % kept_gun) if kept_gun > 0 else ""
	kept_gun = 0   # the next planet's intro doesn't repeat it
	if level_runner.from_wave > 0:
		var where = "the boss" if level_runner.from_wave >= level.waves.size() else "wave %d" % (level_runner.from_wave + 1)
		var help = ""
		if Game.assist > 0:
			var extra = min(Game.assist, 2)
			help = "\nHELP ON: fewer, slower enemy shots, +%d %s, spells clear bullets near you" % [extra, "life" if extra == 1 else "lives"]
		hud.show_message("PLANET %d - TRY AGAIN from %s%s%s" % [index + 1, where, gun, help])
	else:
		# item 18: help carried over from the last planet was never announced, only its rank C
		var carried = "\nHELP STILL ON after your game overs: fewer, slower enemy shots (rank C at best)" if Game.assist > Game.relaxed_assist else ""
		hud.show_message("PLANET %d - %s\n%s%s%s" % [index + 1, level.title, level.story, gun, carried])


func _on_boss_incoming(boss_name: String):
	# one text at a time: the first bosses explain spell cards, later ones suggest the laser
	if Game.run is BossRush:
		hud.banner_queue.clear()   # what is still waiting is about the last boss
	var explained = hud.show_card_tip()
	if explained:
		level_runner.hold_break()
	var tip = "" if explained or Game.weapon == Game.Weapon.LASER else "\nTip: %s for the LASER POINTER - made for bosses" % Game.btn("press 2", "LB / RB")
	hud.show_message("WARNING!\n%s%s" % [boss_name, tip])
	Sfx.play("siren")


func _on_boss_spawned(boss: Boss):
	hud.hide_message()
	hud.show_boss(boss)
	boss.card_started.connect(func(i, _n, _s): banter.boss_card(boss, i))
	boss.armor_changed.connect(func(_p, stunned): if stunned: banter.boss_stunned(boss))
	boss.died.connect(func(_b): banter.boss_defeated(boss))
	# the final boss (Sho) keeps the Princess caged in the corner
	if Levels.LEVELS[level_runner.level_index].get("princess", false) and not boss.is_midboss and Game.run == null:
		queen_cage = QueenCage.new()
		queen_cage.position = QUEEN_CAGE_POSITION
		add_child(queen_cage)


# ZOOMIES RUN (backlog 13): pick a treat, then the runner goes on to the next planet.
var treat_pick: TreatPick
var run_summary: RunSummary

func _offer_treat():
	treat_pick = TreatPick.create(Game.run.offer())
	treat_pick.picked.connect(func(treat):
		Game.take_treat(treat)
		companions.refresh()   # LOYAL PIP comes at once
		level_runner.skip_transition())
	add_child(treat_pick)


# The last boss is down, or the last life is gone.
func _end_run():
	var is_best: bool = Game.bank_run()
	level_runner.stop()
	Game.safe_phase = true   # nothing left to fight, and taps on the end card don't count
	crosshair.set_captured(false)
	Game.save_session("run_finished" if Game.run.finished else "run_over")
	if Game.run is BossRush:
		run_summary = RushSummary.create(is_best)
	elif Game.run is DailyRun:
		run_summary = DailySummary.create(is_best)
	else:
		run_summary = RunSummary.create(is_best)
	run_summary.again.connect(retry)
	run_summary.leave.connect(func(): get_tree().change_scene_to_file(TITLE_SCENE))
	add_child(run_summary)


# "0:41.2" and how that compares with the best rush at the same boss.
func _rush_split() -> String:
	var rush: BossRush = Game.run
	var best: Array = Game.best_rush(rush.score_key(), Game.run_had_help())
	var i: int = rush.splits.size() - 1
	var text: String = BossRush.time_text(rush.splits[i])
	if i < best.size():
		var gap: float = rush.splits[i] - best[i]
		text += "   %.1f s %s your best" % [absf(gap), "ahead of" if gap < 0.0 else "behind"]
	return text


func _on_level_cleared(index: int):
	Game.track("levels_cleared")
	Game.save_session("level_%d_cleared" % (index + 1))
	if Game.run:
		if Game.drawing:
			$GestureInput.cancel()   # a stroke begun in the fight must not spend a charge on nothing
		if Game.run.finished:
			hud.show_message("THE LAST BOSS IS DOWN!" + ("\n" + _rush_split() if Game.run is BossRush else ""))
		elif Game.run is BossRush:
			hud.show_message("BOSS %d OF %d DOWN!\n%s" % [Game.run.stop + 1, Game.run.size(), _rush_split()])
		else:
			_offer_treat()
		return
	if queen_cage and is_instance_valid(queen_cage) and Levels.LEVELS[index].get("princess", false) and index == Levels.playable_count() - 1:
		hud.show_message("THE PRINCESS IS FREE!")
		queen_cage.release(player.global_position)
	else:
		if queen_cage and is_instance_valid(queen_cage):
			queen_cage.release(player.global_position)   # world 1 done - the chase continues
		var seconds: float = level_runner.level_seconds
		var perfect: int = Game.level_perfect_percent()
		var tip: String = Levels.rank_tip(level_runner.last_rank, seconds, level_runner.level().par_seconds, perfect)
		if Game.level_from_checkpoint and not Game.relaxed_mode:   # (on RELAXED C is the best there is: no nagging)
			tip = "FOR RANK B: no game over"
		transition_card = TransitionCard.create(index, level_runner.last_rank, int(seconds), perfect, tip)
		transition_card.dismissed.connect(level_runner.skip_transition)
		add_child(transition_card)


func _on_interlude_started(interlude: Interlude):
	if transition_card and is_instance_valid(transition_card):
		transition_card.close()
		transition_card = null
	hud.show_message("INTERLUDE ~ %s\n%s" % [interlude.title(), interlude.subtitle()])
	get_tree().create_timer(Conductor.seconds_per_beat * 8.0, false).timeout.connect(func(): if level_runner.state == LevelRunner.State.INTERLUDE: hud.hide_message())


# The rare MECH CORE appears right in front of the cat, with fanfare.
func _on_mech_core():
	Sfx.play("jingle")
	hud.flash_text("MECH CORE!  grab it!", Color(1, 0.85, 0.3))
	add_child.call_deferred(Pickup.create(Pickup.Type.MECH_CORE, player.global_position + Vector2(90, 0)))


var _last_graze_msec = 0

func _on_grazed(at: Vector2, on_beat: bool):
	if Conductor.ticks_msec() - _last_graze_msec < 80:
		return
	_last_graze_msec = Conductor.ticks_msec()
	var spark = Label.new()
	spark.text = "✦" if on_beat else "·"
	spark.add_theme_font_size_override("font_size", 22 if on_beat else 18)
	spark.add_theme_color_override("font_color", Color(1, 0.95, 0.5) if on_beat else Color(1, 1, 1, 0.8))
	spark.position = at - Vector2(6, 14)
	spark.z_index = 40
	add_child(spark)
	var tween = spark.create_tween()
	tween.tween_property(spark, "modulate:a", 0.0, 0.3)
	tween.tween_callback(spark.queue_free)


func _on_judged(judgement: int):
	if not Game.dancing or judgement == Conductor.Judgement.MISS:
		return
	if Game.run:   # one tap a beat: mashing here was worth four lives' bonus in a best score (game-balance)
		var beat: int = int(round(Conductor.beat_position()))
		if beat == _dance_beat:
			return
		_dance_beat = beat
	dance_hits += 1
	Game.track("dance_taps")
	Game.add_score(DANCE_SCORE)
	Sfx.play("dance", -6.0)
	if dance_hits <= DANCE_CHEESE:
		add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, player.global_position + Vector2(60, -30)))


# Combo milestone rewards appear right in front of the cat.
func _on_reward(kind: String):
	Sfx.play("jingle")
	var pickup = Pickup.create(REWARD_TYPES[kind], player.global_position + Vector2(70, 0))
	add_child.call_deferred(pickup)


func _on_all_levels_cleared():
	if Game.run:
		hud.hide_message()
		_end_run()
		Conductor.play("level1", 4)
		return
	Game.track("story_completes")
	if level_runner.cleared_on_hard:
		Game.track("hard_completes")
	elif Game.challenge != Game.Challenge.NORMAL and not Game.hard_cleared:
		Game.toast("STORY CLEAR!  HARD CLEAR: NOT YET", "Play this whole planet on HARD to unlock BULLET HELL", false)
	Game.start_level = 0
	Game.start_wave = 0
	Game.clear_assist()
	await get_tree().create_timer(ENDING_DELAY, false).timeout
	get_tree().change_scene_to_file(ENDING_SCENE)


func _best_note(is_best: bool) -> String:
	if not is_best:
		return "   (best %s)" % Game.best_score_text("endless")
	return "   NEW BEST WITH HELP!" if Game.run_had_help() else "   NEW BEST!"


func _on_game_over():
	_game_over_msec = Time.get_ticks_msec()
	if Game.run:
		Game.track(Game.run.stat_key() + "_game_overs")
		_end_run()
		Conductor.stop()
		return
	if Game.endless_mode:
		var best = Game.record_score("endless")
		level_runner.stop()
		Conductor.stop()
		crosshair.set_captured(false)
		hud.show_message("GAME OVER - wave %d\nscore %d%s\n%s - play again     %s - title" % [Game.wave, Game.score, _best_note(best), Game.btn("R", "A"), Game.btn("Esc", "START")])
		return
	game_over_checkpoint = level_runner.checkpoint()
	game_over_gun = Game.game_over_gun(level_runner.checkpoint_gun, Game.gun_level)
	level_runner.stop()
	Conductor.stop()
	crosshair.set_captured(false)
	Game.track("game_overs")
	Game.save_session("game_over")
	var relax = ""
	if offers_relaxed():
		relax = "\n%s - too hard? Try again on RELAXED: %s (rank C at best)" % [Game.btn("T", "Y"), "more help now, and on every planet" if Game.assist == 0 else "help on every planet"]
	var retry_gun = Game.retry_gun(game_over_gun, Game.level)
	var with: Array = []
	if retry_gun > 1:
		with.append("gun Lv %d" % retry_gun)
	if Game.challenge == Game.Challenge.NORMAL:   # (retry() adds a level of help)
		with.append("a little help")
	var bring = (" with " + " and ".join(with)) if not with.is_empty() else ""
	hud.show_message("GAME OVER\n%s\nscore %d\n%s - try again from here%s     %s - title%s" % [Banter.pick(Banter.GAME_OVER), Game.score, Game.btn("R", "A"), bring, Game.btn("Esc", "START"), relax])


# Beginner care (playtest 3): offer Relaxed in one key press, from the first game over on (backlog 31).
# Not on HARD and BULLET HELL: whoever picked those knows what they asked for.
func offers_relaxed() -> bool:
	return Game.challenge == Game.Challenge.NORMAL and not Game.relaxed_mode and not Game.endless_mode and Game.run == null


func switch_to_relaxed():
	Game.pick_difficulty("relaxed")
	Game.track("switched_to_relaxed")
	retry()


func _unhandled_input(event):
	if not Game.is_game_over:
		return
	var pad: int = _pad_choice(event)
	if event.is_action_pressed("restart") or pad == JOY_BUTTON_A:
		retry()
	elif (event.is_action_pressed("relax") or pad == JOY_BUTTON_Y) and offers_relaxed():
		switch_to_relaxed()
	elif event.is_action_pressed("pause"):
		get_tree().change_scene_to_file(TITLE_SCENE)


# A gamepad has no R and T: A and Y, once the player has stopped tapping the beat (-1: none).
func _pad_choice(event: InputEvent) -> int:
	if event is InputEventJoypadButton and event.pressed and Time.get_ticks_msec() - _game_over_msec >= RunSummary.PAD_GUARD * 1000.0:
		return event.button_index
	return -1


# Game over -> retry from the checkpoint with one more assist level (beginner care).
func retry():
	if Game.run:
		Game.begin_next_run()
		get_tree().reload_current_scene()
		return
	if Game.endless_mode:
		Game.forget_banked()   # a new game, not a checkpoint
		get_tree().reload_current_scene()
		return
	Game.start_level = Game.level
	Game.start_wave = game_over_checkpoint
	Game.retry_gun_level = Game.retry_gun(game_over_gun, Game.level)   # a game over costs at most one gun level
	Game.add_assist()
	get_tree().reload_current_scene()

