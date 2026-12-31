extends SceneTree

# Sped-up complete playthroughs with an automated player persona.
#   Godot --headless --fixed-fps 60 --path . -s tests/playthrough.gd -- <persona> <seed> [mode] [planet=N] [boss] [gun=N]
#       [charges=N] [lives=N] [assist=N] [guardian] [model=notebar,offaxis,cross]
# personas: noob, average, speedrunner. Runs as fast as the CPU allows (game time is simulated).
# mode: normal (default), relaxed or hard.
# Focus runs (backlog 0.D5, the "boss lab"): planet=N plays only planet N (1-8) and stops when it is
# cleared or the retries run out; boss starts it at the planet boss (like a checkpoint retry, but
# without assist); gun=N sets the first attempt's gun level (on NORMAL a game over keeps it minus one,
# from planet 2 at least 2, as in play since 0.D5 step 2).
# 0.D5c: charges=N, lives=N and assist=N set the first attempt's spell charges, lives and assist level, guardian
# switches on the early guardian (as after a death in the level), so a focus run can start in the
# state a persona usually reaches that boss with ("arrivals" records it in full runs).
# model=notebar (the bot reads a bar of staff notes as one pattern) and model=offaxis (at a boss
# it doesn't park level with it) are bot-model switches for comparing the staff-note deaths.
# model=cross flies up and down between beats whenever nothing threatens it, for ECHO's CROSSFIRE (backlog 14).
# zoomies plays ZOOMIES RUNs (backlog 13) instead of the story: one trip per seed, with every planet
# open, treats picked at random by the seed; it ends with the trip or the ninth life.
# rush=4 or rush=8 plays a BOSS RUSH (backlog 15) with that many bosses.
# daily=2026-12-29 plays that day's DAILY RUN (all eight planets open; with world1, only the first four).
# cat=echo plays as that cat (scripts/cats.gd, backlog 14).
# Every death records what dealt it and the assist level ("killers": "frostbite.curtain|c1|a0",
# "gunner|w3|a1"); "volleys" counts what was fired the same way, for deaths per 100 volleys.
# Gameplay timers run on the simulated clock (Conductor.ticks_msec), so a seed replays the same run.
# Retries a level after game over (like a real player) up to MAX_RETRIES per level.
# Prints one JSON line per run: per-level deaths (by cause), game overs, judgements, combo,
# skills, time, plus whether the game was finished.

const MAX_RETRIES = 6
const MAX_GAME_SECONDS = 3600.0   # 0.D5: was 2400; the average bot reached P7 at about minute 34 and ran out of time there, so P8 was never measured

var persona = "average"
var seed_value = 1
var stats = {}           # bot-level counters (current level)
var levels = []          # per-level summaries
var level_stats = {}
var game
var conductor
var sim_seconds = 0.0
var bot = null
var relaxed = false   # tester picked RELAXED at the first-start prompt
var mode = "normal"   # relaxed | normal | hard
var last_segment = ""  # the runner stops before a game over is seen, so game overs go to the last segment
var planet_boss = null   # the current level's planet boss (not a mid-boss), for per-card stats (0.D5)
var last_card_key = ""
var focus_planet = 0     # 0.D5 focus run: 1-8 = play only this planet (0 = the whole game)
var focus_boss = false   # start the focus planet at its boss
var start_gun = 0        # gun level of the first attempt (0 = the normal start)
var focus_done = false   # the focus planet was cleared
var start_charges = 0    # spell charges of the first attempt
var start_lives = 0      # lives of the first attempt (0 = the normal start)
var start_assist = -1    # assist level of the first attempt (-1 = the normal start)
var start_guardian = false   # first attempt starts with the early guardian on
var zoomies = false      # play one ZOOMIES RUN
var rush = 0             # ...or one BOSS RUSH with this many bosses
var daily = ""           # ...or the DAILY RUN of this date
var daily_world1 = false # ...drawn from world 1's planets only
var cat = ""             # who plays, an id of Cats.ALL
var bot_model = []       # bot-model switches: "notebar", "offaxis", "cross"
var seen_volleys = {}    # volley ids counted in the current level
var row_mark = [0.0, 0.0, 0.0]   # 0.D5 step 3: Game.session boss-card / row / band seconds when this level began


