extends Node

class_name LevelRunner

# Plays a level from Levels.LEVELS in time with the music:
#   INTRO      - title + story for INTRO_BARS bars
#   WAVES      - each wave spawns on a bar; when it's cleared the next one waits for the next bar
#   BOSS_INTRO - "WARNING" + boss name, boss music starts, BOSS_INTRO_BARS bars
#   BOSS       - until the boss dies
#   CLEARED    - CLEARED_BARS bars (the transition card), then the next level (or DONE)
# Dance breaks (playtest 2: "dead time between waves"): during the intro, between a cleared
# wave and the next one, and during the boss warning, Game.dancing is on - the cat dances,
# pickups fly to her, and on-beat taps earn cheese (see main.gd).

signal level_started(index: int)
signal wave_started(index: int, total: int)
signal boss_incoming(boss_name: String)
signal boss_spawned(boss: Boss)
signal level_cleared(index: int)
signal all_levels_cleared
signal halfway_1up
signal stage_started(index: int, bomb_back: bool)   # Endless moved on to its next planet
signal interlude_started(interlude: Interlude)
signal interlude_ended(perfect: bool)
# Backlog 0.G count-in: 3, 2, 1 on the last beats of a planet's intro, then 0 ("GO!") on the
# downbeat that brings wave 1. Not on checkpoint retries (a game over at wave 1 retries from the
# start, with the count-in) or in Endless.
signal count_in(n: int)

enum State { IDLE, INTRO, WAVES, BOSS_INTRO, BOSS, CLEARED, INTERLUDE, DONE }

const INTRO_BARS = 3
const RETRY_INTRO_BARS = 1
const BOSS_INTRO_BARS = 2
const CLEARED_BARS = 4   # the transition card (Space skips ahead)

var state = State.IDLE
var level_index = 0
var wave_index = -1
var alive = 0
var bars_to_wait = 0
var boss: Boss
var from_wave = 0
var endless = false
var level_seconds = 0.0   # game time spent fighting this level (waves + boss)
var last_rank = ""
var cleared_on_hard: bool = false   # the last boss fell on HARD+, with the whole planet played there (item 19)
var interlude: Interlude
var interludes_enabled = true   # tests switch them off
var spares_this_wave = 0        # ASSEMBLY LINE spare mice rolled in during this wave
var checkpoint_gun: int = 1     # gun level when the current checkpoint (wave or boss) began (0.D5 step 2)


func _ready():
	Conductor.bar.connect(_on_bar)
	Conductor.beat.connect(_on_beat)


func _counts_in() -> bool:
	return state == State.INTRO and from_wave == 0 and not endless and not Game.is_game_over


# The beat signal comes before the bar signal, so on the last intro bar bars_to_wait is 1 for
# beats 1-3; the downbeat after it ends the intro in _on_bar (GO).
func _on_beat(n: int):
	if not is_inside_tree() or bars_to_wait != 1 or not _counts_in():
		return
	var in_bar = n % Conductor.BEATS_PER_BAR
	if in_bar > 0:
		count_in.emit(Conductor.BEATS_PER_BAR - in_bar)


func level() -> Dictionary:
	return Levels.current(level_index)


# from_wave > 0 resumes at a checkpoint (waves.size() = straight to the boss).
func start_level(index: int, resume_wave: int = 0):
	level_index = clamp(index, 0, Levels.playable_count() - 1)
	from_wave = clamp(resume_wave, 0, level().waves.size())
	wave_index = from_wave - 1
	alive = 0
	boss = null
	state = State.INTRO
	level_seconds = 0.0
	checkpoint_gun = Game.gun_level
	bars_to_wait = RETRY_INTRO_BARS if from_wave > 0 else INTRO_BARS
	_set_safe(false)   # (the combo stays paused until the first wave)
	Game.set_level(level_index, level().waves.size(), from_wave > 0)
	if Game.run:
		Game.start_run_planet()
	if Conductor.track == level().track and Conductor.playing and Game.run == null:   # (a run's first planet: from the top)
		Conductor.set_layers(Game.music_layers())   # the interlude already plays this planet's song
	else:
		Conductor.play(level().track, Game.music_layers())
	Game.set_dancing(true)
	for shot in get_tree().get_nodes_in_group("enemy_shots") if is_inside_tree() else []:
		shot.queue_free()   # nothing left over from the last fight
	level_started.emit(level_index)


# SAFE PHASE (v0.12 playtest: "you can die in between levels"): the cleared card and the
# interlude - the cat can't be hit, leftover bullets vanish, the combo is paused (Game.combo_paused).
func _set_safe(on: bool):
	Game.safe_phase = on
	if on:
		Game.combo_rests = true   # until the next fight (Game.resume_combo)
		Conductor.set_layers(Game.music_layers())
	if on and is_inside_tree():
		for shot in get_tree().get_nodes_in_group("enemy_shots"):
			shot.queue_free()


