extends SceneTree

# Sped-up complete playthroughs with an automated player persona.
#   Godot --headless --fixed-fps 60 --path . -s tests/playthrough.gd -- <persona> <seed>
# personas: noob, average, speedrunner. Runs as fast as the CPU allows (game time is simulated).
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


func _initialize():
	var args = OS.get_cmdline_user_args()
	if args.size() > 0:
		persona = args[0]
	if args.size() > 1:
		seed_value = int(args[1])
	relaxed = args.size() > 2 and args[2] == "relaxed"
	mode = args[2] if args.size() > 2 else "normal"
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
		"card_progress": [], "boss_cards": {}}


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
	conductor = root.get_node("Conductor")
	conductor.sim_clock = true
	conductor.time_override = 0.0
	game.tutorial_mode = false
	game.start_level = 0
	game.hard_cleared = false
	game.set_difficulty(mode)
	game.skip_intro = true
	game.clear_assist()
	game.judged.connect(_on_judged)
	game.player_hit.connect(_on_hit)
	game.combo_changed.connect(func(c, _m): level_stats.max_combo = max(level_stats.get("max_combo", 0), c))
	game.reward.connect(func(kind): level_stats[kind] = level_stats.get(kind, 0) + 1)   # combo / yarn-count rewards
	game.fever_changed.connect(func(on): level_stats.fever_triggers += int(on))   # starts and refreshes
	level_stats = _new_level_stats(0)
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
			scene.add_child(bot)
			if not scene.level_runner.boss_spawned.is_connected(_on_boss_spawned):
				scene.level_runner.boss_spawned.connect(_on_boss_spawned)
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
		"game_seconds": snappedf(sim_seconds, 0.1), "score": game.score, "levels": levels}
	print("RESULT " + JSON.stringify(summary))
	quit()


func _close_level():
	level_stats["avg_gun_level"] = snappedf(level_stats.gun_level_seconds / maxf(level_stats.seconds, 0.1), 0.01)
	level_stats.seconds = snappedf(level_stats.seconds, 0.1)
	level_stats.boss_seconds = snappedf(level_stats.boss_seconds, 0.1)
	level_stats.erase("gun_level_seconds")
	for key in level_stats.segments:
		level_stats.segments[key].s = snappedf(level_stats.segments[key].s, 0.1)
	for key in level_stats.boss_cards:
		level_stats.boss_cards[key].s = snappedf(level_stats.boss_cards[key].s, 0.1)
	for key in ["clicks", "casts", "empowered", "fizzles", "fizzle_unrecognised", "fizzle_no_charge"]:
		level_stats[key] = stats.get(key, 0)
	stats.clear()
	level_stats["score_at_clear"] = game.score
	levels.append(level_stats.duplicate(true))


func _on_boss_spawned(boss) -> void:   # untyped: naming Boss here fails to compile before autoloads
	if boss.is_midboss:
		boss.died.connect(func(_b): level_stats["mid_timeouts" if boss.card_timed_out else "mid_kills"] += 1)
		return
	planet_boss = boss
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


func _on_hit(cause: String):
	level_stats.deaths += 1
	var segment = _segment()
	var phase = "boss" if segment == "boss" else "waves"   # the boss intro counts as the boss (death map)
	var key = "%s@%s" % [cause, phase]
	level_stats.causes[key] = level_stats.causes.get(key, 0) + 1
	_segment_add(segment, "d", 1)
	if segment == "boss":
		_card_add(_card_key(), "d", 1)