# Command line after "--": persona, seed and mode by position; planet=N, boss and gun=N anywhere
# after the seed. "boss" without a planet means planet 1.
static func parse_args(args: Array) -> Dictionary:
	var out = {"persona": "average", "seed": 1, "mode": "normal", "planet": 0, "boss": false, "gun": 0,
		"charges": 0, "lives": 0, "assist": -1, "guardian": false, "model": [], "zoomies": false, "rush": 0, "daily": "", "world1": false, "cat": Cats.DEFAULT}
	var positional = []
	for arg in args:
		var text = str(arg)
		if text.begins_with("planet="):
			out.planet = clampi(int(text.substr(7)), 1, 8) if text.substr(7).is_valid_int() else 0   # 8 planets
		elif text == "boss":
			out.boss = true
		elif text.begins_with("gun="):
			out.gun = clampi(int(text.substr(4)), 1, 5) if text.substr(4).is_valid_int() else 0   # Game.MAX_GUN_LEVEL
		elif text.begins_with("charges="):
			out.charges = clampi(int(text.substr(8)), 0, 3) if text.substr(8).is_valid_int() else 0   # Game.MAX_CHARGES
		elif text.begins_with("lives="):
			out.lives = clampi(int(text.substr(6)), 1, 9) if text.substr(6).is_valid_int() else 0
		elif text.begins_with("assist="):
			out.assist = clampi(int(text.substr(7)), 0, 3) if text.substr(7).is_valid_int() else -1   # Game.MAX_ASSIST
		elif text == "zoomies":
			out.zoomies = true
		elif text.begins_with("daily="):
			out.daily = text.trim_prefix("daily=")
			out.zoomies = true
		elif text.begins_with("cat="):
			out.cat = text.trim_prefix("cat=")
		elif text == "world1":
			out.world1 = true
		elif text.begins_with("rush="):
			out.rush = 8 if text == "rush=8" else 4
			out.zoomies = true   # (a rush is a run: it ends the same way)
		elif text == "guardian":
			out.guardian = true
		elif text.begins_with("model="):
			out.model = Array(text.substr(6).split(",", false)).filter(func(m): return m in ["notebar", "offaxis", "cross"])
		else:
			positional.append(text)
	if positional.size() > 0:
		out.persona = positional[0]
	if positional.size() > 1:
		out.seed = int(positional[1])
	if positional.size() > 2:
		out.mode = positional[2]
	if out.boss and out.planet == 0:
		out.planet = 1
	return out


func _initialize():
	var args = parse_args(OS.get_cmdline_user_args())
	persona = args.persona
	seed_value = args.seed
	mode = args.mode
	relaxed = mode == "relaxed"
	focus_planet = args.planet
	focus_boss = args.boss
	start_gun = args.gun
	start_charges = args.charges
	start_lives = args.lives
	start_assist = args.assist
	start_guardian = args.guardian
	bot_model = args.model
	zoomies = args.zoomies
	rush = args.rush
	daily = args.daily
	daily_world1 = args.world1
	cat = args.cat
	if not Cats.ALL.has(cat):
		printerr("no such cat: ", cat)
		quit(2)
		return
	seed(seed_value)
	_run.call_deferred()