func _process(delta):
	if (state == State.WAVES and bars_to_wait > 0) or (state == State.BOSS_INTRO and bars_to_wait > BOSS_INTRO_BARS):
		return   # reading a tip doesn't cost the time rank (hold_break)
	if state == State.WAVES or state == State.BOSS_INTRO or state == State.BOSS:
		level_seconds += delta
	if state == State.BOSS and Game.run is BossRush and not Game.is_game_over:
		# not slowed by drawing (see boss_rush.gd). Never divided by Engine.time_scale: a hit-pause can set
		# that to 0.05 in the middle of a frame whose delta is still whole
		Game.run.clock += delta / (GestureInput.SLOW_MO_SCALE if Game.drawing else 1.0)


# Endless mode: no level ends; bosses every Endless.BOSS_EVERY waves.
func start_endless():
	endless = true
	level_index = 0
	wave_index = -1
	from_wave = 0
	alive = 0
	boss = null
	state = State.INTRO
	level_seconds = 0.0
	bars_to_wait = RETRY_INTRO_BARS
	Game.set_level(0, 0)
	Conductor.play(Endless.TRACKS[0], Game.multiplier() + 1)
	level_started.emit(level_index)


# ZOOMIES RUN (backlog 13): waits in the CLEARED state until a treat is picked, before the first
# planet too; skip_transition() then moves on at the next bar.
const WAIT_FOR_PICK = 1 << 30

func start_run():
	level_index = Game.run.next_planet()
	alive = 0
	boss = null
	state = State.CLEARED
	bars_to_wait = WAIT_FOR_PICK
	Conductor.play(Levels.LEVELS[level_index].track, 2)   # calm: drums + bass
	_set_safe(true)


func _next_run_stop():
	if Game.run.is_last_stop():
		state = State.DONE
		all_levels_cleared.emit()
		return
	var planet: int = Game.run.next_planet()
	Game.run.stop += 1
	if Game.run is BossRush:
		_start_rush_boss(planet)
	else:
		start_level(planet)


# BOSS RUSH (backlog 15): the rules for RUSH_INTRO_BARS bars, then boss after boss, each with its usual
# warning and a rest of RUSH_REST_BARS before it (the bar it starts in counts as one).
const RUSH_INTRO_BARS = 3
const RUSH_REST_BARS = 2

func start_rush():
	start_run()
	bars_to_wait = RUSH_INTRO_BARS


func _start_rush_boss(planet: int):
	level_index = planet
	alive = 0
	level_seconds = 0.0
	Game.set_level(planet, 0)
	Game.start_run_planet()
	Game.set_dancing(true)
	_set_safe(false)
	level_started.emit(planet)
	_start_boss_intro()


func stop():
	state = State.IDLE
	Game.set_twist("")
	Game.safe_phase = false
	Game.combo_rests = false
	Game.set_dancing(false)


# A one-time tip just opened: hold what comes next until it was up for READ_SECONDS, still on a bar
# line, with nothing left over that could hit the reader. Between two waves the dance break goes on;
# the boss WARNING lasts one bar longer (it is two bars, and a boss first fires a bar after it lands).
const READ_SECONDS = 6.0   # = Hud.TIP_SECONDS

func hold_break():
	if state == State.BOSS_INTRO:
		bars_to_wait += 1
	elif state == State.WAVES and alive <= 0:
		var bar = Conductor.seconds_per_beat * Conductor.BEATS_PER_BAR
		var to_next_bar = bar - fposmod(Conductor.song_time(), bar)
		bars_to_wait = 1 + maxi(ceili((READ_SECONDS - to_next_bar) / bar), 0)
	else:
		return
	for shot in get_tree().get_nodes_in_group("enemy_shots"):
		shot.queue_free()
	for visitor in get_tree().get_nodes_in_group("visitors"):
		visitor.hold(bars_to_wait * Conductor.BEATS_PER_BAR)
	_pop_leftovers()


# The transition card was dismissed: move on at the next bar.
func skip_transition():
	if state == State.CLEARED and bars_to_wait > 1:
		bars_to_wait = 1