func _new_level_stats(index: int) -> Dictionary:
	return {"level": index + 1, "deaths": 0, "causes": {}, "game_overs": 0, "seconds": 0.0,
		"perfect": 0, "good": 0, "miss": 0, "max_combo": 0, "boss_seconds": 0.0, "cleared": false,
		"gun_level_seconds": 0.0, "yarn": 0, "battery": 0, "fever_triggers": 0,
		"segments": {},   # "w1".."wN" / "boss" -> {"s": seconds, "d": deaths, "go": game overs}
		# backlog 0.D3: how boss cards and bosses end, to see whether beginners outlast bosses
		# (timeouts) instead of beating them (captures and kills). Planet boss only; mid-bosses apart.
		"cards": {"captured": 0, "broken": 0, "timed_out": 0}, "boss_kills": 0, "boss_timeouts": 0,
		"mid_kills": 0, "mid_timeouts": 0,
		# backlog 0.D4: for each timed-out boss card, the share of its bar the bot had emptied
		"timeout_progress": [],
		# backlog 0.D5: the same share for every card that ended (1.0 when the bar was emptied), and
		# per planet-boss card: "c1".."cN" (and "intro" before the first card) -> seconds, deaths, game overs
		"card_progress": [], "boss_cards": {},
		# backlog 0.D5: deaths by what dealt them, where and at which assist: "<source>|<w3 or c1>|a<n>" -> deaths
		"killers": {},
		# 0.D5c: volleys fired, keyed the same way (shots fired together count once; a beam is one volley)
		"volleys": {},
		# 0.D5c: the state at each planet-boss arrival (one per attempt that reached the boss)
		"arrivals": [],
		# 0.D5 step 3: seconds while a boss (mid-bosses too) plays notes, and the parts spent within
		# Boss.ROW_BAND px of its row and between the stave lines (Boss.track_row, the session stats)
		"boss_card_seconds": 0.0, "boss_row_seconds": 0.0, "boss_band_seconds": 0.0,
		# backlog 35: what the clear card said ("" = not cleared, or a run mode, which has no ranks) and
		# the two numbers it is made of: seconds fought (the last attempt) and the percentage of PERFECT taps
		"rank": "", "rank_seconds": 0.0, "rank_perfect": 0}


# Where in the level the bot is: "w<n>" while a wave (or the gap after it) runs, "boss" from the
# boss intro on, "" before wave 1 and between planets.
func _segment() -> String:
	var scene = current_scene
	if scene == null or scene.name != "Main":
		return ""
	var runner = scene.level_runner
	match runner.state:
		runner.State.WAVES:
			return "w%d" % (runner.wave_index + 1) if runner.wave_index >= 0 else ""
		runner.State.BOSS_INTRO, runner.State.BOSS:
			return "boss"
	return ""


# Which planet-boss card is running: "c1".."cN", "intro" before the first card starts.
func _card_key() -> String:
	if planet_boss == null or not is_instance_valid(planet_boss):
		return "intro"
	return "c%d" % (planet_boss.card + 1) if planet_boss.card >= 0 else "intro"


func _card_add(key: String, field: String, amount: Variant) -> void:
	var c = level_stats.boss_cards.get(key, {"s": 0.0, "d": 0, "go": 0})
	c[field] += amount
	level_stats.boss_cards[key] = c


func _segment_add(key: String, field: String, amount: Variant) -> void:
	if key == "":
		return
	var seg = level_stats.segments.get(key, {"s": 0.0, "d": 0, "go": 0})   # "d" and "go" stay ints
	seg[field] += amount
	level_stats.segments[key] = seg


func _run():
	game = root.get_node("Game")
	game.persist = false   # simulated testers must never touch the player's real save
	game.unlocked_level = 0
	game.story_complete = false
	game.best_scores = {}
	game.best_scores_help = {}
	conductor = root.get_node("Conductor")
	conductor.sim_clock = true
	conductor.time_override = 0.0
	game.tutorial_mode = false
	game.cat = cat
	# the bots don't read: a one-time tip would hold the next wave (LevelRunner.hold_break), and which
	# tips are left would depend on the settings file of the machine
	var hud_script = load("res://scenes/ui/hud.gd")
	for tip in hud_script.TIPS.keys() + hud_script.CARD_TIPS.keys():
		game.tips_seen[tip] = true
	var first = clampi(focus_planet - 1, 0, game.LEVEL_COUNT - 1) if focus_planet > 0 else 0
	game.start_level = first
	# a resume wave past the last wave starts at the boss (LevelRunner.start_level clamps it)
	game.start_wave = load("res://scenes/levels/levels.gd").LEVELS[first].waves.size() if focus_boss else 0
	game.hard_cleared = false
	game.set_difficulty(mode)
	game.skip_intro = true
	game.clear_assist()
	if game.challenge != game.Challenge.NORMAL:
		start_assist = -1   # HARD / TOUHOU: no assist and no guardian (Game.add_assist, Shmitten._process),
		start_guardian = false   # so the report doesn't claim help the game didn't give
	elif start_assist >= 0:
		game.assist = maxi(start_assist, game.assist)   # RELAXED keeps 1; before main.tscn: Game.reset() gives +1 life per assist level (max 2)
		start_assist = game.assist
	if zoomies:
		game.unlocked_level = game.LEVEL_COUNT - 1
		if rush > 0:
			game.begin_rush(rush)
		elif daily != "":
			game.daily_log = {daily: {"planets": 4 if daily_world1 else 8, "tries": 0, "home": false}}
			game.begin_daily(daily)
		else:
			game.begin_run(seed_value)
		first = game.run.planets[0]
	conductor.sim_msec = 100000.0   # as if the game had been running a while (throttles start open, like in play)
	node_added.connect(_on_node_added)
	game.judged.connect(_on_judged)
	game.player_hit.connect(_on_hit)
	game.combo_changed.connect(func(c, _m): level_stats.max_combo = max(level_stats.get("max_combo", 0), c))
	game.reward.connect(func(kind): level_stats[kind] = level_stats.get(kind, 0) + 1)   # combo / yarn-count rewards
	game.fever_changed.connect(func(on): level_stats.fever_triggers += int(on))   # starts and refreshes
	level_stats = _new_level_stats(first)
	change_scene_to_file("res://scenes/main.tscn")
	var finished = false
	while sim_seconds < MAX_GAME_SECONDS:
		await physics_frame
		sim_seconds += 1.0 / 60.0   # one fixed 60 fps frame
		var scene = current_scene
		if scene == null:
			continue
		if scene.name == "Ending":
			finished = true
			level_stats.cleared = true
			break
		if scene.name != "Main":
			continue
		if bot == null or not is_instance_valid(bot):
			bot = load("res://tests/persona_bot.gd").new()
			bot.setup(persona, seed_value * 1000 + levels.size() * 10 + level_stats.game_overs, stats)
			bot.model = bot_model
			scene.add_child(bot)
			if not scene.level_runner.boss_spawned.is_connected(_on_boss_spawned):
				scene.level_runner.boss_spawned.connect(_on_boss_spawned)
				scene.level_runner.level_cleared.connect(_on_level_cleared)
			if focus_planet > 0 and not scene.level_runner.level_cleared.is_connected(_on_focus_cleared):
				scene.level_runner.level_cleared.connect(_on_focus_cleared)
			if levels.is_empty() and level_stats.game_overs == 0:   # first attempt only: a retry resets these (the gun to its retry level), as in play
				if start_gun > 0:
					game.add_gun_level(start_gun - game.gun_level)
				if start_charges > 0:
					game.add_charge(start_charges)
				if start_lives > 0:
					game.lives = start_lives
					game.lives_changed.emit(game.lives)
				if start_guardian:
					game.level_deaths = maxi(game.level_deaths, 1)   # Shmitten.EARLY_GUARDIAN_DEATHS
		if zoomies and scene.run_summary != null:   # the trip is over, one way or the other
			finished = game.run.finished
			level_stats.cleared = finished
			level_stats.game_overs += int(not finished)
			break
		if zoomies and scene.treat_pick != null and is_instance_valid(scene.treat_pick):
			scene.treat_pick.take(hash([seed_value, game.run.stop]) % scene.treat_pick.offers.size())
		if focus_done:
			level_stats.cleared = true
			break
		level_stats.seconds += 1.0 / 60.0
		level_stats.gun_level_seconds += game.gun_level / 60.0
		var segment = _segment()
		if segment != "":
			last_segment = segment
		_segment_add(segment, "s", 1.0 / 60.0)
		if segment == "boss":   # from the boss intro on, like the death map
			level_stats.boss_seconds += 1.0 / 60.0
			last_card_key = _card_key()
			_card_add(last_card_key, "s", 1.0 / 60.0)
		# level finished -> start a new record
		if game.level + 1 > level_stats.level:
			level_stats.cleared = true
			_close_level()
			level_stats = _new_level_stats(game.level)
			last_segment = ""
			planet_boss = null
			last_card_key = ""
		if game.is_game_over:
			level_stats.game_overs += 1
			_segment_add(last_segment, "go", 1)
			if last_segment == "boss":
				_card_add(last_card_key, "go", 1)
			if level_stats.game_overs > MAX_RETRIES:
				break
			conductor.time_override = 0.0
			scene.retry()   # same retry path as a player pressing R
			bot = null
			for i in 3:
				await process_frame
	_close_level()
	var summary = {"persona": persona, "seed": seed_value, "finished": finished,
		"game_seconds": snappedf(sim_seconds, 0.1), "score": game.score, "levels": levels,
		"focus": {"planet": focus_planet, "boss": focus_boss, "gun": start_gun, "mode": mode,
			"charges": start_charges, "lives": start_lives, "assist": start_assist, "guardian": start_guardian, "model": bot_model}}
	if zoomies:
		summary["run"] = {"planets": game.run.planets, "treats": game.run.treats, "stop": game.run.stop, "lives": game.lives}
		if rush > 0:
			summary.run["splits"] = game.run.splits
	print("RESULT " + JSON.stringify(summary))
	quit()