func _on_bar(_n: int):
	if not is_inside_tree():
		return
	_twist_bar(_n)   # before the wave logic: a wave that starts on this bar gets no spare yet
	if state == State.IDLE or state == State.DONE or state == State.BOSS or Game.is_game_over:
		return
	if bars_to_wait > 0:
		bars_to_wait -= 1
		if bars_to_wait > 0:
			return
	match state:
		State.INTERLUDE:
			var perfect = interlude.finish() if interlude and is_instance_valid(interlude) else false
			interlude = null
			interlude_ended.emit(perfect)
			start_level(level_index + 1)
		State.INTRO:
			if _counts_in():
				count_in.emit(0)
			state = State.WAVES
			Game.start_rank_count()
			_next_wave()   # starts at from_wave (or the boss intro if past the last wave)
		State.WAVES:
			if alive <= 0:
				_next_wave()
		State.BOSS_INTRO:
			_spawn_boss()
		State.CLEARED:
			if Game.run:
				_next_run_stop()
			elif not _is_last_planet():
				Game.carry_assist()   # struggling players keep one level less of help
				if interludes_enabled:
					_start_interlude()
				else:
					start_level(level_index + 1)
			else:
				state = State.DONE
				all_levels_cleared.emit()


func _is_last_planet() -> bool:
	return level_index + 1 >= Levels.playable_count()


# Travel between planets: a calm, silly, can't-get-hurt INTERLUDE (see interlude.gd).
func _start_interlude():
	state = State.INTERLUDE
	bars_to_wait = Interlude.BARS
	_set_safe(true)
	Game.set_dancing(false)
	Conductor.play(Levels.LEVELS[level_index + 1].track, 2)   # calm: drums + bass
	interlude = Interlude.create(level_index)
	get_tree().current_scene.add_child(interlude)
	interlude_started.emit(interlude)


func _next_wave():
	wave_index += 1
	Game.resume_combo()
	if endless:
		_next_endless_wave()
		return
	var waves = level().waves
	if wave_index >= waves.size():
		_start_boss_intro()
		return
	Game.set_wave(wave_index + 1)
	Game.set_dancing(false)
	spares_this_wave = 0
	checkpoint_gun = Game.gun_level
	if Levels.wave_shape(waves[wave_index]) == "midboss":
		_send_visitors_off()
	var twist = PlanetTwists.for_wave(level(), wave_index)
	if twist != "" and Game.twist != twist:
		Game.set_twist(twist)   # the HUD shows the banner and the chip
	# HALFWAY 1UP (beginner care): reaching the middle of a planet refills one lost life
	# (not in a ZOOMIES RUN: its lives are for the whole trip)
	if wave_index == waves.size() / 2 and Game.lives < Game.START_LIVES and Game.run == null:
		Game.lives += 1
		Game.lives_changed.emit(Game.lives)
		Game.track("halfway_1ups")
		halfway_1up.emit()
	for group in waves[wave_index]:
		for enemy in Levels.create_group(group, level().get("volley_rate", 1.0) * Game.density()):
			enemy.tree_exited.connect(_on_enemy_gone)
			alive += 1
			get_tree().current_scene.add_child.call_deferred(enemy)
			if enemy is Boss:
				boss_spawned.emit.call_deferred(enemy)   # mid-boss: health bar, banter
	if CheeseCourier.visits(level(), wave_index, level_index):
		if Game.run and Game.run.stop % 2 == 1:
			_invite(ComboThief.create(level_index))   # (a trip's 6 waves have room for one visitor: they take turns)
		else:
			_invite(CheeseCourier.create(level_index))
	elif Game.run == null and ComboThief.visits(level(), wave_index, level_index):
		_invite(ComboThief.create(level_index))
	wave_started.emit(wave_index, waves.size())


# Where a retry after game over resumes: the current wave, or the boss.
func checkpoint() -> int:
	match state:
		State.WAVES:
			return max(wave_index, 0)
		State.BOSS_INTRO, State.BOSS, State.CLEARED, State.DONE:
			return level().waves.size()
	return from_wave


func _on_enemy_gone():
	alive -= 1
	if alive <= 0 and state == State.WAVES and is_inside_tree():
		Game.set_dancing(true)
		_pop_leftovers(true)
	# the next wave starts on the next bar (handled in _on_bar)


# SURPRISE VISITORS (backlog 4). Not one of the wave's mice: they never hold a wave open. One at a time.
func _invite(visitor: Visitor) -> void:
	_send_visitors_off()
	get_tree().current_scene.add_child.call_deferred(visitor)


func _send_visitors_off() -> void:
	for visitor in get_tree().get_nodes_in_group("visitors"):
		visitor.leave()


func _start_boss_intro():
	state = State.BOSS_INTRO
	_send_visitors_off()
	checkpoint_gun = Game.gun_level
	bars_to_wait = BOSS_INTRO_BARS
	Game.set_twist("")   # twists are for the mice; bosses keep their own spell cards
	Game.fill_run_charges()
	boss = Levels.create_boss(level_index)
	Game.set_wave(-1)   # HUD shows BOSS
	# switching tracks restarts the bar count, so the intro is measured in boss-music bars
	Conductor.play(level().boss_track, Game.multiplier() + 1)
	boss_incoming.emit(boss.boss_name)