func _close_level():
	level_stats["avg_gun_level"] = snappedf(level_stats.gun_level_seconds / maxf(level_stats.seconds, 0.1), 0.01)
	level_stats.seconds = snappedf(level_stats.seconds, 0.1)
	level_stats.boss_seconds = snappedf(level_stats.boss_seconds, 0.1)
	var totals = [game.session.get("seconds_boss_card", 0.0), game.session.get("seconds_boss_row", 0.0), game.session.get("seconds_boss_band", 0.0)]
	level_stats.boss_card_seconds = snappedf(totals[0] - row_mark[0], 0.1)
	level_stats.boss_row_seconds = snappedf(totals[1] - row_mark[1], 0.1)
	level_stats.boss_band_seconds = snappedf(totals[2] - row_mark[2], 0.1)
	row_mark = totals
	level_stats.erase("gun_level_seconds")
	for key in level_stats.segments:
		level_stats.segments[key].s = snappedf(level_stats.segments[key].s, 0.1)
	for key in level_stats.boss_cards:
		level_stats.boss_cards[key].s = snappedf(level_stats.boss_cards[key].s, 0.1)
	for key in ["clicks", "casts", "empowered", "fizzles", "fizzle_unrecognised", "fizzle_no_charge"]:
		level_stats[key] = stats.get(key, 0)
	stats.clear()
	level_stats["score_at_clear"] = game.score
	seen_volleys.clear()
	levels.append(level_stats.duplicate(true))


func _on_level_cleared(_index: int) -> void:
	if game.run != null:
		return
	var runner = current_scene.level_runner
	level_stats["rank"] = runner.last_rank
	level_stats["rank_seconds"] = snappedf(runner.level_seconds, 0.1)
	level_stats["rank_perfect"] = game.level_perfect_percent()


func _on_focus_cleared(_index: int) -> void:
	focus_done = true


func _on_boss_spawned(boss) -> void:   # untyped: naming Boss here fails to compile before autoloads
	if boss.is_midboss:
		boss.died.connect(func(_b): level_stats["mid_timeouts" if boss.card_timed_out else "mid_kills"] += 1)
		return
	planet_boss = boss
	level_stats.arrivals.append({"gun": game.gun_level, "charges": game.charges, "lives": game.lives,
		"assist": game.assist, "overdrive": game.overdrive, "attempt": level_stats.game_overs,
		"guardian": game.challenge == game.Challenge.NORMAL and (game.assist > 0 or game.level_deaths >= 1)})   # Shmitten._process
	boss.card_ended.connect(func(_i, captured): _count_card(boss.card_timed_out, captured, boss.card_progress))
	boss.died.connect(func(_b): _on_boss_died(boss))


func _count_card(timed_out: bool, captured: bool, progress: float) -> void:
	var key = "timed_out" if timed_out else ("captured" if captured else "broken")
	level_stats.cards[key] += 1
	if timed_out:
		level_stats.timeout_progress.append(snappedf(progress, 0.01))
	level_stats.card_progress.append(snappedf(progress, 0.01) if timed_out else 1.0)


# Every card, the last one included, emits card_ended once (a beaten boss emits it right after
# died), so this only counts how the boss went down.
func _on_boss_died(boss) -> void:
	level_stats["boss_timeouts" if boss.card_timed_out else "boss_kills"] += 1


func _on_judged(judgement: int):
	match judgement:
		2: level_stats.perfect += 1
		1: level_stats.good += 1
		_: level_stats.miss += 1


func _on_hit(cause: String, source: String):
	level_stats.deaths += 1
	var segment = _segment()
	var phase = "boss" if segment == "boss" else "waves"   # the boss intro counts as the boss (death map)
	var key = "%s@%s" % [cause, phase]
	level_stats.causes[key] = level_stats.causes.get(key, 0) + 1
	_segment_add(segment, "d", 1)
	if segment == "boss":
		_card_add(_card_key(), "d", 1)
	var killer = "%s|%s" % [source if source != "" else cause, _where()]
	level_stats.killers[killer] = level_stats.killers.get(killer, 0) + 1


# "<w3 or c1>|a<assist>": the second half of a killers / volleys key
func _where() -> String:
	var segment = _segment()
	return "%s|a%d" % [_card_key() if segment == "boss" else (segment if segment != "" else "-"), game.assist]


const SHOT_SCRIPT = "res://scenes/enemies/enemy_shot.gd"
const BEAM_SCRIPT = "res://scenes/enemies/enemy_beam.gd"

# 0.D5c exposure: count each volley once, by what fired it (deaths per 100 volleys in the report).
# A volley is the shots one source fires in one physics frame: the shot's volley id ("<shooter>:<frame>")
# plus its source, since a boss can fire two patterns on the same frame. Split pieces carry their orbs'
# volley id + ":split" (item 23); burst and elite pieces have no volley id, so their pieces fired in
# one frame are grouped by source and frame. Either way one burst counts once.
func _on_node_added(node: Node) -> void:
	var script = node.get_script()
	if script == null or (script.resource_path != SHOT_SCRIPT and script.resource_path != BEAM_SCRIPT):
		return
	if script.resource_path == SHOT_SCRIPT and node.source.ends_with(".staff_note"):
		node.set_meta("fired_bar", int(floor(conductor.beat_position() / 4.0)))   # bot model "notebar"
	var id = node.get("volley") if script.resource_path == SHOT_SCRIPT else ""
	if id == null:
		id = ""
	if script.resource_path == BEAM_SCRIPT:
		id = "beam:%d" % node.get_instance_id()   # a beam is one volley
	elif id == "":
		id = "%d" % Engine.get_physics_frames()
	id = "%s|%s" % [id, node.source]
	if seen_volleys.has(id):
		return
	seen_volleys[id] = true
	var key = "%s|%s" % [node.source if node.source != "" else "other", _where()]
	level_stats.volleys[key] = level_stats.volleys.get(key, 0) + 1