const BOSS_MIN_LIVES = 2   # lives are topped up to at least this when a boss appears

func _spawn_boss():
	state = State.BOSS
	Game.resume_combo()   # (BOSS RUSH: the rest and the WARNING are over)
	Game.set_dancing(false)
	if Game.lives < BOSS_MIN_LIVES and Game.run == null:
		Game.lives = BOSS_MIN_LIVES
		Game.lives_changed.emit(Game.lives)
	boss.died.connect(_on_boss_died)
	get_tree().current_scene.add_child(boss)
	boss_spawned.emit(boss)


func _next_endless_wave():
	var stage = Endless.stage(wave_index)
	if Game.level != stage:
		var bomb_back: bool = Game.bomb_used_this_level
		Game.set_stage(stage)
		Conductor.play(Endless.TRACKS[stage], Game.multiplier() + 1)
		Game.start_cast_grace()   # the next song has its own tempo: a miss while finding it keeps the combo
		stage_started.emit(stage, bomb_back)
	Game.set_wave(wave_index + 1)
	Game.set_dancing(false)
	if Endless.is_boss_wave(wave_index):
		_send_visitors_off()
		state = State.BOSS
		boss = Levels.create_boss(stage)
		boss.max_health *= Endless.boss_health_scale(wave_index)
		boss.died.connect(func(_b): state = State.WAVES)
		get_tree().current_scene.add_child(boss)
		boss_spawned.emit(boss)
		return
	for group in Endless.wave_groups(wave_index):
		for enemy in Levels.create_group(group):
			enemy.tree_exited.connect(_on_enemy_gone)
			alive += 1
			get_tree().current_scene.add_child.call_deferred(enemy)
	if Endless.has_courier(wave_index):
		_invite(CheeseCourier.create(wave_index))
	elif Endless.has_thief(wave_index):
		_invite(ComboThief.create(wave_index))
	wave_started.emit(wave_index, 0)


func _on_boss_died(_boss):
	# a boss that times out behind the GAME OVER screen doesn't clear the planet
	if endless or Game.is_game_over:
		return
	if Game.run:   # no ranks, stars or story progress: it is not the whole planet
		Game.run.finished = Game.run.is_last_stop()
		state = State.CLEARED
		bars_to_wait = CLEARED_BARS if Game.run.finished else WAIT_FOR_PICK
		Game.run.boss_down()
		var next_boss: bool = Game.run is BossRush and not Game.run.finished
		if next_boss:
			bars_to_wait = RUSH_REST_BARS
		if Game.run is BossRush:
			_pop_leftovers()   # (the Cheese Saucer's grunts)
		_set_safe(true)
		Game.set_dancing(next_boss)   # (the drops fly to the cat, taps earn cheese)
		level_cleared.emit(level_index)
		return
	last_rank = Levels.rank(level_seconds, level().par_seconds, Game.level_perfect_percent(), Game.planet_had_help() or Game.level_from_checkpoint)
	# decided here: switching the difficulty on the planet-clear card changes nothing (item 19)
	cleared_on_hard = Game.planet_on_hard()
	Game.ranks.append(last_rank)
	Game.record_planet(level_index, last_rank)
	if _is_last_planet():   # saved by record_level_clear: leaving on the clear card must not lose it
		Game.story_complete = true
		if cleared_on_hard:
			Game.hard_cleared = true   # unlocks TOUHOU
	Game.record_level_clear(level_index)
	state = State.CLEARED
	bars_to_wait = CLEARED_BARS
	_set_safe(true)
	Game.set_dancing(false)
	level_cleared.emit(level_index)


# PLANET TWISTS: bar-based state (flow direction, double-time bars) and Mousetronica's spare mice.
func _twist_bar(n: int):
	if Game.twist == "" or not is_inside_tree():
		return
	PlanetTwists.on_bar(n)
	if Game.twist != "assembly" or state != State.WAVES or alive <= 0 or Game.is_game_over:
		return
	if spares_this_wave >= PlanetTwists.SPARES_PER_WAVE or n % PlanetTwists.SPARE_EVERY_BARS != 0:
		return
	# spares don't count toward clearing the wave (they never hold it open)
	var spare = PlanetTwists.create_spare(spares_this_wave)
	spares_this_wave += 1
	get_tree().current_scene.add_child.call_deferred(spare)


# The real mice are gone: leftover spare mice pop (no score) so the next wave isn't crowded. While a
# tip is up everything left pops (a splitter's minis fly on after the wave is cleared).
func _pop_leftovers(spares_only: bool = false):
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy is EnemyBase and not enemy is Visitor and (enemy.is_spare or not spares_only) and not enemy.is_dead:
			enemy.drops = false
			enemy.is_elite = false   # no farewell ring of bullets
			enemy.score_value = 0
			enemy.die()
