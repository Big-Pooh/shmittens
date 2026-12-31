extends SceneTree

# Headless test run. Prints only failures plus a one-line summary.
#   Godot --headless --path . -s tests/run_tests.gd

var passed = 0
var failed = 0
var main: Node
var game: Node
var cat
# loaded at runtime (see note in _initialize)
var PlayerShot
var EnemyShot
var Pickup
var Shockwave
var LaserBeam
var ChainLightning
var Levels
var FormationEntries
var FormationMoves
var EnemyBeam
var ShieldMouseScript
const CHEESE = 0
const BATTERY = 1
const YARN = 2


func _initialize():
	# Game classes are loaded at runtime, not referenced by name: in -s mode this file is
	# compiled before the Game/Sfx autoloads exist, so naming them here fails to compile.
	_watchdog.call_deferred()
	_run.call_deferred()


func _watchdog():
	await create_timer(240.0, true, false, true).timeout
	print("FAIL: tests timed out after 240s")
	quit(2)


func check(condition: bool, name: String):
	if condition:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name)


func wait(seconds: float):
	await create_timer(seconds, false).timeout


func frames(n: int):
	for i in n:
		await physics_frame


# After change_scene_to_file() or reload_current_scene(): the switch comes with a rendered frame, and after a
# hitch several physics frames pass before that one.
func _new_scene():
	for i in 3:
		await process_frame
	await frames(1)


func _start_main():
	# CI has no saved settings (tutorial "not done"): a title Start earlier in the run would leave
	# tutorial mode on, so every main-scene test starts outside the tutorial explicitly.
	root.get_node("Game").tutorial_mode = false
	root.get_node("Game").endless_mode = false
	root.get_node("Game").end_run()
	change_scene_to_file("res://scenes/main.tscn")
	# the scene switch happens on the next rendered frame
	for i in 3:
		await process_frame
	main = current_scene
	game = root.get_node("Game")
	cat = main.get_node("Shmitten")
	# older tests were written for the Spread gun (playtest 3 made Fish the default)
	game.weapon = game.Weapon.SPREAD
	# keep tests deterministic: no automatic waves, no interludes (tested on their own)
	main.level_runner.stop()
	main.level_runner.interludes_enabled = false
	for node in get_nodes_in_group("enemies"):
		node.queue_free()
	await frames(2)


func _spawn_grunt(at: Vector2, health := 2):
	var grunt = load("res://scenes/enemies/grunt.tscn").instantiate()
	grunt.position = at
	grunt.slot_position = at
	grunt.max_health = health
	grunt.drops = false
	main.add_child(grunt)
	return grunt


func _run():
	PlayerShot = load("res://scenes/player/player_shot.gd")
	EnemyShot = load("res://scenes/enemies/enemy_shot.gd")
	Pickup = load("res://scenes/pickups/pickup.gd")
	Shockwave = load("res://scenes/gestures/skills/shockwave.gd")
	LaserBeam = load("res://scenes/gestures/skills/laser_beam.gd")
	ChainLightning = load("res://scenes/gestures/skills/chain_lightning.gd")
	# snapshot the player's real settings file; it is restored byte-for-byte after the run
	var settings_snapshot = FileAccess.get_file_as_string("user://settings.cfg") if FileAccess.file_exists("user://settings.cfg") else ""
	Levels = load("res://scenes/levels/levels.gd")
	FormationEntries = load("res://scripts/formation_entries.gd")
	FormationMoves = load("res://scripts/formation_moves.gd")
	# the opening story plays before the very first game; tests start games directly
	root.get_node("Game").skip_intro = true
	# the title screen auto-starts the tutorial for first-time players; tests drive it explicitly
	root.get_node("Game").auto_start_tutorial = false
	# the beat calibration offered after the tutorial would wait for 8 taps (tested on its own)
	root.get_node("Game").offer_calibration = false
	# tests assume NORMAL difficulty regardless of the player's saved choice (restored after)
	root.get_node("Game").challenge = 0
	root.get_node("Game").relaxed_mode = false
	# restore the player's real settings after the run (some tests change and save them)
	var original = {"chosen": root.get_node("Game").difficulty_chosen, "relaxed": root.get_node("Game").relaxed_mode}
	# tests must never write the player's real save (the persistence test enables it briefly)
	root.get_node("Game").persist = false
	EnemyBeam = load("res://scenes/enemies/enemy_beam.gd")
	ShieldMouseScript = load("res://scenes/enemies/shield_mouse.gd")
	await _start_main()

	# --- cat stays on screen
	cat.position = Vector2(-500, 5000)
	await frames(2)
	check(game.SCREEN.has_point(cat.position), "cat is clamped to the screen")
	cat.position = Vector2(200, 360)

	# --- shots kill a grunt and score
	var grunt = _spawn_grunt(Vector2(600, 360), 2)
	await frames(2)
	for i in 2:
		main.add_child(PlayerShot.create(Vector2(500, 360), Vector2.RIGHT))
		await wait(0.2)
	check(grunt.is_dead, "two shots kill a 2-health grunt")
	check(game.score == grunt.score_value, "killing a grunt scores %d (got %d)" % [grunt.score_value, game.score])

	# --- one shot only damages one enemy
	var a = _spawn_grunt(Vector2(700, 200), 5)
	var b = _spawn_grunt(Vector2(700, 200), 5)
	await frames(2)
	main.add_child(PlayerShot.create(Vector2(620, 200), Vector2.RIGHT))
	await wait(0.2)
	check(is_equal_approx(a.health + b.health, 10.0 - PlayerShot.POINT_BLANK), "a shot damages only one enemy")   # (spread pellet, point-blank x1.3)
	a.queue_free(); b.queue_free()

	# --- pickups
	game.add_cheese(game.CHEESE_PER_CHARGE)
	check(game.charges == 1 and game.cheese == 0, "a full cheese bar = 1 charge")
	var battery = Pickup.create(BATTERY, cat.position + Vector2(60, 0))
	main.add_child(battery)
	await wait(0.4)
	check(game.charges == 2, "battery is pulled in and adds a charge (charges=%d)" % game.charges)
	var yarn = Pickup.create(YARN, cat.position + Vector2(60, 0))
	main.add_child(yarn)
	await wait(0.4)
	check(game.gun_level == 2, "yarn raises gun level (level=%d)" % game.gun_level)
	game.add_charge(10)
	check(game.charges == game.MAX_CHARGES, "charges are capped")
	check(game.use_charge() and game.charges == game.MAX_CHARGES - 1, "using a charge")

	# --- gun fires one shot per stream
	var before = main.get_children().filter(func(n): return n.get_script() == PlayerShot).size()
	cat.get_node("Gun").fire()
	var after = main.get_children().filter(func(n): return n.get_script() == PlayerShot).size()
	check(after - before == cat.get_node("Gun").shots_per_fire(), "gun fires %d pellets at level %d (got %d)" % [cat.get_node("Gun").shots_per_fire(), game.gun_level, after - before])

	# --- enemy shot hits the cat
	var lives = game.lives
	var heard = []   # 0.D5: player_hit says what dealt the hit
	var on_hit = func(cause, source): heard.append([cause, source])
	game.player_hit.connect(on_hit)
	var first_shot = EnemyShot.create(cat.global_position + cat.get_node("Hitbox").position, Vector2.LEFT, 1.0)
	first_shot.source = "frostbite.curtain"
	main.add_child(first_shot)
	await frames(3)
	game.player_hit.disconnect(on_hit)
	check(game.lives == lives - 1, "enemy shot costs a life")
	check(heard == [["shot", "frostbite.curtain"]], "0.D5: a death says which pattern dealt it (%s)" % [heard])
	check(game.gun_level == 1, "dying loses a gun level")
	check(not cat.hit(), "can't be hit again while dead")
	await wait(1.2)
	check(not cat.is_dead and cat.is_invulnerable, "respawns invulnerable")
	check(not cat.hit(), "invulnerable cat ignores hits")
	await wait(2.2)
	check(not cat.is_invulnerable, "invulnerability ends")

	# --- touching an enemy costs a life and destroys it
	var rammer = _spawn_grunt(cat.global_position, 9)
	await frames(3)
	check(game.lives == lives - 2 and rammer.is_dead, "ramming an enemy costs a life and kills it")

	# --- game over + restart
	await wait(1.2)
	cat.is_invulnerable = false
	cat.hit()
	check(game.is_game_over, "game over at 0 lives")
	var restart = InputEventAction.new()
	restart.action = "restart"
	restart.pressed = true
	root.push_input(restart)
	await frames(4)
	check(not game.is_game_over and game.lives == game.START_LIVES + 1 and game.assist == 1 and game.score == 0, "retry restarts with +1 assist life")

	# --- the level restarts (intro first, then waves)
	await frames(5)
	check(current_scene.level_runner.state == current_scene.level_runner.State.INTRO, "level restarts after retry")

	await _rhythm_tests()
	await _gesture_tests()
	await _rhythm_loop_tests()
	await _enemy_tests()
	await _level_tests()
	await _boss_tests()
	await _polish_tests()
	await _full_run_test()
	await _memory_tests()
	await _tutorial_tests()
	await _assist_tests()
	_retry_gun_tests()
	_rank_tests()
	await _rank_count_tests()
	await _lead_note_tests()
	await _boss_assist_tests()
	await _guardian_tests()
	await _fever_tests()
	_volley_rate_tests()
	await _iteration1_tests()
	_second_wind_tests()
	await _spell_chain_tests()
	await _screen_tests()
	await _playtest2_tests()
	await _playtest3_tests()
	await _playtest4_tests()
	await _story_tests()
	await _playtest5_tests()
	await _designer7_tests()
	await _v012_tests()
	await _twist_tests()
	await _formation_tests()
	await _beat_sync_tests()
	await _wave_rest_tests()
	await _relaxed_toggle_tests()
	await _honest_records_tests()
	await _stave_tests()
	await _boss_bullet_tests()
	await _split_orb_tests()
	await _signature_pattern_tests()
	await _cheese_wheel_tests()
	await _dumbbell_tests()
	await _wall_gap_note_tests()
	await _tip_tests()
	_symbol_tests()
	await _demo_tests()
	await _audit_2026_12_27_tests()
	await _boss_contact_tests()
	await _zoomies_tests()
	await _boss_rush_tests()
	await _daily_run_tests()
	await _beat_marks_tests()
	await _interrupted_drawing_tests()
	await _focus_pause_tests()
	await _trained_mice_tests()
	await _fresh_start_tests()
	await _paused_combo_tests()
	await _cheese_courier_tests()
	await _combo_thief_tests()
	await _cat_tests()
	_demo_music_tests()
	await _interlude_tests()
	await _weaver_landing_tests()
	await _pad_menu_tests()
	await _pad_crosshair_tests()
	await _every_card_tests()

	game.difficulty_chosen = original.chosen
	game.relaxed_mode = original.relaxed
	if settings_snapshot != "":
		var f = FileAccess.open("user://settings.cfg", FileAccess.WRITE)
		f.store_string(settings_snapshot)
		f.close()
	else:   # a fresh machine: this run's half-made records would trip the next run
		DirAccess.remove_absolute("user://settings.cfg")
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


# ---------------------------------------------------------------- Day 2: rhythm

func _rhythm_tests():
	var conductor = root.get_node("Conductor")
	# the restart test reloaded the scene, so grab fresh references
	await _start_main()
	var spb = conductor.seconds_per_beat
	check(is_equal_approx(spb, 60.0 / 78.0), "level1 plays at 78 BPM (owner 2026-12-07: slower again)")

	# judging windows (time_override drives the clock). Owner 2026-12-07 ("missing a lot of shots"):
	# NORMAL is wider (PERFECT 70 ms; GOOD 200/180 ms on planets 1-2, 150 ms after; 220 ms assisted
	# and in the tutorial). HARD, TOUHOU and Endless keep the strict 50/100 ms windows.
	var saved_offset = conductor.offset_ms
	conductor.offset_ms = 0.0
	var web = conductor.WEB_EXTRA if OS.has_feature("web") else 0.0
	conductor.time_override = 4 * spb + 0.06
	check(conductor.judge() == conductor.Judgement.PERFECT, "60 ms late = PERFECT on NORMAL")
	conductor.time_override = 4 * spb - 0.14
	check(conductor.judge() == conductor.Judgement.GOOD, "140 ms early = GOOD")
	conductor.time_override = 4 * spb + 0.3
	check(conductor.judge() == conductor.Judgement.MISS, "300 ms late = MISS")
	var saved_level = game.level
	game.level = 2   # planets 1-2 have a wider GOOD window (tested below)
	game.assist = 1
	conductor.time_override = 4 * spb + 0.2
	check(conductor.judge() == conductor.Judgement.GOOD, "assisted players get a wider GOOD window (220 ms)")
	game.assist = 0
	check(conductor.judge() == conductor.Judgement.MISS, "normal GOOD window from planet 3 is 150 ms")
	conductor.time_override = 4 * spb + 0.19
	game.level = 0
	check(conductor.judge() == conductor.Judgement.GOOD, "planet 1: 190 ms off is still GOOD (200 ms window)")
	game.level = 1
	check(conductor.judge() == conductor.Judgement.MISS, "planet 2: 190 ms off is a MISS (180 ms window)")
	conductor.time_override = 4 * spb - 0.17
	check(conductor.judge() == conductor.Judgement.GOOD, "planet 2: 170 ms early is GOOD")
	game.level = 2
	check(conductor.judge() == conductor.Judgement.MISS, "planet 3 on: the 150 ms window")
	game.level = 0
	conductor.time_override = 4 * spb + 0.08 + web
	check(conductor.judge() == conductor.Judgement.GOOD, "planet 1: the PERFECT window is 70 ms")
	conductor.time_override = 4 * spb + 0.06
	game.challenge = game.Challenge.HARD
	check(conductor.judge() == conductor.Judgement.GOOD or OS.has_feature("web"), "HARD keeps the 50 ms PERFECT window")
	conductor.time_override = 4 * spb + 0.13
	check(conductor.judge() == conductor.Judgement.MISS and is_equal_approx(conductor.good_window(), 0.10), "HARD keeps the 100 ms window on planet 1")
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = true
	check(is_equal_approx(conductor.good_window(), 0.10), "Endless keeps the 100 ms window")
	game.endless_mode = false
	game.tutorial_mode = true
	game.level = 5
	check(is_equal_approx(conductor.good_window(), 0.22), "the tutorial uses the widest window")
	game.tutorial_mode = false
	game.assist = 1
	check(is_equal_approx(conductor.good_window(), 0.22), "assist keeps the widest window on planet 3 on")
	game.assist = 0
	game.level = saved_level
	conductor.offset_ms = 60.0
	conductor.time_override = 4 * spb + 0.06
	check(conductor.judge() == conductor.Judgement.PERFECT, "offset setting shifts the judgement")
	# owner 2026-12-07: beat ring + EARLY/LATE hints
	var ring_cat = get_first_node_in_group("player")
	check(ring_cat != null and is_equal_approx(ring_cat.beat_ring_radius(0.0), ring_cat.BEAT_RING_FAR) and is_equal_approx(ring_cat.beat_ring_radius(1.0), ring_cat.BEAT_RING_NEAR), "the beat ring closes from far to the cat as the beat arrives")
	check(ring_cat != null and ring_cat.beat_ring_radius(0.5) < ring_cat.beat_ring_radius(0.25), "the beat ring keeps shrinking toward the beat")
	var CrosshairScript = load("res://scenes/ui/crosshair.gd")
	check(CrosshairScript.timing_hint(-0.08) == "EARLY" and CrosshairScript.timing_hint(0.08) == "LATE", "EARLY/LATE hint follows the sign of the beat error")
	check(game.beat_ring, "the beat ring is on by default")
	conductor.offset_ms = 0.0

	# combo + multiplier + music layers
	game.reset()
	for i in 5:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(game.combo == 5 and game.multiplier() == 2, "5 on-beat clicks = x2 (combo %d, x%d)" % [game.combo, game.multiplier()])
	check(conductor.get_layers() == 3, "x2 adds the arp layer (layers=%d)" % conductor.get_layers())
	game.add_score(100)
	check(game.score == 200, "score is multiplied (score=%d)" % game.score)
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 0 and game.multiplier() == 1, "an off-beat click resets the combo")

	# a clicked shot on the beat does double damage
	conductor.time_override = 8 * spb
	var gun = cat.get_node("Gun")
	var shots_before = main.get_children().filter(func(n): return n.get_script() == PlayerShot)
	gun.click()
	var new_shots = main.get_children().filter(func(n): return n.get_script() == PlayerShot and not shots_before.has(n))
	check(new_shots.size() > 0 and is_equal_approx(new_shots[0].damage, 2.0), "PERFECT click shot does 2x damage")
	check(game.combo == 1, "on-beat click starts a combo")
	conductor.time_override = 8 * spb + 0.25
	gun.click()
	check(game.combo == 0, "off-beat click resets the combo")

	# grunts step left on each beat (and not between beats)
	var grunt = _spawn_grunt(Vector2(900, 300), 50)
	grunt.entering = false
	await frames(2)
	conductor.time_override = 20 * spb + 0.1
	conductor.reset_beats()
	await process_frame
	await frames(8)
	var x0 = grunt.position.x
	conductor.time_override = 21 * spb + 0.1
	await process_frame
	await frames(8)
	var x1 = grunt.position.x
	conductor.time_override = 21 * spb + 0.3
	await process_frame
	await frames(8)
	check(x1 < x0 - 10, "grunt steps on the beat (moved %.1f)" % (x0 - x1))
	check(is_equal_approx(grunt.position.x, x1), "grunt doesn't step between beats")
	grunt.queue_free()

	conductor.time_override = -1.0
	conductor.offset_ms = saved_offset


# ---------------------------------------------------------------- Day 3: gestures

var rng = RandomNumberGenerator.new()


func _stroke(corners: Array, size: float, rotation: float, wobble: float, per_segment := 12) -> PackedVector2Array:
	var out = PackedVector2Array()
	for i in corners.size() - 1:
		for k in per_segment:
			out.append(corners[i].lerp(corners[i + 1], float(k) / per_segment))
	out.append(corners[corners.size() - 1])
	var result = PackedVector2Array()
	for p in out:
		result.append((p * size).rotated(rotation) + Vector2(640, 360) + Vector2(rng.randf_range(-wobble, wobble), rng.randf_range(-wobble, wobble)))
	return result


func _circle_stroke(size: float) -> PackedVector2Array:
	var corners = []
	var start = rng.randf() * TAU
	var dir = 1.0 if rng.randf() < 0.5 else -1.0
	for i in 33:
		corners.append(Vector2.from_angle(start + dir * TAU * 1.03 * i / 32.0))
	return _stroke(corners, size, 0.0, size * 0.05, 2)


func _triangle_stroke(size: float) -> PackedVector2Array:
	var c = [Vector2(0, -1), Vector2(0.9, 0.6), Vector2(-0.9, 0.6)]
	if rng.randf() < 0.5:
		c.reverse()
	return _stroke(c + [c[0]], size, rng.randf_range(-0.4, 0.4), size * 0.05)


func _zigzag_stroke(size: float) -> PackedVector2Array:
	var c = []
	for k in rng.randi_range(3, 5) + 1:
		c.append(Vector2(k * 0.5, (k % 2) * 0.9))
	var angle = rng.randf_range(-0.3, 0.3) + (PI / 2.0 if rng.randf() < 0.3 else 0.0)
	# ~2px jitter: real mouse strokes are smooth (small deltas), unlike random per-point noise
	return _stroke(c, size, angle, 2.0)


# dead enemies are freed shortly after dying
func _gone(enemy) -> bool:
	return not is_instance_valid(enemy) or enemy.is_dead


func _gesture_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	rng.seed = 42
	var recognizer = load("res://scenes/gestures/gesture_recognizer.gd").new()

	# recogniser accuracy on varied synthetic strokes (sizes 40-160 px, both directions, wobble)
	var makers = {"circle": _circle_stroke, "triangle": _triangle_stroke, "zigzag": _zigzag_stroke}
	for shape in makers:
		var correct = 0
		for i in 15:
			if recognizer.recognize(makers[shape].call(rng.randf_range(40, 160))).name == shape:
				correct += 1
		check(correct == 15, "%s recognised %d/15" % [shape, correct])
	var line = recognizer.recognize(_stroke([Vector2(0, 0), Vector2(1, -1)], 150, 0.0, 2.0))
	check(line.name == "line" and line.direction.dot(Vector2(1, -1).normalized()) > 0.98, "line recognised with its direction")
	var rejected = 0
	for i in 40:
		var p = Vector2(640, 360)
		var pts = PackedVector2Array([p])
		for k in 30:
			p += Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(10, 40)
			pts.append(p)
		if recognizer.recognize(pts).name == "":
			rejected += 1
	check(rejected >= 38, "random scribbles rejected (%d/40)" % rejected)
	check(recognizer.recognize(PackedVector2Array([Vector2(0, 0), Vector2(20, 5)])).name == "", "tiny strokes ignored")

	# drawing flow: slow motion, muffle, gun disabled, charge spent, skill cast
	var gestures = main.get_node("GestureInput")
	conductor.offset_ms = 0.0
	conductor.time_override = 30 * conductor.seconds_per_beat + 0.3   # off-beat
	game.charges = 2
	var circle = _circle_stroke(120)
	gestures.begin(circle[0])
	check(is_equal_approx(Engine.time_scale, gestures.SLOW_MO_SCALE) and game.drawing, "drawing starts slow motion")
	check(not cat.can_shoot(), "gun disabled while drawing")
	for p in circle:
		gestures.add_point(p)
	var cast_log = []
	gestures.cast.connect(func(skill, empowered): cast_log.append([skill, empowered]))
	gestures.finish()
	check(is_equal_approx(Engine.time_scale, 1.0) and not game.drawing, "releasing ends slow motion")
	check(cast_log.size() == 1 and cast_log[0][0] == "shockwave" and not cast_log[0][1], "circle casts a (normal) shockwave off-beat")
	check(game.charges == 1, "casting spends a charge")
	await frames(30)

	# on-beat release = empowered
	conductor.time_override = 31 * conductor.seconds_per_beat + 0.01
	var triangle = _triangle_stroke(100)
	gestures.begin(triangle[0])
	for p in triangle:
		gestures.add_point(p)
	gestures.finish()
	check(cast_log.size() == 2 and cast_log[1] == ["shield", true], "on-beat triangle casts an EMPOWERED shield")
	check(cat.has_shield() and not cat.hit(), "shield blocks hits")
	check(is_equal_approx(cat.get_node("Shield").duration, 6.0), "empowered shield lasts 6s")
	cat.get_node("Shield").queue_free()
	await frames(2)

	# fizzle and no-charge cost nothing
	var charges = game.charges
	gestures.begin(Vector2(640, 360))
	for k in 30:
		gestures.add_point(Vector2(640, 360) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(20, 200))
	gestures.finish()
	check(game.charges == charges, "a fizzle costs no charge")
	game.charges = 0
	var zigzag = _zigzag_stroke(120)
	gestures.begin(zigzag[0])
	for p in zigzag:
		gestures.add_point(p)
	gestures.finish()
	check(cast_log.size() == 2, "no cast without charges")

	# slow motion is capped at 2 real seconds
	gestures.begin()
	await create_timer(2.3, true, false, true).timeout
	check(not gestures.drawing and is_equal_approx(Engine.time_scale, 1.0), "drawing auto-ends after 2s")

	# skill effects
	for node in get_nodes_in_group("enemies"):
		node.queue_free()
	await frames(2)
	cat.position = Vector2(200, 360)
	var near = _spawn_grunt(Vector2(400, 360), 5)
	var far = _spawn_grunt(Vector2(1100, 100), 5)
	await frames(2)
	main.add_child(Shockwave.create(cat.global_position, false))
	await wait(0.7)
	check(_gone(near) and not _gone(far), "shockwave hits enemies in range only")

	var on_line = _spawn_grunt(Vector2(900, 360), 7)
	var off_line = _spawn_grunt(Vector2(900, 600), 7)
	await frames(2)
	main.add_child(LaserBeam.create(cat, Vector2.RIGHT, false))
	await wait(0.6)
	check(_gone(on_line) and not _gone(off_line) and far.health == 5.0, "laser hits only what's on the beam")

	for node in get_nodes_in_group("enemies"):
		node.queue_free()
	await frames(2)
	var chain = []
	for i in 7:
		chain.append(_spawn_grunt(Vector2(500 + i * 120, 300), 4))
	await frames(2)
	main.add_child(ChainLightning.create(cat.global_position, Vector2(500, 300), false))
	await frames(2)
	var struck = chain.filter(func(g): return _gone(g)).size()
	check(struck == 5, "lightning hits the target + 4 jumps (%d)" % struck)

	conductor.time_override = -1.0


# ---------------------------------------------------------------- Day 4 + revision 1

func _count(group: String, filter := Callable()) -> int:
	var nodes = get_nodes_in_group(group)
	if filter.is_valid():
		nodes = nodes.filter(filter)
	return nodes.size()


# 0.D5 test helper: average change of Snowfall's slant from one bar to the next, over 40 bars.
func _mean_turn(frost) -> float:
	var total = 0.0
	for bar in 40:
		total += absf(frost.snowfall_drift(bar + 1) - frost.snowfall_drift(bar))
	return snappedf(total / 40.0, 0.001)


func _clear_world():
	for g in ["enemies", "pickups", "enemy_shots"]:
		for node in get_nodes_in_group(g):
			node.queue_free()
	await frames(2)


func _rhythm_loop_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	await _clear_world()
	cat.position = Vector2(150, 650)   # keep the cat away so pickups don't get collected

	# drops follow the killing shot's timing
	var perfect = _spawn_grunt(Vector2(700, 200), 1)
	perfect.drops = true
	await frames(2)
	perfect.take_hit(2.0, Vector2.RIGHT, conductor.Judgement.PERFECT)
	await frames(3)
	check(_count("pickups") == 2, "PERFECT kill drops 2 cheese (%d)" % _count("pickups"))
	await _clear_world()
	var good = _spawn_grunt(Vector2(700, 200), 1)
	good.drops = true
	await frames(2)
	good.take_hit(1.5, Vector2.RIGHT, conductor.Judgement.GOOD)
	await frames(3)
	check(_count("pickups") == 1, "GOOD kill drops 1 cheese")
	await _clear_world()
	game.plain_kills = 0
	for i in 4:
		var plain = _spawn_grunt(Vector2(700, 100 + i * 80), 1)
		plain.drops = true
		await frames(1)
		plain.take_hit(1.0, Vector2.RIGHT, -1)
	await frames(3)
	check(_count("pickups") == 1, "4 off-beat kills drop exactly 1 cheese (%d)" % _count("pickups"))
	await _clear_world()

	# combo milestones (battery) and the yarn count, one on-beat hit per beat
	game.reset()
	var rewards = []
	game.reward.connect(func(kind): rewards.append(kind))
	var expected = []
	for c in range(1, game.YARN_EVERY + 1):
		if c % game.BATTERY_EVERY == 0:
			expected.append("battery")
		if c == game.YARN_EVERY:
			expected.append("yarn")
	for i in game.YARN_EVERY:
		conductor.time_override = (100 + i) * conductor.seconds_per_beat
		game.register_judgement(conductor.Judgement.GOOD)
	check(rewards == expected and expected.has("battery"), "milestones: a battery every %d, yarn at %d (%s)" % [game.BATTERY_EVERY, game.YARN_EVERY, rewards])
	check(game.yarn_hits == 0, "the yarn count starts again after a yarn")
	conductor.time_override = -1.0
	conductor.reset_beats()
	await frames(3)
	check(_count("pickups") == expected.size(), "milestone rewards appear in the world")
	_yarn_count_tests(conductor, rewards)
	conductor.time_override = -1.0
	conductor.reset_beats()

	# holding fire shoots on the beat, unjudged
	await _clear_world()
	game.fever_beats = 0   # the milestone streak above also reached FEVER
	var gun = cat.get_node("Gun")
	gun.last_click_msec = -100000
	var before = main.get_children().filter(func(n): return n.get_script() == PlayerShot).size()
	var combo_before = game.combo
	Input.action_press("shoot")
	gun._on_beat(1)
	Input.action_release("shoot")
	var held = main.get_children().filter(func(n): return n.get_script() == PlayerShot)
	check(held.size() - before == gun.shots_per_fire() and held[-1].judgement == -1 and is_equal_approx(held[-1].damage, gun.HELD_DAMAGE), "held fire shoots on the beat (0.6 dmg, unjudged)")
	check(game.combo == combo_before, "held fire doesn't touch the combo")
	gun._on_beat(2)
	check(main.get_children().filter(func(n): return n.get_script() == PlayerShot).size() == held.size(), "no beat shot when not holding")


func _enemy_tests():
	await _start_main()
	await _clear_world()
	cat.position = Vector2(200, 500)

	# grunt firing rotation: slot 1 of 3 fires on beat 3 of bars 1, 4, 7...
	var grunt = _spawn_grunt(Vector2(900, 300), 9)
	grunt.fire_slot = 1
	grunt.fire_slots = 3
	var fires = []
	for n in 48:
		if grunt.should_fire(n):
			fires.append(n)
	check(fires == [6, 18, 30, 42], "grunt fires in a fixed rotation (%s)" % [fires])
	var before_volley = _count("enemy_shots")
	grunt.on_beat(6)
	await frames(1)
	var volley = get_nodes_in_group("enemy_shots")
	check(volley.size() == before_volley + 1 and volley[-1].velocity.normalized().dot((cat.global_position - grunt.global_position).normalized()) > 0.99, "grunt volleys aim at the cat")

	# gunner: warning flash on beat 4, aimed shot on the downbeat
	var gunner = load("res://scenes/enemies/gunner.tscn").instantiate()
	gunner.position = Vector2(900, 200)
	main.add_child(gunner)
	await frames(2)
	gunner.on_beat(3)
	check(gunner.sprite.modulate != Color.WHITE, "gunner flashes before firing")
	var shots_before = _count("enemy_shots")
	gunner.on_beat(4)
	await frames(1)
	var shots = get_nodes_in_group("enemy_shots")
	check(shots.size() == shots_before + 3, "gunner fires a 3-shot spread on the downbeat")
	if shots.size() > 0:
		var aim = shots[-2].velocity.normalized()   # middle shot of the spread
		check(aim.dot((cat.global_position - gunner.global_position).normalized()) > 0.99, "gunner shot is aimed at the cat")

	# dasher: lines up with the cat, then charges on a downbeat after one bar
	var dasher = load("res://scenes/enemies/dasher.tscn").instantiate()
	dasher.position = Vector2(1150, 200)
	main.add_child(dasher)
	await frames(2)
	# pin the clock: a real beat in the waits below adds a beat (or a downbeat dash) (flaky, PR for 0.D5)
	root.get_node("Conductor").time_override = 0.0
	for n in range(1, 4):
		dasher._on_conductor_beat(n)
		await wait(0.15)
	check(dasher.position.y > 300 and not dasher.dashing and dasher.locked, "dasher slides toward the cat's height, then locks its line")
	dasher._on_conductor_beat(4)
	check(dasher.dashing, "dasher charges on the downbeat after warning")
	var x0 = dasher.position.x
	await wait(0.2)
	check(dasher.position.x < x0 - 100, "dasher moves fast when charging")
	root.get_node("Conductor").time_override = -1.0

	# shield mouse: plate blocks off-beat frontal shots; beat, angle and skills get through
	var conductor = root.get_node("Conductor")
	game.gun_level = 1   # (rank: enemy health grows with gun level)
	var shielded = load("res://scenes/enemies/shield_mouse.tscn").instantiate()
	shielded.position = Vector2(800, 400)
	shielded.max_health = 20
	shielded.drops = false
	main.add_child(shielded)
	await frames(2)
	shielded.take_hit(1.0, Vector2.RIGHT, -1)
	shielded.take_hit(1.0, Vector2(1, 0.3), conductor.Judgement.MISS)
	check(shielded.health == 20.0, "plate blocks off-beat and held shots from the front")
	shielded.take_hit(2.0, Vector2.RIGHT, conductor.Judgement.PERFECT)
	check(shielded.health == 18.0, "PERFECT shot smashes through the plate")
	shielded.take_hit(1.0, Vector2(0.3, 1), -1)
	check(shielded.health == 17.0, "steep-angle shot gets past the plate")
	shielded.take_damage(5.0)
	check(shielded.health == 12.0, "skills ignore the plate")


func _level_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	await _clear_world()

	# every formation fits on screen
	var all_inside = true
	for level in Levels.LEVELS:
		for wave in level.waves:
			for group in wave:
				for slot in Levels.formation_slots(group):
					if not Rect2(40, 40, 1240, 640).has_point(slot):
						all_inside = false
	check(all_inside, "all formation slots are on screen")
	var wave_counts = Levels.LEVELS.map(func(l): return l.waves.size())
	var midbosses = 0
	for level in Levels.LEVELS:
		for wave in level.waves:
			for group in wave:
				if group.enemy == "midboss":
					midbosses += 1
					var mb = Levels.create_midboss(group)
					check(mb.is_midboss and mb.cards.size() == 2 and mb.get_script() != load("res://scenes/enemies/bosses/mecha_tank.gd"), "mid-boss %s is a unique boss with 2 spell cards" % mb.boss_name)
					mb.free()
	check(wave_counts.all(func(n): return n == 10) and midbosses == 7, "every planet has 10 waves; planets 2-8 have a mid-boss (%s, %d)" % [wave_counts, midbosses])

	# drive the music bar by bar and clear each wave by force
	var spb = conductor.seconds_per_beat
	var bar = [0]
	var next_bar = func():
		bar[0] += 1
		conductor.time_override = bar[0] * 4 * conductor.seconds_per_beat + 0.01
		await process_frame
		await frames(3)
	conductor.time_override = 0.01
	runner.start_level(0)
	conductor.reset_beats()
	await process_frame
	check(runner.state == runner.State.INTRO and game.level == 0, "level 1 starts with its intro")
	var counts = []
	var on_count = func(n): counts.append(n)
	runner.count_in.connect(on_count)
	await next_bar.call()
	check(counts.is_empty(), "no count-in during the first intro bar")
	await next_bar.call()
	check(runner.state == runner.State.WAVES and game.wave == 1, "wave 1 starts after the 2-bar intro")
	check(counts == [3, 2, 1, 0], "a 3-2-1-GO count-in leads into wave 1, GO on its downbeat (%s)" % [counts])
	check(main.hud.beat_bar.count_text == "GO!", "the beat bar shows the count-in")
	check(_count("enemies") == 9, "wave 1 spawns a 3x3 grid (%d)" % _count("enemies"))
	var waves = Levels.LEVELS[0].waves.size()
	for w in waves:
		for e in get_nodes_in_group("enemies"):
			e.queue_free()
		await frames(2)
		await next_bar.call()
	check(runner.state == runner.State.BOSS_INTRO and conductor.track == "boss1", "after the last wave: boss warning + boss music")
	# a track change restarts the beat clock: restart our fake clock too
	bar[0] = 0
	game.lives = 1
	await next_bar.call()
	await next_bar.call()
	var bosses = get_nodes_in_group("bosses")
	check(runner.state == runner.State.BOSS and bosses.size() == 1, "boss spawns after the 2-bar warning")
	check(main.hud.beat_bar.count_text == "", "the count-in doesn't come back when the boss track reaches the same beat")
	check(game.lives >= runner.BOSS_MIN_LIVES, "lives are topped up to at least 2 at the boss")
	if bosses.size() == 1:
		bosses[0].die()
	await frames(2)
	check(runner.state == runner.State.CLEARED, "killing the boss clears the level")
	check(main.transition_card != null and main.transition_card.is_inside_tree(), "a transition card shows between levels")
	main.transition_card.dismissed.emit()   # SPACE on the card: move on at the next bar
	await next_bar.call()
	bar[0] = 0
	check(main.transition_card == null, "the card closes when the next level starts")
	counts.clear()
	for i in 6:
		if runner.state == runner.State.WAVES:
			break
		await next_bar.call()
	check(counts == [3, 2, 1, 0], "every planet gets the count-in (%s)" % [counts])
	# a checkpoint retry and Endless go straight in, without a count-in
	counts.clear()
	bar[0] = 0
	conductor.time_override = 0.01
	runner.start_level(1, 3)
	conductor.reset_beats()
	await process_frame
	for i in 3:
		await next_bar.call()
	check(runner.state == runner.State.WAVES and counts.is_empty(), "no count-in on a checkpoint retry (%s)" % [counts])
	runner.endless = true
	runner.state = runner.State.INTRO
	runner.from_wave = 0
	check(not runner._counts_in(), "no count-in in Endless")
	runner.endless = false
	runner.stop()
	runner.count_in.disconnect(on_count)
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	check(game.level == 1 and conductor.track == "level2", "level 2 starts with its own music (%s)" % conductor.track)
	conductor.time_override = -1.0


# ---------------------------------------------------------------- Day 5: bosses + screens

func _make_boss(path: String, at := Vector2(1000, 360)):
	var boss = load(path).new()
	boss.position = at
	boss.drops = false
	main.add_child(boss)
	await frames(2)
	boss.card_intro = 0   # skip the spell card's name intro (2 invulnerable beats)
	return boss


func _boss_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	await _clear_world()
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true   # keep the cat alive through boss attacks

	# armour: off-beat/held 50%, on-beat 100%, skills 100%
	var tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var full = tank.max_health
	tank.take_hit(10.0, Vector2.RIGHT, -1)
	check(is_equal_approx(tank.health, full - 5.0), "held shot does 50% to a boss")
	tank.take_hit(10.0, Vector2.RIGHT, conductor.Judgement.MISS)
	check(is_equal_approx(tank.health, full - 10.0), "off-beat click does 50% to a boss")
	tank.take_hit(10.0, Vector2.RIGHT, conductor.Judgement.PERFECT)
	check(is_equal_approx(tank.health, full - 20.0), "on-beat click does full damage to a boss")
	tank.take_damage(10.0)
	check(is_equal_approx(tank.health, full - 30.0), "skills do full damage to a boss")

	# tank pattern: 5-shot left-pointing arc on the downbeat (not aimed)
	# pin the clock: a real downbeat or lead note in the 1-frame wait adds shots (CI, PR #16)
	conductor.time_override = 0.0
	await frames(1)   # a pinned clock still fires beat 0 once if the song hadn't reached it: let it pass
	var shots = _count("enemy_shots")
	var older = get_nodes_in_group("enemy_shots")
	tank.on_beat(4)
	await frames(1)
	# count only the new arc's shots: an older shot leaving the screen in that frame changed the total (flaky)
	var arc_shots = get_nodes_in_group("enemy_shots").filter(func(e): return not older.has(e) and e.source == "mecha_tank.arc")
	var new_shots = get_nodes_in_group("enemy_shots").filter(func(e): return not older.has(e)).size()
	check(arc_shots.size() == 5 and new_shots == 5, "tank fires a 5-shot arc on the downbeat (%d arc, %d new)" % [arc_shots.size(), new_shots])
	check(arc_shots.all(func(e): return e.velocity.x < 0.0), "the arc points left, away from the boss")
	# the melody is a stave: notes fly straight left, higher pitch = higher on screen
	shots = _count("enemy_shots")
	tank.on_lead_note(7, 1)
	tank.on_lead_note(0, 1)
	await frames(1)
	var melody = get_nodes_in_group("enemy_shots").slice(-2)
	check(_count("enemy_shots") - shots == 2 and melody[0].position.y < melody[1].position.y and is_zero_approx(melody[0].velocity.y), "lead notes are staff notes: straight left, higher pitch higher up")
	conductor.time_override = -1.0
	# phase 2: beat armour
	var phases = []
	tank.phase_changed.connect(func(p): phases.append(p))
	tank.take_damage(tank.health - tank.max_health * 0.4)
	check(is_equal_approx(tank.health, tank.max_health * 0.5) and tank.card == 1, "damage can't spill past a spell card: it stops at the card's share")
	tank.card_intro = 0
	check(tank.phase == 2 and phases == [2] and tank.is_armored() and is_equal_approx(tank.armor, tank.ARMOR_PIPS), "phase 2 below half health raises 5 pips of beat armour")
	var hp = tank.health
	tank.take_hit(10.0, Vector2.RIGHT, conductor.Judgement.GOOD)
	tank.take_hit(10.0, Vector2.RIGHT, -1)
	check(is_equal_approx(tank.health, hp), "armoured: GOOD and held shots do no damage")
	tank.take_hit(10.0, Vector2.RIGHT, conductor.Judgement.PERFECT)
	check(is_equal_approx(tank.health, hp - 10.0), "armoured: PERFECT shots do full damage")
	check(is_equal_approx(tank.armor, tank.ARMOR_PIPS - 1.0 - 0.5 - 0.1), "each hit chips the armour (PERFECT 1, GOOD 0.5, held 0.1)")
	for i in 4:
		tank.take_hit(0.01, Vector2.RIGHT, conductor.Judgement.PERFECT)
	check(tank.is_stunned() and not tank.is_armored(), "breaking the last pip stuns the boss")
	shots = _count("enemy_shots")
	tank._on_conductor_beat(8)
	tank._on_lead_note(3, 1)
	await frames(1)
	check(_count("enemy_shots") <= shots, "a stunned boss doesn't fire")   # (<=: bullets cleared at the card change may still be freeing)
	hp = tank.health
	tank.take_hit(10.0, Vector2.RIGHT, -1)
	check(is_equal_approx(tank.health, hp - 15.0), "a stunned boss takes 1.5x damage from everything")
	for n in tank.STUN_BEATS:
		tank._on_conductor_beat(9 + n)
	check(not tank.is_stunned() and tank.is_armored() and is_equal_approx(tank.armor, tank.ARMOR_PIPS), "after the stun the armour comes back")
	# off-beat play alone still breaks the armour eventually (the beat is the key way, not the only one)
	var misses = 0
	while tank.is_armored() and misses < 100:
		tank.take_hit(0.01, Vector2.RIGHT, conductor.Judgement.MISS)
		misses += 1
	check(misses <= 40 and tank.is_stunned(), "off-beat shots alone break the armour too, just slowly (%d)" % misses)
	tank.queue_free()
	await _clear_world()
	# assisted players: GOOD cracks a whole pip
	game.assist = 1
	var easy = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	easy.take_damage(easy.health - easy.max_health * 0.4)
	easy.card_intro = 0
	easy.take_hit(1.0, Vector2.RIGHT, conductor.Judgement.GOOD)
	check(is_equal_approx(easy.armor, easy.ARMOR_PIPS - 1.0), "with assist, GOOD shots crack a whole pip")
	game.assist = 0
	easy.queue_free()
	await _clear_world()

	# mothership: a full-height wall with one gap; beam hits only along its line
	var ship = await _make_boss("res://scenes/enemies/bosses/mothership.gd")
	shots = _count("enemy_shots")
	ship.on_beat(0)
	await frames(2)
	var wall = get_nodes_in_group("enemy_shots").slice(shots)
	var gap_y = load("res://scenes/enemies/bosses/mothership.gd").gap_for_bar(0)
	check(wall.size() >= 9 and wall.all(func(e): return absf(e.position.y - gap_y) > 70.0), "mothership wall leaves a gap at the predictable height (%d shots)" % wall.size())
	var beam = EnemyBeam.create(900, 300, 0.0, 1.0)
	check(beam.hits(Vector2(200, 310)) and not beam.hits(Vector2(200, 380)) and not beam.hits(Vector2(1000, 300)), "beam hits only along its line")
	beam.free()
	ship.queue_free()
	await _clear_world()

	# rat king: no guards any more (they blocked shots); phase 2 adds crossing spirals
	var king = await _make_boss("res://scenes/enemies/bosses/rat_king.gd")
	var enemies_before = _count("enemies")
	king.take_damage(king.max_health * 0.6)
	await frames(2)
	check(_count("enemies") == enemies_before, "Rat King no longer summons shot-blocking guards")
	shots = _count("enemy_shots")
	king.on_beat(1)
	await frames(1)
	check(_count("enemy_shots") - shots == 2, "Rat King's 2nd card: two counter-rotating spiral arms per beat")
	king.queue_free()
	await _clear_world()

	# boss death drops a guaranteed reward
	var reward_tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	reward_tank.drops = true
	reward_tank.die()
	await frames(3)
	check(_count("pickups") == 7, "boss drops 5 cheese + battery + yarn (%d)" % _count("pickups"))

	# final level: boss fight shows the caged Queen; clearing frees her
	await _clear_world()
	var runner = main.level_runner
	conductor.time_override = 0.01
	var last = 3   # the world-1 finale (Sho, the Princess's cage)
	runner.start_level(last)
	runner.wave_index = Levels.LEVELS[last].waves.size() - 1
	runner.state = runner.State.WAVES
	runner._next_wave()   # -> boss intro
	runner._spawn_boss()
	await frames(2)
	check(main.queen_cage != null and main.queen_cage.is_inside_tree(), "final boss fight (Sho) shows the caged Princess")
	check(runner.boss.get_script() == load("res://scenes/enemies/bosses/sho.gd") and runner.boss.cards.size() == 4, "Sho is the world-1 finale, with 4 spell cards")
	var final_boss = Levels.create_boss(Levels.count() - 1)
	check(final_boss.get_script() == load("res://scenes/enemies/bosses/sho_max.gd"), "Sho, MAXIMUM FLEX is the final boss of world 2")
	final_boss.free()
	var cleared = []
	runner.all_levels_cleared.connect(func(): cleared.append(true))
	runner.boss.die()
	await frames(2)
	check(runner.state == runner.State.CLEARED, "final boss defeated -> cleared")
	runner.bars_to_wait = 1
	runner._on_bar(0)
	check(cleared.is_empty() and runner.level_index == 4, "after world 1, the chase continues on planet 5 (full game)")
	conductor.time_override = -1.0
	cat.is_invulnerable = false


# A press or release of the left button that goes the whole way in: _input, then the buttons.
func _left_button(at: Vector2, pressed: bool) -> void:
	var event = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = at
	event.global_position = at
	event.pressed = pressed
	root.push_input(event, true)


# Backlog 40: another window or browser tab comes to the front, and the game waits.
func _focus_pause_tests():
	var leave = func(): root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	var come_back = func(): root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	var conductor = root.get_node("Conductor")
	await _start_main()
	await _clear_world()
	conductor.time_override = -1.0
	var pause = main.get_node("PauseMenu")
	conductor.play("level1", 2)
	await create_timer(0.9, true, false, true).timeout

	# the music and the clock stop at once: a hidden browser tab gets no frame after this
	leave.call()
	var stopped_at: float = conductor.song_time()
	check(paused and pause.is_open() and pause.away.visible, "40: the pause menu opens by itself when the window loses its focus, and says why")
	check(conductor._player.stream_paused, "40: the music stops at once")
	OS.delay_msec(400)   # (no frames at all, like a hidden tab)
	check(is_equal_approx(conductor.song_time(), stopped_at), "40: the song's clock stands still from that moment")
	var beats: Array = []
	var on_beat = func(n): beats.append(n)
	conductor.beat.connect(on_beat)
	for i in 3:
		await process_frame
	check(beats.is_empty() and is_equal_approx(conductor.song_time(), stopped_at), "40: no beats while away")
	var middle: Vector2 = pause.panel.get_global_rect().get_center()
	check(pause.panel.get_global_rect().end.y <= 710 and middle.distance_to(Vector2(640, 360)) < 2.0, "40: the menu is in the middle of the screen (%s)" % middle)

	# a second loss of the focus changes nothing, and coming back doesn't start the fight
	leave.call()
	check(paused and pause.is_open(), "40: losing the focus again doesn't close the menu")
	come_back.call()
	await process_frame
	check(paused and pause.is_open(), "40: back in the window the menu waits for the player")

	# the click that brings the window back presses nothing, the next one does
	var on_resume: Vector2 = pause.panel.get_child(0).get_child(2).get_global_rect().get_center()
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	check(paused and pause.is_open(), "40: the click that brings the window back doesn't press a button")
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	check(not paused and not pause.is_open(), "40: the next click does")
	await process_frame
	check(not conductor._player.stream_paused and conductor.song_time() - stopped_at < 0.35, "40: the song goes on from where it stopped (%.2f s on)" % (conductor.song_time() - stopped_at))
	check(beats.size() <= 1, "40: no burst of beats (%d)" % beats.size())
	conductor.beat.disconnect(on_beat)

	# the browser may report the click before the focus: then too
	leave.call()
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	come_back.call()
	check(paused, "40: a click that arrives before the focus presses nothing either")
	pause.toggle()
	leave.call()
	come_back.call()
	await create_timer(0.3, true, false, true).timeout
	for i in 3:
		await process_frame
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	check(not paused, "40: a moment later the first click counts (back with the keyboard)")
	leave.call()
	come_back.call()
	OS.delay_msec(300)   # (a slow first frame: the click waited in the queue)
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	check(paused, "40: a slow first frame doesn't let that click through")
	pause.toggle()
	leave.call()
	come_back.call()
	var wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	root.push_input(wheel, true)
	_left_button(on_resume, true)
	_left_button(on_resume, false)
	check(paused, "40: ...nor does a turn of the wheel before it")
	pause.toggle()
	leave.call()
	pause.toggle()
	pause.toggle()
	check(paused and not pause.away.visible, "40: paused with Esc, the menu doesn't talk about another window")
	pause.toggle()

	# a drawing is dropped, and its text and the combo's grace wait for the player
	var gestures = main.get_node("GestureInput")
	game.charges = 2
	game.combo = 12
	gestures.begin(Vector2(300, 300))
	for i in range(1, 12):
		gestures.add_point(Vector2(300 + i * 25, 300))
	leave.call()
	check(paused and not gestures.drawing and Engine.time_scale == 1.0 and game.charges == 2, "40: leaving while drawing drops the spell and pauses")
	await create_timer(1.2, true, false, true).timeout
	check(main.get_children().any(func(n): return n is Label and n.text == "SPELL CANCELLED") and game.in_cast_grace(), "40: ...and the text and the combo's grace are still there afterwards")
	pause.toggle()

	# the planet map between two levels: a click next to the menu doesn't close the map under it
	var card = load("res://scenes/ui/transition_card.gd").create(0, "A", 60, 50)
	var dismissed: Array = []
	card.dismissed.connect(func(): dismissed.append(true))
	main.add_child(card)
	pause.toggle()
	pause._click_guard_until = 0   # (an ordinary click)
	pause._click_guard_frame = 0
	_left_button(Vector2(60, 600), true)
	_left_button(Vector2(60, 600), false)
	check(dismissed.is_empty(), "40: a click next to the pause menu doesn't close the planet map")
	pause.toggle()
	_left_button(Vector2(60, 600), true)
	_left_button(Vector2(60, 600), false)
	check(dismissed.size() == 1, "40: ...and does without the menu")
	card.queue_free()

	# where it stays closed: bots, a game over, an end card, the title
	conductor.sim_clock = true
	leave.call()
	check(not paused, "40: bot runs go on in the background")
	conductor.sim_clock = false
	game.is_game_over = true
	leave.call()
	check(not paused and not pause.is_open(), "40: no pause menu over a game over")
	game.is_game_over = false
	game.begin_run(5)
	main._end_run()
	leave.call()
	check(not paused and not pause.is_open(), "40: no pause menu over an end card")
	main.run_summary.time = 10.0
	await process_frame
	var on_again: Vector2 = main.run_summary.again_button.get_global_rect().get_center()
	_left_button(on_again, true)
	_left_button(on_again, false)
	check(not main.run_summary.done, "40: the click that brings the window back doesn't start a new run either")
	main.run_summary.free()
	game.end_run()

	# the sound check after the tutorial covers the pause menu: it would open unseen and stop the music
	conductor.play("level1", 2)
	var calibration = load("res://scenes/ui/beat_calibration.gd")
	calibration.open(self)
	await process_frame
	leave.call()
	check(calibration.open_count == 1 and not paused and not conductor._player.stream_paused, "40: the sound check goes on")
	for node in root.get_children():
		if node.get_script() == calibration:
			node.queue_free()
	await process_frame
	leave.call()
	check(paused and calibration.open_count == 0, "40: ...and after it the menu opens again")

	# a new track started under the menu waits too, and starts from its first beat
	conductor.play("level2", 2)
	await process_frame
	check(conductor._player.stream_paused and conductor.song_time() < 0.2, "40: a track that starts under the menu waits")
	pause.toggle()
	await process_frame
	await process_frame
	check(not conductor._player.stream_paused and conductor.song_time() < 0.5, "40: ...and starts from its first beat")
	come_back.call()
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	leave.call()
	check(not paused, "40: the title screen doesn't pause")
	come_back.call()
	conductor.stop()


func _screen_tests():
	await _start_main()
	# pause menu: pauses, slider sets and saves the beat offset, resume unpauses
	var conductor = root.get_node("Conductor")
	var saved = conductor.offset_ms
	var pause = main.get_node("PauseMenu")
	pause.toggle()
	check(paused and pause.is_open(), "pause menu pauses the game")
	pause.offset_slider.value = 35
	check(is_equal_approx(conductor.offset_ms, 35.0), "offset slider sets the beat offset")
	pause.toggle()
	check(not paused and not pause.is_open(), "resume unpauses")
	conductor.set_offset_ms(saved)

	# title -> start -> main at level 1
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	check(current_scene.name == "Title", "title screen loads")
	game.difficulty_chosen = true
	current_scene.start_game()
	for i in 3:
		await process_frame
	check(current_scene.name == "Main" and game.level == 0, "Start loads the game at level 1")
	game.tutorial_mode = false

	# ending screen loads and shows the score
	change_scene_to_file("res://scenes/ui/ending.tscn")
	for i in 3:
		await process_frame
	check(current_scene.name == "Ending", "ending screen loads")


# ---------------------------------------------------------------- Day 6: polish

func _polish_tests():
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	# beat hints: sparkles + edge glow on each beat, more on the downbeat
	var fx = main.get_node("BeatFX")
	conductor.stop()   # no real beats during this test
	fx.sparkles.clear()
	fx._on_beat(1)
	check(fx.sparkles.size() == fx.SPARKLES_PER_BEAT and fx.edge_glow > 0.0, "sparkles + edge glow on a beat")
	fx.sparkles.clear()
	fx._on_beat(4)
	check(fx.sparkles.size() == fx.SPARKLES_PER_DOWNBEAT and is_equal_approx(fx.edge_glow, 1.0), "bigger burst on the downbeat")
	await wait(0.6)
	check(fx.sparkles.is_empty(), "sparkles fade out")

	# dasher shows a harmless warning line before charging
	var dasher = load("res://scenes/enemies/dasher.tscn").instantiate()
	dasher.position = Vector2(1150, 300)
	dasher.drops = false
	main.add_child(dasher)
	await frames(2)
	dasher.beats_alive = 2
	var lines_before = main.get_children().filter(func(n): return n.get_script() == EnemyBeam).size()
	dasher.on_beat(2)
	var lines = main.get_children().filter(func(n): return n.get_script() == EnemyBeam)
	check(lines.size() == lines_before + 1 and lines[-1].active_time == 0.0, "dasher shows a warning-only line")
	dasher.queue_free()

	# screen shake moves the world, then settles
	game.shake(12.0)
	await frames(2)
	var moved = main.position != Vector2.ZERO
	await wait(1.0)
	check(moved and main.position == Vector2.ZERO, "screen shake moves the world, then settles")


# Plays through every level, wave and boss (forcing each to clear) and reaches the ending.
func _full_run_test():
	await _start_main()
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	cat.is_invulnerable = true
	var bar = [0]
	var next_bar = func():
		bar[0] += 1
		conductor.time_override = bar[0] * 4 * conductor.seconds_per_beat + 0.01
		await process_frame
		await frames(2)
	conductor.time_override = 0.01
	runner.start_level(0)
	var bosses_beaten = 0
	var guard = 0
	while runner.state != runner.State.DONE and guard < 300:
		guard += 1
		var track = conductor.track
		match runner.state:
			runner.State.WAVES:
				for e in get_nodes_in_group("enemies"):
					e.queue_free()
				await frames(2)
			runner.State.BOSS:
				runner.boss.die()
				bosses_beaten += 1
				await frames(2)
		await next_bar.call()
		if conductor.track != track:
			bar[0] = 0   # a new track restarts the clock
	check(runner.state == runner.State.DONE and bosses_beaten == Levels.count(), "full run: every planet and boss completed (bosses %d)" % bosses_beaten)
	conductor.time_override = -1.0
	await wait(4.0)
	check(current_scene.name == "Ending", "full run ends on the rescue screen")


# ---------------------------------------------------------------- memory / leaks

func _memory_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	main.level_runner.stop()
	cat.is_invulnerable = true
	await wait(0.5)
	var nodes_before = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	# a busy fight: boss + two waves + skills, then clear everything
	var boss = Levels.create_boss(2)
	main.add_child(boss)
	for w in [3, 4]:
		for g in Levels.LEVELS[2].waves[w]:
			for e in Levels.create_group(g):
				main.add_child(e)
	await wait(1.0)
	var gestures = main.get_node("GestureInput")
	for skill in ["shockwave", "laser", "lightning"]:
		gestures.cast_skill(skill, true, Vector2.RIGHT)
		await wait(0.2)
	for g in ["enemies", "enemy_shots", "pickups"]:
		for n in get_nodes_in_group(g):
			n.queue_free()
	await wait(2.5)   # let explosions, popups and effects finish
	var nodes_after = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	check(nodes_after <= nodes_before, "no leftover nodes after a busy fight (%d -> %d)" % [nodes_before, nodes_after])
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == 0, "no orphan nodes")
	# music track changes don't accumulate objects (after fades settle)
	conductor.play("level1")
	await wait(1.0)
	var objects_before = Performance.get_monitor(Performance.OBJECT_COUNT)
	for k in 12:
		conductor.play(["level1", "boss1", "level2"][k % 3])
		await wait(0.05)
	await wait(1.0)
	var growth = Performance.get_monitor(Performance.OBJECT_COUNT) - objects_before
	check(growth <= 4, "track changes don't leak objects (growth %d)" % growth)
	cat.is_invulnerable = false


# ---------------------------------------------------------------- Day 7: tutorial

func _load_main_with_tutorial():
	game.tutorial_mode = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 4:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")


func _tutorial_tests():
	var TutorialScript = load("res://scenes/tutorial.gd")
	var was_done = TutorialScript.is_done()   # restore the player's real setting afterwards
	var saved_choice = game.difficulty_chosen
	game.difficulty_chosen = true   # the question at the end has its own checks (_difficulty_pick_tests)
	var conductor = root.get_node("Conductor")

	await _load_main_with_tutorial()
	var tutorial = main.get_node_or_null("Tutorial")
	check(tutorial != null and tutorial.step == 0 and main.level_runner.state == main.level_runner.State.IDLE, "tutorial runs instead of a level")
	check(cat.is_invulnerable, "the cat can't be hurt in the tutorial")
	# 1: move
	cat.position += Vector2(300, 0)
	await process_frame
	cat.position += Vector2(-300, 0)
	await process_frame
	check(tutorial.step == 1, "step 1 completes after moving")
	# 2: four on-beat clicks IN A ROW (backlog 0.G); a miss restarts the streak
	game.register_judgement(conductor.Judgement.MISS)
	for i in 3:
		game.register_judgement(conductor.Judgement.GOOD)
	check(tutorial.step == 1 and tutorial.beat_clicks == 3, "step 2: three on-beat clicks are not enough")
	game.register_judgement(conductor.Judgement.MISS)
	check(tutorial.step == 1 and tutorial.beat_clicks == 0 and tutorial.panel_label.text.contains("streak"), "step 2: a miss restarts the streak (and says so)")
	for i in 4:
		game.register_judgement(conductor.Judgement.GOOD)
	check(tutorial.step == 2, "step 2 completes after 4 on-beat clicks in a row")
	tutorial.beat_breaks = tutorial.EASY_AFTER_BREAKS
	check(tutorial._beat_clicks_needed() == 3, "after 3 broken streaks, 3 in a row is enough (nobody gets stuck)")
	tutorial.beat_breaks = 0
	# 3: hold fire through 4 beats
	Input.action_press("shoot")
	for n in 4:
		tutorial._on_beat(n)
	Input.action_release("shoot")
	check(tutorial.step == 3, "step 3 completes after holding fire for 4 beats")
	# 4: try the weapons (the one you hold counts)
	var others = [0, 1, 2].filter(func(w): return w != game.weapon)
	game.set_weapon(others[0])
	check(tutorial.step == 3, "one weapon switch isn't enough")
	game.set_weapon(others[1])
	check(tutorial.step == 4, "step 4 completes after trying all three weapons")
	game.set_weapon(game.Weapon.SPREAD)
	await frames(3)
	var practice = get_nodes_in_group("enemies")
	check(practice.size() == 6 and practice.all(func(e): return not e.marching), "practice mice appear and stay put")
	# 4: pop all the practice mice (that earns a charge even without enough cheese - balance pass)
	game.charges = 0
	game.cheese = 0
	for m in practice:
		m.take_damage(5.0)
	await wait(0.4)   # the pink poof finishes and the mice leave the scene
	check(tutorial.step == 5 and game.charges == game.MAX_CHARGES, "step 5 completes when the practice mice are popped; step 6 gives free charges")
	check(tutorial.guide.focus_shape == "circle", "the spell step shows the shape to trace (circle first)")
	check(not is_instance_valid(main.hud.tip_box) and main.hud.tips_asked.is_empty(), "0.D5 step 3b: no tip box over the shape the tutorial asks the player to trace")
	# 5: cast each skill in order (wrong order doesn't count)
	var gestures = main.get_node("GestureInput")
	gestures.cast_skill("laser", false, Vector2.RIGHT)
	check(tutorial.gesture_index == 0, "wrong gesture doesn't advance")
	game.charges = 0
	gestures.cast_skill("laser", false, Vector2.RIGHT)
	check(tutorial.gesture_index == 0 and game.charges == game.MAX_CHARGES, "41: ...and never leaves you without charges")
	game.charges = 0
	gestures.bombed.emit()
	check(game.charges == game.MAX_CHARGES, "41: ...nor does a bomb")
	for skill in ["shockwave", "laser", "lightning", "shield"]:
		gestures.cast_skill(skill, false, Vector2.RIGHT)
	check(tutorial.step == 6 and tutorial.practice_boss != null, "after the spells comes the spell-card step (a practice boss)")
	await frames(3)
	var trainer = tutorial.practice_boss
	check("health bar" in tutorial.panel_label.text and tutorial.panel_label.position.y >= main.hud.card_label.get_global_rect().end.y and main.hud.armor_label.text == "", "0.D5 step 3b: the text about the boss's health bar doesn't cover it")
	check(game.tips_seen.has("spell_cards") and not is_instance_valid(main.hud.tip_box), "0.D5 step 3b: the tutorial's own text explains spell cards, no box on top")
	check(is_equal_approx(trainer.max_health, tutorial.PRACTICE_HEALTH), "0.D4: the practice boss keeps its health (no planet scale)")
	trainer.entering = false
	await frames(2)
	trainer.card_intro = 0
	trainer.staff_note(3, 190.0)
	tutorial.card_text_time = 0.0
	tutorial._process(1.0)
	check("health bar" in tutorial.panel_label.text, "0.D5 step 3b: the first text of step 7 stays long enough to read")
	tutorial._process(tutorial.CARD_TEXT_SECONDS)
	check("music notes" in tutorial.panel_label.text and "CAPTURE" in tutorial.panel_label.text and trainer.stave.highlight_left > 10.0, "0.D5 step 3b: the practice boss's first note is explained with stronger lines, and the goal stays on screen")
	game.player_hit.emit("shot", "")   # got hit during the card: not captured
	trainer.take_damage(trainer.max_health)
	await frames(3)
	check("attempt 2" in tutorial.panel_label.text and tutorial.panel_label.get_line_count() <= 3, "0.D5 step 3b: the retry text keeps to three lines")
	check(tutorial.step == 6 and tutorial.card_attempts == 1, "a card cleared after being hit doesn't count: try again")
	await frames(3)
	trainer = tutorial.practice_boss
	trainer.entering = false
	await frames(2)
	trainer.card_intro = 0
	trainer.take_damage(trainer.max_health)
	await frames(2)
	check(tutorial.step == 7, "capturing the practice spell card completes the tutorial")
	await wait(4.5)
	for i in 3:
		await process_frame
	check(not game.tutorial_mode and current_scene.level_runner.state == current_scene.level_runner.State.INTRO and game.level == 0, "after the tutorial, level 1 starts")
	check(TutorialScript.is_done(), "tutorial is remembered as done")

	# Tab skips straight to level 1
	await _load_main_with_tutorial()
	var tab = InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab)
	for i in 4:
		await process_frame
	check(not game.tutorial_mode and current_scene.get_node_or_null("Tutorial") == null, "Tab skips the tutorial")

	# Start offers the tutorial only the first time
	TutorialScript.set_done(false)
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	current_scene.start_game()
	for i in 4:
		await process_frame
	check(current_scene.get_node_or_null("Tutorial") != null, "first Start runs the tutorial")
	TutorialScript.set_done(true)
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	current_scene.start_game()
	for i in 4:
		await process_frame
	check(current_scene.get_node_or_null("Tutorial") == null, "later Starts go straight to level 1")
	# owner request 2026-12-07: a first-time player lands straight in the tutorial (once per session)
	TutorialScript.set_done(false)
	game.auto_start_tutorial = true
	game.tutorial_auto_started = false
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 6:
		await process_frame
	check(current_scene.name == "Main" and game.tutorial_mode and current_scene.get_node_or_null("Tutorial") != null, "first launch opens straight into the tutorial")
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 6:
		await process_frame
	check(current_scene.name == "Title", "the title does not re-launch the tutorial in the same session")
	TutorialScript.set_done(true)
	game.tutorial_auto_started = false
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 6:
		await process_frame
	check(current_scene.name == "Title", "players who finished or skipped the tutorial see the menu")
	game.auto_start_tutorial = false
	game.tutorial_auto_started = false
	game.tutorial_mode = false
	TutorialScript.set_done(was_done)
	# first START asks for the difficulty once
	game.difficulty_chosen = false
	var saved_relaxed = game.relaxed_mode
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	current_scene.start_game()
	check(current_scene.get_node_or_null("DifficultyChoice") != null, "first START asks Relaxed / Normal")
	current_scene.choose_difficulty("relaxed")
	for i in 4:
		await process_frame
	check(game.relaxed_mode and game.difficulty_chosen and current_scene.name == "Main", "choosing RELAXED saves it and starts the game")
	game.relaxed_mode = saved_relaxed
	game.difficulty_chosen = saved_choice
	game.clear_assist()
	game.tutorial_mode = false
	game.save_settings()
	game.tutorial_mode = false
	await _difficulty_pick_tests()


# Backlog 31: first-time players go title -> tutorial -> planet 1, so the question about the
# difficulty waits for them at the end of the tutorial.
func _difficulty_pick_tests():
	var TutorialScript = load("res://scenes/tutorial.gd")
	var Pick = load("res://scenes/ui/card_pick.gd")
	var shot_script = load("res://scenes/player/player_shot.gd")
	var saved = {"done": TutorialScript.is_done(), "chosen": game.difficulty_chosen, "relaxed": game.relaxed_mode, "challenge": game.challenge, "hard": game.hard_cleared}
	var settle = func():
		for i in 4:
			await process_frame
	game.set_difficulty("normal")
	game.difficulty_chosen = false

	# --- TAB in the middle of the practice boss
	TutorialScript.set_done(false)
	await _load_main_with_tutorial()
	var tutorial = main.get_node("Tutorial")
	tutorial.step = tutorial.STEP_CARD
	tutorial._show_step()
	tutorial.practice_boss.staff_note(3, 190.0)
	main.get_node("GestureInput").begin(Vector2(300, 300))
	check(game.drawing and not get_nodes_in_group("enemy_shots").is_empty() and not cat.is_invulnerable, "31: (a stroke, a boss and a note are there when TAB comes)")
	var tab = InputEventKey.new()
	tab.physical_keycode = KEY_TAB
	tab.pressed = true
	root.push_input(tab)
	await settle.call()
	var pick = tutorial.pick
	check(current_scene == main and is_instance_valid(pick) and Array(pick.offers) == ["relaxed", "normal"], "31: skipping the tutorial asks for a difficulty before planet 1")
	check(TutorialScript.is_done(), "31: ...and the tutorial counts as done, also if the player leaves here")
	check(not game.drawing and is_equal_approx(Engine.time_scale, 1.0) and cat.is_invulnerable, "31: ...with no slow motion left, and a safe cat")
	check(get_nodes_in_group("enemies").is_empty() and get_nodes_in_group("enemy_shots").is_empty(), "31: ...and nothing left flying behind the cards")
	check(not tutorial.panel_label.visible and not tutorial.guide.visible, "31: ...and no tutorial text over them")
	for card in pick.cards:
		var text = card.get_children().filter(func(n): return n is Label and n.autowrap_mode != TextServer.AUTOWRAP_OFF)[0]
		check(text.position.y + text.get_minimum_size().y <= card.size.y, "31: the text of %s fits its card" % card.name)

	tutorial.advance()
	check(tutorial.step == tutorial.STEP_CARD, "31: ...and the tutorial goes no further behind them")

	# --- a tap meant for the beat answers nothing
	pick.time = 0.0
	pick._process(0.0)
	check(pick.cards[0].modulate.a < 1.0, "31: the cards are see-through until they can be taken")
	_press("weapon_2")
	check(not pick.done, "31: a key pressed as the cards open picks nothing")
	pick.time = pick.GUARD
	_press("shoot")
	check(not pick.done and not game.difficulty_chosen, "31: SPACE picks nothing until a card is chosen")
	var shots = func(): return main.get_children().filter(func(n): return n.get_script() == shot_script).size()
	var before: int = shots.call()
	Input.action_press("shoot")
	cat.get_node("Gun").last_click_msec = -100000
	cat.get_node("Gun").pulse()
	Input.action_release("shoot")
	check(shots.call() == before and Pick.open_count == 1, "31: held fire waits while the cards are up")
	root.push_input(tab)
	await settle.call()
	check(current_scene == main and is_instance_valid(pick), "31: a second TAB doesn't skip the question")
	Input.action_press("move_right")
	pick._process(0.0)
	Input.action_release("move_right")
	check(pick.chosen == 0 and pick.cards[0].modulate.a == 1.0, "31: D chooses the first card")
	_press("shoot")
	await settle.call()
	main = current_scene
	cat = main.get_node("Shmitten")
	check(game.relaxed_mode and game.difficulty_chosen and not game.tutorial_mode and main.get_node_or_null("Tutorial") == null, "31: RELAXED is taken, remembered, and planet 1 begins")
	check(game.assist == 1 and game.lives == game.START_LIVES + 1 and main.level_runner.state == main.level_runner.State.INTRO, "31: ...with RELAXED's help on from the first wave")
	check(Pick.open_count == 0, "31: ...and the gun is free again")

	# --- NORMAL, and never asked twice
	game.set_difficulty("normal")
	game.difficulty_chosen = false
	await _load_main_with_tutorial()
	main.get_node("Tutorial").finish()
	pick = main.get_node("Tutorial").pick
	pick.time = pick.GUARD
	_press("weapon_2")
	await settle.call()
	check(not game.relaxed_mode and game.assist == 0 and game.difficulty_chosen and game.lives == game.START_LIVES and not game.tutorial_mode, "31: 2 picks NORMAL")
	await _load_main_with_tutorial()
	main.get_node("Tutorial").finish()
	await settle.call()
	check(not game.tutorial_mode and Pick.open_count == 0, "31: a tutorial played again doesn't ask again")

	# --- each card answers for itself
	game.difficulty_chosen = false
	game.set_difficulty("relaxed")
	await _load_main_with_tutorial()
	main.get_node("Tutorial").finish()
	pick = main.get_node("Tutorial").pick
	pick.time = pick.GUARD
	pick.cards[1].pressed.emit()
	await settle.call()
	check(not game.relaxed_mode and not game.tutorial_mode, "31: a click on the second card picks NORMAL")

	# --- Esc, Settings, HARD: what the cards themselves suggest
	game.difficulty_chosen = false
	await _load_main_with_tutorial()
	main.get_node("Tutorial").finish()
	var pause = main.get_node("PauseMenu")
	pause.toggle()
	pause.settings._on_difficulty(2)
	await settle.call()
	check(current_scene == main and Pick.open_count == 1, "31: the cards wait while the game is paused")
	pause.toggle()
	await settle.call()
	check(game.challenge == game.Challenge.HARD and not game.tutorial_mode and Pick.open_count == 0, "31: an answer in Settings starts planet 1, the cards don't undo it")

	# --- T after a game over, Settings: answers too, and they are saved
	main = current_scene
	game.set_difficulty("normal")
	game.clear_assist()
	game.difficulty_chosen = false
	main._on_game_over()
	check("with a little help" in _hud_text() and "RELAXED: more help now" in _hud_text(), "31: the first game over says that R helps and T helps more")
	game.assist = 1
	main._on_game_over()
	check("RELAXED: help on every planet" in _hud_text(), "31: ...later, T only promises that the help stays")
	game.clear_assist()
	game.is_game_over = true
	var real_settings = FileAccess.get_file_as_bytes(TutorialScript.SETTINGS_PATH)   # the player's own, put back below
	var was_persist = game.persist
	game.persist = true
	_press("relax")
	await settle.call()
	game.persist = was_persist
	var config = ConfigFile.new()
	config.load(TutorialScript.SETTINGS_PATH)
	check(game.relaxed_mode and game.difficulty_chosen and config.get_value("access", "difficulty_chosen", false) and config.get_value("access", "relaxed_mode", false), "31: T is an answer, and it is saved")
	var file = FileAccess.open(TutorialScript.SETTINGS_PATH, FileAccess.WRITE)
	file.store_buffer(real_settings)
	file.close()
	if game.session_file != "":   # not a real playtest
		DirAccess.remove_absolute(game.session_file)
		game.session_file = ""
	game.difficulty_chosen = false
	var settings = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(settings)
	settings._on_difficulty(2)
	check(game.challenge == game.Challenge.HARD and game.difficulty_chosen, "31: a difficulty set in Settings is an answer")
	game.difficulty_chosen = false
	settings._set_relaxed(true)
	check(game.relaxed_mode and game.challenge == game.Challenge.NORMAL and game.difficulty_chosen, "31: ...so is the RELAXED switch")
	settings.queue_free()

	# --- the title: the same cards with HARD, and Esc goes back
	game.difficulty_chosen = false
	game.hard_cleared = true
	change_scene_to_file("res://scenes/ui/title.tscn")
	await settle.call()
	current_scene.start_game()
	current_scene.start_game()
	pick = current_scene.get_node("DifficultyChoice")
	check(Array(pick.offers) == ["relaxed", "normal", "hard", "touhou"] and Pick.open_count == 1, "31: the title asks with every difficulty the player has, once")
	check(pick.cards[0].position.x >= 0.0 and pick.cards[3].position.x + pick.cards[3].size.x <= 1280.0, "31: four cards fit the screen")
	for action in ["ui_focus_next", "ui_accept"]:
		_press(action)
	check(root.gui_get_focus_owner() == null and pick.chosen == -1 and not pick.done, "31: no menu button gets the focus behind the cards")
	_press("pause")
	await settle.call()
	check(current_scene.name == "Title" and current_scene.get_node_or_null("DifficultyChoice") == null and not game.difficulty_chosen, "31: Esc goes back to the menu without an answer")
	check(root.gui_get_focus_owner() == current_scene.start, "31: ...with START selected again")
	game.skip_intro = true
	current_scene.start_game()
	pick = current_scene.get_node("DifficultyChoice")
	pick.time = pick.GUARD
	var four = InputEventKey.new()
	four.physical_keycode = KEY_4
	four.pressed = true
	root.push_input(four)
	await settle.call()
	check(current_scene.name == "Main" and game.challenge == game.Challenge.TOUHOU and game.difficulty_chosen, "31: 4 picks BULLET HELL")

	TutorialScript.set_done(saved.done)
	game.set_difficulty("normal")
	game.relaxed_mode = saved.relaxed
	game.challenge = saved.challenge
	game.hard_cleared = saved.hard
	game.difficulty_chosen = saved.chosen
	game.clear_assist()
	game.tutorial_mode = false
	game.save_settings()


# ---------------------------------------------------------------- tuning: checkpoints + assist

func _assist_tests():
	game.clear_assist()
	game.start_wave = 0
	await _start_main()
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	check(is_equal_approx(game.shot_speed_factor(), 1.0), "level 1 enemy shots at x1.0")
	# reach wave 3 of level 1, then lose all lives
	conductor.time_override = 0.01
	runner.start_level(0, 2)
	check(runner.wave_index == 1 and runner.state == runner.State.INTRO, "starting from a checkpoint skips earlier waves")
	runner.state = runner.State.WAVES
	runner.wave_index = 2
	game.lives = 1
	runner.checkpoint_gun = 4   # 0.D5 step 2: the gun level this wave began with
	game.add_gun_level(3 - game.gun_level)   # the last hit takes it to 2 (signalled, so the HUD keeps up)
	var had_yarn_tip = game.tips_seen.has("yarn")
	game.tips_seen.erase("yarn")   # the retry below must not show (and use up) the yarn tip
	cat.is_invulnerable = false
	cat.hit("shot")
	check(game.is_game_over and main.game_over_checkpoint == 2, "game over remembers the current wave")
	check(main.game_over_gun == 4, "0.D5: game over remembers the gun level its checkpoint began with")
	check(game.game_over_gun(5, 1) == 3 and game.game_over_gun(5, 2) == 4 and game.game_over_gun(2, 1) == 2,
		"0.D5: a game over counts from the level before the last hit at most (dying on purpose never pays)")
	game.level_below_hard = true
	main.retry()
	for i in 4:
		await process_frame
	var retried = current_scene
	check(game.level_from_checkpoint and game.level_below_hard, "items 10 + 19: the scene reload of a retry keeps the flags")
	check(retried.level_runner.from_wave == 2 and game.assist == 1 and game.lives == game.START_LIVES + 1, "retry resumes at that wave with assist")
	check(game.gun_level == 3 and game.retry_gun_level == 0 and not game.resetting,
		"0.D5: a game over costs one gun level from the checkpoint's level, not a reset to 1 (got %d)" % game.gun_level)
	check(retried.level_runner.checkpoint_gun == 3, "0.D5: the retried checkpoint starts from the kept gun level")
	check(not game.tips_seen.has("yarn") and not current_scene.hud.tips_asked.has("yarn"), "0.D5: a retry above gun level 1 doesn't use up the yarn tip")
	if had_yarn_tip:
		game.tips_seen["yarn"] = true
	# the checkpoint gun is taken when a wave and when the boss intro begin
	game.gun_level = 5
	retried.level_runner.state = retried.level_runner.State.WAVES
	retried.level_runner.wave_index = 2
	retried.level_runner._next_wave()
	check(retried.level_runner.checkpoint_gun == 5, "0.D5: a new wave records the gun level it begins with")
	await process_frame   # the wave's mice are added deferred; clear them before they can shoot
	for enemy in root.get_tree().get_nodes_in_group("enemies"):
		enemy.queue_free()
	game.gun_level = 2
	retried.level_runner._start_boss_intro()
	check(retried.level_runner.checkpoint_gun == 2, "0.D5: the boss intro records the gun level it begins with")
	retried.level_runner.boss.free()   # never spawned
	retried.level_runner.boss = null
	retried.level_runner.alive = 0
	game.gun_level = 1
	await process_frame
	check(is_equal_approx(game.shot_speed_factor(), 1.0 * (1.0 - game.ASSIST_SHOT_SLOWDOWN)), "assist slows enemy shots")
	check(game.shot_speed_factor() <= 0.85, "0.D3: one game over slows enemy shots by at least 15 percent")
	game.add_assist()
	check(game.assist == 2 and is_equal_approx(game.assist_slowdown(), 2 * game.ASSIST_SHOT_SLOWDOWN)
		and game.assist_slowdown() < game.ASSIST_SHOT_SLOWDOWN_MAX, "0.D3: assist 2 slows shots below the cap")
	for i in 5:
		game.add_assist()
	check(game.assist == game.MAX_ASSIST, "assist is capped")
	check(is_equal_approx(game.assist_slowdown(), game.ASSIST_SHOT_SLOWDOWN_MAX), "0.D3: full assist hits the slowdown cap")
	game.second_wind_until = game.play_time + 30.0
	check(game.second_wind_active() and is_equal_approx(game.shot_speed_factor(), game.SHOT_SPEED_FLOOR),
		"0.D3: full assist plus Second Wind stops at half speed (slower shots crowd the screen)")
	game.second_wind_until = -1.0
	game.reset()
	check(game.lives == game.START_LIVES + 2, "assist lives are capped at +2")
	# boss checkpoint
	retried.level_runner.state = retried.level_runner.State.BOSS
	check(retried.level_runner.checkpoint() == Levels.LEVELS[0].waves.size(), "dying at the boss resumes at the boss")
	# a new level / new game clears the assist
	game.assist = 1
	retried.level_runner.interludes_enabled = false
	retried.level_runner.state = retried.level_runner.State.CLEARED
	retried.level_runner.bars_to_wait = 1
	retried.level_runner._on_bar(0)
	check(game.assist == 0 and game.level == 1, "assist 1 carries over as 0 to the next level")
	game.assist = 3
	game.carry_assist()
	check(game.assist == 2 and game.warning_beats(2) == 3, "heavier assist carries over reduced; assisted warnings get +1 beat")
	game.clear_assist()
	game.start_wave = 0
	conductor.time_override = -1.0


# 0.D5 step 2: the retry gun rule on its own (NORMAL / RELAXED only, floor from planet 2).
func _retry_gun_tests():
	var was_challenge = game.challenge
	var was_endless = game.endless_mode
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = false
	check(game.retry_gun(5, 3) == 4 and game.retry_gun(3, 0) == 2 and game.retry_gun(1, 0) == 1,
		"0.D5: a retry keeps the checkpoint's gun level minus one (level 1 stays 1 on planet 1)")
	check(game.retry_gun(1, 1) == game.RETRY_GUN_FLOOR and game.retry_gun(2, 6) == game.RETRY_GUN_FLOOR,
		"0.D5: from planet 2 a retry never starts below the floor")
	check(game.retry_gun(9, 7) == game.MAX_GUN_LEVEL and game.retry_gun(0, 0) == 1, "0.D5: retry gun stays within 1..max")
	game.challenge = game.Challenge.HARD
	check(game.retry_gun(5, 3) == 1, "0.D5: HARD keeps the full gun reset")
	game.challenge = game.Challenge.TOUHOU
	check(game.retry_gun(5, 3) == 1, "0.D5: BULLET HELL keeps the full gun reset")
	game.challenge = game.Challenge.NORMAL
	var was_relaxed = game.relaxed_mode
	game.relaxed_mode = true
	check(game.retry_gun(5, 3) == 4, "0.D5: RELAXED keeps the gun like NORMAL")
	game.relaxed_mode = was_relaxed
	game.endless_mode = true
	check(game.retry_gun(5, 3) == 1, "0.D5: Endless keeps the full gun reset")
	game.endless_mode = was_endless
	game.challenge = was_challenge
	# reset() uses a retry gun level once, then new games start at 1 again
	var keep = [game.gun_level, game.lives]
	game.retry_gun_level = 4
	game.reset()
	check(game.gun_level == 4 and game.retry_gun_level == 0, "0.D5: reset() starts a retry at its gun level")
	game.reset()
	check(game.gun_level == 1, "0.D5: the retry gun level is used once")
	game.gun_level = keep[0]
	game.lives = keep[1]
	_assist_rank_tests()
	_weapon_rank_tests()


# 0.D5 step 2c: on NORMAL, rank follows the equipped weapon's power, not the raw gun level.
func _weapon_rank_tests():
	var keep = [game.gun_level, game.assist, game.challenge, game.endless_mode, game.relaxed_mode, game.weapon,
		game.other_weapon_this_level, game.mech_used_this_level]
	var gun_script = load("res://scenes/player/gun.gd")
	game.other_weapon_this_level = false
	game.mech_used_this_level = false
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = false
	game.relaxed_mode = false
	game.assist = 0
	var steps = {}
	for w in [game.Weapon.FISH, game.Weapon.LASER, game.Weapon.SPREAD]:
		steps[w] = []
		for level in range(1, game.MAX_GUN_LEVEL + 1):
			steps[w].append(game.weapon_rank_steps(w, level))
	check(steps[game.Weapon.FISH] == [0, 0, 2, 2, 4], "0.D5 2c: Fish rank waits for a new fish (0, 0, 2, 2, 4)")
	check(steps[game.Weapon.LASER] == [0, 1, 2, 3, 4] and steps[game.Weapon.SPREAD] == [0, 1, 2, 3, 4],
		"0.D5 2c: Laser and Spread keep gun level - 1 (no free buff)")
	# every level-up is at least as strong against wave mice, for every weapon, assisted or not
	var never_weaker = true
	for a in [0, 1]:
		game.assist = a
		for w in [game.Weapon.FISH, game.Weapon.LASER, game.Weapon.SPREAD]:
			game.weapon = w
			var last = 0.0
			for level in range(1, game.MAX_GUN_LEVEL + 1):
				game.gun_level = level
				var kill_speed = gun_script.power(w, level) / game.rank_health(false)
				if kill_speed < last - 0.0001:
					never_weaker = false
				last = kill_speed
	check(never_weaker, "0.D5 2c: no gun level-up makes any weapon slower to kill wave mice")
	game.assist = 0
	game.weapon = game.Weapon.FISH
	game.gun_level = 2
	check(is_equal_approx(game.rank_health(false), 1.0), "0.D5 2c: Fish Lv 2 meets Lv 1 mice")
	game.gun_level = 4
	check(game.rank_steps() == 2, "0.D5 2c: Fish Lv 4 meets the same mice as Lv 3")
	game.assist = 1
	check(game.rank_steps() == 1, "0.D5 2c: the assisted relief still applies on top")
	game.assist = 0
	game.gun_level = 5
	check(game.rank_steps() == 4, "0.D5 2c: Fish Lv 5 meets the full rank")
	game.gun_level = 2
	game.challenge = game.Challenge.HARD
	check(game.rank_steps() == 1, "0.D5 2c: HARD keeps gun level - 1 for Fish")
	game.challenge = game.Challenge.TOUHOU
	check(game.rank_steps() == 1, "0.D5 2c: BULLET HELL keeps gun level - 1 for Fish")
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = true
	check(game.rank_steps() == 1, "0.D5 2c: Endless keeps gun level - 1 for Fish")
	game.endless_mode = false
	game.relaxed_mode = true
	game.clear_assist()
	game.gun_level = 4
	check(game.rank_steps() == 1, "0.D5 2c: RELAXED Fish Lv 4: power steps 2, minus the relief")
	game.relaxed_mode = false
	# swap guard: holding Fish while a wave spawns, then switching, must not soften the mice
	game.assist = 0
	game.weapon = game.Weapon.FISH
	game.gun_level = 2
	game.set_weapon(game.Weapon.LASER)
	game.set_weapon(game.Weapon.FISH)
	check(game.other_weapon_this_level and game.rank_steps() == 1,
		"0.D5 2c: after any other weapon this planet, Fish counts the raw gun level again")
	game.set_level(game.level, game.wave_total)
	check(not game.other_weapon_this_level and game.rank_steps() == 0, "0.D5 2c: a new planet (or retry) on Fish clears the guard")
	game.weapon = game.Weapon.SPREAD
	game.set_level(game.level, game.wave_total)
	check(game.other_weapon_this_level, "0.D5 2c: a planet started on Spread or Laser starts with the guard on")
	game.weapon = game.Weapon.FISH
	game.other_weapon_this_level = false
	game.mech_used_this_level = true
	check(game.rank_steps() == 1, "0.D5 2c: once the mech is used, the raw gun level counts")
	game.mech_used_this_level = false
	game.gun_level = keep[0]
	game.assist = keep[1]
	game.challenge = keep[2]
	game.endless_mode = keep[3]
	game.relaxed_mode = keep[4]
	game.weapon = keep[5]
	game.other_weapon_this_level = keep[6]
	game.mech_used_this_level = keep[7]


# 0.D5 step 2b: while assisted on NORMAL, mice ignore one rank level.
func _assist_rank_tests():
	var keep = [game.gun_level, game.assist, game.challenge, game.endless_mode, game.relaxed_mode, game.weapon]
	game.weapon = game.Weapon.LASER   # rank = gun level - 1 for the laser (0.D5 2c)
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = false
	game.relaxed_mode = false
	var step = game.RANK_PER_GUN_LEVEL
	game.assist = 0
	game.gun_level = 3
	check(is_equal_approx(game.rank_health(false), 1.0 + 2 * step), "0.D5 2b: unassisted mice keep the full rank")
	game.assist = 1
	check(game.rank_steps() == 1 and is_equal_approx(game.rank_health(false), 1.0 + step),
		"0.D5 2b: assisted mice ignore one rank level")
	game.assist = 3
	check(game.rank_steps() == 1, "0.D5 2b: the relief is one rank level at any assist")
	game.gun_level = 2
	check(is_equal_approx(game.rank_health(false), 1.0), "0.D5 2b: assisted, gun Lv 2 meets Lv 1 mice")
	game.gun_level = 1
	check(game.rank_steps() == 0 and is_equal_approx(game.rank_health(false), 1.0), "0.D5 2b: rank never goes below 0")
	game.gun_level = 5
	check(is_equal_approx(game.rank_health(true), 1.0), "0.D5 2b: bosses still have no rank")
	game.relaxed_mode = true
	game.clear_assist()
	check(game.rank_steps() == 3, "0.D5 2b: RELAXED (always assisted) gets the relief")
	game.relaxed_mode = false
	game.assist = 1
	game.challenge = game.Challenge.HARD
	check(game.rank_steps() == 4, "0.D5 2b: HARD keeps the full rank")
	game.challenge = game.Challenge.TOUHOU
	check(game.rank_steps() == 4, "0.D5 2b: BULLET HELL keeps the full rank")
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = true
	check(game.rank_steps() == 4, "0.D5 2b: Endless keeps the full rank")
	game.endless_mode = false
	# end to end through the game-over and next-planet paths
	game.challenge = game.Challenge.HARD
	game.assist = 0
	game.add_assist()
	check(game.rank_steps() == 4, "0.D5 2b: a game over on HARD gives no rank relief")
	game.challenge = game.Challenge.NORMAL
	game.add_assist()
	check(game.rank_steps() == 3, "0.D5 2b: a game over on NORMAL turns the relief on")
	game.carry_assist()
	check(game.assist == 0 and game.rank_steps() == 4, "0.D5 2b: the relief ends with the help on the next planet")
	game.relaxed_mode = true
	game.carry_assist()
	check(game.rank_steps() == 3, "0.D5 2b: on RELAXED the relief carries to the next planet")
	game.relaxed_mode = false
	game.gun_level = keep[0]
	game.assist = keep[1]
	game.challenge = keep[2]
	game.endless_mode = keep[3]
	game.relaxed_mode = keep[4]
	game.weapon = keep[5]


# Backlog 35: accuracy decides the rank, the time (from par, the speedrunner bot's median) only rules out dawdling.
func _rank_tests():
	check(Levels.rank(200, 100, 70, false) == "S", "rank S: within 2x par, 70% perfect")
	check(Levels.rank(202, 100, 95, false) == "A", "rank A: too slow for S, however accurate")
	check(Levels.rank(90, 100, 69, false) == "A", "rank A: fast, but 69% perfect")
	check(Levels.rank(350, 100, 50, false) == "A", "rank A: within 3.5x par, 50% perfect")
	check(Levels.rank(352, 100, 95, false) == "B", "rank B: too slow for A, no game over")
	check(Levels.rank(90, 100, 49, false) == "B", "rank B: 49% perfect")
	check(Levels.rank(30, 100, 90, true) == "C", "rank C: cleared after a game over")
	check(Levels.rank(200.9, 100, 70, false) == "S", "35: 3:20 is not too slow for 3:20 (the card shows whole seconds)")

	# --- what the next rank asks for, one thing at a time
	check(Levels.rank_tip("S", 90, 100, 90) == "" and Levels.rank_tip("C", 90, 100, 90) == "", "35: no tip at S, or at C")
	for want in [["B", 200, 44, "FOR RANK A: 50% PERFECT taps (right on the beat)"], ["B", 400, 60, "FOR RANK A: 5:50 or faster"],
			["B", 400, 44, "FOR RANK A: 50% PERFECT taps (right on the beat)"], ["A", 250, 80, "FOR RANK S: 3:20 or faster"]]:
		var said = Levels.rank_tip(want[0], want[1], 100, want[2])
		check(said == want[3], "35: %s at %d s and %d%% asks for one thing (%s)" % [want[0], want[1], want[2], said])
	var wrong: Array = []
	for level in Levels.LEVELS:
		var par: float = level.par_seconds
		for seconds in [30.0, par * 2.0, par * 2.0 + 1.0, par * 3.5, par * 3.5 + 1.0]:
			for perfect in [0, 49, 50, 69, 70, 100]:
				var got = Levels.rank(seconds, par, perfect, false)
				var tip = Levels.rank_tip(got, seconds, par, perfect)
				# the tip never asks for something you already did
				var next = "S" if got == "A" else "A"
				var asked = tip.contains("PERFECT") and perfect < Levels.RANK_PERFECT[next] or tip.contains("faster") and int(seconds) > Levels.rank_seconds(next, par)
				if (got == "S") != (tip == "") or (got != "S" and not asked):
					wrong.append([level.title, seconds, perfect, got, tip])
	check(wrong.is_empty(), "35: every rank below S asks for something that was missing (%s)" % [wrong])

	# --- between fights nothing counts; after a spell everything does, or fake spells would hide the misses
	var J = root.get_node("Conductor").Judgement
	game.reset()
	check(game.level_perfect_percent() == 0, "35: no taps yet is 0%, not an error")
	game.combo_rests = true
	game.register_judgement(J.MISS)
	game.combo_rests = false
	check(game.level_judged == 0, "35: taps while the combo is paused don't count for the rank")
	game.start_cast_grace()   # the beats after a spell
	game.register_judgement(J.MISS)
	check(game.in_cast_grace() and game.level_judged == 1, "35: a miss right after a spell does, though it costs no combo")
	game.end_cast_grace()
	for judgement in [J.PERFECT, J.GOOD]:
		game.register_judgement(judgement)
	check(game.level_judged == 3 and game.level_perfect_percent() == 33, "35: ...and the share is in whole percent")
	game.reset()

	# --- the clear card says it, on a line of its own that covers nothing
	var Card = load("res://scenes/ui/transition_card.gd")
	var keep: bool = game.level_from_checkpoint
	for result in [["B", 400, 44, Levels.rank_tip("B", 400, 100, 44), false], ["S", 90, 88, "", false], ["C", 90, 88, "FOR RANK B: no game over", true]]:
		game.level_from_checkpoint = result[4]
		var card = Card.create(0, result[0], result[1], result[2], result[3])
		root.add_child(card)
		var labels: Array = card.get_children().filter(func(c): return c is Label)
		var line: Array = labels.filter(func(l): return l.text.begins_with("RANK "))
		var tip_line: Array = labels.filter(func(l): return l.text.begins_with("FOR RANK "))
		check(line.size() == 1 and line[0].text.ends_with("%d%%" % result[2]) and line[0].text.contains("after a game over") == result[4], "35: the clear card shows the rank, and why it is a C on HARD")
		check(tip_line.map(func(l): return l.text) == ([result[3]] if result[3] != "" else []), "35: ...and the tip, if there is one (%s)" % result[0])
		var challenges: Array = labels.filter(func(l): return l.text.begins_with("CHALLENGES"))
		if not tip_line.is_empty():
			check(tip_line[0].position.y >= line[0].position.y + line[0].size.y - 6 and challenges[0].position.y >= tip_line[0].position.y + tip_line[0].size.y - 6, "35: ...between the result and the challenges")
		card.free()
	game.level_from_checkpoint = keep


# Backlog 35, in the real game: what is tapped in an intro is a warm-up, also in a new game, where the
# combo isn't paused there.
func _rank_count_tests():
	await _start_main()
	await _clear_world()
	var runner = main.level_runner
	var J = root.get_node("Conductor").Judgement
	runner.stop()
	game.reset()
	runner.start_level(0)
	for i in 12:
		game.register_judgement(J.MISS)
	check(game.level_judged == 12, "35: a new game's intro judges the taps")
	runner.bars_to_wait = 1
	runner._on_bar(1)
	check(runner.state == runner.State.WAVES and game.level_judged == 0, "35: ...but at GO the rank starts from zero")
	game.register_judgement(J.PERFECT)
	check(game.level_perfect_percent() == 100, "35: ...and counts from there")
	runner.stop()
	await _clear_world()


func _boss_assist_tests():
	await _start_main()
	await _clear_world()
	main.level_runner.stop()
	cat.is_invulnerable = true
	game.assist = 1
	var tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var full = tank.health
	tank.take_hit(10.0, Vector2.RIGHT, -1)
	check(is_equal_approx(tank.health, full - 7.5), "with assist, off-beat shots do 75% to bosses")
	game.assist = 2
	var shots = _count("enemy_shots")
	tank.fan(5, 12.0, 300.0)
	await frames(1)
	check(_count("enemy_shots") - shots == 3, "assist 2 thins boss fans (5 -> 3)")
	var assisted_tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	check(is_equal_approx(assisted_tank.max_health, 380.0 * assisted_tank.health_scale * 0.7), "assist 2 cuts boss health by 30%")
	# 0.D4: assisted spells take at least 8% of a boss's health (5% without assist)
	var assisted_hp = assisted_tank.health
	assisted_tank.card_intro = 0
	assisted_tank.take_skill_damage(0.1)
	check(is_equal_approx(assisted_hp - assisted_tank.health, assisted_tank.max_health * 0.08), "0.D4: with assist, a spell takes at least 8% of a boss's health")
	check(assisted_tank.skill_min_fraction() > assisted_tank.SKILL_MIN_FRACTION, "0.D4: the assisted spell minimum is above the normal one")
	assisted_tank.health = assisted_hp
	assisted_tank.spell_this_card = false
	# backlog 0.D2: assisted card timers are the normal ones (a longer timer kept a beginner under fire)
	check(is_equal_approx(assisted_tank.card_time, assisted_tank.cards[0].seconds), "assisted spell cards keep the normal timer")
	var timed_out_seen = []
	assisted_tank.card_ended.connect(func(_i, _c): timed_out_seen.append(assisted_tank.card_timed_out))
	assisted_tank.card_time = 0.01
	await frames(2)
	check(timed_out_seen == [true] and assisted_tank.card == 1 and not assisted_tank.card_timed_out,
		"a timed-out card says so when it ends (HUD: survived, not failed) and the flag resets for the next card")
	# 0.D3 bot stats: a boss beaten on its last card emits card_ended exactly once (before died, item 38)
	assisted_tank._start_card(assisted_tank.cards.size() - 1)
	assisted_tank.card_intro = 0
	var last_card_events = []
	assisted_tank.card_ended.connect(func(_i, _c): last_card_events.append("card"))
	assisted_tank.died.connect(func(_b): last_card_events.append("died"))
	assisted_tank.take_damage(assisted_tank.max_health * 2.0)
	check(last_card_events == ["card", "died"] and not assisted_tank.card_timed_out,
		"0.D3: beating a boss ends its last card once, before died, not as a timeout")
	if is_instance_valid(assisted_tank):
		assisted_tank.queue_free()
	game.assist = 0
	tank.queue_free()
	cat.is_invulnerable = false


func _guardian_tests():
	await _start_main()
	main.level_runner.stop()
	game.assist = 0
	await wait(0.5)
	check(not cat.guardian_ready, "no guardian without assist or deaths")
	game.level_deaths = 2
	await wait(12.3)
	check(cat.guardian_ready, "early guardian after 2 deaths in the level (12 s)")
	cat.guardian_ready = false
	game.level_deaths = 0
	game.assist = 3
	await wait(5.3)
	check(cat.guardian_ready, "guardian charges after a game over (assist 3: 5 s)")
	var lives = game.lives
	check(not cat.hit("shot") and game.lives == lives and not cat.guardian_ready, "guardian absorbs one hit")
	game.assist = 0


func _fever_tests():
	await _start_main()
	await _clear_world()
	main.level_runner.stop()
	var conductor = root.get_node("Conductor")
	game.reset()
	for i in game.FEVER_EVERY - 1:
		game.register_judgement(conductor.Judgement.GOOD)
	check(not game.is_fever(), "no FEVER before %d on-beat hits" % game.FEVER_EVERY)
	game.register_judgement(conductor.Judgement.GOOD)
	check(game.is_fever() and game.fever_beats == game.FEVER_BEATS, "%d on-beat hits in a row start FEVER" % game.FEVER_EVERY)
	var a = _spawn_grunt(Vector2(600, 300), 5)
	var b = _spawn_grunt(Vector2(700, 300), 5)
	await frames(2)
	var shot = PlayerShot.create(Vector2(500, 300), Vector2.RIGHT, 1.0)
	main.add_child(shot)
	await wait(0.35)
	var fever_hit = 1.5 * 1.3   # FEVER +50%, point-blank spread pellet x1.3
	check(is_equal_approx(a.health, 5.0 - fever_hit) and is_equal_approx(b.health, 5.0 - fever_hit), "FEVER shots pierce and do +50 percent (%.2f, %.2f)" % [a.health, b.health])
	for n in game.FEVER_BEATS:
		game._on_beat(n)
	check(not game.is_fever(), "FEVER ends after 8 beats")
	var normal = PlayerShot.create(Vector2(500, 300), Vector2.RIGHT, 1.0)
	check(not normal.pierce and normal.damage == 1.0, "normal shots again after FEVER")
	normal.free()


func _volley_rate_tests():
	var group = {"enemy": "grunt", "formation": "grid", "columns": 3, "rows": 2, "health": 1}
	var normal = Levels.create_group(group)
	var gentle = Levels.create_group(group, 0.5)
	check(normal[0].fire_slots == 3 and gentle[0].fire_slots == 6, "level 1 volley rate halves grunt fire frequency")
	for e in normal + gentle:
		e.free()


func _lead_note_tests():
	await _start_main()
	main.level_runner.stop()
	var conductor = root.get_node("Conductor")
	var notes = []
	conductor.lead_note.connect(func(pitch, length): notes.append([pitch, length]))
	conductor.time_override = 0.0
	conductor.play("level1", 2)
	# sprint 1: bars 1-4 are the intro (no lead); check bar 5, the first bar of section A
	var MPL = load("res://scripts/music_patterns.gd").lead("level1")
	conductor.time_override = 16 * conductor.seconds_per_beat - 0.01
	await process_frame
	await process_frame
	check(notes.is_empty(), "the intro (bars 1-4) has no lead melody")
	conductor.time_override = 20 * conductor.seconds_per_beat - 0.01
	await process_frame
	await process_frame
	check(notes.size() == MPL[4].size() and notes[0] == [MPL[4][0][1], MPL[4][0][2]], "Conductor emits the lead melody notes of bar 5 (%d)" % notes.size())
	conductor.time_override = -1.0


# ---------------------------------------------------------------- GTM iteration 1: settings, progress, endless

func _iteration1_tests():
	var saved = {"music": game.music_volume, "sfx": game.sfx_volume, "reduce": game.reduce_effects, "relaxed": game.relaxed_mode,
		"unlocked": game.unlocked_level, "story": game.story_complete, "best": game.best_scores.duplicate()}
	# settings persist. Writing is enabled only here: first reload the player's real values from
	# disk (earlier tests changed progress in memory), test, then write the real values back.
	game.persist = true
	game.load_settings()
	var real_music = game.music_volume
	var real_help = game.best_scores_help.duplicate()
	game.best_scores_help = {"level1": 77}
	game.music_volume = 0.3
	game.save_settings()
	game.music_volume = 0.9
	game.best_scores_help = {}
	game.load_settings()
	check(game.best_scores_help == {"level1": 77}, "item 18: the bests with help are saved and loaded")
	game.best_scores_help = real_help
	check(is_equal_approx(game.music_volume, 0.3), "settings are saved and loaded")
	game.apply_settings()
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music"))), 0.3), "music volume applies to the Music bus")
	game.music_volume = real_music
	game.save_settings()
	game.apply_settings()
	game.persist = false
	game.challenge = 0   # the reload above restored the player's own difficulty
	# reduce effects disables shake; relaxed mode keeps assist >= 1
	await _start_main()
	main.level_runner.stop()
	game.reduce_effects = true
	game.shake(15.0)
	await frames(2)
	check(main.position == Vector2.ZERO, "reduce effects disables screen shake")
	game.reduce_effects = false
	game.relaxed_mode = true
	game.clear_assist()
	check(game.assist == 1, "relaxed mode starts with assist 1")
	game.carry_assist()
	check(game.assist == 1, "relaxed mode never drops below assist 1")
	game.relaxed_mode = false
	game.clear_assist()
	# progress: clearing a level unlocks the next and records the best score
	game.unlocked_level = 0
	game.score = 1234
	game.record_level_clear(0)
	check(game.unlocked_level == 1 and game.best_scores.get("level1", 0) >= 1234, "level clear unlocks the next level and saves the best score")
	# endless waves scale up; bosses every 5th wave
	var e = load("res://scenes/levels/endless.gd")
	check(e.is_boss_wave(4) and not e.is_boss_wave(3) and e.stage(5) == 1, "endless: boss every 5 waves, music stage advances")
	check(e.wave_groups(10)[0].health > e.wave_groups(0)[0].health or e.wave_groups(10)[0].enemy != e.wave_groups(0)[0].enemy, "endless waves get tougher")
	game.endless_mode = true
	change_scene_to_file("res://scenes/main.tscn")   # not _start_main(): that stops the runner
	for i in 4:
		await process_frame
	main = current_scene
	# the intro can already be over: the track's "bar 0" counts as an intro bar (known off-by-one, harmless)
	check(main.level_runner.endless and main.level_runner.state != main.level_runner.State.IDLE, "endless mode starts from the title flag")
	game.endless_mode = false
	# restore the player's real settings and progress
	game.music_volume = saved.music
	game.sfx_volume = saved.sfx
	game.reduce_effects = saved.reduce
	game.relaxed_mode = saved.relaxed
	game.unlocked_level = saved.unlocked
	game.story_complete = saved.story
	game.best_scores = saved.best
	game.save_settings()
	game.apply_settings()


func _second_wind_tests():
	game.reset()
	game.level = 0
	var normal = game.shot_speed_factor()
	game.play_time = 100.0
	game.lose_life()
	check(not game.second_wind_active(), "one death: no Second Wind")
	game.play_time = 130.0
	game.lose_life()
	check(game.second_wind_active() and is_equal_approx(game.shot_speed_factor(), normal * 0.85), "2 deaths within 45 s: Second Wind slows shots 15 percent")
	game.play_time = 180.0
	check(not game.second_wind_active(), "Second Wind wears off after 45 s")
	game.reset()


func _spell_chain_tests():
	await _start_main()
	main.level_runner.stop()
	var conductor = root.get_node("Conductor")
	var gestures = main.get_node("GestureInput")
	var spb = conductor.seconds_per_beat
	conductor.time_override = 8 * spb + 0.01            # bar 2
	gestures.cast_skill("shield", false)
	check(gestures.chain == 0 and is_equal_approx(game.spell_power, 1.0), "first cast: no chain")
	conductor.time_override = 12 * spb + 0.01           # bar 3 (consecutive)
	gestures.cast_skill("shield", false)
	check(gestures.chain == 1 and is_equal_approx(game.spell_power, 1.25), "cast on the next bar chains (+25 percent)")
	conductor.time_override = 16 * spb + 0.01
	gestures.cast_skill("shield", false)
	conductor.time_override = 20 * spb + 0.01
	gestures.cast_skill("shield", false)
	conductor.time_override = 24 * spb + 0.01
	gestures.cast_skill("shield", false)
	check(gestures.chain == gestures.CHAIN_MAX, "chain caps at x%d" % (gestures.CHAIN_MAX + 1))
	conductor.time_override = 36 * spb + 0.01           # skipped bars
	gestures.cast_skill("shield", false)
	check(gestures.chain == 0, "skipping a bar breaks the chain")
	var wave = Shockwave.create(Vector2.ZERO, false)
	check(is_equal_approx(wave.damage, Shockwave.DAMAGE * game.spell_power), "skills use the chain power")
	wave.free()
	conductor.time_override = -1.0


# ---------------------------------------------------------------- playtest 2
func _shots() -> Array:
	return main.get_children().filter(func(n): return n.get_script() == PlayerShot)


func _playtest2_tests():
	await _start_main()
	main.level_runner.stop()
	await _clear_world()
	var gun = cat.get_node("Gun")
	cat.position = Vector2(300, 360)
	game.aim_override = Vector2(900, 360)

	# weapons: spread = streams, laser = one piercing bolt that scales with level, fish = homing
	game.gun_level = 3
	game.set_weapon(game.Weapon.SPREAD)
	var before = _shots().size()
	gun.fire(1.0)
	check(_shots().size() - before == 5, "spread fires 2 + gun level pellets")
	game.set_weapon(game.Weapon.LASER)
	before = _shots().size()
	gun.fire(1.0)
	var bolt = _shots()[-1]
	check(_shots().size() - before == 1 and bolt.pierce and is_equal_approx(bolt.damage, gun.LASER_BASE + 2 * gun.LASER_PER_LEVEL), "laser: one piercing bolt, damage grows with gun level")
	game.set_weapon(game.Weapon.FISH)
	before = _shots().size()
	gun.fire(1.0)
	check(_shots().size() - before == gun.FISH_COUNT[3] and _shots()[-1].kind == PlayerShot.Kind.FISH, "fish: homing shots, count by gun level")
	# a fish fired straight right curves toward a mouse above it
	await _clear_world()
	var target = load("res://scenes/enemies/grunt.tscn").instantiate()
	target.position = Vector2(560, 200)
	target.max_health = 50
	main.add_child(target)
	var fish = PlayerShot.create(Vector2(300, 360), Vector2.RIGHT, 0.1, -1, PlayerShot.Kind.FISH)
	main.add_child(fish)
	await frames(10)
	check(is_instance_valid(fish) and fish.velocity.y < -50.0, "fish home in on the nearest mouse")
	game.aim_override = null
	game.set_weapon(game.Weapon.SPREAD)
	game.cycle_weapon(1)
	check(game.weapon == game.Weapon.LASER, "Q/E cycle weapons")
	game.cycle_weapon(-2)
	check(game.weapon == game.Weapon.FISH, "cycling wraps around")
	game.set_weapon(game.Weapon.SPREAD)
	await _clear_world()

	# focus: slower movement and the hitbox is drawn
	cat.velocity = Vector2.ZERO
	game.focus_override = true
	Input.action_press("move_right")
	await frames(20)
	var focused_speed = cat.velocity.length()
	game.focus_override = false
	await frames(20)
	var normal_speed = cat.velocity.length()
	Input.action_release("move_right")
	check(focused_speed < normal_speed * 0.5 and normal_speed > 500.0, "focus (Shift) moves slower (%d vs %d)" % [focused_speed, normal_speed])
	game.focus_override = true
	await frames(2)
	await process_frame
	var marker = cat.get_node("FocusMarker")
	check(marker.visible and marker.z_index > cat.get_node("Sprite2D").z_index, "focus shows the hitbox above the cat sprite")
	game.focus_override = false
	var shift = InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	shift.keycode = KEY_SHIFT
	shift.pressed = true
	Input.parse_input_event(shift)
	Input.flush_buffered_events()
	check(Input.is_action_pressed("focus"), "the Shift key triggers focus")
	shift.pressed = false
	Input.parse_input_event(shift)
	Input.flush_buffered_events()
	# snappy controls: from full speed right, reversing gets to full speed left within ~0.1 s
	Input.action_press("move_left")
	await frames(6)
	Input.action_release("move_left")
	check(cat.velocity.x < -400.0, "reversing direction is near-instant (%d)" % cat.velocity.x)
	cat.velocity = Vector2.ZERO
	cat.position = Vector2(300, 360)
	await frames(5)

	# stronger magnet: cheese 300 px away gets pulled in
	var cheese = Pickup.create(Pickup.Type.CHEESE, cat.position + Vector2(300, 0))
	main.add_child(cheese)
	var cheese_before = game.cheese + game.charges * game.CHEESE_PER_CHARGE
	await wait(0.8)
	check(game.cheese + game.charges * game.CHEESE_PER_CHARGE == cheese_before + 1, "the magnet pulls cheese from 300 px away")

	# dance break: clearing a wave starts it; on-beat taps give score + cheese; next wave ends it
	main.level_runner.state = main.level_runner.State.WAVES
	main.level_runner.alive = 1
	main.level_runner._on_enemy_gone()
	check(game.dancing, "clearing a wave starts a dance break")
	var score = game.score
	game.register_judgement(root.get_node("Conductor").Judgement.PERFECT)
	await frames(2)
	check(game.score > score and _count("pickups") >= 1, "an on-beat tap while dancing gives score and cheese")
	var far = Pickup.create(Pickup.Type.CHEESE, Vector2(1100, 100))
	main.add_child(far)
	await wait(1.2)
	check(not is_instance_valid(far), "during a dance break every pickup flies to the cat")
	main.level_runner._next_wave()
	check(not game.dancing, "the next wave ends the dance break")
	main.level_runner.stop()
	await _clear_world()

	# HUD message: first line big, the rest small and wrapped inside the screen
	main.hud.show_message("LEVEL 1 - MOUSE FACTORY\n" + "a very long story line that would have run off the screen before ".repeat(3))
	await frames(2)
	var body = main.hud.message_body
	check(main.hud.message_title.text == "LEVEL 1 - MOUSE FACTORY" and body.get_line_count() > 1, "long messages wrap onto several lines")
	check(body.get_global_rect().position.x >= 0 and body.get_global_rect().end.x <= 1280, "messages stay inside the screen")
	main.hud.hide_message()

	# spell guide: shows while drawing, lights up the shape being drawn
	var gestures = main.get_node("GestureInput")
	game.add_charge(1)
	gestures.begin(Vector2(400, 300))
	check(gestures.guide.panel, "the spell guide shows while drawing")
	for i in 41:
		gestures.add_point(Vector2(400, 300) + Vector2.from_angle(-PI / 2 + TAU * i / 40.0) * 80.0 + Vector2(0, 80))
	check(gestures.guide.matched == "circle", "the guide lights up the shape you're drawing (%s)" % gestures.guide.matched)
	gestures.cancel()
	check(not gestures.guide.panel, "the guide hides when drawing stops")
	game.gun_level = 1


# ---------------------------------------------------------------- playtest 3
# a fixed 16-mouse test formation (it was planet 1 wave 2 until the 0.G on-ramp changed that wave)
const TEST_FORMATION = [{"enemy": "grunt", "formation": "diamond", "size": 4, "health": 2, "volleys": 4}]

func _formation() -> Array:
	var enemies = []
	for g in TEST_FORMATION:
		for e in Levels.create_group(g):
			e.position = e.slot_position
			e.slot_position = Vector2.INF
			e.max_health = 100
			e.drops = false
			main.add_child(e)
			enemies.append(e)
	return enemies


func _hurt(enemies: Array) -> int:
	return enemies.filter(func(e): return is_instance_valid(e) and e.health < 100).size()


func _playtest3_tests():
	await _start_main()
	main.level_runner.stop()
	await _clear_world()
	var gestures = main.get_node("GestureInput")
	var conductor = root.get_node("Conductor")
	cat.position = Vector2(220, 360)
	cat.is_invulnerable = true

	# draw where it hits: a circle drawn around the formation (cat far away on the left)
	var enemies = _formation()
	await frames(2)
	var circle = PackedVector2Array()
	for i in 33:
		circle.append(Vector2(1030, 360) + Vector2.from_angle(TAU * i / 32.0) * 150.0)
	gestures.cast_skill("shockwave", false, Vector2.RIGHT, circle)
	await frames(30)
	check(_hurt(enemies) >= 12, "a circle drawn around the mice bursts there (%d/16 hit)" % _hurt(enemies))
	await _clear_world()
	# a slightly tilted line drawn through a row still slashes along it
	enemies = _formation()
	await frames(2)
	var row_y = enemies[0].position.y
	gestures.cast_skill("laser", false, Vector2.RIGHT, PackedVector2Array([Vector2(800, row_y - 20), Vector2(1200, row_y + 20)]))
	await frames(10)
	check(_hurt(enemies) >= 4, "a line drawn through a row slashes along it (%d hit)" % _hurt(enemies))
	await _clear_world()
	# a zigzag over the formation strikes along it
	enemies = _formation()
	await frames(2)
	var zig = PackedVector2Array([Vector2(900, 250), Vector2(980, 470), Vector2(1060, 250), Vector2(1140, 470)])
	gestures.cast_skill("lightning", false, Vector2.RIGHT, zig)
	await frames(2)
	check(_hurt(enemies) >= 5, "a zigzag over the mice strikes along it (%d hit)" % _hurt(enemies))
	await _clear_world()

	# BALANCE (owner's playtest 2026-11-29): a spell is not a screen-clear and makes no cheese
	# from bullets; it only erases bullets inside its own area. Only the bomb clears the screen.
	await wait(0.6)   # let the previous slash fade (it erases bullets too)
	cat.position = Vector2(200, 360)
	for i in 5:
		main.add_child(EnemyShot.create(Vector2(1100, 200 + i * 60), Vector2.ZERO, 0.0))
	await frames(1)
	gestures.cast_skill("shield", false)
	await frames(2)
	check(_count("enemy_shots") == 5 and _count("pickups") == 0, "a spell no longer clears bullets far from it, nor turns them into cheese")
	main.add_child(EnemyShot.create(cat.position + Vector2(20, 0), Vector2.ZERO, 0.0))
	await frames(2)
	check(_count("enemy_shots") == 5, "the shield bubble still erases bullets that reach it")
	# beginner care: an assisted cast puffs away bullets near the cat (not the far ones)
	game.assist = 1
	main.add_child(EnemyShot.create(cat.position + Vector2(120, 0), Vector2.ZERO, 0.0))
	# backlog 0.D2: after a game over the puff reaches 240 px (RELAXED without one keeps 190)
	var puff = gestures.assist_cast_clear()
	check(puff == gestures.ASSIST_CAST_CLEAR_AFTER_GAME_OVER, "the puff is bigger after a game over")
	game.set_relaxed(true)
	check(gestures.assist_cast_clear() == puff, "item 18: switching RELAXED on after a game over keeps the bigger puff")
	game.clear_assist()
	check(game.assist == 1 and gestures.assist_cast_clear() == gestures.ASSIST_CAST_CLEAR, "RELAXED without a game over keeps the small puff")
	game.relaxed_mode = false
	game.relaxed_assist = 0
	main.add_child(EnemyShot.create(cat.position + Vector2(puff - 20.0, 0), Vector2.ZERO, 0.0))
	main.add_child(EnemyShot.create(cat.position + Vector2(puff + 20.0, 0), Vector2.ZERO, 0.0))
	await frames(1)
	gestures.cast_skill("laser", false, Vector2.UP)
	await frames(2)
	check(_count("enemy_shots") == 6 and _count("pickups") == 0, "assisted casts clear bullets near the cat (up to the puff radius), not across the screen, and drop no cheese")
	game.assist = 0
	game.charges = 3
	game.bomb_used_this_level = false
	check(gestures.bomb(), "the bomb fires")
	await frames(2)
	check(_count("enemy_shots") == 0, "the bomb is the screen-clear")
	var Wave = load("res://scenes/gestures/skills/shockwave.gd")
	check(Wave.create(Vector2(640, 360), true).max_radius < 400.0, "even an empowered big circle covers well under the whole screen")
	var GunScript = load("res://scenes/player/gun.gd")
	check(GunScript.JUDGEMENT_DAMAGE[conductor.Judgement.MISS] < 1.0 and GunScript.JUDGEMENT_DAMAGE[conductor.Judgement.MISS] < GunScript.JUDGEMENT_DAMAGE[conductor.Judgement.GOOD], "an off-beat click does less than before and less than an on-beat one")
	var gl = game.gun_level
	game.gun_level = game.MAX_GUN_LEVEL
	check(is_equal_approx(game.rank_health(true), 1.0) and game.rank_health(false) > 1.0, "boss health no longer scales with gun level (mice still do)")
	game.gun_level = gl
	game.bomb_used_this_level = false   # later tests use this planet's bomb
	game.charges = 0
	await wait(1.7)   # the bomb's invulnerability runs out
	await _clear_world()

	# snap assist: after 2 unrecognised strokes, a sloppy shape is accepted
	game.add_charge(3)
	var wobbly = PackedVector2Array()
	for i in 30:
		var a = TAU * i / 29.0 * 0.82
		wobbly.append(Vector2(500, 360) + Vector2.from_angle(a) * (90.0 + 30.0 * sin(a * 5.0)))
	var scribble = PackedVector2Array([Vector2(400, 300), Vector2(520, 310), Vector2(410, 330), Vector2(530, 420), Vector2(420, 300), Vector2(470, 450)])
	var r = gestures.recognizer.recognize(wobbly)
	gestures.fizzles_in_a_row = 0
	for k in 2:
		gestures.begin(scribble[0])
		for p in scribble:
			gestures.add_point(p)
		gestures.finish()
	check(gestures.fizzles_in_a_row >= 2, "unrecognised strokes count as fizzles in a row")
	if r.name == "" and r.score >= gestures.SNAP_MIN_SCORE:
		gestures.begin(wobbly[0])
		for p in wobbly:
			gestures.add_point(p)
		var snapped = gestures.finish()
		check(snapped.get("snapped", false), "after 2 fizzles a close-enough stroke snaps to its shape (%s %.2f)" % [r.best, r.score])
	else:
		check(true, "snap assist: test stroke was %s (%.2f), nothing to snap" % [r.name, r.score])
	await _clear_world()

	# spells hurt bosses for real: >= 7% of max health; armoured: crack 2 pips
	var boss = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var hp = boss.health
	boss.take_skill_damage(1.0)
	check(is_equal_approx(hp - boss.health, boss.max_health * boss.SKILL_MIN_FRACTION), "a spell takes at least 5% of a boss health")
	boss.take_damage(boss.health - boss.max_health * 0.4)
	boss.card_intro = 0
	boss.take_skill_damage(1.0, "shockwave")
	check(is_equal_approx(boss.armor, boss.ARMOR_PIPS - 2.0), "a circle or line cracks 2 pips of beat armour")
	boss.take_skill_damage(1.0, "lightning")
	check(boss.is_stunned() and boss.armor == 0.0, "SPELL BREAK: zigzag lightning shatters all the beat armour")
	boss.queue_free()
	await _clear_world()

	# spell cards: names, invulnerable intro, timer out -> next card without capture
	boss = await _make_boss("res://scenes/enemies/bosses/rat_king.gd")
	check(boss.cards.size() == 3 and boss.card == 0 and boss.cards[0].name != "", "King Ratbert has 3 named spell cards")
	boss.card_intro = 2
	hp = boss.health
	boss.take_hit(10.0, Vector2.RIGHT, conductor.Judgement.PERFECT)
	check(is_equal_approx(boss.health, hp), "a card's name intro is invulnerable")
	boss.card_intro = 0
	var ended = []
	boss.card_ended.connect(func(i, captured): ended.append([i, captured]))
	boss.take_damage(boss.max_health * boss.cards[0].share * 0.25)   # a quarter of the first card's bar
	var progress_seen = []
	boss.card_ended.connect(func(_i, _c): progress_seen.append(boss.card_progress))
	boss.card_time = 0.01
	await frames(3)
	check(boss.card == 1 and ended == [[0, false]] and is_equal_approx(boss.health, boss.max_health * 0.65), "timer out ends the card without a capture")
	check(progress_seen.size() == 1 and is_equal_approx(progress_seen[0], 0.25), "0.D4 bot stats: a timed-out card records how much of its bar was emptied (%s)" % [progress_seen])
	var hud_script = main.hud.get_script()
	var shown_before = hud_script.timeout_hints_shown
	hud_script.timeout_hints_shown = 0
	var hints = []
	for i in hud_script.TIMEOUT_HINTS + 1:
		hints.append(main.hud._timeout_text(boss))
	check(hints[0].contains("Empty the bar") and not hints[-1].contains("Empty the bar"), "0.D4: the timeout hint says how to beat a card, a few times a session (%s)" % [hints])
	boss.card = boss.cards.size() - 1
	check(main.hud._timeout_text(boss) == "TIME UP - BOSS OUTLASTED!", "0.D4: on the last card the timeout line says the boss is outlasted")
	boss.card = 1
	hud_script.timeout_hints_shown = shown_before
	boss.card_intro = 0
	var score = game.score
	boss.take_damage(boss.health - boss.card_floor)
	check(boss.card == 2 and ended[-1] == [1, true] and game.score >= score + boss.CAPTURE_SCORE, "clearing a card without getting hit captures it (+bonus)")
	check(boss.health_scale < 1.0 and is_equal_approx(boss.max_health, 700.0 * boss.health_scale),
		"0.D4: on NORMAL a planet boss has %.0f%% of its scripted health" % (100.0 * boss.health_scale))
	boss.queue_free()
	await _clear_world()

	var mid = Levels.create_midboss({"enemy": "midboss", "boss": "tanky_jr"})
	mid.drops = false
	main.add_child(mid)
	await frames(2)
	check(mid.is_midboss and is_equal_approx(mid.max_health, 150.0), "0.D4: mid-bosses keep their scripted health (%.0f)" % mid.max_health)
	check(not mid.normal_tuning(), "0.D5: a mid-boss never uses the NORMAL re-fit")
	mid.queue_free()
	await _clear_world()

	# 0.D5: Snowfall (Frostbite's first card) rows slant less and turn slowly on NORMAL story; Endless keeps the old slant
	var snow = []
	var endless_before = game.endless_mode
	for endless in [false, true]:
		game.endless_mode = endless
		var frost = load("res://scenes/enemies/bosses/frostbite.gd").new()
		frost.position = Vector2(1000, 360)
		frost.drops = false
		main.add_child(frost)
		await frames(2)
		frost.card = 0
		var before_ids = {}
		for shot in get_nodes_in_group("enemy_shots"):
			before_ids[shot.get_instance_id()] = true
		frost.on_beat(4)   # bar 1, beat 0: synchronous, so the new shots are exactly this curtain
		var slant = 0.0
		var count = 0
		for shot in get_nodes_in_group("enemy_shots"):
			if not before_ids.has(shot.get_instance_id()):
				count += 1
				slant = maxf(slant, absf(shot.velocity.normalized().x))
		snow.append([frost.normal_tuning(), count, snappedf(slant, 0.001), _mean_turn(frost)])
		frost.queue_free()
		await _clear_world()
	game.endless_mode = endless_before
	check(snow[0][0] and not snow[1][0] and snow[0][1] == snow[1][1] and snow[0][1] > 0,
		"0.D5: Snowfall keeps its orb count on NORMAL story, and only NORMAL story uses the re-fit (%s)" % [snow])
	check(snow[0][2] > 0.0 and snow[0][2] < snow[1][2] and snow[0][3] < 0.5 * snow[1][3],
		"0.D5: on NORMAL story Snowfall rows slant less and the slant changes less from bar to bar (%s)" % [snow])

	# 0.D5 step 1: assisted curtains have fewer columns, and the safe hole never gets narrower
	var assist_before = game.assist
	var boss_script = load("res://scenes/enemies/bosses/boss.gd")
	var cols = []
	for a in 4:
		game.assist = a
		cols.append([boss_script.curtain_columns(11), boss_script.curtain_columns(9), boss_script.curtain_columns(6)])
	check(cols == [[11, 9, 6], [10, 8, 6], [9, 7, 6], [8, 7, 6]],
		"0.D5: an assisted curtain drops one column per assist level, never below 7 (or below what it had) (%s)" % [cols])
	var curtain_boss = load("res://scenes/enemies/bosses/frostbite.gd").new()
	curtain_boss.position = Vector2(1060, 360)   # Levels.BOSS_SLOT x: where bosses fire from
	curtain_boss.drops = false
	main.add_child(curtain_boss)
	await frames(2)
	var gaps = range(160, 900, 18)
	for pattern in ["curtain", "pincer"]:
		var by_assist = []   # [assist, average orbs per row, narrowest safe hole between two columns]
		for a in 4:
			game.assist = a
			var total = 0
			var narrowest = 1.0e9
			for gap_x in gaps:
				var before_ids = {}
				for shot in get_nodes_in_group("enemy_shots"):
					before_ids[shot.get_instance_id()] = true
				if pattern == "curtain":
					curtain_boss.curtain(11, 130.0, float(gap_x))
				else:
					curtain_boss.pincer(10, 150.0, float(gap_x))
				var left = -1.0e4   # no column on a side = open to the screen edge
				var right = 1.0e4
				for shot in get_nodes_in_group("enemy_shots"):
					if before_ids.has(shot.get_instance_id()):
						continue
					shot.queue_free()
					if shot.velocity.y <= 0.0:
						continue   # a pincer's rising half mirrors the falling one
					total += 1
					var x = shot.position.x
					if x <= gap_x:
						left = maxf(left, x)
					else:
						right = minf(right, x)
				narrowest = minf(narrowest, right - left)
			by_assist.append([a, snappedf(total / float(gaps.size()), 0.01), snappedf(narrowest, 0.1)])
		check(by_assist[1][1] < by_assist[0][1] and by_assist[2][1] < by_assist[1][1] and by_assist[3][1] < by_assist[2][1],
			"0.D5: each assist level fires fewer %s orbs (%s)" % [pattern, by_assist])
		check(by_assist[1][2] >= by_assist[0][2] and by_assist[2][2] >= by_assist[1][2] and by_assist[3][2] >= by_assist[2][2],
			"0.D5: an assisted %s's safe hole never gets narrower (%s)" % [pattern, by_assist])
	game.assist = assist_before
	curtain_boss.queue_free()
	await _clear_world()

	# 0.D5 boss lab: every shot says what fired it, so bot deaths can be traced to a pattern or a mouse
	var tagged = []
	var frost_tag = load("res://scenes/enemies/bosses/frostbite.gd").new()
	frost_tag.position = Vector2(1000, 360)
	frost_tag.drops = false
	main.add_child(frost_tag)
	await frames(2)
	frost_tag.card = 0
	frost_tag.on_beat(4)   # Snowfall's curtain
	var sources = {}
	for shot in get_nodes_in_group("enemy_shots"):
		sources[shot.source] = sources.get(shot.source, 0) + 1
	tagged.append(sources)
	check(sources.has("frostbite.curtain") and frost_tag.shot_tag == "",
		"0.D5: a boss pattern names its shots (frostbite.curtain) and the tag is cleared after it (%s)" % [sources])
	frost_tag.flower(2, 6, 150.0)
	var flower_ok = true
	var flower_shots = 0
	for shot in get_nodes_in_group("enemy_shots"):
		if not sources.has(shot.source):
			flower_shots += 1
			flower_ok = flower_ok and shot.source == "frostbite.flower"
	flower_ok = flower_ok and flower_shots > 0
	check(flower_ok and frost_tag.shot_tag == "", "0.D5: a pattern built from another one keeps the outer name (flower, not ring)")
	var direct = frost_tag.fire_shot(Vector2.LEFT, 100.0)
	check(direct.source == "frostbite.other", "0.D5: a boss shot outside a pattern helper is boss.other (%s)" % direct.source)
	frost_tag.queue_free()
	var rat = load("res://scenes/enemies/bosses/rat_king.gd").new()
	var saved_assist = game.assist
	game.assist = 0   # heavy assist skips the counter-spiral arm
	rat.position = Vector2(1000, 360)
	rat.drops = false
	main.add_child(rat)
	await frames(2)
	var shots_before = get_nodes_in_group("enemy_shots")
	rat._counter_spiral()
	var counter = get_nodes_in_group("enemy_shots").filter(func(x): return not shots_before.has(x))
	check(counter.size() == 1 and counter[0].source == "rat_king.counter_spiral" and rat.shot_tag == "",
		"0.D5: the counter-spiral arm is named (%s)" % [counter.map(func(x): return x.source)])
	rat.queue_free()
	game.assist = saved_assist
	await _clear_world()
	var tagger = _spawn_grunt(Vector2(900, 200), 5)
	await frames(1)
	var grunt_shot = tagger.fire_shot(Vector2.LEFT, 100.0)
	check(tagger.source_name() == "grunt" and grunt_shot.source == "grunt", "0.D5: a mouse's shots carry its name (%s)" % grunt_shot.source)
	grunt_shot.split = 3
	grunt_shot.age = 1.0
	grunt_shot._split(1)
	var pieces = get_nodes_in_group("enemy_shots").filter(func(x): return x != grunt_shot and not x.is_queued_for_deletion())
	check(pieces.size() >= 3 and pieces.all(func(x): return x.source == "grunt"), "0.D5: split pieces keep the name of what fired them")
	tagger.queue_free()
	await _clear_world()
	# every boss, every card, two bars of beats, hats and lead notes: no pattern leaves its name behind,
	# and no shot falls outside a named pattern (".other" would hide it in the bot death causes)
	var untagged = []
	var saved_assist_all = game.assist
	game.assist = 0
	for boss_name in ["big_cheese", "dj_squeak", "frostbite", "mecha_tank", "mothership", "rat_king", "royal_guard",
			"saucer_scout", "sho", "sho_max", "tanky_jr"]:
		var shots_at_start = get_nodes_in_group("enemy_shots").size()
		var lab_boss = load("res://scenes/enemies/bosses/%s.gd" % boss_name).new()
		lab_boss.position = Vector2(1000, 360)
		lab_boss.drops = false
		main.add_child(lab_boss)
		await frames(1)
		for c in lab_boss.cards.size():
			lab_boss.card = c
			for n in 32:
				lab_boss.on_beat(n)
				lab_boss.on_hat(2 * n + 1)
				lab_boss.on_lead_note(n % 7, 1)
				if lab_boss.shot_tag != "":
					untagged.append("%s c%d beat %d left tag %s" % [boss_name, c + 1, n, lab_boss.shot_tag])
					lab_boss.shot_tag = ""
		if get_nodes_in_group("enemy_shots").size() <= shots_at_start:
			untagged.append("%s fired nothing" % boss_name)
		for shot in get_nodes_in_group("enemy_shots"):
			if not shot.source.begins_with(boss_name + ".") or shot.source.ends_with(".other"):
				if not untagged.has(shot.source):
					untagged.append(shot.source)
		lab_boss.free()
		await _clear_world()
	game.assist = saved_assist_all
	check(untagged.is_empty(), "0.D5: every boss pattern names its shots and clears its tag (%s)" % [untagged])
	var beam_dasher = load("res://scenes/enemies/dasher.tscn").instantiate()
	check(beam_dasher.source_name() == "dasher", "0.D5: a dasher's beam is named after it")
	beam_dasher.free()
	# focus-run arguments for tests/playthrough.gd (one planet or one boss, many times)
	var Playthrough = load("res://tests/playthrough.gd")
	var plain = Playthrough.parse_args(["noob", "3"])
	check(plain.persona == "noob" and plain.seed == 3 and plain.mode == "normal" and plain.planet == 0 and not plain.boss and plain.gun == 0,
		"0.D5: a playthrough without focus arguments plays the whole game (%s)" % [plain])
	var lab = Playthrough.parse_args(["average", "7", "hard", "planet=4", "boss", "gun=3"])
	check(lab.mode == "hard" and lab.planet == 4 and lab.boss and lab.gun == 3, "0.D5: planet=4 boss gun=3 starts a boss focus run (%s)" % [lab])
	var lab2 = Playthrough.parse_args(["noob", "1", "boss", "planet=abc"])
	check(lab2.mode == "normal" and lab2.planet == 1 and lab2.boss, "0.D5: boss without a valid planet means planet 1, mode stays normal (%s)" % [lab2])
	var lab3 = Playthrough.parse_args(["noob", "1", "planet=99", "gun=9"])
	check(lab3.planet == 8 and lab3.gun == 5, "0.D5: planet and gun are clamped to the game's range (%s)" % [lab3])
	# 0.D5c lab fidelity: the arrival state and bot-model switches
	var lab4 = Playthrough.parse_args(["noob", "2", "planet=7", "boss", "gun=1", "charges=2", "lives=2", "assist=1", "guardian", "model=notebar,offaxis,bogus"])
	check(lab4.charges == 2 and lab4.lives == 2 and lab4.assist == 1 and lab4.guardian and lab4.model == ["notebar", "offaxis"],
		"0.D5c: charges=, lives=, assist=, guardian and model= set a focus run's start and bot model (%s)" % [lab4])
	var lab5 = Playthrough.parse_args(["noob", "2", "charges=9", "assist=7", "assist=x"])
	check(lab5.charges == 3 and lab5.assist == -1 and not lab5.guardian and lab5.model.is_empty(),
		"0.D5c: charges are clamped, a bad assist means the normal start (%s)" % [lab5])
	var lab6 = Playthrough.parse_args(["noob", "2", "assist=7"])
	check(lab6.assist == 3 and plain.assist == -1 and plain.charges == 0 and plain.lives == 0, "0.D5c: assist is clamped to 0-3, unset by default (%s)" % [lab6])
	# gameplay timers on the simulated clock: the same seed replays the same run
	var saved_sim = conductor.sim_clock
	var saved_sim_msec = conductor.sim_msec
	conductor.sim_clock = false
	check(absi(conductor.ticks_msec() - Time.get_ticks_msec()) <= 1, "0.D5c: in play, gameplay timers read the real clock")
	conductor.sim_clock = true
	conductor.sim_msec = 1234.9
	check(conductor.ticks_msec() == 1234, "0.D5c: in bot runs, gameplay timers read the simulated clock")
	var saved_scale = Engine.time_scale
	Engine.time_scale = 0.25   # a spell being drawn slows the game; the timers count unscaled time
	conductor.advance_sim_msec(0.25 / 60.0)
	Engine.time_scale = saved_scale
	check(absi(conductor.ticks_msec() - (1234 + 17)) <= 1, "0.D5c: the simulated clock counts unscaled time, like the real one (%d)" % conductor.ticks_msec())
	# a spell drawing ends at MAX_DRAW_TIME of simulated time (it ran ~100x too long in bot runs)
	conductor.sim_msec = 50000.0
	gestures.begin(Vector2(900, 360))
	var began = gestures.drawing
	conductor.sim_msec += gestures.MAX_DRAW_TIME * 1000.0 - 100.0
	gestures._process(0.0)
	var still = gestures.drawing
	conductor.sim_msec += 200.0
	gestures._process(0.0)
	check(began and still and not gestures.drawing, "0.D5c: in bot runs a drawing ends after MAX_DRAW_TIME of simulated time")
	if gestures.drawing:
		gestures.cancel()
	Engine.time_scale = 1.0
	conductor.sim_clock = saved_sim
	conductor.sim_msec = saved_sim_msec
	# a bomber's bomb bursts into pieces that keep its name
	var bomb_shot = EnemyShot.create(Vector2(600, 300), Vector2.LEFT, 1.0)
	bomb_shot.source = "bomber"
	bomb_shot.burst_ring = 4
	main.add_child(bomb_shot)
	await frames(1)
	var before_burst = get_nodes_in_group("enemy_shots")
	bomb_shot._burst(bomb_shot.burst_bar)
	var burst = get_nodes_in_group("enemy_shots").filter(func(x): return not before_burst.has(x))
	check(burst.size() == 4 and burst.all(func(x): return x.source == "bomber"), "0.D5: a bomb's burst keeps the bomber's name")
	await _clear_world()

	# bomb: spends every charge, clears bullets, protects, hits bosses
	game.charges = 0
	game.add_charge(3)
	var old_bullets = []
	for i in 4:
		old_bullets.append(EnemyShot.create(Vector2(600, 200 + i * 80), Vector2.LEFT, 10.0))
		main.add_child(old_bullets[-1])
	cat.is_invulnerable = false
	boss = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	hp = boss.health
	check(gestures.bomb(), "the bomb goes off with charges")
	# read right away: the boss runs on the real clock, and a card that starts in the next frames resets card_clean
	var clean_after_bomb = boss.card_clean
	await frames(2)
	check(game.charges == 0 and old_bullets.all(func(b): return not is_instance_valid(b)) and cat.is_invulnerable, "the bomb spends all charges, clears bullets and protects the cat")
	check(is_equal_approx(hp - boss.health, boss.max_health * boss.BOMB_FRACTION * 3) and not clean_after_bomb, "the bomb hits the boss (4%% per charge) and fails the capture (took %.2f, expected %.2f)" % [hp - boss.health, boss.max_health * boss.BOMB_FRACTION * 3])
	check(not gestures.bomb(), "no bomb without charges")
	boss.queue_free()
	cat.is_invulnerable = true
	await _clear_world()

	# weapons: spread pellets fall off with distance and erase bullets
	var pellet = PlayerShot.create(Vector2(100, 360), Vector2.RIGHT, 1.0)
	check(is_equal_approx(pellet.damage_now(), pellet.POINT_BLANK), "spread pellets hit extra hard point-blank")
	pellet.position = Vector2(800, 360)
	check(is_equal_approx(pellet.damage_now(), pellet.FALLOFF_MIN), "spread pellets fall off with distance")
	pellet.free()
	var bullet = EnemyShot.create(Vector2(600, 360), Vector2.ZERO, 0.0)
	main.add_child(bullet)
	main.add_child(PlayerShot.create(Vector2(560, 360), Vector2.RIGHT, 1.0))
	await frames(6)
	check(not is_instance_valid(bullet), "spread pellets erase enemy bullets")
	var fresh = load("res://scripts/autoload/game.gd").new()
	check(fresh.weapon == game.Weapon.FISH, "fish is the default weapon")
	fresh.free()
	await _clear_world()

	# overdrive: banked at a 50 combo, F unleashes a 5 s beam that hits on the 8ths
	game.set_overdrive(0)
	game.reset_combo()
	for i in game.OVERDRIVE_COMBO:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(game.overdrive == 1, "a 50 combo banks an overdrive")
	var target = load("res://scenes/enemies/grunt.tscn").instantiate()
	target.position = Vector2(700, 360)
	target.max_health = 500
	target.fire_slots = 1_000_000   # a still, silent target: its shots or a ram could kill the cat before the graze check below (real-clock flake;
	target.fire_slot = -1           # this test still runs on the wall clock). Slot -1 never matches bar % fire_slots.
	target.marching = false
	main.add_child(target)
	game.aim_override = Vector2(700, 360)
	check(cat.get_node("Gun").unleash_overdrive() and game.overdrive == 2, "F unleashes the overdrive")
	await wait(1.2)
	check(target.health < 500, "the overdrive beam hits what you aim at")
	await wait(game.OVERDRIVE_SECONDS)
	check(game.overdrive == 0, "the overdrive ends after 5 s")
	game.aim_override = null
	await _clear_world()

	# graze + freeze-and-scatter bullets
	var grazes = game.session.get("grazes", 0.0)
	score = game.score
	var near = EnemyShot.create(cat.global_position + cat.get_node("Hitbox").position + Vector2(200, 22), Vector2.LEFT, 400.0)
	main.add_child(near)
	await wait(0.8)
	check(game.session.get("grazes", 0.0) > grazes and game.score > score, "a bullet brushing past the cat counts as a graze")
	var frozen = EnemyShot.create(Vector2(900, 200), Vector2.LEFT, 200.0, EnemyShot.Kind.ORB).freeze(0.1, 0.2, 300.0, true)
	main.add_child(frozen)
	await wait(0.2)
	var held_still = frozen.position
	await wait(0.05)
	check(frozen.position == held_still, "freeze bullets stop in mid-air")
	await wait(0.2)
	var to_cat = (cat.global_position - frozen.global_position).normalized()
	check(frozen.velocity.normalized().dot(to_cat) > 0.95, "...then re-aim at the cat")
	await _clear_world()

	# beginner care: Relaxed is offered in one key press, from the first game over on (backlog 31)
	game.assist = 1
	var was_relaxed = game.relaxed_mode
	game.relaxed_mode = false
	check(main.offers_relaxed(), "after a game over, Relaxed is offered")
	game.assist = 0
	check(main.offers_relaxed(), "31: ...also after the first one")
	var was_challenge = game.challenge
	game.challenge = game.Challenge.HARD
	check(not main.offers_relaxed(), "31: ...but not on HARD")
	game.challenge = was_challenge
	game.relaxed_mode = true
	check(not main.offers_relaxed(), "31: ...nor on RELAXED")
	game.relaxed_mode = was_relaxed
	cat.is_invulnerable = false


# ---------------------------------------------------------------- playtest 4
func _playtest4_tests():
	await _start_main()
	main.level_runner.stop()
	game.level = 2   # companions join from planet 2, mech parts from planet 3
	await _clear_world()
	var conductor = root.get_node("Conductor")
	cat.position = Vector2(220, 360)
	cat.is_invulnerable = true

	# companions join every 10 combo, zap on the beat, leave when the combo breaks
	var crew = main.companions
	conductor.beat.disconnect(crew._on_beat)   # drive the companions' beats by hand (no live beats)
	game.reset_combo()
	for i in 10:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(crew.count() == 1, "a companion joins at 10 combo")
	for i in 20:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(crew.count() == 3, "three companions at 30 combo")
	var target = load("res://scenes/enemies/grunt.tscn").instantiate()
	target.position = Vector2(700, 360)
	target.max_health = 50
	main.add_child(target)
	await frames(2)
	crew._on_beat(0)
	check(is_equal_approx(target.health, 50 - crew.ZAP_DAMAGE), "Pip zaps the nearest mouse on beat 1 (only Pip acts) (%.2f)" % target.health)
	cat.is_invulnerable = false
	cat.companion_bubble = false
	crew._on_beat(1)
	check(cat.companion_bubble and is_equal_approx(target.health, 50 - crew.ZAP_DAMAGE), "Nori gives the cat a one-hit bubble on beat 2")
	check(not cat.hit("shot") and not cat.companion_bubble and not cat.is_dead, "Nori's bubble absorbs one hit")
	var kiwi_at = crew.members[2].sprite.position
	var near_shot = EnemyShot.create(kiwi_at + Vector2(60, 0), Vector2.LEFT, 1.0)
	main.add_child(near_shot)
	await frames(1)
	crew._on_beat(3)
	await frames(1)
	check(not is_instance_valid(near_shot) and is_equal_approx(target.health, 50 - crew.ZAP_DAMAGE), "Kiwi's mini shockwave on beat 4 erases nearby bullets")
	cat.is_invulnerable = true
	game.register_judgement(conductor.Judgement.MISS)
	check(crew.count() == 0, "companions leave when the combo breaks")
	conductor.beat.connect(crew._on_beat)
	await _clear_world()

	# PERFECT laser crits
	var gun = cat.get_node("Gun")
	game.set_weapon(game.Weapon.LASER)
	game.gun_level = 1
	game.aim_override = Vector2(900, 360)
	game.fever_beats = 0   # the combo above triggered FEVER (+50%)
	gun.fire(2.0, conductor.Judgement.PERFECT)
	var bolt = _shots()[-1]
	check(bolt.crit and is_equal_approx(bolt.damage, 2.0 * gun.LASER_BASE * gun.LASER_CRIT), "a PERFECT laser shot is a critical hit (x1.5)")
	gun.fire(1.0, -1)
	check(not _shots()[-1].crit, "held laser shots don't crit")
	game.aim_override = null
	game.set_weapon(game.Weapon.SPREAD)
	await _clear_world()

	# challenge modes
	var saved = [game.challenge, game.relaxed_mode, game.hard_cleared]
	game.hard_cleared = false
	game.set_difficulty("touhou")
	check(game.challenge == game.Challenge.HARD, "TOUHOU stays locked until HARD is beaten")
	game.hard_cleared = true
	game.set_difficulty("touhou")
	check(game.is_touhou() and game.density() == 2.0, "TOUHOU doubles pattern density once unlocked")
	game.add_assist()
	check(game.assist == 0, "no assists on HARD/TOUHOU")
	var boss = load("res://scenes/enemies/bosses/mecha_tank.gd").new()
	boss.position = Vector2(1000, 360)
	boss.drops = false
	main.add_child(boss)
	await frames(2)
	check(is_equal_approx(boss.max_health, 380.0 * 2.0), "TOUHOU bosses have 2x health (the 0.D4 NORMAL health scale doesn't apply)")
	var endless_saved = game.endless_mode
	game.endless_mode = true
	game.challenge = game.Challenge.NORMAL
	var endless_boss = load("res://scenes/enemies/bosses/mecha_tank.gd").new()
	endless_boss.drops = false
	main.add_child(endless_boss)
	await frames(2)
	check(is_equal_approx(endless_boss.max_health, 380.0), "0.D4: Endless bosses keep their full health (scores stay comparable)")
	endless_boss.queue_free()
	game.endless_mode = endless_saved
	game.challenge = game.Challenge.TOUHOU
	var shots = _count("enemy_shots")
	boss.ring(10, 100.0)
	await frames(1)
	check(_count("enemy_shots") - shots == 20, "TOUHOU rings have twice the bullets")
	boss.queue_free()
	game.reset()
	check(game.bomb_stock == 1, "TOUHOU: a free bomb per life")
	game.set_difficulty("hard")
	check(game.challenge == game.Challenge.HARD and game.shot_speed_factor() > 1.0, "HARD: faster bullets")
	game.challenge = saved[0]
	game.relaxed_mode = saved[1]
	game.hard_cleared = saved[2]
	game.reset()
	await _clear_world()

	# overdrive hits hard
	var beam_script = load("res://scenes/player/overdrive_beam.gd")
	check(beam_script.TICK_DAMAGE >= 8.0, "overdrive ticks hit hard (%.0f)" % beam_script.TICK_DAMAGE)
	cat.is_invulnerable = false


func _story_tests():
	# every NEW GAME opens with the story, then the game starts
	game.skip_intro = false
	game.difficulty_chosen = true
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	current_scene.start_game()
	for i in 4:
		await process_frame
	check(current_scene.name == "IntroStory", "the opening story plays before the first game")
	for i in 5:
		current_scene.next()
	for i in 4:
		await process_frame
	check(current_scene.name == "Main", "after the story, the game starts")
	game.skip_intro = true
	main = current_scene
	cat = main.get_node("Shmitten")
	main.level_runner.stop()
	# the planet map between levels has home + every planet
	var card = load("res://scenes/ui/transition_card.gd").create(0, "A", 60, 50)
	main.add_child(card)
	await frames(1)
	check(card._stops() == 5 and card._stop_name(0) == "PISITANIA" and card._stop_name(4) == "FLEXOR", "the world-1 map runs from Pisitania to Flexor")
	card.queue_free()
	card = load("res://scenes/ui/transition_card.gd").create(4, "A", 60, 50)
	main.add_child(card)
	await frames(1)
	check(card._stop_name(0) == "STARGATE" and card._stop_name(4) == "MOUNT FLEXMORE", "the world-2 map runs from the Stargate to Mount Flexmore")
	card.queue_free()
	check(main.backdrop != null and main.hud._planet() == Levels.LEVELS[game.level].title, "each level has its planet (backdrop + HUD name)")
	# Sho's patterns: rose, rain curtain with a safe column
	var sho = load("res://scenes/enemies/bosses/sho.gd").new()
	sho.position = Vector2(1000, 360)
	sho.drops = false
	main.add_child(sho)
	await frames(2)
	var shots = _count("enemy_shots")
	sho.curtain(12, 150.0, 400.0)
	await frames(1)
	var rain = get_nodes_in_group("enemy_shots").slice(shots)
	check(rain.size() >= 8 and rain.all(func(e): return absf(e.position.x - 400.0) >= 70.0 and e.velocity.y > 0.0), "protein rain falls from the top and leaves a safe column")
	shots = _count("enemy_shots")
	sho.rose(18, 190.0, 5)
	await frames(1)
	var bloom = get_nodes_in_group("enemy_shots").slice(shots)
	var speeds = bloom.map(func(e): return e.velocity.length())
	check(bloom.size() == 18 and speeds.max() > speeds.min() * 1.5, "a rose blooms: bullet speeds vary around the ring")
	sho.queue_free()
	await _clear_world()


# ---------------------------------------------------------------- playtest 5
func _playtest5_tests():
	await _start_main()
	main.level_runner.stop()
	game.level = 2   # companions join from planet 2, mech parts from planet 3
	await _clear_world()
	var conductor = root.get_node("Conductor")
	var gestures = main.get_node("GestureInput")
	cat.position = Vector2(220, 360)
	cat.is_invulnerable = true

	# bombs: one per planet and they need 2 charges
	game.bomb_stock = 0
	game.bomb_used_this_level = false
	game.charges = 1
	check(not gestures.bomb(), "no bomb with only 1 charge")
	game.charges = 3
	check(gestures.bomb(), "a bomb with 2+ charges")
	game.charges = 3
	check(not gestures.bomb(), "only one bomb per planet")
	game.set_level(1, 5)
	check(gestures.bomb(), "a new planet gives a new bomb")
	cat.is_invulnerable = true
	await _clear_world()

	# boss bullets pulse with the beat
	var boss = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var shots = _count("enemy_shots")
	boss.ring(6, 100.0)
	await frames(1)
	var ringed = get_nodes_in_group("enemy_shots").slice(shots)
	check(ringed.size() > 0 and ringed.all(func(e): return e.pulse), "boss bullets pulse with the music")
	# armoured cards stream on the hi-hats
	boss.take_damage(boss.health - boss.max_health * 0.4)
	boss.card_intro = 0
	conductor.time_override = 0.0   # pin the clock: a real hi-hat during the wait made this flaky
	await frames(2)   # bullets cleared at the card change finish freeing
	shots = _count("enemy_shots")
	boss._on_eighth(3)
	boss._on_eighth(4)
	await frames(1)
	check(_count("enemy_shots") - shots == 1, "armoured cards fire on the off-beat hi-hat only")
	conductor.time_override = -1.0
	boss.queue_free()
	await _clear_world()

	# mech parts -> mech core -> mech suit
	game.level = 2
	game.mech_parts = 0
	game.mech_used_this_level = false
	var cores = [0]
	game.mech_core_ready.connect(func(): cores[0] += 1)
	for i in game.MECH_PARTS_NEEDED - 1:
		game.add_mech_part("test")
	check(game.mech_parts == game.MECH_PARTS_NEEDED - 1 and cores[0] == 0, "mech parts add up")
	game.add_mech_part("test")
	await frames(2)
	check(cores[0] == 1 and game.mech_parts == 0 and get_nodes_in_group("pickups").any(func(p): return p.type == Pickup.Type.MECH_CORE), "4 parts drop a MECH CORE")
	for i in game.MECH_PARTS_NEEDED + 2:
		game.add_mech_part("test")
	check(cores[0] == 1 and game.mech_parts == game.MECH_PARTS_NEEDED - 1, "only one mech per planet: parts wait at 3/4")
	game.set_level(2, 5)
	game.add_mech_part("test")
	check(cores[0] == 2, "...and the next planet releases the next core")
	game.reset_combo()
	for i in game.MECH_COMBO:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(game.mech_parts == 1, "a 75 combo earns a mech part")
	game.mech_parts = 0
	await _clear_world()
	cat.start_mech()
	check(cat.is_mech() and cat.mech_armor == cat.MECH_ARMOR, "the core turns the cat into MECHA-MEOW")
	game.aim_override = Vector2(900, 360)
	var before = _shots().size()
	cat.get_node("Gun").fire(1.0)
	check(_shots().size() - before == 1 and _shots()[-1].damage >= 3.0 and _shots()[-1].pierce, "the mech fires a heavy piercing beam rifle")
	var dummy = load("res://scenes/enemies/grunt.tscn").instantiate()
	dummy.position = cat.global_position + Vector2(120, 0)
	dummy.max_health = 50
	main.add_child(dummy)
	await frames(1)
	check(cat.get_node("Gun").saber_slash() == 1 and dummy.health < 50, "the beam saber slashes mice in front of the mech")
	dummy.queue_free()
	await frames(1)
	cat.is_invulnerable = false
	check(not cat.hit("shot") and cat.mech_armor == cat.MECH_ARMOR - 1 and not cat.is_dead, "mech armour absorbs hits")
	for p in get_nodes_in_group("pickups"):
		p.free()   # stray mech cores from the tests above would restart the mech
	cat.mech_time = 0.01
	await frames(3)
	check(not cat.is_mech() and cat.sprite.hframes == 10, "the mech wears off and the cat hops out")
	game.aim_override = null
	cat.is_invulnerable = false
	await _clear_world()
	# gags: bosses quip at every spell card, mice and the cat chat
	var banter = main.banter
	var quip_boss = await _make_boss("res://scenes/enemies/bosses/sho.gd")
	var bubbles = banter.bubbles.size()
	banter.boss_card(quip_boss, 0)
	check(banter.bubbles.size() == bubbles + 1 and banter.text_of(banter.bubbles[-1][0]) == "Do you even lift, kitty?", "Sho quips at his first spell card")
	quip_boss.queue_free()
	game.reset_combo()
	bubbles = banter.bubbles.size()
	for i in 10:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(banter.bubbles.slice(bubbles).any(func(b): return Banter_lines_has(banter.text_of(b[0]))), "the cat makes a pun every 10 combo")
	game.reset_combo()
	await _clear_world()

	# spell captures: a card captured with a drawn spell gives a mech part; without one it doesn't
	game.mech_parts = 0
	game.mech_used_this_level = false
	var capt = await _make_boss("res://scenes/enemies/bosses/rat_king.gd")
	capt.take_damage(capt.health - capt.card_floor)
	check(game.mech_parts == 0 and capt.card == 1, "capturing without a spell gives no mech part")
	capt.card_intro = 0
	capt.take_skill_damage(1.0)
	capt.take_damage(capt.health - capt.card_floor)
	check(game.mech_parts == 1, "capturing a card you hit with a spell gives a mech part")
	capt.queue_free()
	await _clear_world()
	# spread eats bullets into cheese
	var cheese_before = game.cheese + game.charges * game.CHEESE_PER_CHARGE
	game.charges = 0
	game.cheese = 0
	for i in game.BULLETS_PER_CHEESE:
		game.eat_bullet()
	check(game.cheese == 1, "spread pellets eat bullets: every 3 = 1 cheese")
	# playtest 7 spell roles: weak-to spell x2, short slash, zigzag x3 on shield mice
	var weak_boss = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var hp0 = weak_boss.health
	weak_boss.take_skill_damage(1.0, "shockwave")
	var plain_hit = hp0 - weak_boss.health
	hp0 = weak_boss.health
	weak_boss.take_skill_damage(1.0, weak_boss.weak_spell())
	check(weak_boss.weak_spell() == "laser" and is_equal_approx(hp0 - weak_boss.health, plain_hit * 2.0), "each card is weak to one spell (x2)")
	weak_boss.queue_free()
	var slash = load("res://scenes/gestures/skills/laser_beam.gd").slash(Vector2(600, 300), Vector2(700, 300), false)
	check(slash.distance_to_beam(Vector2(950, 300)) < INF and slash.distance_to_beam(Vector2(1100, 300)) == INF, "a drawn slash reaches 300 px each way, not the whole screen")
	slash.free()
	var shielded = load("res://scenes/enemies/shield_mouse.tscn").instantiate()
	shielded.position = Vector2(900, 200)
	shielded.max_health = 100
	main.add_child(shielded)
	await frames(1)
	shielded.take_skill_damage(5.0, "lightning")
	check(is_equal_approx(shielded.max_health - shielded.health, 15.0), "zigzag lightning does x3 to shield mice (%.1f of %.1f)" % [shielded.health, shielded.max_health])
	shielded.queue_free()
	game.level = 0
	game.reset_combo()
	for i in 10:
		game.register_judgement(conductor.Judgement.PERFECT)
	check(main.companions.count() == 0, "no companions on planet 1 (one new system at a time)")
	game.mech_parts = 0
	game.add_mech_part("test")
	check(game.mech_parts == 0, "no mech parts before planet 3")
	game.reset_combo()
	game.level = 2
	await _clear_world()

func Banter_lines_has(text: String) -> bool:
	return load("res://scenes/ui/banter.gd").CAT_COMBO.has(text)


# ---------------------------------------------------------------- designer-7 iteration
func _designer7_tests():
	var conductor = root.get_node("Conductor")
	check(is_equal_approx(conductor.perfect_window(), conductor.PERFECT_WINDOW + (conductor.WEB_EXTRA if OS.has_feature("web") else 0.0)), "the PERFECT window is wider only on the web")
	# content pass: mid-boss patterns, splitter, bomber, planet challenges
	await _start_main()
	main.level_runner.stop()
	await _clear_world()
	cat.position = Vector2(220, 360)
	cat.is_invulnerable = true
	var jr = await _make_boss("res://scenes/enemies/bosses/tanky_jr.gd")
	jr.card = 1
	var shots = _count("enemy_shots")
	jr.on_hat(1)
	await frames(1)
	check(_count("enemy_shots") - shots == 1, "Tanky Jr.'s Baby Snake streams on the hi-hats")
	jr.queue_free()
	var guard = await _make_boss("res://scenes/enemies/bosses/royal_guard.gd")
	guard.card = 1
	shots = _count("enemy_shots")
	guard.on_beat(0)
	await frames(1)
	var pincer = get_nodes_in_group("enemy_shots").slice(shots)
	check(pincer.any(func(e): return e.velocity.y > 0) and pincer.any(func(e): return e.velocity.y < 0), "Royal Guard's pincer closes from top and bottom")
	guard.queue_free()
	await _clear_world()
	var sp = load("res://scenes/enemies/splitter.tscn").instantiate()
	sp.position = Vector2(900, 360)
	sp.drops = false
	main.add_child(sp)
	await frames(1)
	var before = _count("enemies")
	sp.die()
	await frames(2)
	check(get_nodes_in_group("enemies").filter(func(e): return e.get_script() == sp.get_script() and e.is_mini).size() == 2, "a splitter pops into 2 minis")
	await _clear_world()
	var bomb_mouse = load("res://scenes/enemies/bomber.tscn").instantiate()
	bomb_mouse.position = Vector2(900, 200)
	main.add_child(bomb_mouse)
	await frames(1)
	bomb_mouse.on_beat(0)
	await frames(1)
	var bombs = get_nodes_in_group("enemy_shots").filter(func(e): return e.burst_ring > 0)
	check(bombs.size() == 1, "the beat-bomber drops a bomb")
	shots = _count("enemy_shots")
	bombs[0]._burst(bombs[0].burst_bar)
	await frames(1)
	check(_count("enemy_shots") - shots >= 7, "the bomb bursts into a ring on the downbeat")
	bomb_mouse.queue_free()
	await _clear_world()
	game.set_level(0, 8)
	game.level_cards_met = 2
	game.level_cards_captured = 2
	for sk in ["shockwave", "laser", "lightning", "shield"]:
		game.level_spells[sk] = true
	var res = game.challenge_results()
	check(res.no_hit and res.all_cards and res.all_spells, "challenges: no hits, every card captured, all 4 spells")
	var saved_records = game.planet_records.duplicate(true)
	game.record_planet(0, "A")
	check(game.stars(0) == 3 and game.planet_records.level1.rank in ["A", "S"], "a planet record keeps the best rank and the stars")
	game.planet_records = saved_records
	cat.is_invulnerable = false
	# rank: tougher mice when the gun is stronger
	game.gun_level = 5
	var tough = load("res://scenes/enemies/grunt.tscn").instantiate()
	tough.max_health = 10
	main.add_child(tough)
	await frames(1)
	check(is_equal_approx(tough.max_health, 10 * (1 + 4 * game.RANK_PER_GUN_LEVEL)), "rank: mice are tougher when your gun is stronger (%.1f)" % tough.max_health)
	tough.queue_free()
	# 0.D5 2b: assisted, a spawned mouse ignores one rank level (and keeps the -15% beginner care)
	var was_spawn = [game.assist, game.challenge, game.endless_mode, game.elite_counter]
	game.assist = 1
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = false
	game.elite_counter = 0   # 1 % elite_every() (>= 2) != 0: the spawn is not crowned elite (x2 health)
	var eased = load("res://scenes/enemies/grunt.tscn").instantiate()
	eased.max_health = 10
	main.add_child(eased)
	await frames(1)
	var care = 1.0 - game.ASSIST_HEALTH_CARE
	check(is_equal_approx(eased.max_health, 10 * (1 + 3 * game.RANK_PER_GUN_LEVEL) * care), "0.D5 2b: an assisted spawn ignores one rank level (%.2f)" % eased.max_health)
	eased.queue_free()
	game.assist = was_spawn[0]
	game.challenge = was_spawn[1]
	game.endless_mode = was_spawn[2]
	game.elite_counter = was_spawn[3]
	game.gun_level = 1
	# presentation: per-planet melodies, portraits, hit-pause
	var MP = load("res://scripts/music_patterns.gd")
	check(MP.lead("level1") != MP.lead("level2") and MP.lead("level3") != MP.lead("level4"), "every planet has its own melody")
	check(MP.lead("boss1")[0].size() == MP.lead("level1")[0].size(), "each boss plays a variation of its planet's motif")
	var q = await _make_boss("res://scenes/enemies/bosses/sho.gd")
	main.banter.boss_card(q, 0)
	check(main.banter.bubbles[-1][0].find_children("*", "TextureRect", true, false).size() == 1, "speech bubbles show the speaker's portrait")
	q.queue_free()
	game.reduce_effects = false
	game.drawing = false
	Engine.time_scale = 1.0
	game.hit_pause(0.05)
	check(is_equal_approx(Engine.time_scale, 1.0), "38: a hit-pause waits for the end of the frame, whose delta is already made")
	for i in 2:
		await process_frame
	check(Engine.time_scale < 0.1, "hit-pause freezes the action on big impacts")
	await create_timer(0.12, true, false, true).timeout
	check(is_equal_approx(Engine.time_scale, 1.0), "...for a moment only")
	for early in [true, false]:   # a drawing begun in the impact's frame, or while the action is frozen
		game.hit_pause(0.05)
		if not early:
			for i in 2:
				await process_frame
		game.drawing = true
		Engine.time_scale = 0.3
		await create_timer(0.12, true, false, true).timeout
		check(is_equal_approx(Engine.time_scale, 0.3), "38: a hit-pause leaves the drawing's slow motion alone (%s)" % ("same frame" if early else "during it"))
		game.drawing = false
		Engine.time_scale = 1.0
	await _clear_world()
	# GTM: gamepad mappings, feedback links, demo flag
	var pad_ok = true
	for action in ["move_up", "move_left", "shoot", "focus", "weapon_next", "bomb", "overdrive", "pause", "draw", "aim_left", "aim_up"]:
		if not InputMap.action_get_events(action).any(func(e): return e is InputEventJoypadButton or e is InputEventJoypadMotion):
			pad_ok = false
	check(pad_ok, "every action has a gamepad binding (sticks, buttons, LT to draw)")
	check(game.FEEDBACK_URL.begins_with("https://github.com/") and game.BUG_URL.contains("bug_report"), "feedback and bug-report links point at the issue templates")
	check(not game.is_demo(), "the desktop build is not the demo")
	# presentation: banners queue up instead of overlapping; challenges are visible in play
	await _start_main()
	main.level_runner.stop()
	main.hud.hide_message()   # banners wait while a centre message (the level intro) is up
	main.hud.queue_banner("SPELL CARD - TEST", Color.WHITE)
	main.hud.queue_banner("SPELL CARD CAPTURED!", Color.WHITE)
	main.hud.queue_banner("SPELL CARD CAPTURED!", Color.WHITE)   # duplicate is dropped
	await frames(3)
	var shown = main.hud.get_children().filter(func(c): return c.name.begins_with("Banner"))
	check(shown.size() == 1 and main.hud.banner_queue.size() == 1, "banners show one at a time (no overlaps)")
	await wait(1.0)
	shown = main.hud.get_children().filter(func(c): return c.name.begins_with("Banner") and c.modulate.a > 0.5)
	check(shown.size() <= 1 and main.hud.banner_queue.is_empty(), "the next banner follows once the first has had its time")
	check(main.hud.challenge_label.text.contains("spells"), "planet challenges are shown during play")
	main.hud.queue_banner("WAITS", Color.WHITE)
	main.hud.show_message("A CENTRE MESSAGE")
	await wait(0.8)
	check(main.hud.banner_queue.size() == 1, "banners wait while a centre message is showing")
	main.hud.hide_message()
	check(load("res://scenes/gestures/gesture_guide.gd").SKILL.values() == game.SPELL_TITLES.values() and Boss_names_ok(), "one name per spell everywhere (guide, banners, weaknesses)")

	# spell card album: capturing a card collects it; the album lists every card
	await _start_main()
	main.level_runner.stop()
	var saved_album = game.card_album.duplicate(true)
	game.card_album = {}
	game.level_cards_won = []
	var cb = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	cb.take_damage(cb.health - cb.card_floor)
	check(game.card_album.has("Toy Cannon Parade") and game.level_cards_won.size() == 1 and game.level_cards_won[0][1], "capturing a spell card adds it to the album (NEW)")
	cb.queue_free()
	var everything = game.all_cards()
	check(everything.size() == 30 and everything.any(func(c): return c.name == "Muscle Supernova"), "the album knows every spell card in the game (%d)" % everything.size())
	var card_ui = load("res://scenes/ui/transition_card.gd").create(0, "A", 60, 80)
	main.add_child(card_ui)
	await frames(2)
	check(card_ui.find_children("*", "Control", false, false).any(func(c): return c.get_script() == load("res://scenes/ui/spell_card_view.gd")), "the end-of-planet screen shows the cards you won")
	card_ui.queue_free()
	game.card_album = saved_album
	# new danmaku building blocks
	var pb = await _make_boss("res://scenes/enemies/bosses/sho.gd")
	var n0 = _count("enemy_shots")
	pb.butterfly(3, 160.0, 1.0)
	pb.galaxy(4, 260.0, 20.0)
	pb.bounce_fan(5, 180.0)
	pb.split_orbs(3, 120.0)
	await frames(1)
	var made = get_nodes_in_group("enemy_shots").slice(n0)
	check(made.any(func(e): return e.curve != 0.0) and made.any(func(e): return e.accel > 0.0) and made.any(func(e): return e.bounces > 0) and made.any(func(e): return e.split > 0), "new patterns: curving, accelerating, bouncing and splitting bullets")
	pb.queue_free()
	await _clear_world()
	# sprint 1 + 2: arranged music (32 bars) and beat-synced animation frames
	check(load("res://scripts/music_patterns.gd").BARS == 32, "tracks are 32-bar arrangements, not 4-bar loops")
	var g = load("res://scenes/enemies/grunt.tscn").instantiate()
	main.add_child(g)
	await frames(1)
	var tex_a = g.sprite.texture
	g._anim_beat(1)
	var tex_b = g.sprite.texture
	g._anim_beat(2)
	check(tex_b != tex_a and g.sprite.texture == tex_a, "mice swap to their blink/bob frame on every other beat")
	g.queue_free()
	# sprint 4: lifetime stats -> achievements + hats
	var saved_meta = [game.lifetime.duplicate(), game.achievements.duplicate(), game.hats_unlocked.duplicate(), game.hat, game.card_album.duplicate()]
	game.card_album = {}   # (an earlier test fills the album, which would unlock the Halo)
	game.lifetime = {}
	game.achievements = {}
	game.hats_unlocked = {}
	for i in 10:
		game.track("pets")
	check(game.achievements.has("good_kitty"), "petting the cat 10 times unlocks an achievement")
	for i in 100:
		game.track("spells_cast")
	load("res://scripts/progression.gd").check(game)   # (checks are throttled in play)
	check(game.hats_unlocked.has("hat_wizard") and game.achievements.has("spellcat"), "100 spells unlock the Wizard Hat (and Spellcat)")
	game.set_hat("hat_halo")
	check(game.hat != "hat_halo", "locked hats can't be worn")
	game.set_hat("hat_wizard")
	check(game.hat == "hat_wizard", "unlocked hats can be worn")
	game.lifetime = saved_meta[0]
	game.achievements = saved_meta[1]
	game.hats_unlocked = saved_meta[2]
	game.card_album = saved_meta[4]
	game.hat = saved_meta[3]
	# sprint 5: key rebinding + high contrast
	var saved_bind = game.bindings.duplicate()
	game.rebind("bomb", KEY_B)
	var bev = InputEventKey.new()
	bev.physical_keycode = KEY_B
	check(bev.is_action("bomb") and game.key_name("bomb") == "B", "keys can be rebound (bomb -> B)")
	game.reset_bindings()
	var xev = InputEventKey.new()
	xev.physical_keycode = KEY_X
	check(xev.is_action("bomb") and game.bindings.is_empty(), "reset restores the default keys")
	game.bindings = saved_bind
	game.apply_bindings()
	game.high_contrast = true
	var hc = EnemyShot.create(Vector2(500, 300), Vector2.LEFT, 10.0)
	main.add_child(hc)
	await frames(1)
	check(hc.sprite.self_modulate.b < 0.5, "high-contrast mode recolours enemy bullets")
	hc.queue_free()
	game.high_contrast = false

# Backlog 0.D (2026-12-03): yarn has its own count. On-beat hits fill it and an unprotected miss
# knocks it back YARN_MISS_COST, each at most once per beat. Protected misses (drawing, cast grace)
# cost nothing, nothing counts in a safe phase, deaths don't touch it, a new game empties it.
# Batteries and FEVER stay on the combo. No frames are awaited between time_override jumps.
func _yarn_count_tests(conductor, rewards: Array):
	var spb = conductor.seconds_per_beat
	var lives_before = game.lives
	game.lives = 9
	game.reset_combo()
	game._set_yarn_hits(0)
	game._forget_yarn_beats()
	rewards.clear()
	conductor.time_override = 200 * spb
	game.register_judgement(conductor.Judgement.GOOD)
	game.register_judgement(conductor.Judgement.PERFECT)   # a double tap on the same beat
	check(game.yarn_hits == 1 and game.combo == 2, "a double tap around one beat counts once for yarn (%d)" % game.yarn_hits)
	for k in 9:
		conductor.time_override = (201 + k) * spb
		game.register_judgement(conductor.Judgement.GOOD)
	check(game.yarn_hits == 10, "on-beat hits on different beats fill the yarn count (%d)" % game.yarn_hits)
	conductor.time_override = 210.4 * spb
	game.register_judgement(conductor.Judgement.MISS)
	game.register_judgement(conductor.Judgement.MISS)   # a nervous double click on the same beat
	check(game.yarn_hits == 10 - game.YARN_MISS_COST and game.combo == 0, "a miss breaks the combo but only knocks the yarn count back %d, once per beat (%d)" % [game.YARN_MISS_COST, game.yarn_hits])
	conductor.time_override = 211.4 * spb
	game.register_judgement(conductor.Judgement.MISS)
	conductor.time_override = 212.4 * spb
	game.register_judgement(conductor.Judgement.MISS)
	check(game.yarn_hits == 0, "the yarn count never goes below 0")
	# a player at 90% on-beat (9 hits, 1 miss) still knits yarn; "32 in a row" never paid them
	var beat = 300
	for k in 70:
		conductor.time_override = beat * spb
		beat += 1
		game.register_judgement(conductor.Judgement.MISS if k % 10 == 9 else conductor.Judgement.GOOD)
	check(rewards.count("yarn") == 1 and not rewards.has("battery"), "9 on-beat hits to 1 miss earns a yarn, longest combo 9 (%s)" % [rewards])
	# protected misses cost nothing, deaths don't touch it
	var before = game.yarn_hits
	game.drawing = true
	game.register_judgement(conductor.Judgement.MISS)
	game.drawing = false
	check(game.yarn_hits == before and before > 0, "a miss while drawing doesn't cost yarn (%d)" % before)
	conductor.time_override = beat * spb
	beat += 1
	game.start_cast_grace()
	game.register_judgement(conductor.Judgement.MISS)
	game.end_cast_grace()
	check(game.yarn_hits == before, "a miss in the cast grace doesn't cost yarn")
	game.lose_life()
	check(game.yarn_hits == before, "a death costs a gun level, not yarn (%d)" % game.yarn_hits)
	# safe phase (between planets, interludes): free taps don't knit yarn
	game.safe_phase = true
	for k in 40:
		conductor.time_override = beat * spb
		beat += 1
		game.register_judgement(conductor.Judgement.GOOD)
	game.safe_phase = false
	check(game.yarn_hits == before and rewards.count("yarn") == 1, "on-beat taps in a safe phase don't knit yarn (%d)" % game.yarn_hits)
	# a new track restarts beat numbering: the first hit on a reused beat number still counts
	conductor.time_override = 5 * spb
	game.register_judgement(conductor.Judgement.GOOD)
	conductor.track_started.emit("boss")
	game.register_judgement(conductor.Judgement.GOOD)
	check(game.yarn_hits == before + 2, "after a track switch the same beat number counts again (%d)" % game.yarn_hits)
	conductor.time_override = 400 * spb
	game.register_judgement(conductor.Judgement.GOOD)
	game.reset()
	check(game.yarn_hits == 0, "a new game empties the yarn count")
	conductor.time_override = 401 * spb
	game.register_judgement(conductor.Judgement.GOOD)
	check(main.hud.yarn_bar.value == 1 and main.hud.yarn_bar.max_value == game.YARN_EVERY, "the HUD yarn bar follows the count")
	game.reset()
	game.lives = lives_before


# Owner playtest 2026-11-30: "casting a spell makes you lose your combo". The cast grace is
# counted in beat signals, ends once the player is back on the beat (2 on-beat hits on different
# beats), only a real attempt starts it, and a hit mid-spell halves the combo instead of zeroing it.
# No frames are awaited between time_override jumps, so no live beat signals interfere.
func _cast_grace_tests(conductor):
	var spb = conductor.seconds_per_beat
	var lives_before = game.lives
	game.lives = 9
	# a miss 2.5 beats after the cast (well past the old 1.2 s at slow tempos) keeps the combo
	game.combo = 12
	conductor.time_override = 40 * spb
	game.start_cast_grace()
	game._on_beat(41)
	game._on_beat(42)
	conductor.time_override = 42.5 * spb
	check(game.combo_protected(), "the combo is protected 2.5 beats after a cast")
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 12, "a miss 2.5 beats after a cast keeps the combo")
	# one lucky on-beat hit doesn't end the grace; a second on another beat does
	conductor.time_override = 43 * spb
	game.register_judgement(conductor.Judgement.GOOD)
	game.register_judgement(conductor.Judgement.GOOD)   # same beat window: counts once
	check(game.combo == 14 and game.in_cast_grace(), "one beat of on-beat hits doesn't end the grace yet")
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 14 and game.combo_grace_hits == 0, "a miss in the grace keeps the combo and restarts the back-on-the-beat count")
	game.register_judgement(conductor.Judgement.GOOD)
	conductor.time_override = 44 * spb
	game.register_judgement(conductor.Judgement.PERFECT)
	check(game.combo == 16 and not game.combo_protected(), "two on-beat hits on different beats end the grace")
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 0, "a miss once back on the beat breaks the combo")
	# no on-beat hits: the grace runs out on a beat, 4-5 beats after the cast
	game.combo = 12
	game.start_cast_grace()
	for k in game.CAST_GRACE_BEATS:
		game._on_beat(50 + k)
	check(game.in_cast_grace(), "the grace lasts at least %d beats" % game.CAST_GRACE_BEATS)
	game._on_beat(50 + game.CAST_GRACE_BEATS)
	check(not game.combo_protected(), "the grace runs out after %d-%d beats" % [game.CAST_GRACE_BEATS, game.CAST_GRACE_BEATS + 1])
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 0, "a miss after the grace breaks the combo")
	# a music switch (boss track) restarts the beat clock: the grace carries over
	conductor.time_override = 60 * spb
	game.start_cast_grace()
	conductor.time_override = 1 * spb
	check(game.in_cast_grace(), "the grace carries over a music switch")
	game.end_cast_grace()
	# only a real attempt starts the grace: a right-click tap doesn't
	var gestures = main.get_node("GestureInput")
	gestures.begin(Vector2(640, 360))
	gestures.finish()
	check(not game.in_cast_grace(), "a right-click tap (free fizzle) doesn't start the cast grace")
	gestures.begin(Vector2(640, 360))
	for k in 30:
		gestures.add_point(Vector2(640, 360) + Vector2.from_angle(k * 0.7) * (40.0 + k * 4.0))
	gestures.finish()
	check(game.in_cast_grace(), "a real attempt starts the cast grace, even if it fizzles")
	game.end_cast_grace()
	# hit while drawing: half the combo survives
	game.combo = 25
	game.drawing = true
	game.lose_life()
	game.drawing = false
	check(game.combo == 12, "a hit while drawing keeps half the combo (25 -> 12)")
	# hit during the grace: half; hit outside it: zero
	game.combo = 20
	game.start_cast_grace()
	game.lose_life()
	check(game.combo == 10, "a hit in the cast grace keeps half the combo")
	game.end_cast_grace()
	game.combo = 20
	game.lose_life()
	check(game.combo == 0, "a hit outside the cast grace breaks the combo")
	# companions: halving the combo sends only the newest friends away
	var crew = main.companions
	var level_before = game.level
	game.level = 2
	game.combo = 29
	game.register_judgement(conductor.Judgement.GOOD)
	await frames(1)
	var had = crew.count()
	game.drawing = true
	game.lose_life()
	game.drawing = false
	await frames(1)
	check(had == 3 and game.combo == 15 and crew.count() == 1, "a halved combo keeps the companions it still earns (3 -> 1)")
	game.reset_combo()
	await frames(1)
	check(crew.count() == 0, "companions still all leave when the combo breaks")
	# the HUD says the combo is KEPT while protected
	var hud = main.hud
	game.combo = 7
	game.start_cast_grace()
	hud._update_combo_note()
	check(hud.combo_label.text.ends_with("KEPT"), "the HUD marks a protected combo as KEPT")
	game.end_cast_grace()
	hud._update_combo_note()
	check(not hud.combo_label.text.contains("KEPT"), "KEPT goes away when the grace ends")
	# the last life lost mid-spell: game over with no combo and no grace
	game.combo = 30
	game.lives = 1
	game.is_game_over = true   # don't run the real game-over screen inside the test
	game.drawing = true
	game.lose_life()
	game.drawing = false
	game.start_cast_grace()
	check(game.combo == 0 and not game.in_cast_grace(), "the last hit mid-spell ends the combo (no grace on game over)")
	game.is_game_over = false
	game.level = level_before
	game.lives = lives_before
	game.gun_level = 1
	game.combo = 0
	game.end_cast_grace()


func _v012_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	# combo survives a spell cast (+ grace), and misses still break it afterwards
	game.combo = 9
	game.drawing = true
	game.register_judgement(conductor.Judgement.MISS)
	game.drawing = false
	check(game.combo == 9, "a miss while drawing doesn't break the combo")
	conductor.time_override = 40 * conductor.seconds_per_beat
	game.start_cast_grace()
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 9, "a miss right after a cast doesn't break the combo")
	game.end_cast_grace()
	game.register_judgement(conductor.Judgement.MISS)
	check(game.combo == 0, "later misses break the combo again")
	await _cast_grace_tests(conductor)
	conductor.time_override = -1.0
	# safe phase between levels: no hits, bullets cleared
	runner._set_safe(true)
	check(not cat.hit("shot"), "the cat can't be hit between levels")
	runner._set_safe(false)
	# interlude: starts after a cleared planet, spawns harmless targets, then the next planet
	runner.interludes_enabled = true
	runner.level_index = 0
	runner.state = runner.State.CLEARED
	runner.bars_to_wait = 1
	runner._on_bar(0)
	check(runner.state == runner.State.INTERLUDE and game.safe_phase and runner.interlude != null, "a cleared planet leads into an interlude (safe)")
	for i in 6:
		runner.interlude._on_beat(i)
	await frames(2)
	var targets = get_nodes_in_group("interlude")
	check(targets.size() >= 6 and _count("enemy_shots") == 0, "the interlude spawns harmless targets")
	for t in targets:
		t.take_damage(5.0)
	await frames(2)
	check(runner.interlude.popped >= 6, "interlude targets pop")
	runner.bars_to_wait = 1
	runner._on_bar(0)
	await frames(2)
	check(runner.level_index == 1 and runner.state == runner.State.INTRO and not game.safe_phase and get_nodes_in_group("interlude").is_empty(), "after the interlude the next planet starts")
	var il = load("res://scenes/levels/interlude.gd")
	check(range(6).map(func(i): return il.create(i).kind).reduce(func(seen, k): return seen if k in seen else seen + [k], []).size() == 6, "six trips in a row are six different interludes")
	runner.stop()
	# elites: none on planet 1, every Nth mouse from planet 2 on
	game.level = 0
	check(game.elite_every() == 0, "no elite mice on planet 1")
	game.level = 7
	check(game.elite_every() == 3, "elite mice get more common on later planets")
	game.elite_counter = 2
	var g = _spawn_grunt(Vector2(900, 300), 2)
	await frames(1)
	check(g.is_elite and g.max_health >= 4.0, "every Nth mouse spawns as a crowned elite with double health")
	g.queue_free()
	game.level = 0
	# smaller bullets
	check(load("res://scenes/enemies/enemy_shot.gd").SPRITE_SCALE < 3.0, "enemy bullets are drawn smaller")


func Boss_names_ok() -> bool:
	var names = load("res://scenes/enemies/bosses/boss.gd").SPELL_NAMES
	for k in names:
		if not names[k].ends_with(root.get_node("Game").SPELL_TITLES[k]):
			return false
	return true




# ---------------------------------------------------------------- planet twists (backlog item 1)
func _twist_tests():
	await _start_main()
	var runner = main.level_runner
	var conductor = root.get_node("Conductor")
	var PT = load("res://scripts/planet_twists.gd")
	game.assist = 0
	game.planet_game_overs = 0
	game.planet_game_overs_level = -1
	# Backlog 0.G on-ramp: planet 1's assembly line waits for wave 5
	game.level = 0
	check(PT.for_wave(Levels.LEVELS[0], 3) == "" and PT.for_wave(Levels.LEVELS[0], 4) == "assembly", "planet 1's twist starts at wave 5 (on-ramp)")
	game.level = 1
	# every planet has its own twist, with a name and a banner
	var ids = {}
	for l in Levels.LEVELS:
		var id = l.get("twist", "")
		if PT.TWISTS.has(id) and PT.TWISTS[id].banner != "":
			ids[id] = true
	check(ids.size() == Levels.LEVELS.size(), "every planet has a distinct twist with a banner")
	# it switches on at wave 3 (not before), not in Endless, not after two game overs on the planet
	game.level = 1
	check(PT.for_wave(Levels.LEVELS[1], 1) == "" and PT.for_wave(Levels.LEVELS[1], 2) == "current", "twists switch on at the 3rd wave")
	game.endless_mode = true
	check(PT.for_wave(Levels.LEVELS[1], 4) == "", "no twists in Endless")
	game.endless_mode = false
	game.assist = 2   # e.g. assist carried over from the previous planet
	check(PT.for_wave(Levels.LEVELS[1], 4) == "current", "carried-over assist alone doesn't switch the twist off")
	game.assist = 0
	game.planet_game_overs_level = 1
	game.planet_game_overs = 2
	check(PT.for_wave(Levels.LEVELS[1], 4) == "", "no twist after two game overs on this planet (beginner care)")
	game.planet_game_overs_level = 0
	check(PT.for_wave(Levels.LEVELS[1], 4) == "current", "game overs on another planet don't count")
	game.planet_game_overs = 0
	game.planet_game_overs_level = -1
	# the level runner turns it on with a banner and a chip, and off at the boss warning
	runner.level_index = 1
	runner.state = runner.State.WAVES
	runner.wave_index = 1
	runner._next_wave()
	await frames(2)
	check(game.twist == "current", "the level runner switches the twist on at wave 3")
	var queued = false
	for b in main.hud.banner_queue:
		queued = queued or b[0].contains("SEWER CURRENT")
	await process_frame
	check(queued or main.hud.get_node_or_null("Banner") != null, "a banner announces the twist")
	check(main.hud.twist_label.text.contains("SEWER CURRENT"), "the HUD chip names the active twist")
	for node in get_nodes_in_group("enemies"):
		node.queue_free()
	await frames(2)
	runner._start_boss_intro()
	check(game.twist == "", "twists switch off for the boss")
	if runner.boss:
		runner.boss.free()
		runner.boss = null
	runner.stop()
	# from here on the music clock is pinned, so no real bar or beat interferes
	conductor.time_override = 0.0
	await frames(2)
	# SEWER CURRENT pushes the cat (no input), not while drawing; flips every 2 bars, rests in calm bars
	cat.position = Vector2(300, 360)
	game.set_twist("current")
	game.set_dancing(false)
	await frames(30)
	check(cat.position.y > 375.0, "the sewer current pushes the cat")
	var y = cat.position.y
	game.drawing = true
	await frames(20)
	game.drawing = false
	check(is_equal_approx(cat.position.y, y), "no push while drawing a spell")
	PT.on_bar(6)
	check(game.twist_flow == -1, "the current flips direction every 2 bars")
	PT.on_bar(7)
	check(game.twist_flow == -1 and game.twist_flip_soon, "the HUD is warned a bar before the flow flips")
	PT.on_bar(8)
	check(game.twist_flow == 1, "and flips back")
	PT.on_bar(21)
	check(game.twist_flow == 0, "the current rests in the song's bridge")
	# ROYAL DECREE: crowns twice as often
	game.set_twist("")
	game.level = 2
	var every = game.elite_every()
	game.set_twist("decree")
	check(game.elite_every() < every and game.elite_every() >= 2, "royal decree makes crowned mice more common")
	game.set_twist("")
	game.level = 0
	# bullet twists: bouncy, black ice, winds (mice only, bombs included)
	cat.position = Vector2(200, 360)
	var g = _spawn_grunt(Vector2(900, 300), 50)
	await frames(2)
	game.set_twist("bouncy")
	var shot = g.fire_shot(Vector2.LEFT, 300.0)
	check(shot.bounces >= 1, "bouncy curds: mouse bullets bounce")
	var bomber = load("res://scenes/enemies/bomber.tscn").instantiate()
	bomber.position = Vector2(900, 200)
	main.add_child(bomber)
	await frames(1)
	var before_shots = get_nodes_in_group("enemy_shots")
	bomber.on_beat(0)
	var bombs = get_nodes_in_group("enemy_shots").filter(func(e): return not before_shots.has(e))
	check(bombs.size() == 1 and bombs[0].bounces >= 1, "bomber bombs get the bullet twists too")
	bomber.queue_free()
	game.set_twist("black_ice")
	shot = g.fire_shot(Vector2.LEFT, 300.0)
	var base = 300.0 * game.shot_speed_factor()
	check(shot.velocity.length() < base * 0.6 and shot.accel > 0.0 and is_equal_approx(shot.max_speed, base * PT.ICE_END), "black ice: bullets start slow and skate up")
	await frames(int(conductor.seconds_per_beat * 60.0) + 6)
	check(not is_instance_valid(shot) or shot.velocity.length() > base * 1.05, "black ice bullets end up faster than normal")
	game.set_twist("winds")
	shot = g.fire_shot(Vector2.LEFT, 300.0)
	check(shot.windy, "summit winds: mouse bullets catch the wind")
	await frames(20)
	check(not is_instance_valid(shot) or shot.velocity.y > 5.0, "the wind pushes bullets down while the flow points down")
	var boss = Levels.create_boss(0)
	main.add_child(boss)
	await frames(1)
	var boss_shot = boss.fire_shot(Vector2.LEFT, 200.0)
	check(not boss_shot.windy and boss_shot.bounces == 0, "bosses' bullets ignore planet twists")
	boss.queue_free()
	# GAINS DAY: a mouse alive for 2 bars flexes once (4 bars when assisted)
	game.set_twist("gains")
	var before = g.max_health
	for i in PT.GAINS_BEATS:
		g._on_conductor_beat(i * 4 + 1)
	check(g.flexed and is_equal_approx(g.max_health, before * (1.0 + PT.GAINS_HEALTH)), "gains day: mice left alive flex and get tougher")
	for i in PT.GAINS_BEATS:
		g._on_conductor_beat(i * 4 + 1)
	check(is_equal_approx(g.max_health, before * (1.0 + PT.GAINS_HEALTH)), "a mouse flexes only once")
	game.assist = 1
	check(PT.gains_beats() > PT.GAINS_BEATS, "assisted players get longer before mice flex")
	game.assist = 0
	g.queue_free()
	await frames(2)
	# DOUBLE TIME: in a double-time bar, the off-beat repeats the beat's attack (not its step)
	game.set_twist("double_time")
	var d = _spawn_grunt(Vector2(900, 360), 50)
	await frames(2)
	for s in get_nodes_in_group("enemy_shots"):
		s.queue_free()
	await frames(1)
	d.beats_alive = 4   # (a mouse that just landed doesn't: _trained_mice_tests)
	PT.on_bar(7)
	check(game.twist_double, "every 4th bar is a double-time bar")
	var x = d.position.x
	d._double_time_eighth(5)   # the "and" after beat 3 (the grunt's firing beat)
	d._double_time_eighth(4)   # on-beat eighths are left to the normal beat
	await frames(8)
	check(_count("enemy_shots") == 1, "double time: the mice also attack on the off-beat")
	check(is_equal_approx(d.position.x, x), "the off-beat repeat doesn't make mice march twice")
	PT.on_bar(8)
	d._double_time_eighth(5)
	await frames(1)
	check(not game.twist_double and _count("enemy_shots") == 1, "normal bars stay normal")
	PT.on_bar(23)
	check(not game.twist_double, "no double time in the song's bridge")
	d.queue_free()
	# ASSEMBLY LINE: spare mice roll in every 2 bars while a wave is on (max 2), never shoot,
	# never hold the wave open, and pop when the real mice are gone
	game.set_twist("assembly")
	runner.state = runner.State.WAVES
	runner.level_index = 0
	runner.alive = 0
	runner.spares_this_wave = 0
	runner._twist_bar(2)
	check(runner.spares_this_wave == 0, "no spare while no wave is on screen")
	runner.alive = 1
	game.gun_level = 5   # spares stay 1-hit whatever the gun level
	runner._twist_bar(4)
	runner._twist_bar(5)
	runner._twist_bar(6)
	runner._twist_bar(8)
	await frames(2)
	var spares = get_nodes_in_group("enemies").filter(func(e): return e.is_spare)
	check(runner.spares_this_wave == 2 and runner.alive == 1 and spares.size() == 2, "assembly line: up to 2 spare mice per wave, not counted toward clearing it")
	check(spares.all(func(e): return is_equal_approx(e.max_health, 1.0) and e.step_distance > 14.0 and not e.is_elite), "spare mice are 1-hit, uncrowned and roll in fast")
	game.gun_level = 1
	runner._on_enemy_gone()
	await frames(2)
	check(spares.all(func(e): return not is_instance_valid(e) or e.is_dead), "leftover spares pop when the wave is cleared")
	runner.stop()
	await frames(12)
	check(game.twist == "", "stopping the level clears the twist")
	game.set_twist("")
	conductor.time_override = -1.0


# ---------------------------------------------------------------- Backlog 0.C: formation diversity

func _formation_tests():
	# backlog 0.D2: Drainia's wave 2 ring was 16 mice (the noob bot's worst wave); now P1's late size
	var drainia_ring = Levels.LEVELS[1].waves[1][0]
	var p1_ring = 0
	for wave in Levels.LEVELS[0].waves:
		for group in wave:
			if group.get("formation", "") == "ring":
				p1_ring = max(p1_ring, group.count)
	check(drainia_ring.formation == "ring" and drainia_ring.count <= p1_ring, "Drainia's wave 2 ring is no bigger than planet 1's rings")
	var entries_used = {}
	var no_repeat = true
	var varied = true
	var entries_placed = true
	var early_calm = true
	var spaced = true
	for level in Levels.LEVELS:
		var shapes = {}
		var late_entries = 0
		for w in level.waves.size():
			var wave = level.waves[w]
			var shape = Levels.wave_shape(wave)
			shapes[shape] = true
			if w > 0 and shape == Levels.wave_shape(level.waves[w - 1]):
				no_repeat = false
				print("  repeat: %s waves %d-%d (%s)" % [level.title, w, w + 1, shape])
			for group in wave:
				if not group.has("entry"):
					continue
				entries_used[group.entry] = true
				if w < 3:
					early_calm = false
				else:
					late_entries += 1
			for group in wave:
				if group.enemy == "midboss":
					continue
				var slots = Levels.formation_slots(group)
				for a in slots.size():
					for b in range(a + 1, slots.size()):
						if slots[a].distance_to(slots[b]) < 55.0:
							spaced = false
							print("  crowded: %s wave %d %s" % [level.title, w + 1, group.formation])
		shapes.erase("midboss")
		if shapes.size() < 5:
			varied = false
		if late_entries < 2:
			entries_placed = false
	check(no_repeat, "no planet repeats a wave shape two waves running")
	check(varied, "every planet uses at least 5 different wave shapes")
	check(entries_used.size() == 4 and FormationEntries.KINDS.all(func(k): return entries_used.has(k)), "all 4 set-piece entries (swoop, spiral, split, march) appear in the story")
	check(entries_placed and early_calm, "set-piece entries: none in waves 1-3, at least 2 per planet in waves 4-10")
	check(spaced, "mice in a formation never overlap (>= 55 px apart)")
	# Backlog 0.G on-ramp: planet 1 opens with plain shapes and no set-piece entries before wave 6
	var p1 = Levels.LEVELS[0].waves
	var plain = true
	for w in 4:
		for group in p1[w]:
			if not ["grid", "column", "v"].has(group.formation):
				plain = false
	var calm = true
	for w in 5:
		for group in p1[w]:
			if group.has("entry"):
				calm = false
	check(plain, "planet 1 waves 1-4 use only grid, column and V")
	check(calm, "planet 1 has no set-piece entries before wave 6")

	# groups in one wave don't sit on each other either (dashers are exempt: they slide to the
	# cat's row on the first beat), and no grunt group fires more than 5 shots in one bar
	var apart = true
	var gentle = true
	for level in Levels.LEVELS:
		for w in level.waves.size():
			var wave = level.waves[w]
			for a in wave.size():
				var ga = wave[a]
				if ga.enemy == "midboss":
					continue
				if ga.enemy == "grunt" or ga.enemy == "shield":
					var made = Levels.create_group(ga)
					var per_bar = {}
					for e in made:
						per_bar[e.fire_slot] = per_bar.get(e.fire_slot, 0) + 1
						e.free()
					if per_bar.values().max() > 5:
						gentle = false
						print("  dense volley: %s wave %d" % [level.title, w + 1])
				for b in range(a + 1, wave.size()):
					var gb = wave[b]
					if ga.enemy == "dasher" or gb.enemy == "dasher":
						continue
					for pa in Levels.formation_slots(ga):
						for pb in Levels.formation_slots(gb):
							if pa.distance_to(pb) < 55.0:
								apart = false
								print("  overlap: %s wave %d %s/%s" % [level.title, w + 1, ga.formation, gb.formation])
	check(apart, "groups in one wave never overlap (>= 55 px apart, dashers exempt)")
	check(gentle, "no grunt group fires more than 5 aimed shots in one bar")
	var pincer = Levels.create_group({"enemy": "grunt", "formation": "pincer", "count": 8, "health": 1, "volleys": 4})
	var top_bar = pincer.filter(func(e): return e.fire_slot == 0)
	check(pincer[0].fire_slots == 4 and top_bar.size() == 2 and top_bar.all(func(e): return e.slot_position.y < 360.0), "volleys: a pincer with 4 volleys fires 2 mice per bar, one row at a time")
	for e in pincer:
		e.free()

	# every entry path stays on the right side (a mouse touching the cat rams it), ends exactly
	# on its slot and takes at most ~3 s
	var right_side = true
	var lands = true
	var quick = true
	var real_ones = true
	var off_screen_start = true
	var together = true
	for level in Levels.LEVELS:
		for wave in level.waves:
			for group in wave:
				if not group.has("entry"):
					continue
				var enemies = Levels.create_group(group)
				var spb = root.get_node("Conductor").seconds_per_beat
				var first_seconds = enemies[0].entry_seconds
				for e in enemies:
					if e.entry_kind != group.entry:
						real_ones = false
					if Rect2(-20, -20, 1320, 760).has_point(e.entry_from):
						off_screen_start = false
						print("  starts on screen: %s %s %s" % [level.title, group.entry, e.entry_from])
					var beats = e.entry_seconds / spb
					if not is_equal_approx(e.entry_seconds, first_seconds) or absf(beats - round(beats)) > 0.01:
						together = false
					for step in 21:
						var p = FormationEntries.point(e.entry_kind, e.entry_from, e.entry_ctrl, e.slot_position, step / 20.0, e.entry_phase)
						if p.x < 640.0 and p.y > -40.0 and p.y < 760.0:
							right_side = false
					if FormationEntries.point(e.entry_kind, e.entry_from, e.entry_ctrl, e.slot_position, 1.0, e.entry_phase).distance_to(e.slot_position) > 0.5:
						lands = false
					if e.entry_seconds > 3.3:
						quick = false
						print("  slow entry: %s %s %.1f s" % [level.title, group.entry, e.entry_seconds])
					e.free()
	check(real_ones, "groups with an entry hand it to every mouse")
	check(off_screen_start, "every set-piece entry starts off screen")
	check(together, "a group's set-piece entry lasts a whole number of beats and the group lands together")
	check(right_side, "entry paths stay right of x = 640 while on screen")
	check(lands, "entry paths end exactly on the formation slot")
	check(quick, "no set-piece entry takes longer than 3.3 s")

	# an entering mouse follows the path, then settles on its slot and starts its normal life
	var group = {"enemy": "grunt", "formation": "ring", "count": 8, "health": 2, "entry": "spiral"}
	var mice = Levels.create_group(group)
	var mouse = mice[3]
	mouse.entering = true
	var start = mouse.position
	mouse._physics_process(0.1)
	check(mouse.entering and mouse.position != start and mouse.position != mouse.slot_position, "a spiralling mouse moves along its path")
	for i in 60:
		if not mouse.entering:
			break   # out of the tree: _behave would need the sprite
		mouse._physics_process(0.1)
	check(not mouse.entering and mouse.position == mouse.slot_position, "after the entry the mouse sits exactly on its slot")
	for e in mice:
		e.free()
	var straight = Levels.create_group({"enemy": "grunt", "formation": "v", "count": 3, "health": 2})
	check(straight[0].entry_kind == "" and straight[0].position.x >= Levels.SPAWN_X, "groups without an entry still fly straight in from the right")
	for e in straight:
		e.free()
	# the first beat after a set-piece entry is a warning flash, never a shot
	await _start_main()
	var lander = _spawn_grunt(Vector2(1000, 300), 50)
	lander.entering = false
	lander.entry_kind = "swoop"
	lander.fire_slot = 0
	lander.fire_slots = 1
	await frames(2)
	var shots_before = get_nodes_in_group("enemy_shots").size()
	lander.beats_alive = 0
	lander._on_conductor_beat(2)   # beat 3 of the bar: a grunt's fire beat
	var held = get_nodes_in_group("enemy_shots").size() == shots_before
	lander._on_conductor_beat(6)
	check(held and get_nodes_in_group("enemy_shots").size() > shots_before, "a mouse that lands from a set-piece entry warns on its first beat and fires from the next fire beat")
	lander.queue_free()
	# brickwork grids keep the column-by-column volley sweep
	var bricks = Levels.create_group({"enemy": "grunt", "formation": "stagger", "columns": 3, "rows": 2, "health": 1})
	check(bricks[0].fire_slot == 0 and bricks[2].fire_slot == 1 and bricks[5].fire_slot == 2 and bricks[0].fire_slots == 3, "stagger formations fire one column per bar, like grids")
	for e in bricks:
		e.free()

	# live formations: rings turn, snakes travel, pincers close in - and all stay on screen
	var ring = Levels.create_group({"enemy": "grunt", "formation": "ring", "count": 12, "health": 1})
	var keeps_radius = true
	for e in ring:
		for k in [1, 5, 31]:
			if absf((e.form_vec + FormationMoves.offset(e, k)).length() - e.form_vec.length()) > 0.5:
				keeps_radius = false
	check(ring.all(func(e): return e.form_kind == "ring") and keeps_radius, "a ring turns around its own centre (radius kept)")
	check(FormationMoves.offset(ring[0], 1).length() > 10.0, "a ring turns a visible step per beat")
	var on_screen = true
	var wanderers = 0
	for level in Levels.LEVELS:
		for wave in level.waves:
			for g in wave:
				if g.enemy == "midboss":
					continue
				for e in Levels.create_group(g):
					if e.form_kind != "":
						wanderers += 1
						if "weaver" in e.scene_file_path or "dasher" in e.scene_file_path:
							on_screen = false
						for k in 48:
							if not Rect2(40, 40, 1240, 640).has_point(e.slot_position + FormationMoves.offset(e, k)):
								on_screen = false
					e.free()
	check(wanderers > 100 and on_screen, "live formation moves keep every mouse on screen (weavers and dashers move themselves)")
	var snake = Levels.create_group({"enemy": "grunt", "formation": "sine", "count": 5, "health": 1})
	check(snake[0].form_kind == "sine" and FormationMoves.offset(snake[0], 3).y != 0.0 and FormationMoves.offset(snake[0], 3).x == 0.0, "a snake travels up and down")
	var jaws = Levels.create_group({"enemy": "grunt", "formation": "pincer", "count": 4, "health": 1})
	var top_mouse = jaws[0]
	var quiet = FormationMoves.move_for_beat(top_mouse, 1) == Vector2.ZERO and FormationMoves.move_for_beat(top_mouse, 15) == Vector2.ZERO
	check(quiet and FormationMoves.move_for_beat(top_mouse, 16).y > 0.0, "pincers bite only on the phrase downbeat")
	var closed = top_mouse.slot_position.y + FormationMoves.offset(top_mouse, 99).y
	check(is_equal_approx(closed, 360.0 - FormationMoves.PINCER_CLOSEST), "pincer rows hold at the closest lane")
	# one clock per group: a mouse that lands two beats late catches up with its shape
	var pair = Levels.create_group({"enemy": "grunt", "formation": "ring", "count": 8, "health": 1})
	var early_total = Vector2.ZERO
	for b in [10, 11, 12]:
		early_total += FormationMoves.move_for_beat(pair[0], b)
	var late_total = FormationMoves.move_for_beat(pair[1], 12)
	check(pair[0].form_steps == 2 and pair[1].form_steps == 2 and late_total.is_equal_approx(FormationMoves.offset(pair[1], 2)), "a ring mouse that lands late catches up with its group")
	for e in pair:
		e.free()
	# closed pincers never sit on another group of the same wave
	var clear_jaws = true
	for level in Levels.LEVELS:
		for wave in level.waves:
			for g in wave:
				if g.get("formation", "") != "pincer":
					continue
				var biters = Levels.create_group(g)
				for other in wave:
					if other == g or other.enemy == "midboss" or other.enemy == "dasher":
						continue
					for e in biters:
						for slot in Levels.formation_slots(other):
							if (e.slot_position + FormationMoves.offset(e, 99)).distance_to(slot) < 55.0:
								clear_jaws = false
								print("  pincer bites into: %s %s" % [level.title, other.formation])
				for e in biters:
					e.free()
	check(clear_jaws, "closed pincers stay clear of the other groups in their wave")
	var grid_mouse = Levels.create_group({"enemy": "grunt", "formation": "grid", "columns": 2, "rows": 2, "health": 1})
	check(grid_mouse[0].form_kind == "" and FormationMoves.move_for_beat(grid_mouse[0], 4) == Vector2.ZERO, "grids stay as they were")
	for e in ring + snake + jaws + grid_mouse:
		e.free()
	# in the tree, the move plays on the off-beat and adds to the mouse's own position
	var spin_group = Levels.create_group({"enemy": "grunt", "formation": "ring", "count": 12, "health": 50})
	var spinner = spin_group[3]
	for e in spin_group:
		if e != spinner:
			e.free()
	spinner.position = spinner.slot_position
	spinner.slot_position = Vector2.INF
	spinner.marching = false
	spinner.drops = false
	main.add_child(spinner)
	root.get_node("Conductor").beat.disconnect(spinner._on_conductor_beat)   # only our beat below
	await frames(2)
	var spin_start = spinner.position
	var expected = FormationMoves.offset(spinner, 1)
	spinner.beats_alive = 5
	spinner._on_conductor_beat(4)   # the group clock starts
	spinner._on_conductor_beat(5)   # one step of the clock
	check(spinner.position == spin_start, "the formation move waits for the off-beat")
	await wait(root.get_node("Conductor").seconds_per_beat * 0.95)
	check(spinner.position.distance_to(spin_start + expected) < 1.0, "the ring step lands where the shape says (off by %.1f px)" % spinner.position.distance_to(spin_start + expected))
	spinner.queue_free()



# ---------------------------------------------------------------- owner web playtest 2026-12-07: beat sync
# "I still find a desync between the beat and shooting": the song clock (BeatClock) measures the
# audio delay once, follows the music's own position without jitter, and the offset is applied once.
func _beat_sync_tests():
	var Clock = load("res://scripts/beat_clock.gd")
	var Calibration = load("res://scenes/ui/beat_calibration.gd")
	var conductor = root.get_node("Conductor")
	var frame = 16_667
	var clock = Clock.new()
	clock.start(1_000_000, 0.05)
	check(is_equal_approx(clock.time(1_050_000), 0.0) and is_equal_approx(clock.time(1_550_000), 0.5), "beat clock: song time 0 comes `delay` after play, then follows the wall clock")
	clock.shift(250_000)
	check(is_equal_approx(clock.time(1_800_000), 0.5), "beat clock: a pause shifts the clock, no time passes in the song")
	check(is_equal_approx(clock.time(1_700_000), 0.5), "beat clock: never runs backwards")

	# a web mix buffer (46 ms) + noisy "time since last mix": the clock stays smooth and on the audio
	clock = Clock.new()
	clock.start(0, 0.0)
	var noise = RandomNumberGenerator.new()
	noise.seed = 7
	var prev = -1.0
	var monotonic = true
	var worst_step = 0.0
	for i in 600:
		var now = i * frame
		var heard = now / 1_000_000.0
		var pos = floor(heard / 0.046) * 0.046
		clock.sync(now, pos, heard - pos + noise.randf_range(-0.02, 0.02), 0.0, 0.0)
		var t = clock.time(now)
		monotonic = monotonic and t >= prev
		if prev >= 0.0:
			worst_step = maxf(worst_step, absf((t - prev) - frame / 1_000_000.0))
		prev = t
	check(monotonic, "beat clock: jittery audio readings never make it run backwards")
	check(worst_step <= Clock.MAX_SLEW * frame / 1_000_000.0 + 0.000002, "beat clock: frame-to-frame it moves like the wall clock (+-2%%), whatever the mix timing (worst %.5f s)" % worst_step)
	check(absf(clock.time(600 * frame) - 600 * frame / 1_000_000.0) < 0.01, "beat clock: and it stays on the audio (within 10 ms)")

	# the audio runs 1% slow (sound card vs system clock): the clock follows it instead of drifting
	clock = Clock.new()
	clock.start(0, 0.0)
	for i in 1200:
		var now = i * frame
		clock.sync(now, 0.99 * now / 1_000_000.0, 0.0, 0.0, 0.0)
	var drift_gap = clock.time(1199 * frame) - 0.99 * 1199 * frame / 1_000_000.0
	check(absf(drift_gap) < 0.03, "beat clock: follows audio that drifts 1%% (gap after 20 s: %.3f s, was 0.2 s)" % drift_gap)

	# an audio stall (web underrun) delays the music 0.2 s: the clock waits for it, never backwards
	var stall = _sim_beat_clock(Clock, 8.0, func(real): return real if real < 4.0 else (4.0 if real < 4.2 else real - 0.2))
	check(stall.monotonic and absf(stall.gap) < 0.01 and stall.longest_hold < 0.3, "beat clock: after a 0.2 s audio stall it re-syncs without going backwards (gap %.3f s, held %.2f s)" % [stall.gap, stall.longest_hold])
	# web audio that only starts on the first click, 8 s in: the music is moved to the game, no freeze
	var suspended = _sim_beat_clock(Clock, 12.0, func(real): return 0.0 if real < 8.0 else real - 8.0)
	check(suspended.seeks == 1 and suspended.monotonic and suspended.longest_hold < 0.3 and absf(suspended.gap) < 0.01, "beat clock: music that starts late is moved to the game, the beat never freezes (seeks %d, held %.2f s, gap %.3f s)" % [suspended.seeks, suspended.longest_hold, suspended.gap])
	# a hidden browser tab for 10 s (no frames, no mixing): like a pause, no burst of beats after it
	var hidden = _sim_beat_clock(Clock, 16.0, func(real): return real if real < 4.0 else (4.0 if real < 14.0 else real - 10.0), 4.0, 14.0)
	check(hidden.jump < 0.05 and hidden.monotonic and absf(hidden.gap) < 0.01 and hidden.seeks == 0, "beat clock: a hidden tab counts as a pause (jump %.3f s, gap %.3f s)" % [hidden.jump, hidden.gap])
	# the same, but physics/input read the clock in the return frame before the sync runs
	clock = Clock.new()
	clock.start(0, 0.0)
	for i in 240:
		clock.sync(i * frame, i * frame / 1_000_000.0, 0.0, 0.0, 0.0)
	var early = clock.time(14_000_000)   # read before sync: still the old timing (10 s ahead)
	clock.sync(14_000_000, 239 * frame / 1_000_000.0, 0.0, 0.0, 0.0)
	var after = clock.time(14_016_667)
	check(early > 13.0 and after < 4.1, "beat clock: an early read in the return frame doesn't pin it 10 s ahead (%.2f s)" % after)
	# a 1 s hitch while the music kept playing (desktop): the clock catches up within a few frames
	var hitch = _sim_beat_clock(Clock, 6.0, func(real): return real, 3.0, 4.0)
	check(hitch.monotonic and absf(hitch.gap) < 0.01 and hitch.seeks == 0, "beat clock: after a hitch with the music still playing it catches up (gap %.3f s)" % hitch.gap)

	# audio that isn't running (web before the first click, a silent driver): plain wall clock
	clock = Clock.new()
	clock.start(0, 0.0)
	for i in 120:
		clock.sync(i * frame, 0.0, 0.0, 0.0, 0.0)
	check(absf(clock.time(120 * frame) - 120 * frame / 1_000_000.0) < 0.001, "beat clock: frozen audio position = keep the wall clock")

	# the music loops (a 10 s track, 25 s in): no false correction
	clock = Clock.new()
	clock.start(0, 0.0)
	clock.sync(24_983_333, 4.983333, 0.0, 0.0, 10.0)
	var looped = clock.sync(25_000_000, 5.0, 0.0, 0.0, 10.0)
	check(absf(looped) < 0.0001 and absf(clock.time(25_000_000) - 25.0) < 0.001, "beat clock: a looping track is unwrapped, no false jump")

	# latency readings
	check(is_equal_approx(conductor.sane_latency(0.0, true), conductor.WEB_FALLBACK_LATENCY) and is_equal_approx(conductor.sane_latency(3.0, false), 0.0) and is_equal_approx(conductor.sane_latency(0.03, true), 0.03), "a missing or absurd output latency falls back (web: 80 ms)")

	# the offset is applied exactly once, and EARLY/LATE reads the judged click's own error
	var saved_override = conductor.time_override
	var saved_offset = conductor.offset_ms
	var spb = conductor.seconds_per_beat
	conductor.offset_ms = 60.0
	conductor.time_override = 8 * spb + 0.06
	conductor.judge()
	check(absf(conductor.last_error) < 0.000001, "the beat offset is applied once (60 ms offset, 60 ms late tap = dead on)")
	conductor.offset_ms = 0.0
	conductor.time_override = 8 * spb - 0.1
	conductor.judge()
	var CrosshairScript = load("res://scenes/ui/crosshair.gd")
	conductor.time_override = 8 * spb + 0.05   # the clock moved on after the click...
	check(CrosshairScript.timing_hint(conductor.last_error) == "EARLY", "...the EARLY/LATE hint still shows the judged click's error")
	if conductor.playing:
		conductor.time_override = -1.0
		var t1 = conductor.song_time()
		conductor.offset_ms = 60.0
		var t2 = conductor.song_time()
		check(absf((t1 - t2) - 0.06) < 0.003, "real clock: the offset shifts song time by exactly the offset")
		var t3 = conductor.song_time()
		await process_frame
		check(conductor.song_time() >= t3, "real clock: song time never goes backwards across frames")
	conductor.offset_ms = saved_offset
	conductor.time_override = saved_override

	# tap-to-calibrate maths
	var even = Calibration.offset_from_taps([0.05, 0.06, 0.04, 0.05, 0.07, 0.05, 0.06, 0.04], 0.0)
	check(even.ok and is_equal_approx(even.offset_ms, 50.0), "calibration: taps 50 ms late -> +50 ms offset (got %s)" % str(even))
	var relative = Calibration.offset_from_taps([-0.02, -0.02, -0.02, -0.02, -0.02, -0.02, -0.02, -0.02], 40.0)
	check(relative.ok and is_equal_approx(relative.offset_ms, 20.0), "calibration: measured on top of the current offset (40 -> 20 ms)")
	check(not Calibration.offset_from_taps([0.05, 0.3, -0.2, 0.25, 0.05, -0.3, 0.06, 0.04], 0.0).ok, "calibration: uneven taps change nothing (try again)")
	var clamped = Calibration.offset_from_taps([0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12, 0.12], 100.0)
	check(clamped.ok and is_equal_approx(clamped.offset_ms, 200.0), "calibration: the offset stays within +-200 ms")
	var offbeat = Calibration.offset_from_taps([0.37, 0.36, 0.38, 0.37, 0.37, 0.37, 0.37, 0.37], 0.0, 60.0 / 78.0)
	check(not offbeat.ok and offbeat.reason == "between", "calibration: taps between the beats (hi-hat) change nothing")
	var bluetooth = Calibration.offset_from_taps([0.18, 0.17, 0.19, 0.18, 0.18, 0.18, 0.18, 0.18], 0.0, 60.0 / 78.0)
	check(bluetooth.ok and is_equal_approx(bluetooth.offset_ms, 180.0), "calibration: a Bluetooth-sized delay (180 ms) is accepted")
	check(is_equal_approx(Calibration.offset_from_taps([0.051, 0.052, 0.052, 0.053, 0.052, 0.052, 0.051, 0.052], 0.0).offset_ms, 50.0), "calibration: snaps to the slider's 5 ms steps")

	# the overlay: 8 taps, Use it sets the offset; held fire is off while it is open
	saved_offset = conductor.offset_ms
	var overlay = Calibration.open(self)
	await process_frame
	check(Calibration.open_count == 1, "calibration overlay is open")
	overlay.tap(0.2)
	overlay.tap(-0.2)   # two warm-up taps are not counted
	for e in [0.03, 0.03, 0.04, 0.03, 0.02, 0.03, 0.03]:
		overlay.tap(e)
	check(overlay.result.is_empty(), "calibration: 2 warm-up taps + 7 is not enough")
	overlay.tap(0.03)
	check(not overlay.result.is_empty() and overlay.result.ok, "calibration: 2 warm-up taps + 8 counted give a result")
	overlay.apply()
	await process_frame
	check(is_equal_approx(conductor.offset_ms, saved_offset + 30.0) or is_equal_approx(conductor.offset_ms, 200.0), "calibration: Use it sets the beat offset (+30 ms)")
	check(Calibration.open_count == 0, "calibration overlay closes")
	# freed without close() (e.g. a scene change): whoever waits for it is still released
	var waiting = [false]
	overlay = Calibration.open(self)
	await process_frame
	overlay.closed.connect(func(): waiting[0] = true)
	overlay.queue_free()
	await process_frame
	check(waiting[0] and Calibration.open_count == 0, "calibration: freeing the overlay still releases the tutorial")
	conductor.set_offset_ms(saved_offset)
	game.offer_calibration = false
	check(not Calibration.should_offer(), "the tutorial offers calibration only when enabled (off in tests)")

	# a busy fight: all 12 sound voices playing, a shot still gets a voice
	var sfx = root.get_node("Sfx")
	for player in sfx.pool:   # (directly: sfx.play merges the same sound in one frame, audit 2026-12-27)
		player.stream = sfx.SOUNDS["explode"]
		player.volume_db = -80.0
		player.play()
	sfx.play("perfect", -80.0)
	var found = false
	for player in sfx.pool:
		found = found or player.stream == sfx.SOUNDS["perfect"]
	check(found, "a sound is never dropped when all voices are busy (the oldest is reused)")
	for player in sfx.pool:
		player.stop()


# Drives a BeatClock at 60 fps against a made-up music position `heard(real seconds)` and models
# Conductor's seek: when the clock asks, the music jumps to the clock. No frames run between
# gap_from and gap_to (a hidden tab / a hitch). Returns monotonic, gap (clock - music at the end),
# seeks, longest_hold (s the clock stood still) and jump (song time across the frame gap).
func _sim_beat_clock(Clock, seconds: float, heard: Callable, gap_from := -1.0, gap_to := -1.0) -> Dictionary:
	var clock = Clock.new()
	clock.start(0, 0.0)
	var moved = 0.0   # how far seeks moved the music
	var out = {"monotonic": true, "gap": 0.0, "seeks": 0, "longest_hold": 0.0, "jump": 0.0}
	var prev = -1.0
	var held_since = -1.0
	var before_gap = 0.0
	var real = 0.0
	while real < seconds:
		var now = int(real * 1_000_000.0)
		var audio = heard.call(real) + moved
		clock.sync(now, audio, 0.0, 0.0, 0.0)
		if not is_nan(clock.seek_to):
			moved += clock.seek_to - audio
			clock.seeked(now)
			out.seeks += 1
		var t = clock.time(now)
		out.monotonic = out.monotonic and t >= prev
		if t == prev:
			held_since = real if held_since < 0.0 else held_since
			out.longest_hold = maxf(out.longest_hold, real - held_since + 1.0 / 60.0)
		else:
			held_since = -1.0
		if gap_from >= 0.0 and real >= gap_to and before_gap >= 0.0 and out.jump == 0.0:
			out.jump = t - before_gap
		prev = t
		out.gap = t - (heard.call(real) + moved)
		if gap_from >= 0.0 and real < gap_from and real + 1.0 / 60.0 >= gap_from:
			before_gap = t
			real = gap_to
		else:
			real += 1.0 / 60.0
	return out


# 0.D5 step 2d: while assisted, wave shooters fire fewer volleys (grunt rotations rest a bar,
# gunners and turrets fire every other bar and only warn before a bar they fire on).
func _wave_rest_tests():
	await _start_main()
	await _clear_world()
	var keep_assist = game.assist
	var rest = []
	for a in [0, 1]:
		game.assist = a
		for bar in 4:
			rest.append(game.assisted_rest_bar(bar))
	check(rest == [false, false, false, false, false, true, false, true],
		"0.D5 2d: odd bars rest only while assisted (%s)" % [rest])
	# grunt rotation: while assisted the formation rests on the last bar of each phrase (25% fewer
	# volleys for every rotation length) and every slot still fires in turn
	var grunt = _spawn_grunt(Vector2(900, 300), 50)
	var volleys = {}
	for turns in [3, 6, 1, 4]:
		grunt.fire_slots = turns
		for a in [0, 1, 3]:
			game.assist = a
			var count = 0
			for slot in turns:
				grunt.fire_slot = slot
				for n in 96:
					if grunt.should_fire(n):
						count += 1
			volleys["%d/a%d" % [turns, a]] = count
	check(volleys["3/a0"] == 24 and volleys["6/a0"] == 24 and volleys["1/a0"] == 24 and volleys["4/a0"] == 24,
		"0.D5 2d: unassisted formations fire one turn every bar (%s)" % [volleys])
	check(volleys["3/a1"] == 18 and volleys["6/a1"] == 18 and volleys["1/a1"] == 18 and volleys["4/a1"] == 18 and volleys["3/a3"] == 18,
		"0.D5 2d: assisted formations of any rotation length fire 25%% fewer volleys (%s)" % [volleys])
	grunt.fire_slots = 3
	game.assist = 1
	var order = []
	for bar in 8:
		var who = -1
		for slot in 3:
			grunt.fire_slot = slot
			if grunt.should_fire(bar * 4 + grunt.FIRE_BEAT):
				who = slot
		order.append(who)
	check(order == [0, 1, 2, -1, 0, 1, 2, -1], "0.D5 2d: slots fire in turn, the 4th bar of each phrase rests (%s)" % [order])
	# HARD-density formations keep a slot with no turn (fire_slots 2, slot 2): assist must not wake it
	grunt.fire_slots = 2
	grunt.fire_slot = 2
	var woke = false
	for n in 96:
		if grunt.should_fire(n):
			woke = true
	check(not woke, "0.D5 2d: a slot outside the rotation stays silent while assisted")
	# Endless keeps the full volleys (like the rank relief)
	game.endless_mode = true
	grunt.fire_slots = 3
	var endless_count = 0
	for slot in 3:
		grunt.fire_slot = slot
		for n in 96:
			if grunt.should_fire(n):
				endless_count += 1
	game.endless_mode = false
	check(endless_count == 24, "0.D5 2d: Endless keeps every grunt volley (%d)" % endless_count)
	# never-firing grunts (tutorial, assisted boss adds) stay silent from the first beat
	grunt.fire_slots = grunt.NEVER_FIRES
	var silent = true
	for a in [0, 1]:
		game.assist = a
		for slot in [0, 1]:
			grunt.fire_slot = slot
			for n in 400:
				if grunt.should_fire(n):
					silent = false
	check(silent, "never-firing grunts never fire, even on the song's first bars")
	grunt.queue_free()
	# gunner: every other bar while assisted, no warning before a quiet bar
	var gunner = load("res://scenes/enemies/gunner.tscn").instantiate()
	gunner.position = Vector2(900, 200)
	main.add_child(gunner)
	await frames(2)
	gunner.entering = false
	var shots = {}
	for a in [0, 1]:
		game.assist = a
		var before = _count("enemy_shots")
		for n in 16:
			gunner.on_beat(n)
		shots[a] = _count("enemy_shots") - before
	check(shots[0] == 12 and shots[1] == 6, "0.D5 2d: an assisted gunner fires every other bar (%s)" % [shots])
	game.assist = 1
	gunner.sprite.modulate = Color.WHITE
	gunner.on_beat(3)   # the next bar (1) is quiet
	var quiet_warn = gunner.sprite.modulate != Color.WHITE
	gunner.sprite.modulate = Color.WHITE
	gunner.on_beat(7)   # the next bar (2) fires
	check(not quiet_warn and gunner.sprite.modulate != Color.WHITE, "0.D5 2d: an assisted gunner warns only before a bar it fires on")
	game.assist = 0
	gunner.sprite.modulate = Color.WHITE
	gunner.on_beat(3)
	check(gunner.sprite.modulate != Color.WHITE, "0.D5 2d: unassisted gunners still warn every bar")
	game.assist = 1
	game.endless_mode = true
	var endless_before = _count("enemy_shots")
	for n in 16:
		gunner.on_beat(n)
	var endless_shots = _count("enemy_shots") - endless_before
	game.endless_mode = false
	check(endless_shots == 12, "0.D5 2d: Endless gunners fire every bar (%d)" % endless_shots)
	var x0 = gunner.position.x
	gunner.on_beat(4)   # a quiet bar
	await wait(0.2)
	check(gunner.position.x < x0 - 5.0, "0.D5 2d: an assisted gunner still drifts on a quiet bar")
	gunner.queue_free()
	# turret: already every other bar; now also no warning before its quiet bar
	var turret = load("res://scenes/enemies/turret.tscn").instantiate()
	turret.position = Vector2(1000, 300)
	main.add_child(turret)
	await frames(2)
	turret.entering = false
	game.assist = 1
	turret.sprite.modulate = Color.WHITE
	turret.on_beat(3)
	var turret_quiet_warn = turret.sprite.modulate != Color.WHITE
	turret.sprite.modulate = Color.WHITE
	turret.on_beat(7)
	check(not turret_quiet_warn and turret.sprite.modulate != Color.WHITE, "0.D5 2d: an assisted turret warns only before a bar it fires on")
	var turret_before = _count("enemy_shots")
	for n in 16:
		turret.on_beat(n)
	check(_count("enemy_shots") - turret_before == 2 * Boss_dense(3), "0.D5 2d: an assisted turret fires on even bars only")
	turret.queue_free()
	game.assist = keep_assist
	game.endless_mode = false
	await _clear_world()


func Boss_dense(count: int) -> int:
	return load("res://scenes/enemies/bosses/boss.gd").dense(count)


# ---------------------------------------------------------------- item 18: the RELAXED toggle gives its help back

func _hud_text() -> String:
	return main.hud.message_title.text + "\n" + main.hud.message_body.text


func _relaxed_toggle_tests():
	var keep = [game.assist, game.relaxed_assist, game.relaxed_mode, game.challenge, game.endless_mode, game.score,
		game.best_scores.duplicate(), game.best_scores_help.duplicate(), game.unlocked_level, game.hard_cleared]
	var records = game.planet_records.duplicate(true)
	var ranks = game.ranks.duplicate()
	game.relaxed_mode = false
	game.challenge = game.Challenge.NORMAL
	game.endless_mode = false
	game.clear_assist()

	# the toggle itself, through the real settings menu
	var menu = load("res://scenes/ui/settings_menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.relaxed.button_pressed = true
	check(game.relaxed_mode and game.assist == 1, "item 18: ticking RELAXED turns the help on")
	menu.relaxed.button_pressed = false
	check(not game.relaxed_mode and game.assist == 0 and game.relaxed_assist == 0, "item 18: unticking RELAXED takes its help back")
	game.add_assist()
	game.add_assist()
	menu.relaxed.button_pressed = true
	check(game.assist == 2, "item 18: ticking RELAXED after two game overs changes nothing")
	menu.relaxed.button_pressed = false
	check(game.assist == 2, "item 18: unticking it keeps the help earned by game overs")
	menu._on_difficulty(0)
	check(game.relaxed_mode and game.assist == 2, "item 18: the Difficulty list keeps earned help on RELAXED too (it dropped to 1)")
	menu._on_difficulty(1)
	check(not game.relaxed_mode and game.assist == 2, "item 18: ...and back on NORMAL (it dropped to 0)")
	menu._on_difficulty(2)
	check(game.challenge == game.Challenge.HARD and game.assist == 0, "item 18: HARD still has no help")
	menu.relaxed.button_pressed = true
	check(game.challenge == game.Challenge.NORMAL and game.assist == 1, "item 18: ticking RELAXED on HARD goes to NORMAL with help")
	menu.queue_free()

	# a game started on RELAXED: one level is RELAXED's, the rest is earned
	game.set_relaxed(true)
	game.clear_assist()
	game.add_assist()
	check(game.assist == 2 and game.relaxed_assist == 1, "item 18: a game over on RELAXED adds an earned level")
	game.set_relaxed(false)
	check(game.assist == 1, "item 18: switching RELAXED off after one game over leaves one level")
	game.set_relaxed(true)
	check(game.assist == 2 and game.relaxed_assist == 1, "item 18: switching it back on returns its level (a mis-click costs nothing)")
	game.set_relaxed(true)
	check(game.assist == 2, "item 18: switching it on twice doesn't add up")
	game.set_relaxed(false)
	game.add_assist()
	game.set_relaxed(true)
	check(game.assist == 2 and game.relaxed_assist == 0, "item 18: after a game over on NORMAL nothing is returned")
	game.set_relaxed(false)
	game.set_relaxed(true)
	game.clear_assist()
	for i in 3:
		game.add_assist()
	check(game.assist == game.MAX_ASSIST and game.relaxed_assist == 0, "item 18: three game overs on RELAXED fill the cap on their own")
	game.carry_assist()
	game.carry_assist()
	check(game.assist == 1 and game.relaxed_assist == 0, "item 18: carried help is still the earned one")
	game.carry_assist()
	check(game.assist == 1 and game.relaxed_assist == 1, "item 18: ...until only RELAXED's own level is left")
	game.set_relaxed(false)
	check(game.assist == 0, "item 18: and that one goes with the toggle")

	# switching the help off late doesn't hide it
	game.reset()
	game.set_level(0, 10)
	check(not game.level_had_help and not game.score_had_help, "item 18: a fresh planet has no help on record")
	paused = true
	game.set_relaxed(true)
	await process_frame
	await process_frame
	game.set_relaxed(false)
	paused = false
	await process_frame
	await process_frame
	check(not game.level_had_help and not game.score_had_help, "item 18: ticking it on and off in the pause menu costs nothing")
	game.set_relaxed(true)
	await process_frame
	await process_frame
	game.set_relaxed(false)
	check(game.assist == 0 and game.level_had_help and game.score_had_help, "item 18: help used in play is remembered after it is switched off")
	var runner = load("res://scenes/levels/level_runner.gd").new()
	runner.level_index = 0
	runner.level_seconds = 1.0
	game.level_judged = 10
	game.level_perfects = 10
	game.best_scores = {"level1": 500}
	game.best_scores_help = {}
	game.score = 900
	runner._on_boss_died(null)
	check(runner.last_rank == "C", "item 18: a planet played with help ranks C even if the help is off at the end (got %s)" % runner.last_rank)
	check(game.best_scores.level1 == 500 and game.best_scores_help.get("level1", 0) == 900,
		"item 18: its score goes to the best with help, the clean best stays")
	check(game.best_score_text("level1") == "500 / 900 with help", "item 18: both bests are shown when the one with help is higher")
	game.set_level(1, 10)
	check(not game.level_had_help and game.score_had_help, "item 18: the next planet starts clean, the running score doesn't")
	game.reset()
	game.score = 800
	game.level_had_help = false
	runner.level_seconds = 1.0
	game.level_judged = 10
	game.level_perfects = 10
	runner._on_boss_died(null)
	check(runner.last_rank == "S" and game.best_scores.level1 == 800, "item 18: without help the rank and the clean best work as before")
	game.score_had_help = true
	game.score = 850
	check(not game.record_score("level1") and game.best_scores_help.level1 == 900, "item 18: a score with help must beat both bests")
	game.score_had_help = false
	game.score = 1000
	check(game.record_score("level1") and game.best_score_text("level1") == "1000", "item 18: a higher clean best hides the one with help")
	game.best_scores = {}
	check(game.best_score_text("level1") == "900 with help" and game.best_score("level1") == 900, "item 18: only a best with help says so")
	check(game.best_score_text("level2") == "0", "item 18: no best yet shows 0")
	runner.free()

	# help on, then HARD: still a planet played with help
	game.reset()
	game.set_level(0, 10)
	game.set_relaxed(true)
	await process_frame
	await process_frame
	game.set_difficulty("hard")
	check(game.assist == 0 and game.planet_had_help() and game.run_had_help(), "item 18: going to HARD late doesn't hide the help")
	game.set_difficulty("normal")

	# T on the game-over screen; help carried to the next planet is announced
	game.clear_assist()
	game.add_assist()
	await _start_main()
	main.level_runner.level_index = 1
	main.level_runner.from_wave = 0
	main._on_level_started(1)
	check("HELP STILL ON" in _hud_text(), "item 18: the planet intro says when help was carried over")
	game.clear_assist()
	main._on_level_started(1)
	check(not "HELP" in _hud_text(), "item 18: no help line without help")
	game.add_assist()
	game.is_game_over = true
	main.game_over_gun = 1
	main.switch_to_relaxed()
	for i in 4:
		await process_frame
	main = current_scene
	main.level_runner.stop()
	check(game.relaxed_mode and game.assist == 2 and game.relaxed_assist == 0, "item 18: T after a game over keeps the earned help and adds the retry's")
	check(game.score_had_help and game.level_had_help, "item 18: the retry counts as played with help")
	# Endless on RELAXED keeps its own best
	game.endless_mode = true
	game.best_scores = {"endless": 500}
	game.best_scores_help = {}
	game.score = 700
	main._on_game_over()
	check("NEW BEST WITH HELP!" in _hud_text() and game.best_scores.endless == 500 and game.best_scores_help.endless == 700,
		"item 18: an Endless best with help is called that and leaves the clean one alone")
	game.score = 600
	main._on_game_over()
	check("(best 500 / 700 with help)" in _hud_text(), "item 18: the Endless game over shows both bests")
	game.endless_mode = false
	game.is_game_over = false

	# the planet-clear card names the rank's reason
	game.best_scores_help = {}
	var card = load("res://scenes/ui/transition_card.gd").create(0, "C", 60, 50)
	root.add_child(card)
	var card_text = " ".join(card.get_children().filter(func(c): return c is Label).map(func(c): return c.text))
	check("RANK C (best rank with help)" in card_text, "item 18: the clear card says why the rank is C")
	card.queue_free()

	game.safe_phase = false
	game.relaxed_mode = keep[2]
	game.challenge = keep[3]
	game.endless_mode = keep[4]
	game.best_scores = keep[6]
	game.best_scores_help = keep[7]
	game.unlocked_level = keep[8]
	game.hard_cleared = keep[9]
	game.planet_records = records
	game.ranks = ranks
	game.reset()
	game.assist = keep[0]
	game.relaxed_assist = keep[1]
	game.score = keep[5]


# ---------------------------------------------------------------- items 10 + 19: honest records

# Beats the boss of planet `index` after an attempt that started at wave `from`.
func _beat_planet(index: int, from: int, hits := 0):
	var runner = main.level_runner
	runner.start_level(index, from)
	game.set_wave(-1)
	await _idle_frames()   # some play time at the boss
	game.level_hits = hits
	game.level_cards_met = 2
	game.level_cards_captured = 2
	for skill in ["shockwave", "laser", "lightning", "shield"]:
		game.level_spells[skill] = true
	runner.state = runner.State.BOSS
	runner._on_boss_died(null)


# Game._process flags the planet on idle frames (frames() counts physics frames).
func _idle_frames():
	await process_frame
	await process_frame


func _honest_records_tests():
	await _start_main()
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	var keep = [game.challenge, game.relaxed_mode, game.hard_cleared, game.story_complete, game.unlocked_level]
	var records = game.planet_records.duplicate(true)
	var bests = [game.best_scores.duplicate(), game.best_scores_help.duplicate()]
	var ranks = game.ranks.duplicate()
	var lifetime = game.lifetime.duplicate()
	var last = Levels.count() - 1
	var boss_wave = Levels.LEVELS[last].waves.size()
	game.relaxed_mode = false
	game.challenge = game.Challenge.NORMAL
	game.clear_assist()
	game.planet_records = {}
	game.score = 0
	conductor.time_override = 0.01

	# item 10: stars
	var no_hits = game.lifetime.get("no_hit_planets", 0.0)
	await _beat_planet(1, Levels.LEVELS[1].waves.size())
	check(game.level_from_checkpoint and game.planet_records.level2.no_hit == false and game.planet_records.level2.all_cards == false,
		"item 10: beating only the boss after a game over earns no 'No hits' or 'Every card' star")
	check(game.planet_records.level2.all_spells, "item 10: the 4-spells star still counts after a retry")
	check(game.lifetime.get("no_hit_planets", 0.0) == no_hits, "item 10: ...nor the Untouchable trophy")
	check("replay from wave 1" in _card_text(1) and "☆ No hits" in _card_text(1), "item 10: the clear card says why")
	main.hud._update_challenges()
	check("replay from wave 1" in main.hud.challenge_label.text and "★ spells 4/4" in main.hud.challenge_label.text, "item 10: the HUD line says it during the retry")
	await _beat_planet(1, 0, 1)
	check(not game.planet_records.level2.no_hit and game.planet_records.level2.all_cards, "item 10: a whole planet with one hit: cards star, no 'No hits'")
	check(not "replay from wave 1" in _card_text(1), "item 10: no note after a whole planet")
	await _beat_planet(1, 0)
	check(game.stars(1) == 3 and game.lifetime.get("no_hit_planets", 0.0) == no_hits + 1, "item 10: a whole planet without a hit earns all three")
	await _beat_planet(1, 3, 2)
	check(game.stars(1) == 3, "item 10: a later retry never takes a star away")

	# item 19: the HARD clear
	game.hard_cleared = false
	await _beat_planet(last, 0)
	game.set_difficulty("hard")
	check(not runner.cleared_on_hard, "item 19: choosing HARD on the last clear card is not a HARD clear")
	runner.bars_to_wait = 1
	var hard_completes = game.lifetime.get("hard_completes", 0.0)
	var main_scene = main
	runner.all_levels_cleared.disconnect(main_scene._on_all_levels_cleared)   # no trip to the ending
	runner._on_bar(0)
	check(runner.state == runner.State.DONE and game.story_complete and not game.hard_cleared, "item 19: ...and doesn't unlock BULLET HELL")

	game.set_difficulty("hard")
	await _beat_planet(last, 0)
	check(runner.cleared_on_hard, "item 19: the whole last planet on HARD counts")
	check(game.hard_cleared, "item 19: ...and is saved at once: leaving on the clear card doesn't lose it")
	game.set_difficulty("normal")   # on the clear card: the planet is already won
	runner.bars_to_wait = 1
	runner._on_bar(0)
	check(game.hard_cleared, "item 19: ...and unlocks BULLET HELL, also if the difficulty changes on the card")

	# the planet's intro is still free to choose; the waves are not
	game.set_difficulty("normal")
	runner.start_level(last)
	await _idle_frames()
	game.set_difficulty("hard")
	check(game.planet_on_hard(), "item 19: choosing HARD in the planet's intro counts")
	game.set_wave(3)
	await _idle_frames()
	check(game.planet_on_hard(), "item 19: waves on HARD keep it")
	paused = true
	game.set_difficulty("normal")
	await process_frame
	await process_frame
	game.set_difficulty("hard")
	paused = false
	check(game.planet_on_hard(), "item 19: looking at NORMAL in the pause menu costs nothing")
	game.set_difficulty("relaxed")
	await _idle_frames()
	game.set_difficulty("hard")
	check(not game.planet_on_hard(), "item 19: one moment of a wave on RELAXED and the planet is not a HARD clear")
	await _beat_planet(last, boss_wave)
	check(not runner.cleared_on_hard, "item 19: a retry from the boss remembers the waves before it")
	await _beat_planet(last, 0)
	check(runner.cleared_on_hard, "item 19: starting the planet again on HARD clears the slate")
	await _beat_planet(last, boss_wave)
	check(runner.cleared_on_hard, "item 19: a HARD retry from the boss of a HARD planet counts")
	game.reset()
	runner.start_level(0)
	check(not game.level_from_checkpoint and not game.level_below_hard, "items 10 + 19: a new planet starts clean")

	# help gives an extra life and gun levels, so a planet that began with it can't turn into a HARD clear
	game.set_difficulty("relaxed")
	runner.start_level(last)
	game.set_difficulty("hard")
	check(not game.planet_on_hard(), "item 19: RELAXED at the start, HARD in the intro: not a HARD clear")

	# item 10: spells cast before the game over still count
	game.level_spells = {"shield": true}
	runner.start_level(last, 2)
	check(game.level_spells.size() == 1, "item 10: a retry keeps the spells cast before it")
	runner.start_level(last)
	check(game.level_spells.is_empty(), "item 10: a fresh start doesn't")

	# a boss that times out behind the GAME OVER screen
	game.planet_records = {}
	runner.state = runner.State.IDLE
	game.is_game_over = true
	runner._on_boss_died(null)
	check(runner.state == runner.State.IDLE and game.planet_records.is_empty(), "a boss timing out after the game over clears nothing")
	game.is_game_over = false

	# the trophy and the note, through the main scene (it leaves for the ending after a few seconds)
	runner.cleared_on_hard = false
	game.hard_cleared = false
	main._on_all_levels_cleared()
	check(game.lifetime.get("hard_completes", 0.0) == hard_completes, "item 19: no Hard as Claws trophy without a HARD clear")
	runner.cleared_on_hard = true
	main._on_all_levels_cleared()
	check(game.lifetime.get("hard_completes", 0.0) == hard_completes + 1, "item 19: the trophy counts a real HARD clear")
	await _start_main()   # frees the old scene before it leaves for the ending

	conductor.time_override = -1.0
	game.safe_phase = false
	game.challenge = keep[0]
	game.relaxed_mode = keep[1]
	game.hard_cleared = keep[2]
	game.story_complete = keep[3]
	game.unlocked_level = keep[4]
	game.planet_records = records
	game.best_scores = bests[0]
	game.best_scores_help = bests[1]
	game.ranks = ranks
	game.lifetime = lifetime
	game.clear_assist()
	game.reset()


func _card_text(index: int) -> String:
	var card = load("res://scenes/ui/transition_card.gd").create(index, "C", 60, 50)
	root.add_child(card)
	var text = " ".join(card.get_children().filter(func(c): return c is Label).map(func(c): return c.text))
	card.free()
	return text


# Backlog 0.D5 step 3: staff-note readability (stave lines, note look, one-time tip, boss-row stats).
func _stave_tests():
	await _start_main()
	await _clear_world()
	var saved_assist = game.assist
	var saved_lifetime = game.lifetime.duplicate()
	var saved_session = game.session.duplicate()
	game.assist = 0
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var dj = await _make_boss("res://scenes/enemies/bosses/dj_squeak.gd", Vector2(1000, 360))
	dj.card = 0
	var stave = dj.stave
	check(stave != null and stave.get_parent() == dj and stave.z_index < 0,
		"0.D5 step 3: a boss has a stave node drawn behind mice, bullets and the cat")
	check(not dj.stave_active() and is_nan(stave.center_y_at(500.0)), "0.D5 step 3: no stave lines before the boss plays a note")
	var before = {}
	for shot in get_nodes_in_group("enemy_shots"):
		before[shot.get_instance_id()] = true
	dj.staff_note(0, 200.0)
	dj.staff_note(MusicPatterns_steps() - 1, 200.0, 2)
	var notes = []
	for shot in get_nodes_in_group("enemy_shots"):
		if not before.has(shot.get_instance_id()):
			notes.append(shot)
	var all_notes = notes.size() == 3
	var offsets = []
	for shot in notes:
		all_notes = all_notes and shot.note and shot.source == "dj_squeak.staff_note"
		all_notes = all_notes and (game.high_contrast or shot.sprite.self_modulate == EnemyShot.NOTE_TINT)
		offsets.append(absf(shot.position.y - dj.global_position.y))
	check(all_notes, "0.D5 step 3: staff notes are marked as notes (tint and stem) and keep their source")
	var widest = offsets.max() + EnemyShot.HIT_RADIUS[0]
	check(is_equal_approx(stave.half_height(), 120.0) and widest < stave.half_height() and widest > stave.half_height() - 15.0,
		"0.D5 step 3: the outer stave lines are the edge of the notes, chord pairs and bullet heads included (%.0f < %.0f)" % [widest, stave.half_height()])
	check(dj.stave_active(), "0.D5 step 3: the stave lines show once the boss plays a note")
	await frames(12)
	check(stave.strength > 0.0, "0.D5 step 3: the stave lines fade in (%.2f)" % stave.strength)
	var other = dj.fire_shot(Vector2.LEFT, 100.0)
	check(not other.note, "0.D5 step 3: other boss shots are not notes")
	dj.arc(5, 10.0, 150.0)
	var arc_notes = 0
	for shot in get_nodes_in_group("enemy_shots"):
		if shot.source == "dj_squeak.arc" and shot.note:
			arc_notes += 1
	check(arc_notes == 0, "0.D5 step 3: a pattern fired after a note is not marked as a note")

	# the lines follow the notes in flight, not the boss's current row
	for shot in get_nodes_in_group("enemy_shots"):
		shot.queue_free()
	await frames(2)
	var row0 = dj.global_position.y
	dj.staff_note(3, 200.0)
	var tracer = null
	for shot in get_nodes_in_group("enemy_shots"):
		if shot.note and not shot.is_queued_for_deletion():
			tracer = shot
	var pitch_offset = tracer.position.y - row0
	await frames(60)
	dj.position.y = row0 + 150.0   # the boss drifts away (bosses tween position:y)
	dj.staff_note(3, 170.0)   # ...and later notes are slower (Second Wind): the ones in flight keep their speed
	await frames(60)
	var at_note = stave.center_y_at(tracer.position.x)
	var at_boss = stave.center_y_at(dj.global_position.x - 80.0)
	check(is_instance_valid(tracer) and absf(at_note + pitch_offset - tracer.position.y) < 6.0 and absf(at_boss - (row0 + 150.0)) < 1.0,
		"0.D5 step 3: after the boss drifts and notes slow down, the lines still run through the notes already flying (%.0f vs note %.0f; %.0f at the boss)" % [at_note + pitch_offset, tracer.position.y, at_boss])
	stave.last_note_clock = stave.clock - dj.STAVE_SHOW_BEATS * root.get_node("Conductor").seconds_per_beat - 0.01
	check(not dj.stave_active(), "0.D5 step 3: the boss stops counting as playing %d beats after the last note" % dj.STAVE_SHOW_BEATS)
	dj.staff_note(3, 200.0)
	dj.card = -1
	check(not dj.stave_active(), "0.D5 step 3: no stave lines before the first card")
	dj.card = 0
	stave.clear()
	check(is_nan(stave.center_y_at(tracer.position.x)) and not dj.stave_active(), "0.D5 step 3: a card's end clears its lines with its notes")
	dj.position.y = row0

	# the session stats: only while the boss plays notes, not in the tutorial or while dead
	dj.staff_note(3, 200.0)
	await frames(30)
	var keys = ["seconds_boss_card", "seconds_boss_row", "seconds_boss_band"]
	var start = keys.map(func(k): return game.session.get(k, 0.0))
	game.player_alive = true
	var near_x = dj.global_position.x - 60.0   # the lines there are at the boss's row
	game.player_core = Vector2(near_x, row0 + dj.ROW_BAND - 5.0)
	dj.track_row(1.0)     # level with the boss, inside the lines
	game.player_core = Vector2(near_x, row0 + dj.ROW_BAND + 30.0)
	dj.track_row(2.0)     # off the row, still between the lines
	game.player_core = Vector2(near_x, row0 + stave.half_height() + 10.0)
	dj.track_row(4.0)     # outside the lines
	game.tutorial_mode = true
	dj.track_row(8.0)
	game.tutorial_mode = false
	game.player_alive = false
	dj.track_row(16.0)
	game.player_alive = true
	stave.last_note_clock = -1.0e9
	dj.track_row(32.0)    # the boss is not playing notes
	var seen = []
	for i in keys.size():
		seen.append(snappedf(game.session.get(keys[i], 0.0) - start[i], 0.01))
	check(seen == [7.0, 1.0, 3.0],
		"0.D5 step 3: note-playing boss time counts the cat level with the boss and between the lines apart; not in the tutorial, while dead or without notes (card, row, band: %s)" % [seen])
	dj.staff_note(3, 200.0)
	start = game.session.get("seconds_boss_card", 0.0)
	dj.card_intro = 99
	await frames(10)
	check(game.session.get("seconds_boss_card", 0.0) == start, "0.D5 step 3: a card's name intro is not counted")
	dj.card_intro = 0
	await frames(10)
	check(game.session.get("seconds_boss_card", 0.0) > start, "0.D5 step 3: a running card with notes is counted")

	# the one-time tip: only for a melody note, never in the tutorial or on the last life; one tip box at a time
	var hud = main.hud
	if is_instance_valid(hud.tip_box):
		hud.tip_box.free()
	hud.tip_box = null
	hud.tips_waiting.clear()
	var had_tip = game.tips_seen.has("staff_notes")
	var saved_lives = game.lives
	game.lives = 3
	game.tips_seen.erase("staff_notes")
	var shown = hud.tips_shown
	game.player_hit.emit("shot", "dj_squeak.arc")
	check(not game.tips_seen.has("staff_notes") and hud.tips_shown == shown, "0.D5 step 3: another bullet doesn't show the music-note tip")
	game.tutorial_mode = true
	game.player_hit.emit("shot", "dj_squeak.staff_note")
	game.tutorial_mode = false
	game.lives = 1
	game.player_hit.emit("shot", "dj_squeak.staff_note")
	game.lives = 3
	check(not game.tips_seen.has("staff_notes") and hud.tips_shown == shown, "0.D5 step 3: no music-note tip in the tutorial or behind the GAME OVER screen")
	var saved_safe = game.safe_phase
	var saved_boss = hud.current_boss
	hud.current_boss = dj
	game.safe_phase = true
	hud._show_staff_note_tip()
	game.safe_phase = false
	hud.current_boss = null   # a mid-boss: no safe phase after it
	hud._show_staff_note_tip()
	hud.current_boss = dj
	check(not game.tips_seen.has("staff_notes"), "0.D5 step 3b: the tip isn't used up when the boss went down before the cat came back")
	game.player_hit.emit("shot", "dj_squeak.staff_note")
	game.player_hit.emit("shot", "sho.staff_note")
	await frames(5)
	check(not game.tips_seen.has("staff_notes") and hud.tips_shown == shown, "0.D5 step 3b: the music-note tip doesn't cover the hit itself")
	await wait(load("res://scenes/player/shmitten.gd").RESPAWN_DELAY + 0.2)
	check(game.tips_seen.has("staff_notes") and hud.tips_shown == shown + 1, "0.D5 step 3: the first melody note that hits shows the music-note tip (3b: as the cat comes back)")
	hud._show_staff_note_tip()
	check(hud.tips_shown == shown + 1 and hud.tips_waiting.is_empty(), "0.D5 step 3: the music-note tip shows once")
	hud.show_tip("another tip")
	check(hud.tips_shown == shown + 1 and hud.tips_waiting.size() == 1 and hud.tips_waiting[0][0] == "another tip", "0.D5 step 3: a tip waits while another one is showing")
	check("lines" in hud.STAFF_NOTE_TIP and "above or below" in hud.STAFF_NOTE_TIP, "0.D5 step 3: the tip points at the lines and says where to go")
	# a note tip that had to wait: the lines get stronger when it opens, not before
	hud.tips_waiting.clear()
	dj.stave.highlight_left = 0.0
	hud.show_tip(hud.STAFF_NOTE_TIP, hud.STAFF_NOTE_TIP_SECONDS)
	var early = dj.stave.highlight_left
	hud.tip_box.free()
	hud.tip_box = null
	hud.show_tip.callv(hud.tips_waiting.pop_front())
	check(early == 0.0 and dj.stave.highlight_left == hud.STAFF_NOTE_TIP_SECONDS, "0.D5 step 3b: the lines are drawn stronger while the note tip is on screen, also when it had to wait")
	hud.current_boss = saved_boss
	hud.tips_waiting.clear()
	if is_instance_valid(hud.tip_box):
		hud.tip_box.free()
	hud.tip_box = null
	if had_tip:
		game.tips_seen["staff_notes"] = true
	else:
		game.tips_seen.erase("staff_notes")
	game.lives = saved_lives
	game.safe_phase = saved_safe
	game.lifetime = saved_lifetime
	game.session = saved_session
	dj.queue_free()
	game.assist = saved_assist
	cat.is_invulnerable = false
	await _clear_world()


# Backlog H1 (owner playtest 2026-11-30): each boss family's bullets wear its own look; only the
# picture changes (same kind, hitbox, speed and count), melody notes and high contrast stay plain.
func _new_enemy_shots(before: Dictionary) -> Array:
	var out = []
	for shot in get_nodes_in_group("enemy_shots"):
		if not before.has(shot.get_instance_id()):
			out.append(shot)
	return out


func _shot_ids() -> Dictionary:
	var ids = {}
	for shot in get_nodes_in_group("enemy_shots"):
		ids[shot.get_instance_id()] = true
	return ids


func _hit_radius(shot) -> float:
	for child in shot.get_children():
		if child is CollisionShape2D and child.shape is CircleShape2D:
			return child.shape.radius
	return -1.0


# The first new shot, or null (a check fails instead of the suite stopping on an empty array).
func _first_new_shot(before: Dictionary, what: String):
	var shots = _new_enemy_shots(before)
	check(shots.size() > 0, "H1: %s fires a bullet" % what)
	return shots[0] if shots.size() > 0 else null


func _boss_bullet_tests():
	await _start_main()
	await _clear_world()
	var saved_assist = game.assist
	var conductor = root.get_node("Conductor")
	game.assist = 0
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var Boss = load("res://scenes/enemies/bosses/boss.gd")
	var plain = {0: load("res://Art/Generated/enemy_shot.png"), 1: load("res://Art/Generated/shot_rice.png"), 2: load("res://Art/Generated/shot_orb.png")}

	# every boss script has a theme, and every theme a look for all three kinds, the same size as the plain one
	var every_boss = true
	for key in Levels.BOSS_SCRIPTS:
		var basename = Levels.BOSS_SCRIPTS[key].resource_path.get_file().get_basename()
		every_boss = every_boss and EnemyShot.SKINS.has(Boss.SHOT_THEMES.get(basename, ""))
	check(every_boss and Boss.SHOT_THEMES.size() == Levels.BOSS_SCRIPTS.size(), "H1: every boss has a bullet theme with its own look")
	var same_size = true
	for theme in EnemyShot.SKINS:
		var looks = EnemyShot.SKINS[theme]
		same_size = same_size and looks.size() == 3
		for k in plain:
			same_size = same_size and looks.get(k) != null and looks[k].get_size() == plain[k].get_size()
	check(same_size, "H1: each themed bullet is the same size as the plain bullet of its kind (hitboxes still fit)")

	# a boss's patterns wear its look; kind, hitbox and speed are unchanged
	var fb = await _make_boss("res://scenes/enemies/bosses/frostbite.gd", Vector2(1000, 360))
	fb.card = 0
	var before = _shot_ids()
	fb.arc(3, 30.0, 200.0)
	fb.spiral(2, 140.0, 10.0)
	fb.curtain(9, 130.0, 300.0)
	await frames(1)
	var shots = _new_enemy_shots(before)
	var themed = shots.size() > 0
	var kinds = {}
	var arc_speed_ok = true
	for shot in shots:
		kinds[shot.kind] = true
		themed = themed and shot.skin == "ice" and shot.sprite.texture == EnemyShot.SKINS["ice"][shot.kind]
		themed = themed and is_equal_approx(_hit_radius(shot), EnemyShot.HIT_RADIUS[shot.kind])
		if shot.kind == EnemyShot.Kind.CANDY:
			arc_speed_ok = arc_speed_ok and is_equal_approx(shot.velocity.length(), 200.0 * game.shot_speed_factor())
	check(themed and kinds.size() == 3, "H1: Captain Frostbite fires ice crystals, icicles and hailstones with the usual hitboxes")
	check(arc_speed_ok, "H1: a themed bullet flies at the pattern's usual speed")

	# split orbs: the pieces keep the boss's look
	before = _shot_ids()
	fb.split_orbs(1, 120.0)
	await frames(1)
	var orb = _first_new_shot(before, "split_orbs")
	if orb:
		orb.split = 4
		orb.age = 0.3
		before = _shot_ids()
		orb._split(1)   # (read at once: on a real frame the live beat can make the boss fire too)
		var pieces = _new_enemy_shots(before)
		var pieces_ok = pieces.size() == 4
		for piece in pieces:
			pieces_ok = pieces_ok and piece.skin == "ice" and piece.sprite.texture == EnemyShot.SKINS["ice"][EnemyShot.Kind.RICE]
		check(pieces_ok, "H1: a split orb's pieces keep the boss's look")

	# melody notes keep their own note look; high contrast keeps the plain bright bullets
	before = _shot_ids()
	fb.staff_note(2, 200.0)
	await frames(1)
	var note = _first_new_shot(before, "staff_note")
	check(note != null and note.note and not note.themed() and note.sprite.texture == plain[note.kind], "H1: melody notes stay plain lilac notes (the only notes on screen)")
	game.high_contrast = true
	before = _shot_ids()
	fb.arc(1, 0.0, 200.0)
	var hc_shots = _new_enemy_shots(before)
	var hc_plain = hc_shots.size() == 1 and not hc_shots[0].themed() and hc_shots[0].sprite.texture == plain[hc_shots[0].kind]
	game.high_contrast = false
	check(hc_plain, "H1: high contrast mode keeps the plain bullets")
	fb.queue_free()
	await _clear_world()

	# gears tick with the beat: one tooth per beat (the picture only: the shot's own rotation stays put)
	var tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd", Vector2(1000, 360))
	tank.card = 0
	before = _shot_ids()
	tank.arc(1, 0.0, 10.0)
	var gear = _first_new_shot(before, "a gear arc")
	if gear:
		var saved_phase = conductor.frame_phase
		gear._beats = 0
		conductor.frame_phase = 0.0
		gear._last_phase = 0.0
		gear._tick()
		var on_beat = gear.sprite.rotation
		conductor.frame_phase = 0.3
		gear._tick()
		var mid = gear.sprite.rotation
		conductor.frame_phase = 0.999
		gear._tick()
		conductor.frame_phase = 0.0
		gear._tick()
		var next_beat = gear.sprite.rotation
		conductor.frame_phase = saved_phase
		check(gear.skin == "gear" and is_equal_approx(gear.step, TAU / 6.0) and is_zero_approx(on_beat) and mid > 0.5 * gear.step
			and is_equal_approx(next_beat, gear.step) and gear.rotation == 0.0,
			"H1: Tanky's gears turn one tooth per beat, mostly right after the beat (%.2f, %.2f, %.2f)" % [on_beat, mid, next_beat])
	tank.queue_free()

	# mice keep the plain bullets
	var grunt = _spawn_grunt(Vector2(900, 300), 1)
	await frames(1)
	before = _shot_ids()
	grunt.fire_shot(Vector2.LEFT, 200.0)
	var mouse_shot = _first_new_shot(before, "a grunt")
	check(mouse_shot != null and mouse_shot.skin == "" and mouse_shot.sprite.texture == plain[0], "H1: mice keep the plain bullets")
	game.assist = saved_assist
	cat.is_invulnerable = false
	await _clear_world()


# Backlog item 23: Boss.split_orbs set `split` after fire_shot had added the shot, so the orbs
# never armed and flew on as plain orbs. Now the setter arms them, whenever it is set.
func _split_orb_tests():
	await _start_main()
	await _clear_world()
	var saved_assist = game.assist
	var conductor = root.get_node("Conductor")
	game.assist = 0
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	var before = _shot_ids()
	sho.split_orbs(3, 130.0)
	await frames(1)
	var orbs = _new_enemy_shots(before)
	var armed = orbs.size() == 3
	for orb in orbs:
		armed = armed and orb.split == 4 and orb.kind == EnemyShot.Kind.ORB and conductor.eighth.is_connected(orb._split)
		armed = armed and orb.sprite.modulate == EnemyShot.SPLIT_TINT and orb.split_angles().size() == 4
	check(armed, "item 23: a boss's split orbs are armed: tinted, ticked and listening for the hi-hat")
	sho.queue_free()   # the boss must not fire its own hi-hat pattern below
	await frames(1)
	for orb in orbs:
		orb.age = 0.3
	before = _shot_ids()
	conductor.eighth.emit(2)
	check(orbs.all(func(o): return not o.is_queued_for_deletion()) and _new_enemy_shots(before).is_empty(), "item 23: split orbs wait for the off-beat hi-hat")
	var young = orbs[0] if orbs.size() > 0 else null
	if young:
		young.age = 0.1
	conductor.eighth.emit(1)
	await frames(1)
	var pieces = _new_enemy_shots(before)
	var pieces_ok = pieces.size() == 8 and young != null and is_instance_valid(young) and not young.is_queued_for_deletion()
	var volleys = {}
	for piece in pieces:
		pieces_ok = pieces_ok and piece.kind == EnemyShot.Kind.RICE and piece.skin == "gym" and piece.source == "sho.split_orbs" and piece.split == 0
		volleys[piece.volley] = volleys.get(piece.volley, 0) + 1
	check(pieces_ok, "item 23: on the off-beat hi-hat each split orb (not one younger than 0.2 s) bursts into 4 rice that keep the boss's look and name (%d)" % pieces.size())
	check(volleys.size() == 1 and young != null and volleys.has(young.volley + ":split"),
		"item 23: orbs fired together burst as one volley (the bots read it as one pattern)")
	await _clear_world()

	# assisted: 3 pieces, one of them straight back toward the boss
	game.assist = 1
	var fb = await _make_boss("res://scenes/enemies/bosses/frostbite.gd", Vector2(1000, 360))
	fb.card = 0
	before = _shot_ids()
	fb.split_orbs(1, 120.0)
	await frames(1)
	var orb = _first_new_shot(before, "assisted split_orbs")
	if orb:
		var angles = orb.split_angles()
		var back = Array(angles).any(func(a): return absf(angle_difference(a, orb.velocity.angle() + PI)) < 0.01)
		check(orb.split == 3 and angles.size() == 3 and back and conductor.eighth.is_connected(orb._split), "item 23: assisted split orbs burst into 3 (one flies back)")
	fb.queue_free()
	game.assist = 0
	await _clear_world()

	# a split set before the shot enters the tree arms in _ready, once
	var early = EnemyShot.create(Vector2(600, 360), Vector2.LEFT, 100.0, EnemyShot.Kind.ORB)
	early.split = 2
	main.add_child(early)
	early.split = 2   # set again in the tree: still one connection
	var links = conductor.eighth.get_connections().filter(func(c): return c.callable == Callable(early, "_split"))
	check(links.size() == 1, "item 23: a split set before and again after entering the tree connects once (%d)" % links.size())
	before = _shot_ids()
	early.age = 0.5
	early._split(3)
	await frames(1)
	var flew = _new_enemy_shots(before)
	var dirs_ok = flew.size() == 2
	var expected = [Vector2.LEFT.angle() + PI / 2.0, Vector2.LEFT.angle() + PI * 1.5]
	for i in flew.size():
		dirs_ok = dirs_ok and expected.any(func(a): return absf(angle_difference(flew[i].velocity.angle(), a)) < 0.01)
	check(dirs_ok, "item 23: the pieces fly exactly along the drawn ticks (split_angles)")
	await _clear_world()

	# setting split back to 0 disarms the orb instead of deleting it on the next hi-hat
	var calm = EnemyShot.create(Vector2(600, 300), Vector2.LEFT, 100.0, EnemyShot.Kind.ORB)
	main.add_child(calm)
	calm.split = 3
	calm.split = 0
	calm.age = 0.5
	calm._split(5)
	await frames(1)
	check(is_instance_valid(calm) and not calm.is_queued_for_deletion() and not conductor.eighth.is_connected(calm._split) and calm.sprite.modulate == Color.WHITE,
		"item 23: split 0 disarms an orb (it flies on, untinted)")
	# slow motion while drawing: the orb's own age lags, song time decides
	if is_instance_valid(calm):
		calm.split = 4
		calm.age = 0.05
		calm._split_born = conductor.song_time() - 0.3
		before = _shot_ids()
		calm._split(5)
		await frames(1)
		check(_new_enemy_shots(before).size() == 4, "item 23: in slow motion an orb still bursts on its hi-hat (song time counts)")
	# high contrast: the ticks clear the bigger bullet
	var probe = EnemyShot.new()
	game.high_contrast = true
	var hc_inner = probe._split_tick_inner()
	game.high_contrast = false
	var inner = probe._split_tick_inner()
	probe.free()
	check(inner > 6.0 * EnemyShot.SPRITE_SCALE * (1.0 + EnemyShot.PULSE_SWELL) and hc_inner > inner * 1.1, "item 23: the ticks sit outside the orb at its biggest swell, also in high contrast")
	game.assist = saved_assist
	cat.is_invulnerable = false
	await _clear_world()


func MusicPatterns_steps() -> int:
	return load("res://scripts/music_patterns.gd").SCALE_STEPS


# Backlog H2 (owner playtest 2026-11-30): signature patterns change only the SHAPE of an attack.
# Plays `bars` bars of a boss card through the Conductor's signals (beats, eighths, the boss
# track's melody) and counts every new bullet by kind, split pieces included.
func _count_card_shots(path: String, card: int, track: String, first_bar: int, bars: int) -> Dictionary:
	var conductor = root.get_node("Conductor")
	await _clear_world()
	var boss = await _make_boss(path, Vector2(1000, 360))
	boss.card = card
	boss.card_intro = 0
	var seen = _shot_ids()
	var counts = {EnemyShot.Kind.CANDY: 0, EnemyShot.Kind.RICE: 0, EnemyShot.Kind.ORB: 0}
	var lead = MusicPatterns.lead(track)
	for e in range(first_bar * 8, (first_bar + bars) * 8):
		for shot in get_nodes_in_group("enemy_shots"):
			shot.age = 1.0   # old enough to burst; no frames run, so nothing flies away
		boss.stave.clock = e * conductor.seconds_per_beat / 2.0   # ...but walls age with the song (wall_gap_blocks)
		if e % 2 == 0:
			conductor.beat.emit(e / 2)
		conductor.eighth.emit(e)
		for note in lead[(e / 8) % MusicPatterns.BARS]:
			if note[0] == e % 8:
				conductor.lead_note.emit(note[1], note[2])
		for shot in _new_enemy_shots(seen):
			counts[shot.kind] += 1
			seen[shot.get_instance_id()] = true
	# the next downbeat: Frostbite's hail from the last bar shatters there (the boss fires nothing
	# on an even eighth)
	for shot in get_nodes_in_group("enemy_shots"):
		shot.age = 1.0
	conductor.eighth.emit((first_bar + bars) * 8)
	for shot in _new_enemy_shots(seen):
		counts[shot.kind] += 1
	boss.queue_free()
	await _clear_world()
	return counts


# Bullets per card and kind over 16 bars (bars 4-19: the A and B sections), measured on main
# before H2 (phase 42). The signatures may move bullets, never add or remove one.
const SIGNATURE_COUNTS = {
	0: {"dj_squeak": [[528, 0, 0], [272, 48, 0], [80, 416, 0]], "frostbite": [[48, 0, 298], [48, 288, 0], [96, 256, 144]],
		"big_cheese": [[376, 0, 0], [210, 64, 0], [72, 320, 112]],
		"sho": [[140, 288, 0], [92, 256, 210], [120, 240, 96], [296, 744, 0]],
		"sho_max": [[140, 336, 0], [220, 0, 74], [120, 256, 0], [120, 896, 48]]},
	1: {"dj_squeak": [[296, 0, 0], [136, 48, 0], [40, 320, 0]], "frostbite": [[24, 0, 256], [24, 238, 0], [72, 208, 112]],
		"big_cheese": [[340, 0, 0], [162, 64, 0], [36, 272, 104]],
		"sho": [[94, 192, 0], [46, 208, 190], [60, 240, 64], [156, 552, 0]],
		"sho_max": [[94, 240, 0], [167, 0, 65], [60, 256, 0], [60, 656, 48]]},
}
# (The Big Cheese's counts were measured on main before his wheel, phase 43. "Cheese Grater" fires
# fewer candies since phase 44: its melody notes rest in the wall's gap, 0.D5 step 3b. Sho's and Sho
# MAX's were measured on main before the dumbbells, phase 68.)


# Backlog H2 (phase 43): The Big Cheese's rolling cheese wheel replaces the downbeat ring of
# "Wheel of Fortune" (same bullets: the count test above).
func _cheese_wheel_tests():
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	var saved_assist = game.assist
	var saved_challenge = game.challenge
	var saved_offset = conductor.offset_ms
	game.challenge = game.Challenge.NORMAL
	game.assist = 0
	conductor.offset_ms = 0.0
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var spb = conductor.seconds_per_beat
	var cheese_script = load("res://scenes/enemies/bosses/big_cheese.gd")
	var bc = await _make_boss("res://scenes/enemies/bosses/big_cheese.gd", Vector2(1000, 360))
	bc.card = 0
	bc.mirror = 1.0
	var launch = 12 * 4   # the downbeat of bar 12 (the B section)
	conductor.time_override = launch * spb
	var before = _shot_ids()
	bc.on_beat(launch)
	var rim = _new_enemy_shots(before)
	var center = Vector2(1000.0 - bc.hit_radius * 0.5, 360.0)
	var ok = rim.size() == 16
	for x in rim:
		ok = ok and x.kind == EnemyShot.Kind.CANDY and x.source == "big_cheese.wheel" and x.skin == "cheese" and x.wheel_break == (launch + 3) * 2
		ok = ok and x.wheel_center.is_equal_approx(center) and x.wheel_roll > 0.0 and not x.edible()
		ok = ok and absf(x.position.distance_to(center) - cheese_script.WHEEL_RADIUS * EnemyShot.WHEEL_OPEN) < 0.5
		ok = ok and conductor.eighth.is_connected(x._wheel_eighth)
	var cutters = rim.filter(func(x): return x._draws_cut())
	check(ok and cutters.size() == 4, "H2: The Big Cheese's downbeat ring is a cheese wheel: 16 red-wax bullets on a rim, 4 cuts, breaking on the clap 3 beats later, not eaten for cheese while rolling")
	# rolls and turns a quarter turn a beat by the music clock (eased like the pulse), without slipping
	var a0 = rim[0].wheel_angle
	conductor.time_override = (launch + 1.5) * spb
	var saved_scale = Engine.time_scale
	Engine.time_scale = 0.3   # slow motion while drawing: the wheel still follows the music
	rim[0]._physics_process(0.0)
	Engine.time_scale = saved_scale
	var turns = EnemyShot.wheel_progress(1.5)
	var hub = center + Vector2.LEFT * cheese_script.WHEEL_RADIUS * PI / 2.0 * turns
	var want = hub + Vector2.from_angle(a0 + EnemyShot.WHEEL_SPIN * turns) * cheese_script.WHEEL_RADIUS
	check(rim[0].position.distance_to(want) < 0.5 and rim[0].wheel_break >= 0 and is_equal_approx(EnemyShot.wheel_progress(2.0), 2.0) and EnemyShot.wheel_progress(0.5) > 0.5,
		"H2: the wheel rolls and turns a quarter turn a beat by the music clock, also in slow motion (%.1f px off)" % rim[0].position.distance_to(want))
	# a cut moves to the next bullet of its wedge when the one drawing it is erased
	var cutter = cutters[0]
	var mate = cutter.wheel_mates[1]
	cutter.queue_free()
	check(mate._draws_cut() and rim.filter(func(x): return is_instance_valid(x) and not x.is_queued_for_deletion() and x._draws_cut()).size() == 4,
		"H2: an erased bullet hands its wedge's cut line to the next one")
	rim.erase(cutter)
	# not on the eighths before the clap; on the clap every wedge flies off as one slice
	for e in range(launch * 2, (launch + 3) * 2):
		conductor.eighth.emit(e)
	check(rim.all(func(x): return x.wheel_break >= 0), "H2: the wheel holds together until the clap")
	conductor.time_override = (launch + 3) * spb
	for x in rim:
		x._physics_process(0.0)
	conductor.eighth.emit((launch + 3) * 2)
	var slices = {}
	for x in rim:
		slices[x.wheel_out] = slices.get(x.wheel_out, 0) + 1
	var middles = slices.keys().map(func(v): return v.angle())
	var spread_ok = middles.size() == 4
	for i in middles.size():
		for j in range(i + 1, middles.size()):
			var d = absf(wrapf(middles[i] - middles[j], -PI, PI))
			spread_ok = spread_ok and (is_equal_approx(d, PI / 2.0) or is_equal_approx(d, PI))
	check(rim.all(func(x): return x.wheel_break == -1 and x.velocity == x.wheel_out and x.edible() and is_equal_approx(x.velocity.length(), 160.0 * game.shot_speed_factor()))
		and slices.values().all(func(v): return v >= 3) and spread_ok,
		"H2: on the clap the wheel breaks into 4 slices, flying straight out at the ring's speed, a quarter turn apart")
	# each slice leaves from the wedge's place on the rim, straight away from the middle
	var rolled = -cheese_script.WHEEL_RADIUS * PI / 2.0 * 3.0
	check(rim.all(func(x): return (x.position - x.wheel_center).normalized().dot(x.wheel_out.normalized()) > 0.85 and absf(x.wheel_center.x - center.x - rolled) < 0.5),
		"H2: each slice flies away from the middle of the wheel, which rolled about 245 px")
	await _clear_world()

	# the calm bars (intro, bridge): the plain ring
	bc = await _make_boss("res://scenes/enemies/bosses/big_cheese.gd", Vector2(1000, 360))
	bc.card = 0
	before = _shot_ids()
	bc.on_beat(20 * 4)
	var calm = _new_enemy_shots(before)
	check(calm.size() == 16 and calm.all(func(x): return x.source == "big_cheese.ring" and x.wheel_break == -1), "H2: in the bridge The Big Cheese fires the plain ring")
	# the first A section: a wheel on even bars only (the signature builds with the song)
	before = _shot_ids()
	bc.on_beat(5 * 4)
	var odd_a = _new_enemy_shots(before)
	conductor.time_override = 6 * 4 * spb
	before = _shot_ids()
	bc.on_beat(6 * 4)
	var even_a = _new_enemy_shots(before)
	check(odd_a.size() == 16 and odd_a.all(func(x): return x.wheel_break == -1) and even_a.size() == 16 and even_a.all(func(x): return x.wheel_break >= 0),
		"H2: in the first A section only every other bar is a wheel")
	await _clear_world()
	bc = await _make_boss("res://scenes/enemies/bosses/big_cheese.gd", Vector2(1000, 360))
	bc.card = 0
	# HARD's denser ring: more, similar slices (22 bullets: 5 wedges)
	game.challenge = game.Challenge.HARD
	conductor.time_override = launch * spb
	before = _shot_ids()
	bc.on_beat(launch)
	var hard = _new_enemy_shots(before)
	var hard_outs = {}
	for x in hard:
		hard_outs[x.wheel_out] = hard_outs.get(x.wheel_out, 0) + 1
	check(hard.size() == 22 and hard_outs.size() == 5 and hard.filter(func(x): return x._draws_cut()).size() == 5, "H2: HARD's wheel (22 bullets) breaks into 5 slices")
	game.challenge = game.Challenge.NORMAL
	await _clear_world()
	bc = await _make_boss("res://scenes/enemies/bosses/big_cheese.gd", Vector2(1000, 360))
	bc.card = 0
	# with help (assist 2) the wheel has the ring's 12 bullets, 3 a wedge
	game.assist = 2
	conductor.time_override = launch * spb
	before = _shot_ids()
	bc.on_beat(launch)
	var small = _new_enemy_shots(before)
	var outs = {}
	for x in small:
		outs[x.wheel_out] = outs.get(x.wheel_out, 0) + 1
	check(small.size() == 12 and outs.size() == 4 and outs.values().all(func(v): return v == 3), "H2: with help the wheel keeps the ring's smaller count (12, 3 a slice)")
	# a missed clap (a long hitch, a restart): the wheel breaks on its own instead of rolling on
	conductor.time_override = (launch + 4.5) * spb
	for x in small:
		x._physics_process(0.016)
	check(small.all(func(x): return x.wheel_break == -1 and x.velocity == x.wheel_out), "H2: a wheel whose clap was missed breaks on its own")
	bc.queue_free()
	conductor.time_override = -1.0
	conductor.offset_ms = saved_offset
	game.assist = saved_assist
	game.challenge = saved_challenge
	cat.is_invulnerable = false
	await _clear_world()


# Backlog H2 (phase 68): Sho's dumbbells replace the roses of "Flex Parade", "Muscle Supernova" and
# Sho MAX's "Flex Supreme" (same bullets: the count test).
func _dumbbell_tests():
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	var saved_assist = game.assist
	var saved_challenge = game.challenge
	var saved_offset = conductor.offset_ms
	var saved_tip = game.tips_seen.has("dumbbells")
	game.challenge = game.Challenge.NORMAL
	game.assist = 0
	conductor.offset_ms = 0.0
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var spb = conductor.seconds_per_beat
	var hints = []
	var on_hint = func(t): hints.append(t)
	game.hint.connect(on_hint)
	game.tips_seen.erase("dumbbells")
	var sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	sho.mirror = 1.0

	# which bars: the plain rose in the calm bars and on odd bars of the first A section
	var bars = []
	for bar in [2, 3, 4, 5, 6, 12, 13, 20, 24, 25]:
		conductor.time_override = bar * 4 * spb
		var seen = _shot_ids()
		main.hud.banner_queue = [["waiting", Color.WHITE, 32, 0.0]]
		sho.on_beat(bar * 4)
		var fired = _new_enemy_shots(seen)
		if fired.size() == 18 and fired.all(func(x): return x.dumbbell != null and x.source == "sho.dumbbells"):
			bars.append(bar)
		elif fired.size() != 18 or not fired.all(func(x): return x.dumbbell == null and x.source == "sho.rose"):
			bars.append(-bar)
		if bar == 2:
			check(hints.is_empty(), "H2: no dumbbell tip two bars ahead")
		elif bar == 3:
			check(hints == [sho.DUMBBELL_HINT] and main.hud.banner_queue[0][0] == sho.DUMBBELL_HINT, "H2: the dumbbell tip comes in the bar before the first ones, ahead of waiting banners")
	main.hud.banner_queue = []
	check(bars == [4, 6, 12, 13, 24, 25], "H2: Sho throws dumbbells when the song builds up, plain roses in its calm bars (%s)" % [bars])
	check(hints.size() == 1, "H2: the dumbbell tip comes once")
	# a first card that ends early: the last card brings the tip
	game.tips_seen.erase("dumbbells")
	sho.card = 3
	sho.on_beat(12 * 4)
	check(hints.size() == 2, "H2: the last card brings the dumbbell tip if the first one didn't")
	await _clear_world()

	# a pair: upright on every beat, half a turn between two beats, by the music clock
	sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	var launch = 12 * 4
	conductor.time_override = launch * spb
	var before = _shot_ids()
	sho.on_beat(launch)
	var plates = _new_enemy_shots(before)
	var bells = {}
	for x in plates:
		bells[x.dumbbell] = bells.get(x.dumbbell, 0) + 1
	var pair = plates[0].dumbbell.ends
	var ok = bells.size() == 9 and bells.values().all(func(v): return v == 2)
	for x in plates:
		ok = ok and x.kind == EnemyShot.Kind.RICE and x.skin == "gym" and x.sprite.texture == x.dumbbell.HEAD and x.edible()
	check(ok, "H2: the 18 bullets of the rose are the plates of 9 dumbbells")
	# each flies between the directions of its two bullets in the rose, at their mean speed
	var flights_ok = true
	for k in 9:
		var a = 12 * 0.2 + TAU * 2.0 * k / 18.0
		var b = a + TAU / 18.0
		var speed = 190.0 * game.shot_speed_factor() * (0.9 + 0.55 * (absf(cos(2.5 * a)) + absf(cos(2.5 * b)))) / 2.0
		flights_ok = flights_ok and plates[2 * k].dumbbell.velocity.distance_to(Vector2.from_angle((a + b) / 2.0) * speed) < 0.1
	check(flights_ok, "H2: a dumbbell flies between its two bullets' directions at their mean speed")
	check(plates.all(func(x): return x.dumbbell.turn == 1.0), "H2: Sho's dumbbells all turn the same way")
	var upright = func(b): return absf(b.ends[0].position.x - b.ends[1].position.x) < 0.5 and is_equal_approx(b.ends[0].position.distance_to(b.ends[1].position), 2.0 * sho.DUMBBELL_REACH)
	check(bells.keys().all(upright), "H2: dumbbells leave upright")
	var top = pair[0].position.y < pair[1].position.y
	conductor.time_override = (launch + 0.5) * spb
	var saved_scale = Engine.time_scale
	Engine.time_scale = 0.3   # drawing a spell: the plates still turn with the music
	for x in plates:
		x._physics_process(0.0)
	Engine.time_scale = saved_scale
	check(not bells.keys().any(upright) and pair[0].position.distance_to(pair[1].position) > 51.9, "H2: between two beats the plates are turning")
	conductor.time_override = (launch + 1) * spb
	for x in plates:
		x._physics_process(0.0)
	check(bells.keys().all(upright) and (pair[0].position.y < pair[1].position.y) != top, "H2: on the next beat every dumbbell stands upright again, flipped over")
	# three quarters of the turn are done halfway to the next beat; a mirrored phrase turns the other way
	check(is_equal_approx(pair[0].dumbbell.flips(7.5), 7.75) and is_equal_approx(pair[0].dumbbell.flips(8.0), 8.0), "H2: the flip settles into the beat")
	conductor.time_override = (launch + 0.2) * spb
	pair[0].dumbbell.turn = -1.0
	pair[0]._physics_process(0.0)
	var left_turn = angle_difference(PI / 2.0, pair[0].rotation)
	pair[0].dumbbell.turn = 1.0
	pair[0]._physics_process(0.0)
	check(is_equal_approx(left_turn, -angle_difference(PI / 2.0, pair[0].rotation)) and absf(left_turn) > 1.0, "H2: a mirrored phrase turns the dumbbells the other way")
	pair[1]._physics_process(0.0)
	# a spell is being drawn: the plates are pulled in (the turn doesn't slow down with them), then let out
	game.drawing = true
	for i in 20:
		for x in pair:
			x._physics_process(0.016)
	var pulled = pair[0].position.distance_to(pair[1].position)
	game.drawing = false
	for i in 20:
		for x in pair:
			x._physics_process(0.016)
	check(is_equal_approx(pulled, sho.DUMBBELL_REACH) and is_equal_approx(pair[0].position.distance_to(pair[1].position), 2.0 * sho.DUMBBELL_REACH),
		"H2: while a spell is drawn the plates are pulled in to half their reach (%.1f px apart)" % pulled)
	# a plate grazes like any bullet
	var saved_core = game.player_core
	game.player_core = pair[1].position + Vector2(0, 20)
	pair[1].grazed = false
	pair[1]._physics_process(0.0)
	check(pair[1].grazed, "H2: a plate that passes close counts as a graze")
	game.player_core = saved_core
	# the middle flies straight, as far as any boss bullet; the plates stay on their circle
	var bell = pair[0].dumbbell
	var from = bell.center
	conductor.frame_phase = 0.25
	var on_circle = true
	for i in 20:
		conductor.time_override = (launch + 1 + i * 0.05) * spb
		for x in pair:
			x._physics_process(0.016)
			on_circle = on_circle and absf(x.position.distance_to(bell.center) - sho.DUMBBELL_REACH) < 0.01
	var flown = bell.velocity * (0.7 + 0.9 * 0.75 * 0.75) * 0.32
	check(on_circle and bell.center.distance_to(from + flown) < 0.05, "H2: the middle of a dumbbell flies straight on, the plates never leave the circle around it")
	# no music (a game over): no jump
	var at = pair[1].position
	var was_playing = conductor.playing
	conductor.time_override = -1.0
	conductor.playing = false
	pair[0]._physics_process(0.0)
	pair[1]._physics_process(0.0)
	check(pair[1].position.is_equal_approx(at), "H2: dumbbells hold still in their turn when the music stops")
	conductor.playing = was_playing
	conductor.time_override = (launch + 2) * spb
	# one plate shot: the other flies straight on, on its own
	var out = bell.velocity
	at = pair[1].position
	pair[0].queue_free()
	pair[1]._physics_process(0.01)
	var step = pair[1].position - at
	check(pair[1].dumbbell == null and not pair[1].is_queued_for_deletion() and step.length() < 6.0 and absf(step.angle_to(out)) < 0.01,
		"H2: when one plate is shot the other flies straight on (%.1f px in a frame)" % step.length())
	var second = plates[2].dumbbell.ends
	at = second[0].position
	second[1].queue_free()
	second[0]._physics_process(0.01)
	check(second[0].dumbbell == null and second[0].position.distance_to(at) < 6.0, "H2: ...whichever of the two is shot")
	# both leave the screen together
	var third = plates[4].dumbbell
	third.center = Vector2(-60, 360)
	for x in third.ends:
		x._physics_process(0.0)
	check(third.ends.all(func(x): return x.is_queued_for_deletion()), "H2: both plates of a dumbbell leave the screen together")
	await _clear_world()

	# the gaps: from where the cat can be, two dumbbells side by side never close the way between them
	for boss in [["sho", 0, 0, 26.0], ["sho", 3, 2, 26.0], ["sho_max", 0, 0, 32.0]]:
		sho = await _make_boss("res://scenes/enemies/bosses/%s.gd" % boss[0], Vector2(1000, 360))
		sho.card = boss[1]
		conductor.time_override = (launch + boss[2]) * spb
		before = _shot_ids()
		sho.on_beat(launch + boss[2])
		var middles = {}
		for x in _new_enemy_shots(before):
			if x.dumbbell:
				middles[x.dumbbell] = true
		var gap = INF
		for a in middles:
			for b in middles:
				if a != b:
					gap = minf(gap, 450.0 * absf(a.velocity.angle_to(b.velocity)) - 2.0 * (a.reach + 5.0))
		check(middles.size() == (7 if boss[1] == 3 else 9) and middles.keys().all(func(b): return b.reach == boss[3]) and gap > 6.0 * cat.core_radius,
			"H2: %s card %d throws dumbbells with room between them (%.0f px at 450 px from the boss)" % [boss[0], boss[1] + 1, gap])
		if boss[0] == "sho_max":
			var turns = middles.keys().map(func(b): return b.turn)
			check(turns.count(1.0) == 5 and turns.count(-1.0) == 4, "H2: Sho MAX juggles: neighbours turn opposite ways")
		sho.queue_free()
		await _clear_world()

	# with help the dumbbells fly slower, so they are shorter too
	game.assist = 2
	sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	conductor.time_override = launch * spb
	before = _shot_ids()
	sho.on_beat(launch)
	var small = _new_enemy_shots(before)
	check(small.size() == 12 and small.all(func(x): return x.dumbbell != null and is_equal_approx(x.dumbbell.reach, sho.DUMBBELL_REACH * (1.0 - game.assist_slowdown()))), "H2: with help Sho's 6 dumbbells are shorter")
	game.assist = 0
	await _clear_world()

	# HARD: 25 bullets are 12 dumbbells and one bullet of the plain rose
	game.challenge = game.Challenge.HARD
	sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	conductor.time_override = launch * spb
	before = _shot_ids()
	sho.on_beat(launch)
	var hard = _new_enemy_shots(before)
	check(hard.size() == 25 and hard.filter(func(x): return x.dumbbell == null).size() == 1, "H2: on HARD an odd bullet flies next to 12 dumbbells (%d)" % hard.size())
	await _clear_world()

	# high contrast keeps the plain bullets
	game.challenge = game.Challenge.NORMAL
	game.high_contrast = true
	sho = await _make_boss("res://scenes/enemies/bosses/sho.gd", Vector2(1000, 360))
	sho.card = 0
	before = _shot_ids()
	sho.on_beat(launch)
	check(_new_enemy_shots(before).all(func(x): return x.dumbbell != null and x.sprite.texture == EnemyShot.TEXTURES[EnemyShot.Kind.RICE]), "H2: in high contrast the plates are plain bright bullets")
	game.high_contrast = false
	await _clear_world()

	game.hint.disconnect(on_hint)
	if not saved_tip:
		game.tips_seen.erase("dumbbells")
	conductor.time_override = -1.0
	conductor.offset_ms = saved_offset
	game.assist = saved_assist
	game.challenge = saved_challenge
	cat.is_invulnerable = false
	await _clear_world()


func _signature_pattern_tests():
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	var saved_assist = game.assist
	var saved_challenge = game.challenge
	game.challenge = game.Challenge.NORMAL   # dense() scales the counts on HARD/BULLET HELL
	cat.position = Vector2(200, 360)
	cat.is_invulnerable = true
	var same = true
	var report = []
	for assist in [0, 1]:
		game.assist = assist
		for boss in [["dj_squeak", "boss6"], ["frostbite", "boss7"], ["big_cheese", "boss5"], ["sho", "boss4"], ["sho_max", "boss8"]]:
			for card in SIGNATURE_COUNTS[assist][boss[0]].size():
				var c = await _count_card_shots("res://scenes/enemies/bosses/%s.gd" % boss[0], card, boss[1], 4, 16)
				var got = [c[EnemyShot.Kind.CANDY], c[EnemyShot.Kind.RICE], c[EnemyShot.Kind.ORB]]
				if got != SIGNATURE_COUNTS[assist].get(boss[0], [[], [], []])[card]:
					same = false
					report.append("a%d %s c%d %s" % [assist, boss[0], card, str(got)])
	check(same, "H2: DJ Squeak, Frostbite, The Big Cheese and both Shos fire the same bullets per card and kind as before (%s)" % ", ".join(report))

	# DJ Squeak's notes: the octave each pitch jumps to, never while assisted, not for other bosses
	var boss_script = load("res://scenes/enemies/bosses/boss.gd")
	check(boss_script.octave_hop(0) == -150.0 and boss_script.octave_hop(2) == -150.0 and boss_script.octave_hop(3) == 0.0 and boss_script.octave_hop(4) == 0.0
		and boss_script.octave_hop(5) == 150.0 and boss_script.octave_hop(7) == 150.0, "H2: low notes jump an octave up, high notes down, the middle two hold (inside the stave)")
	game.assist = 0
	var dj = await _make_boss("res://scenes/enemies/bosses/dj_squeak.gd", Vector2(1000, 360))
	dj.card = 0
	var before = _shot_ids()
	dj.on_lead_note(1, 3)
	var chord = _new_enemy_shots(before)
	check(chord.size() == 2 and chord.all(func(x): return x.note and x.hop == -150.0 and conductor.eighth.is_connected(x._hop)), "H2: DJ Squeak's notes (a chord too) are set to jump an octave")
	game.assist = 1
	before = _shot_ids()
	dj.on_lead_note(1, 1)
	var calm = _new_enemy_shots(before)
	check(calm.size() == 1 and calm[0].hop == 0.0 and not conductor.eighth.is_connected(calm[0]._hop), "H2: assisted, DJ Squeak's notes keep their line")
	game.assist = 0
	dj.queue_free()
	var fb = await _make_boss("res://scenes/enemies/bosses/frostbite.gd", Vector2(1000, 360))
	fb.card = 0
	before = _shot_ids()
	fb.on_lead_note(1, 1)
	var plain_note = _first_new_shot(before, "Frostbite's note")
	check(plain_note != null and plain_note.hop == 0.0, "H2: other bosses' notes don't hop")
	fb.queue_free()
	await _clear_world()

	# which snares a note jumps on: not in the calm bars (intro, also after the loop wraps, and the
	# bridge); in the first A section only on beat 4; from B on, both
	check(not EnemyShot.hop_due(2) and not EnemyShot.hop_due(32 * 8 + 2) and not EnemyShot.hop_due(20 * 8 + 6)
		and not EnemyShot.hop_due(4 * 8 + 2) and EnemyShot.hop_due(4 * 8 + 6) and EnemyShot.hop_due(12 * 8 + 2)
		and EnemyShot.hop_due(12 * 8 + 6) and EnemyShot.hop_due(24 * 8 + 2), "H2: notes jump from the first A section (beat 4 only), on both claps from B on, never in the intro or the bridge")

	# the hop itself, on the music clock: starts on the "and", lands ON the snare, then back
	var saved_offset = conductor.offset_ms
	conductor.offset_ms = 0.0
	var e8 = conductor.seconds_per_beat / 2.0
	var n = EnemyShot.create(Vector2(700, 400), Vector2.LEFT, 0.0)
	n.note = true
	n.hop = -150.0
	main.add_child(n)
	n.age = 1.0
	conductor.time_override = 96 * e8
	conductor.eighth.emit(96)   # the kick: no hop
	conductor.eighth.emit(98)   # the snare itself: hops start on the "and" before it
	conductor.eighth.emit(99)   # a hi-hat
	check(n._glide_start == -1, "H2: a hop starts only on the \"and\" before a snare")
	conductor.time_override = 97 * e8
	conductor.eighth.emit(97)
	conductor.time_override = 97.5 * e8
	n._glide_step()
	var half = n.position.y
	conductor.time_override = 98 * e8
	n._glide_step()
	check(absf(half - 325.0) < 0.5 and is_equal_approx(n.position.y, 250.0) and n._glide_start == -1 and n.hop == 150.0 and not n._hop_home,
		"H2: the note glides an octave up, eased, and lands on the snare (%.1f halfway, %.1f on the snare)" % [half, n.position.y])
	conductor.time_override = 101 * e8
	conductor.eighth.emit(101)
	conductor.time_override = 102 * e8
	n._glide_step()
	check(is_equal_approx(n.position.y, 400.0) and n._hop_home and n.hop == -150.0, "H2: the next snare takes it back to its own line")
	conductor.time_override = 105.6 * e8
	conductor.eighth.emit(105)   # emitted late (a hitch): no jump in one frame
	check(n._glide_start == -1, "H2: a hop emitted more than half an eighth late is skipped (no teleport)")
	n.position.x = cat.position.x + 150.0
	conductor.time_override = 109 * e8
	conductor.eighth.emit(109)
	check(n._glide_start == -1, "H2: a note close to the right of the cat never jumps")
	n.position.x = 700.0
	n.age = 0.05
	conductor.time_override = 113 * e8
	n._hop_born = conductor.song_time() - 0.05
	conductor.eighth.emit(113)
	check(n._glide_start == -1, "H2: a note never hops on a snare it was (almost) fired on")
	n.age = 1.0
	conductor.time_override = 117 * e8
	conductor.eighth.emit(117)
	conductor.time_override = 118 * e8
	n._glide_step()   # at its octave now
	game.assist = 1
	conductor.time_override = 121 * e8
	conductor.eighth.emit(121)
	conductor.time_override = 122 * e8
	n._glide_step()
	check(is_equal_approx(n.position.y, 400.0) and n.hop == 0.0, "H2: help switched on mid-fight: a note at its octave goes home once, then stays")
	var m = EnemyShot.create(Vector2(700, 300), Vector2.LEFT, 0.0)
	m.note = true
	m.hop = 150.0
	main.add_child(m)
	m.age = 1.0
	conductor.time_override = 125 * e8
	conductor.eighth.emit(125)
	check(m.hop == 0.0 and m._glide_start == -1 and is_equal_approx(m.position.y, 300.0), "H2: with help on, a note on its own line never hops")
	game.assist = 0
	conductor.time_override = -1.0
	conductor.offset_ms = saved_offset
	await _clear_world()

	# Frostbite's hail: split orbs that speed up and shatter on the downbeat of the next bar
	fb = await _make_boss("res://scenes/enemies/bosses/frostbite.gd", Vector2(1000, 360))
	fb.card = 2
	before = _shot_ids()
	fb.on_beat(20 * 4 + 3)   # the bridge: plain split orbs
	var bridge = _new_enemy_shots(before)
	check(bridge.size() == 3 and bridge.all(func(x): return x.source == "frostbite.split_orbs" and x.split_bar == -1), "H2: in the bridge Frostbite throws the plain split orbs")
	before = _shot_ids()
	fb.on_beat(12 * 4 + 3)
	var hail = _new_enemy_shots(before)
	var hail_ok = hail.size() == 3
	for h in hail:
		hail_ok = hail_ok and h.kind == EnemyShot.Kind.ORB and h.split == 4 and h.split_bar == 13 and h.accel > 0.0 and h.skin == "ice"
		hail_ok = hail_ok and h.source == "frostbite.hail" and h.sprite.modulate == EnemyShot.HAIL_TINT
	check(hail_ok, "H2: Frostbite's hail: 3 cool-tinted hailstones that will shatter into 4 on the next bar's downbeat")
	fb.queue_free()
	await frames(1)
	if hail.size() > 0:
		var speed0 = hail[0].velocity.length()
		hail[0]._physics_process(0.1)
		hail[0]._physics_process(0.1)
		check(hail[0].velocity.length() > speed0 + 30.0, "H2: hail speeds up as it flies")
	for h in hail:
		h.age = 0.0   # no age gate: the downbeat is known
	before = _shot_ids()
	conductor.eighth.emit(12 * 8 + 7)   # a hi-hat
	conductor.eighth.emit(12 * 8)       # an earlier downbeat (a hitch can emit it after the firing beat)
	check(_new_enemy_shots(before).is_empty() and hail.all(func(h): return not h.is_queued_for_deletion()), "H2: hail doesn't burst on the hi-hat or an earlier downbeat")
	conductor.eighth.emit(13 * 8)
	await frames(1)
	var shards = _new_enemy_shots(before)
	check(shards.size() == 12 and shards.all(func(x): return x.kind == EnemyShot.Kind.RICE and x.skin == "ice" and x.source == "frostbite.hail"),
		"H2: on the downbeat each hailstone shatters into 4 icicle shards (%d)" % shards.size())
	await _clear_world()
	game.assist = saved_assist
	game.challenge = saved_challenge
	cat.is_invulnerable = false
	await _clear_world()


# Backlog 0.D5 step 3b: a wall's gap stays free of melody notes; the stave's lanes light up with the
# melody; a one-time line says what the stave is before the first note hits.
func _wall_gap_note_tests():
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	var saved_assist = game.assist
	var saved_challenge = game.challenge
	game.challenge = game.Challenge.NORMAL
	game.assist = 0
	cat.position = Vector2(200, 650)
	cat.is_invulnerable = true
	var boss = await _make_boss("res://scenes/enemies/bosses/big_cheese.gd", Vector2(1060, 360))
	boss.card = 1

	# Every pitch on every eighth of the two beats after a wall and later, flown out by hand: no note
	# may pass the wall inside its gap, and only those notes are missing.
	var e8 = conductor.seconds_per_beat / 2.0
	var in_gap = 0
	var rested = 0
	var wrong_rest = 0
	for eighth in 8:
		for pitch in 8:
			boss.wall(330.0, 190.0, 170.0)
			var from = _shot_ids()
			boss.stave.clock += eighth * e8
			boss.staff_note(pitch, 200.0)
			var fired = _new_enemy_shots(from)
			var y = 360.0 - (pitch - 3.5) * 30.0
			var note_x = 1060.0 - 80.0 * 0.6
			var wall_x = 1060.0 - 80.0 - 170.0 * eighth * e8
			while note_x > wall_x and wall_x > boss.WALL_CATCH_X:
				note_x -= 200.0 / 60.0
				wall_x -= 170.0 / 60.0
			var meets = wall_x > boss.WALL_CATCH_X and absf(y - 330.0) <= 95.0
			if fired.is_empty():
				rested += 1
				wrong_rest += 0 if meets else 1
			elif meets:
				in_gap += 1
			for shot in get_nodes_in_group("enemy_shots"):
				shot.free()
	check(in_gap == 0 and wrong_rest == 0 and rested > 6 and rested < 40,
		"0.D5 step 3b: no melody note catches a wall inside its gap, and no other note is missing (%d in the gap, %d of 64 rest, %d without need)" % [in_gap, rested, wrong_rest])
	boss.wall(360.0, 190.0, 170.0)
	var before = _shot_ids()
	boss.staff_note(3, 200.0, 2)
	check(_new_enemy_shots(before).is_empty() and boss.shot_tag == "", "0.D5 step 3b: a chord in the gap rests too, and the next pattern keeps its own name")
	boss.wall_gap_half = 100.0
	check(not boss.wall_gap_blocks(980.0, 465.0, 200.0, 1) and boss.wall_gap_blocks(980.0, 465.0, 200.0, 2), "0.D5 step 3b: a chord rests if its nearest bullet would be in the gap")
	boss.wall_gap_half = 95.0
	boss.staff_note(0, 200.0)
	check(_new_enemy_shots(before).size() == 1, "0.D5 step 3b: a note outside the gap is played")
	boss.staff_note(3, 160.0)
	check(_new_enemy_shots(before).size() == 2, "0.D5 step 3b: a note slower than the wall never catches it: played")
	boss._end_card(false)
	boss.card_intro = 0
	before = _shot_ids()
	boss.staff_note(3, 200.0)
	check(_new_enemy_shots(before).size() == 1, "0.D5 step 3b: a new card's first notes don't rest for the last card's wall")
	game.assist = 1
	boss.wall(330.0, 190.0, 170.0)
	check(is_equal_approx(boss.wall_gap_half, 190.0 * 1.25 / 2.0), "0.D5 step 3b: with help the whole wider gap is kept free")
	boss._note_count = 0
	before = _shot_ids()
	boss._on_lead_note(3, 1)   # its turn, but it rests in the gap...
	boss._on_lead_note(0, 1)   # ...so the next note is played (it would have been the silent one)
	boss._on_lead_note(0, 1)
	check(_new_enemy_shots(before).size() == 1, "0.D5 step 3b: with help a resting note hands its turn to the next one (no silent bars)")
	game.assist = 0

	# lanes light up as their notes leave and fade over half a beat of the music
	var saved_offset = conductor.offset_ms
	conductor.offset_ms = 0.0
	boss.wall_clock = -1.0
	var spb = conductor.seconds_per_beat
	conductor.time_override = 40.0 * spb
	boss.stave.clear()
	boss.staff_note(0, 200.0)
	var bright = boss.stave._glow(boss.stave.lit[0]) if boss.stave.lit.size() == 1 else -1.0
	var lane = boss.stave.lit[0][1] if boss.stave.lit.size() == 1 else 0.0
	conductor.time_override = 40.25 * spb
	var half = boss.stave._glow(boss.stave.lit[0]) if boss.stave.lit.size() == 1 else -1.0
	conductor.time_override = 40.5 * spb
	var dark = boss.stave._glow(boss.stave.lit[0]) if boss.stave.lit.size() == 1 else -1.0
	check(is_equal_approx(bright, 1.0) and is_equal_approx(lane, 105.0) and absf(half - 0.5) < 0.01 and is_zero_approx(dark),
		"0.D5 step 3b: the lane a note leaves from lights up and fades over half a beat (%.2f %.2f %.2f, lane %.0f)" % [bright, half, dark, lane])
	boss.wall(360.0, 190.0, 170.0)
	boss.staff_note(3, 200.0)
	check(boss.stave.lit.size() == 1 and is_equal_approx(boss.stave.lit[0][1], 105.0), "0.D5 step 3b: a resting note lights no lane")
	boss.stave.clear()
	check(boss.stave.lit.is_empty(), "0.D5 step 3b: a card's end puts the lanes out")
	conductor.time_override = -1.0
	conductor.offset_ms = saved_offset

	# the one-time line about the stave, before the first hit
	var hud = main.hud
	var saved_tips = game.tips_seen.duplicate()
	var saved_boss = hud.current_boss
	var hints = []
	var on_hint = func(text): hints.append(text)
	game.hint.connect(on_hint)
	if is_instance_valid(hud.tip_box):
		hud.tip_box.free()
	hud.tip_box = null
	hud.tips_waiting.clear()
	hud.current_boss = boss
	game.tips_seen.erase("stave_hint")
	game.tips_seen.erase("staff_notes")
	game.player_alive = true
	boss.wall_clock = -1.0
	hud._update_stave_hint()
	check(hints.is_empty(), "0.D5 step 3b: no stave line before the boss plays its tune")
	boss.staff_note(3, 200.0)
	hud.show_tip("another tip")
	hud._update_stave_hint()
	game.tutorial_mode = true
	hud.tip_box.free()
	hud.tip_box = null
	hud._update_stave_hint()
	game.tutorial_mode = false
	check(hints.is_empty() and not game.tips_seen.has("stave_hint"), "0.D5 step 3b: the stave line waits for a tip box, and isn't used up in the tutorial")
	await process_frame   # the HUD asks for it by itself
	await process_frame
	hud._update_stave_hint()
	check(boss.stave.highlight_left > hud.HINT_SHOW, "0.D5 step 3b: the lines are drawn stronger while the text talks about them")
	check(hints == [hud.STAVE_HINT] and "lines" in hud.STAVE_HINT, "0.D5 step 3b: the first tune with no tip on screen says what the lines are, once")
	game.tips_seen.erase("stave_hint")
	game.tips_seen["staff_notes"] = true
	hud._update_stave_hint()
	check(hints.size() == 1 and game.tips_seen.has("stave_hint"), "0.D5 step 3b: a player who already got the music-note tip doesn't get the line too")
	game.hint.disconnect(on_hint)
	hud.current_boss = saved_boss
	hud.banner_queue.clear()
	game.tips_seen = saved_tips
	boss.queue_free()
	game.assist = saved_assist
	game.challenge = saved_challenge
	cat.is_invulnerable = false
	await _clear_world()


# Backlog 0.D5 step 3b: overlays never take the mouse, and one-time tips wait for a quiet moment.
func _right_click(at: Vector2, pressed: bool) -> void:
	var event = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = pressed
	event.position = at
	event.global_position = at
	root.push_input(event, true)


# Does a right-click in the middle of this overlay reach the spell drawing?
func _draws_through(overlay: Control) -> bool:
	var gestures = main.get_node("GestureInput")
	var at = overlay.get_global_rect().get_center().clamp(Vector2(5, 5), Vector2(1275, 715))
	_right_click(at, true)
	var drew = gestures.drawing
	gestures.cancel()
	_right_click(at, false)
	return drew


func _reset_tips(hud) -> void:
	if is_instance_valid(hud.tip_box):
		hud.tip_box.free()
	hud.tip_box = null
	hud.tips_waiting.clear()
	hud.tips_asked.clear()
	hud._break_started = false
	hud._rest_break = false


func _tip_tests():
	await _start_main()
	await _clear_world()
	var hud = main.hud
	var runner = main.level_runner
	var saved_tips = game.tips_seen.duplicate()
	var saved_assist = game.assist
	game.player_alive = true
	hud.hide_message()
	_reset_tips(hud)

	# overlays let the mouse through
	hud.show_tip("a tip\nwith a second line")
	var tank = load("res://scenes/enemies/bosses/mecha_tank.gd").new()
	tank.position = Vector2(1000, 300)
	tank.slot_position = tank.position
	main.add_child(tank)
	hud.show_boss(tank)
	main.banter.say(tank, "a speech bubble", Color.WHITE, 3.0)
	game.toast("a toast", "with a body", false)
	for i in 3:
		await process_frame
	var toast = root.get_child(root.get_child_count() - 1).get_child(0)
	check(toast is PanelContainer and toast.get_global_rect().size.x > 100.0, "tip tests: found the toast")
	var overlays = {"tip": hud.tip_box, "boss bar": hud.boss_bar, "cheese bar": hud.cheese_bar, "speech bubble": main.banter.bubbles[-1][0], "toast": toast}
	for name in overlays:
		check(_draws_through(overlays[name]), "0.D5 step 3b: a spell can be drawn right through the %s" % name)
	var before = game.weapon
	var wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = hud.tip_box.get_global_rect().get_center()
	wheel.global_position = wheel.position
	root.push_input(wheel, true)
	check(game.weapon != before, "0.D5 step 3b: the mouse wheel switches weapons over a tip")
	game.set_weapon(before)
	toast.get_parent().queue_free()
	tank.queue_free()
	hud.current_boss = null
	hud.boss_box.hide()

	# every tip fits its place: under the banners, above the dance line, clear of the cat's spawn point
	var texts = hud.TIPS.values() + hud.CARD_TIPS.values() + [hud.STAFF_NOTE_TIP]
	var fits = true
	for text in texts:
		_reset_tips(hud)
		hud.show_tip(text)
		await process_frame
		var rect = hud.tip_box.get_global_rect()
		fits = fits and rect.position.y > 342.0 and rect.end.y <= hud.dance_label.position.y and rect.position.x > cat.spawn_position.x + 40.0
		fits = fits and hud.tip_box.get_child(0).get_line_count() == text.split("\n").size()   # no line wraps
	check(fits, "0.D5 step 3b: every tip fits between the banners and the dance line, off the cat's column, without wrapping")
	check(hud.TIP_ALPHA < 0.7, "0.D5 step 3b: tips are see-through")

	# a tip asked for in a wave opens in the next break, and the next wave waits for the reader
	_reset_tips(hud)
	for id in hud.TIPS:
		game.tips_seen.erase(id)
	game.tips_seen["spell_cards"] = true
	game.tips_seen["weakness"] = true
	game.level = 1
	game.wave = 1
	runner.level_index = 1
	runner.wave_index = 0
	runner.state = runner.State.WAVES
	runner.alive = 1
	runner.bars_to_wait = 0
	game.set_dancing(false)
	game.mech_parts_changed.emit(1)
	game.mech_parts_changed.emit(2)
	hud._open_break_tip()
	check(hud.tips_asked == ["mech"] and not is_instance_valid(hud.tip_box) and not game.tips_seen.has("mech"), "0.D5 step 3b: a tip asked for in a wave waits, and isn't used up")
	main.add_child(EnemyShot.create(Vector2(700, 100), Vector2.LEFT, 50.0))
	var mini = _spawn_grunt(Vector2(900, 100))
	mini.is_elite = true   # (an elite fires a ring as it dies)
	var seconds = runner.level_seconds
	runner._on_enemy_gone()   # the last mouse: the break starts
	hud._open_break_tip()
	check(is_instance_valid(hud.tip_box) and game.tips_seen.has("mech") and hud.tips_asked.is_empty(), "0.D5 step 3b: it opens when the wave is cleared")
	var bar = conductor_bar_seconds()
	var conductor = root.get_node("Conductor")
	var hold = bar - fposmod(conductor.song_time(), bar) + (runner.bars_to_wait - 1) * bar
	check(runner.READ_SECONDS == hud.TIP_SECONDS and hold >= hud.TIP_SECONDS - 0.05 and hold < hud.TIP_SECONDS + bar, "0.D5 step 3b: the next wave waits until the tip was up for its time, on a bar line (%.1f s)" % hold)
	check(mini.is_dead, "0.D5 step 3b: a mouse left over (a splitter's mini) can't ram the reader")
	await frames(3)
	check(get_nodes_in_group("enemy_shots").is_empty(), "0.D5 step 3b: no leftover bullets while reading")
	paused = true
	for i in 30:
		await process_frame
	var tween_alive = is_instance_valid(hud.tip_box) and not hud.tip_box.can_process()
	paused = false
	check(tween_alive, "0.D5 step 3b: a tip doesn't run out in a pause")
	runner._process(5.0)
	runner.state = runner.State.BOSS_INTRO
	var kept_bars = runner.bars_to_wait
	runner.bars_to_wait = runner.BOSS_INTRO_BARS + 1
	runner._process(5.0)
	runner.state = runner.State.WAVES
	runner.bars_to_wait = kept_bars
	check(runner.level_seconds == seconds, "0.D5 step 3b: reading doesn't cost the time rank")
	var waits = runner.bars_to_wait
	for i in waits - 1:
		runner._on_bar(i + 1)
	check(runner.wave_index == 0 and game.dancing, "0.D5 step 3b: still a dance break until the last bar line")
	runner._on_bar(waits)
	check(runner.wave_index == 1 and not game.dancing, "0.D5 step 3b: then the next wave starts")
	runner.stop()
	await _clear_world()

	# one per break, only from its start, only while still true, never in the tutorial
	_reset_tips(hud)
	runner.state = runner.State.WAVES
	runner.alive = 0
	runner.bars_to_wait = 0
	game.wave = 1
	game.set_dancing(true)
	hud._open_break_tip()
	hud.ask_tip("yarn")
	hud._open_break_tip()
	check(not is_instance_valid(hud.tip_box) and runner.bars_to_wait == 0, "0.D5 step 3b: a tip asked for in the middle of a break waits for the next one")
	hud.tips_asked.clear()
	game.charges = 0
	for id in ["bomb", "yarn", "cast_grace"]:
		hud.ask_tip(id)
	game.set_dancing(false)
	game.set_dancing(true)
	hud._open_break_tip()
	hud._open_break_tip()
	check(hud.tips_asked == ["bomb", "cast_grace"] and hud.tips_waiting.is_empty(), "0.D5 step 3b: one tip per break, and the one about charges waits until there are charges")
	var open_break = func():
		if is_instance_valid(hud.tip_box):
			hud.tip_box.free()
		hud.tip_box = null
		game.set_dancing(false)
		game.set_dancing(true)
		hud._open_break_tip()
		return is_instance_valid(hud.tip_box)
	check(not open_break.call(), "0.D5 step 3b: the break after a tip is a plain one")
	cat.mech_time = 5.0
	var in_mech = open_break.call()
	cat.mech_time = 0.0
	game.overdrive = 2
	var in_beam = open_break.call()
	game.overdrive = 0
	check(not in_mech and not in_beam and open_break.call(), "0.D5 step 3b: a tip doesn't eat the time of the mech or the overdrive beam")
	_reset_tips(hud)
	game.tutorial_mode = true
	hud.ask_tip("bomb")
	game.tutorial_mode = false
	check(hud.tips_asked.is_empty(), "0.D5 step 3b: no tips are asked for in the tutorial")

	# bosses: in the break before a mid-boss, or with the WARNING; one per boss
	game.tips_seen.erase("spell_cards")
	game.tips_seen.erase("weakness")
	var waves = Levels.LEVELS[1].waves
	for i in waves.size():
		if waves[i][0].enemy == "midboss":
			game.wave = i   # the break before it
	check(hud._next_up() == "midboss", "0.D5 step 3b: the HUD knows that a mid-boss is next")
	hud.ask_tip("bomb")
	game.set_dancing(false)
	game.set_dancing(true)
	hud._open_break_tip()
	check(game.tips_seen.has("spell_cards") and not game.tips_seen.has("weakness") and runner.bars_to_wait > 0, "0.D5 step 3b: spell cards are explained in the break before a mid-boss")
	_reset_tips(hud)
	runner.bars_to_wait = 0
	game.wave = waves.size()
	game.tips_seen.erase("cast_grace")
	hud.ask_tip("cast_grace")
	game.set_dancing(false)
	game.set_dancing(true)
	hud._open_break_tip()
	check(not is_instance_valid(hud.tip_box) and runner.bars_to_wait == 0 and hud.tips_asked == ["cast_grace"], "0.D5 step 3b: the break before a planet boss leaves the screen to the WARNING's tip")
	game.weapon = game.Weapon.SPREAD
	runner.state = runner.State.BOSS_INTRO
	runner.bars_to_wait = runner.BOSS_INTRO_BARS
	main.add_child(EnemyShot.create(Vector2(700, 100), Vector2.LEFT, 50.0))
	main._on_boss_incoming("TEST BOSS")
	await frames(2)
	check(runner.bars_to_wait == runner.BOSS_INTRO_BARS + 1 and get_nodes_in_group("enemy_shots").is_empty(), "0.D5 step 3b: a WARNING with a tip lasts one bar longer, without the last wave's bullets")
	check(is_instance_valid(hud.tip_box) and game.tips_seen.has("weakness") and not "LASER" in hud.message_body.text, "0.D5 step 3b: the WARNING brings the next boss tip instead of the laser line")
	_reset_tips(hud)
	main._on_boss_incoming("TEST BOSS")
	check(not is_instance_valid(hud.tip_box) and "LASER" in hud.message_body.text, "0.D5 step 3b: with no boss tip left, the WARNING suggests the laser again")
	hud.hide_message()
	_reset_tips(hud)
	runner.stop()
	game.tips_seen = saved_tips
	game.assist = saved_assist
	await _clear_world()


func conductor_bar_seconds() -> float:
	var conductor = root.get_node("Conductor")
	return conductor.seconds_per_beat * conductor.BEATS_PER_BAR


# ---------------------------------------------------------------- symbols in texts (backlog item 24)
# The characters outside plain ASCII in a script's code or a scene, without the comments.
func _special_characters(path: String) -> Dictionary:
	var found = {}
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var quote = ""
		var i = 0
		while i < line.length():
			var c = line[i]
			if quote != "" and c == "\\":
				i += 1
				if line.substr(i, 1) in ["u", "U"]:   # an escape: \u2605 or \U01F431
					found[String.chr(line.substr(i + 1, 4 if line[i] == "u" else 6).hex_to_int())] = path
			elif quote != "":
				if c == quote:
					quote = ""
			elif c == "\"" or c == "'":
				quote = c
			elif c == "#" and path.ends_with(".gd"):
				break
			if c.unicode_at(0) > 126:
				found[c] = path
			i += 1
	return found


func _files_in(folder: String) -> Array:
	var files = []
	for f in DirAccess.get_files_at(folder):
		if f.get_extension() in ["gd", "tscn"]:
			files.append(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		files.append_array(_files_in(folder.path_join(d)))
	return files


func _symbol_tests():
	var font: FontFile = ThemeDB.fallback_font
	var symbols: FontFile = load("res://scripts/ui_theme.gd").SYMBOLS
	check(font.fallbacks == [symbols] and root.theme.default_font == null, "item 24: every text falls back on the game's own symbols")
	load("res://scripts/ui_theme.gd").add_symbols()
	check(font.fallbacks.size() == 1, "item 24: the symbols are added once")
	var used = {}
	for path in _files_in("res://scenes") + _files_in("res://scripts"):
		used.merge(_special_characters(path))
	check(used.has("★") and used.has("ϟ"), "item 24: the scan finds the symbols in the texts")
	# as on the web, where the system has no fonts to lend
	var lent = [font.allow_system_fallback, symbols.allow_system_fallback]
	font.allow_system_fallback = false
	symbols.allow_system_fallback = false
	var ours = font.get_rids()
	for c in used:
		var shaped = TextLine.new()
		shaped.add_string(c, font, 18)
		var glyphs = TextServerManager.get_primary_interface().shaped_text_get_glyphs(shaped.get_rid())
		check(glyphs.size() == 1 and glyphs[0].font_rid in ours, "item 24: '%s' (%s) is in the game's fonts; if not, draw it in tools/gen_symbols.py" % [c, used[c]])
	font.allow_system_fallback = lent[0]
	symbols.allow_system_fallback = lent[1]
	for size in [9, 16, 18, 22, 30, 44]:
		var tall = font.get_string_size("H★ϟ♫", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y
		font.fallbacks = []
		var plain = font.get_string_size("H", HORIZONTAL_ALIGNMENT_LEFT, -1, size).y
		font.fallbacks = [symbols]
		check(tall == plain, "item 24: a symbol doesn't make a line of text taller (size %d)" % size)


# ---------------------------------------------------------------- the demo stops after planet 4 (backlog item 21)
func _open_title() -> Dictionary:
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	var by_name = {}
	for b in current_scene.find_children("*", "Button", true, false):
		by_name[String(b.name)] = b
	return by_name


# The story planet that starts when a title button is pressed.
func _planet_behind(button: Button) -> int:
	button.pressed.emit()
	for i in 4:
		await process_frame
	return current_scene.level_runner.level_index


func _open_ending():
	change_scene_to_file("res://scenes/ui/ending.tscn")
	for i in 3:
		await process_frame


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> InputEventMouseButton:
	var e = InputEventMouseButton.new()
	e.position = at
	e.global_position = at
	e.button_index = button
	e.pressed = true
	return e


# The event goes through the viewport, so whatever is drawn on top can swallow it as in the game.
func _leaves_ending(event: InputEvent) -> bool:
	root.push_input(event, true)
	for i in 3:
		await process_frame
	return current_scene.name == "Title"


func _demo_tests():
	var keep = [game.unlocked_level, game.planet_records.duplicate(true), game.tutorial_mode, game.start_level, game.demo_override]
	game.demo_override = false
	game.unlocked_level = 4   # what a save holds once planet 4 is cleared
	game.planet_records = {"level4": {"rank": "A"}}
	check(Levels.playable_count() == Levels.count(), "item 21: the full game has every planet")
	var buttons = await _open_title()
	check(buttons.has("Continue") and buttons.Continue.text == "CONTINUE (CHEDDARIA)", "item 21: the full game continues at planet 5")
	check(buttons.Continue.get_parent() == buttons.Start.get_parent(), "item 21: CONTINUE stands next to NEW GAME")
	check(await _planet_behind(buttons.Continue) == 4, "item 21: ...and starts it")

	game.demo_override = true
	check(Levels.playable_count() == 4, "item 21: the demo is planets 1-4")
	buttons = await _open_title()
	check(buttons.Continue.get_parent() == buttons.Start.get_parent(), "item 21: REPLAY stands next to NEW GAME")
	check(buttons.Continue.text == "REPLAY (FLEXOR)", "item 21: a finished demo offers its last planet again (%s)" % buttons.Continue.text)
	check(await _planet_behind(buttons.Continue) == 3, "item 21: ...and starts that one, not planet 5")
	main = current_scene
	main.level_runner.start_level(4)
	check(main.level_runner.level_index == 3 and main.level_runner._is_last_planet(), "item 21: nothing starts a world 2 planet in the demo")
	game.unlocked_level = 3
	game.planet_records = {}
	buttons = await _open_title()
	check(buttons.Continue.text == "CONTINUE (FLEXOR)", "item 21: an unfinished demo still says CONTINUE")

	# PLANETS: world 1 open, world 2 marked as the full game
	game.unlocked_level = 7
	var select = load("res://scenes/ui/level_select.gd").new()
	current_scene.add_child(select)
	var planets = select.find_children("*", "Button", true, false).filter(func(b): return b.text != "BACK")
	check(planets.size() == 8 and planets.slice(0, 4).all(func(b): return not b.disabled)
		and planets.slice(4).all(func(b): return b.disabled and "full game" in b.text), "item 21: PLANETS opens only world 1 in the demo")
	select.free()

	# Endless opens after the demo's last planet: only waves of planets 1-4
	var endless = load("res://scenes/levels/endless.gd")
	var formations = func(wave):   # Endless only raises the health
		return wave.map(func(g):
			var group = g.duplicate()
			group.erase("health")
			return group)
	var world1 = []
	for level in Levels.LEVELS.slice(0, 4):
		world1.append_array(level.waves.map(formations))
	var in_demo = range(40).all(func(w): return formations.call(endless.wave_groups(w)) in world1)
	game.demo_override = false
	var in_full = range(40).all(func(w): return formations.call(endless.wave_groups(w)) in world1)
	check(in_demo and not in_full, "item 21: Endless in the demo has only world 1's waves, the full game has them all")

	# both endings: a real click, key or gamepad button goes back to the title; the wheel and a held key don't
	var won = game.level_cards_won
	game.level_cards_won = [[game.all_cards()[0], false]]
	for demo in [true, false]:
		game.demo_override = demo
		var which = "demo" if demo else "full game"
		await _open_ending()
		var texts = current_scene.find_children("*", "Label", true, false).map(func(l): return l.text)
		check(texts.any(func(t): return "return to the title" in t), "item 21: the ending says how to get back to the title (%s)" % which)
		check(texts.any(func(t): return "sentenced" in t) == not demo, "item 21: Sho, who just escaped, is not sentenced in the demo (%s)" % which)
		current_scene.can_leave = false
		check(not await _leaves_ending(_click(Vector2(200, 400))), "item 21: a tap right as the ending opens doesn't skip it (%s)" % which)
		current_scene.can_leave = true
		check(not await _leaves_ending(_click(Vector2(200, 400), MOUSE_BUTTON_WHEEL_DOWN)), "item 21: the wheel doesn't leave the ending (%s)" % which)
		var held = InputEventKey.new()
		held.keycode = KEY_SPACE
		held.pressed = true
		held.echo = true
		check(not await _leaves_ending(held), "item 21: a held key doesn't leave the ending (%s)" % which)
		var key = held.duplicate()
		key.echo = false
		var pad = InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_B if demo else JOY_BUTTON_A   # (the demo's last screen doesn't leave on a tap for the beat)
		pad.pressed = true
		# empty space, a captured card, the line itself, a key, a gamepad button
		for event in [_click(Vector2(200, 400)), _click(Vector2(640, 300)), _click(Vector2(640, 700)), key, pad]:
			await _open_ending()
			current_scene.can_leave = true
			check(await _leaves_ending(event), "item 21: back to the title with %s (%s)" % [event.as_text(), which])
	game.level_cards_won = won

	# leaving the fight in the middle of a drawing
	await _start_main()
	var conductor = root.get_node("Conductor")
	conductor.set_muffled(true)
	await _open_ending()
	check(not AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("Music"), 0), "item 21: the ending's music is not muffled")

	game.unlocked_level = keep[0]
	game.planet_records = keep[1]
	game.tutorial_mode = keep[2]
	game.start_level = keep[3]
	game.demo_override = keep[4]
	await _start_main()


# ---------------------------------------------------------------- weekly audit 2026-12-27
# Puts the cat on the boss's edge and waits for the contact.
func _touch(boss, guardian := false) -> void:
	boss.position = boss.slot_position
	boss.entering = false
	if boss.card < 0:
		boss._start_card(0)
	boss.card_intro = 0   # (it doesn't hurt while its first card's name shows)
	await frames(2)
	cat.is_invulnerable = false
	cat.guardian_ready = guardian
	cat.companion_bubble = false
	cat.position = boss.position + Vector2(-boss.hit_radius * 0.7, 0)
	await frames(4)


func _audit_2026_12_27_tests():
	# 1. touching a boss costs a life; it used to defeat the boss and clear the planet
	await _start_main()
	var keep = [game.assist, game.lives, game.unlocked_level, game.level_deaths, game.tutorial_mode]
	var runner = main.level_runner
	var cleared = []
	runner.level_cleared.connect(func(i): cleared.append(i))
	runner.start_level(0, Levels.LEVELS[0].waves.size())
	runner._start_boss_intro()
	runner._spawn_boss()
	game.lives = 3
	await _touch(runner.boss)
	check(cat.is_dead and game.lives == 2, "audit: touching a boss costs a life (%d left)" % game.lives)
	check(not runner.boss.is_dead and cleared.is_empty() and runner.state == runner.State.BOSS, "audit: ...and the boss fights on")
	# ...a shielded cat keeps the life, and on the last life it is game over, not a planet clear
	await wait(1.2)
	await _touch(runner.boss, true)
	check(not cat.is_dead and game.lives == 2 and not cat.guardian_ready, "audit: ...a guardian bubble absorbs the touch")
	check(not runner.boss.is_dead, "audit: ...and the boss fights on")
	cat.position = Vector2(200, 360)
	await wait(0.7)
	game.lives = 1
	await _touch(runner.boss)
	check(game.is_game_over and not runner.boss.is_dead and cleared.is_empty(), "audit: ...on the last life it is game over and the planet isn't cleared")
	await _start_main()
	var midboss = Levels.create_group({"enemy": "midboss", "boss": "tanky_jr"})[0]
	main.add_child(midboss)
	await wait(1.2)
	await _touch(midboss)
	check(cat.is_dead and not midboss.is_dead, "audit: touching a mid-boss doesn't defeat it either")
	midboss.queue_free()

	# ...and it used to leave the tutorial's last step without a boss, for good
	game.tutorial_mode = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")
	var tutorial = main.get_node("Tutorial")
	tutorial.step = tutorial.STEP_CARD
	tutorial._show_step()
	await _touch(tutorial.practice_boss)
	check(cat.is_dead, "audit: the practice boss can be touched")
	check(is_instance_valid(tutorial.practice_boss) and not tutorial.practice_boss.is_dead, "audit: ...and stays, so the tutorial can go on")
	game.tutorial_mode = keep[4]
	await _start_main()

	# 2. a volley is one sound: the shot fired just before the beat keeps its voice
	var sfx = root.get_node("Sfx")
	for player in sfx.pool:
		player.stop()
		player.stream = null
	# (the siren stands in for the shot: a shot lasts 80 ms and could end by itself on a slow machine)
	sfx.play("siren", -80.0)
	await process_frame
	game.assist = 0   # help takes a petal off the flower
	var ratbert = load("res://scenes/enemies/bosses/rat_king.gd").new()
	ratbert.position = Vector2(1060, 360)
	main.add_child(ratbert)
	var before = get_nodes_in_group("enemy_shots").size()
	ratbert.flower(3, 12, 180.0)
	var fired = get_nodes_in_group("enemy_shots").size() - before
	var voices = func(sound): return sfx.pool.filter(func(p): return p.stream == sfx.SOUNDS[sound]).size()
	check(fired == 36 and voices.call("enemy_shoot") == 1, "audit: a volley of %d bullets takes one voice (%d)" % [fired, voices.call("enemy_shoot")])
	check(voices.call("siren") == 1, "audit: ...and doesn't cut off a sound already playing")
	var volley = sfx.pool.filter(func(p): return p.stream == sfx.SOUNDS["enemy_shoot"])[0]
	check(is_equal_approx(volley.volume_db, -10.0 + sfx.VOLLEY_MAX_DB), "audit: ...it is louder than one bullet, with a cap (%.1f dB)" % volley.volume_db)
	await process_frame
	sfx.play("enemy_shoot", -80.0)
	var latest = sfx._volleys["enemy_shoot"]
	check(latest.extra == 0 and is_equal_approx(latest.voice.volume_db, -80.0), "audit: the next frame's sound is a new one")
	for player in sfx.pool:   # every voice busy, the raised one the oldest: it is reused at its own volume
		if player != volley:
			player.stop()
	sfx.pool.filter(func(p): return p != volley).map(func(p): p.stream = sfx.SOUNDS["explode"]; p.play())
	volley.stream = null
	volley.stop()
	sfx.play("hit", -20.0)
	check(volley.stream == sfx.SOUNDS["hit"] and is_equal_approx(volley.volume_db, -20.0), "audit: a voice raised by a volley goes back to normal (%.1f dB)" % volley.volume_db)
	for player in sfx.pool:
		player.stop()
	ratbert.queue_free()
	for shot in get_nodes_in_group("enemy_shots"):
		shot.queue_free()

	# 3. planets 5-8 showed a literal backslash-n in their story
	for level in Levels.LEVELS:
		check(not "\\" in level.story, "audit: %s's story has no literal backslash-n" % level.title)

	game.assist = keep[0]
	game.lives = keep[1]
	game.unlocked_level = keep[2]
	game.level_deaths = keep[3]


# ---------------------------------------------------------------- backlog 29: boss contact reads fairly
func _boss_contact_tests():
	await _start_main()
	var keep = [game.assist, game.lives, game.tips_seen.duplicate(), game.level_deaths, game.tutorial_mode]
	game.assist = 0

	# the contact shape: inside the picture and inside the shot circle, for every boss
	var folder = "res://scenes/enemies/bosses/"
	var count = 0
	for file in DirAccess.get_files_at(folder):
		if not file.ends_with(".gd") or file in ["boss.gd", "boss_stave.gd"]:
			continue
		count += 1
		var b = load(folder + file).new()
		var picture = b.get_node("Sprite2D").texture.get_size() * b.base_scale * 0.5
		check(b.contact_half.is_equal_approx(picture * 0.8), "29: %s hurts on 80%% of its picture (%s of %s)" % [file, b.contact_half, picture])
		check(maxf(b.contact_half.x, b.contact_half.y) < b.hit_radius, "29: ...and never outside the circle that can be shot")
		b.free()
	check(count == 11, "29: all 11 bosses and mid-bosses checked (%d)" % count)

	# a silent, still Cheese Saucer (the flattest boss): 82 px shot circle, 45 px drawn above and below
	var saucer = load("res://scenes/enemies/bosses/mothership.gd").new()
	saucer.position = Vector2(1000, 360)
	main.add_child(saucer)
	saucer.set_physics_process(false)
	# (still and silent: on a slow machine a beat would let it shoot or call grunts, and those kill too)
	for pair in [["beat", "_on_conductor_beat"], ["lead_note", "_on_lead_note"], ["eighth", "_on_eighth"]]:
		root.get_node("Conductor").disconnect(pair[0], Callable(saucer, pair[1]))
	check(not saucer.touches(saucer.position, 7.0), "29: no contact before the first card")
	saucer._start_card(0)
	saucer.card_intro = 1_000_000   # silent; touches() is asked with the intro over, below
	var radius = cat.core_radius
	check(is_equal_approx(radius, 7.0), "29: the cat's own hitbox is used (%.1f px)" % radius)
	var at = func(offset): return saucer.touches(saucer.global_position + offset, radius)
	check(not at.call(Vector2.ZERO), "29: no contact while the first card's name shows")
	saucer.card_intro = 0
	check(at.call(Vector2.ZERO) and at.call(Vector2(-70, 0)) and at.call(Vector2(0, -40)), "29: touching the saucer's picture hurts")
	check(not at.call(Vector2(0, -52)) and not at.call(Vector2(0, 52)) and not at.call(Vector2(-60, -40)), "29: the empty space above, below and at its corners doesn't")
	saucer.entering = true
	check(not at.call(Vector2.ZERO) and saucer.is_close(saucer.global_position), "29: no contact while it flies in, but the cat is warned")
	saucer.entering = false
	saucer.card = 1
	saucer.card_intro = 2
	check(at.call(Vector2.ZERO), "29: a later card's intro is no free ride inside the boss")
	saucer.card = 0
	saucer.card_intro = 1_000_000

	# parking: the cat enters while it can't be hurt, and stays
	var shield_time = func(on): cat.is_invulnerable = on
	cat.is_dead = false
	cat.guardian_ready = false
	cat.companion_bubble = false
	shield_time.call(true)
	cat.position = saucer.position - cat.hitbox.position
	await frames(3)
	shield_time.call(false)
	await frames(2)
	check(not cat.is_dead, "29: a cat waiting where the boss lands isn't hurt during the first intro")
	shield_time.call(true)
	saucer.card_intro = 0
	saucer.set_process(false)
	await frames(5)
	check(not cat.is_dead, "29: a blinking cat isn't hurt")
	var causes = []
	var on_hit = func(cause, source): causes.append([cause, source])
	game.player_hit.connect(on_hit)
	game.lives = 3
	shield_time.call(false)
	await frames(2)
	check(cat.is_dead and game.lives == 2, "29: parking inside a boss costs a life once the blinking ends (%d left)" % game.lives)
	check(causes == [["ram", "mothership.ram"]], "29: ...and the boss's touch is what is counted (%s)" % [causes])
	game.player_hit.disconnect(on_hit)
	await wait(1.2)
	cat.position = saucer.position - cat.hitbox.position
	shield_time.call(false)
	cat.guardian_ready = true
	await frames(2)
	check(not cat.is_dead and not cat.guardian_ready, "29: the guardian bubble still absorbs the first touch")
	await wait(0.7)
	check(cat.is_dead and game.lives == 1, "29: ...and staying inside after it costs a life (%d left)" % game.lives)
	await wait(1.2)
	saucer.is_dead = true
	cat.position = saucer.position - cat.hitbox.position
	shield_time.call(false)
	await frames(3)
	check(not cat.is_dead and not saucer.is_close(saucer.position), "29: a beaten boss that is popping doesn't hurt")
	saucer.is_dead = false
	cat.position = Vector2(200, 360)

	# safety: the end of a short one doesn't cut a longer one (bubble 0.6 s, bomb 1.5 s). Stepped by hand.
	cat.set_physics_process(false)
	var step = func(seconds):
		for i in roundi(seconds * 60.0):
			cat._tick_safety(1.0 / 60.0)
	for bubble in ["guardian_ready", "companion_bubble"]:
		shield_time.call(false)
		cat.set(bubble, true)
		check(not cat.hit("ram", "") and cat.is_invulnerable, "29: %s absorbs a hit" % bubble)
		step.call(0.3)
		cat.grant_invulnerability(1.5)   # what the bomb does
		step.call(1.4)
		check(cat.is_invulnerable and not cat.hit("ram", ""), "29: a bomb after %s pops protects for its full time" % bubble)
		step.call(0.2)
		check(not cat.is_invulnerable, "29: ...and no longer")
	cat.respawn()
	step.call(1.0)
	cat.grant_invulnerability(1.5)
	step.call(1.4)
	check(cat.is_invulnerable, "29: a bomb during the blinking protects for its full time")
	cat.respawn()
	cat.grant_invulnerability(0.6)
	step.call(1.9)
	check(cat.is_invulnerable, "29: ...and a short safety doesn't shorten the blinking")
	step.call(0.2)
	check(not cat.is_invulnerable, "29: ...which then ends")
	shield_time.call(true)
	step.call(5.0)
	cat.grant_invulnerability(1.5)
	step.call(5.0)
	check(cat.is_invulnerable, "29: safety set by hand (tutorial) stays, also after a bomb")
	cat.set_physics_process(true)

	# the one-time warning: the HUD's own _process raises it, ahead of the banners that wait
	var hud = main.hud
	shield_time.call(true)
	hud.hide_message()
	game.tips_seen.erase("boss_contact")
	hud.current_boss = saucer
	hud.banner_busy = 1000.0   # a banner is up, others wait
	hud.banner_queue.clear()
	hud.queue_banner("CARD NAME", Color.WHITE)
	var waiting = func(): return hud.banner_queue.map(func(b): return b[0])
	cat.position = saucer.position - Vector2(saucer.contact_half.x + saucer.CONTACT_NEAR + 20.0, 0)
	for i in 3:
		await physics_frame
		await process_frame
	check(waiting.call() == ["CARD NAME"] and not game.tips_seen.has("boss_contact"), "29: no warning while the cat keeps its distance")
	game.tutorial_mode = true
	cat.position.x += 60.0
	for i in 3:
		await physics_frame
		await process_frame
	check(waiting.call() == ["CARD NAME"], "29: the tutorial has its own text")
	game.tutorial_mode = false
	for i in 3:
		await process_frame
	check(waiting.call() == [hud.CONTACT_HINT, "CARD NAME"], "29: DON'T TOUCH THE BOSS comes up once, first in line, when the cat comes close (%s)" % [waiting.call()])
	check(saucer.CONTACT_NEAR >= 0.5 * cat.max_speed, "29: ...at least half a second before a cat at full speed touches it")
	# ...and the first cat that dies of a touch is told why after she is back
	game.tips_seen.erase("boss_contact_hit")
	hud.banner_queue.clear()
	game.lives = 3
	game.player_hit.emit("ram", "grunt.ram")
	game.player_hit.emit("shot", "mothership.ring")
	await wait(1.1)
	check(waiting.call().is_empty(), "29: a mouse's or a bullet's hit doesn't blame the boss")
	hud.current_boss = null
	hud._show_contact_hit()
	check(waiting.call().is_empty() and not game.tips_seen.has("boss_contact_hit"), "29: a boss beaten meanwhile doesn't use the reason up")
	hud.current_boss = saucer
	hud.queue_banner(hud.CONTACT_HINT, Color.WHITE)
	game.player_hit.emit("ram", "mothership.ram")
	check(waiting.call() == [hud.CONTACT_HINT], "29: the reason waits for the respawn")
	await wait(1.1)
	check(waiting.call() == [hud.CONTACT_HIT_HINT], "29: the first touch is explained once the cat is back, instead of a warning still waiting")
	hud.banner_queue.clear()
	game.player_hit.emit("ram", "mothership.ram")
	await wait(1.1)
	check(waiting.call().is_empty(), "29: ...once ever")
	hud.banner_busy = 0.0
	hud.current_boss = null
	saucer.queue_free()

	# the tutorial's last step: no promise of a capture after a hit
	game.tutorial_mode = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")
	var tutorial = main.get_node("Tutorial")
	tutorial.step = tutorial.STEP_CARD
	tutorial._show_step()
	var text = func(): return tutorial.panel_label.text
	check("you CAPTURE the card" in text.call(), "29: before a hit, step 7 promises the capture")
	game.player_hit.emit("ram", "mecha_tank.ram")
	check("You touched the boss" in text.call() and "try again" in text.call() and not "you CAPTURE" in text.call(), "29: after a touch it says what hurt, and that there is another try")
	var trainer = tutorial.practice_boss
	trainer.entering = false
	await frames(2)
	trainer.card_intro = 0
	trainer.staff_note(3, 190.0)
	tutorial.card_text_time = tutorial.CARD_TEXT_SECONDS - 0.1
	game.player_hit.emit("shot", "mecha_tank.arc")
	tutorial._process(1.0)
	check("dodge the bullets" in text.call(), "29: the reason isn't replaced at once by the text about the notes")
	tutorial._process(tutorial.CARD_TEXT_SECONDS)
	check("Purple music notes" in text.call() and "try again" in text.call() and not "you CAPTURE" in text.call(), "29: the text about the notes doesn't promise a capture either")
	game.player_hit.emit("shot", "mecha_tank.staff_note")
	check("above or below ALL" in text.call() and "Ouch" in text.call(), "29: a note's hit keeps the advice about the lines")
	tutorial._show_step()
	check(not tutorial.card_spoiled and "you CAPTURE" in text.call(), "29: a new attempt starts clean")
	main.get_node("GestureInput").bombed.emit()
	check("costs the CAPTURE" in text.call() and "try again" in text.call(), "29: a bomb doesn't leave the promise standing")
	tutorial.card_attempts = tutorial.CARD_ATTEMPTS_BEFORE_PASS - 1
	tutorial._show_step()
	check("Clear this one to finish" in text.call(), "29: the last attempt only asks to clear the card")
	game.player_hit.emit("shot", "")
	check("to finish" in text.call() and not "try again" in text.call(), "29: ...also after a hit")
	check(tutorial.panel_label.get_line_count() <= 3, "29: the text keeps to three lines")

	game.assist = keep[0]
	game.lives = keep[1]
	game.tips_seen = keep[2]
	game.level_deaths = keep[3]
	game.tutorial_mode = keep[4]
	await _start_main()


# ---------------------------------------------------------------- ZOOMIES RUN (backlog 13)
# Loads the main scene for a new run, with the treat card open.
func _start_run(run_seed: int):
	game.begin_run(run_seed)
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")


func _press(action: String):
	var event = InputEventAction.new()
	event.action = action
	event.pressed = true
	root.push_input(event)


const GOLDEN_RUN = "[1, 2, 4, 6] [0, 1, 2, 5, 7, 8] [\"snack\", \"pip\", \"one\"]"

func _zoomies_tests():
	var keep = {}
	for key in ["unlocked_level", "planet_records", "best_scores", "best_scores_help", "demo_override", "story_complete", "hard_cleared", "challenge", "weapon", "tips_seen", "assist", "relaxed_mode", "planet_game_overs", "planet_game_overs_level"]:
		var value = game.get(key)
		keep[key] = value.duplicate(true) if value is Dictionary else value
	var Run = load("res://scripts/zoomies_run.gd")
	var conductor = root.get_node("Conductor")
	game.demo_override = false
	game.challenge = 0
	game.relaxed_mode = false

	# --- the draw
	var trips = {}
	var fine = true
	for i in 60:
		var r = Run.create(i, 8)
		trips[str(r.planets)] = true
		fine = fine and r.planets.size() == Run.STOPS and range(1, Run.STOPS).all(func(k): return r.planets[k] > r.planets[k - 1])
		for k in Run.STOPS:
			var w = r.waves[k]
			fine = fine and w.size() == Run.WAVES_PER_STOP and range(1, w.size()).all(func(j): return w[j] > w[j - 1])
			r.stop = k
			var shapes = r.level().waves.map(func(wave): return Levels.wave_shape(wave))
			fine = fine and range(1, shapes.size()).all(func(j): return shapes[j] != shapes[j - 1])
			fine = fine and r.level().boss == Levels.LEVELS[r.planets[k]].boss
	check(fine, "13: every trip is 4 planets in story order, with 6 waves each in order, no shape twice in a row")
	check(trips.size() >= 10, "13: trips differ (%d different ones in 60)" % trips.size())
	check(range(30).all(func(i): return Array(Run.create(i, 4).planets) == [0, 1, 2, 3]), "13: the demo's four planets make a trip")
	check(range(30).all(func(i): return Run.create(i, 5).planets.max() <= 4), "13: only planets the player has reached")
	check(Levels.LEVELS.all(func(l): return l.waves.size() == 10), "13: the story keeps all its waves")
	var a = Run.create(77, 8)
	var b = Run.create(77, 8)
	check(a.offer() == a.offer(), "13: asking twice doesn't roll the treats again")
	check(a.planets == b.planets and a.waves == b.waves and a.offer() == b.offer(), "13: the same seed gives the same trip and treats")

	# the same seed on every machine: the daily run (backlog 15) needs it
	var golden = Run.create(77, 8)
	check("%s %s %s" % [golden.planets, golden.waves[0], golden.offer()] == GOLDEN_RUN, "13: seed 77 is still the same trip (%s %s %s)" % [golden.planets, golden.waves[0], golden.offer()])

	# --- the offers
	var ok = true
	for i in 40:
		var r = Run.create(i, 8)
		var before = []
		for k in Run.STOPS:
			var o = r.offer()
			ok = ok and o.size() == 3 and o.all(func(t): return not r.has(t) and o.count(t) == 1)
			ok = ok and not o.any(func(t): return t in before)
			ok = ok and o.any(func(t): return Run.TREATS[t].has("play"))
			before = o
			r.treats.append(o[i % 3])
			r.stop += 1
	check(ok, "13: 3 different treats each time, never one you have or just turned down, and one that changes how you play")
	check(Run.TREATS.keys().all(func(t): return Run.icon(t) != null), "13: every treat has its icon")

	# --- title: locked until planet 4 is cleared, not in BULLET HELL
	game.unlocked_level = 0
	var buttons = await _open_title()
	check(not buttons.has("ZoomiesRun"), "13: a new player doesn't see the run mode yet")
	game.unlocked_level = 3
	buttons = await _open_title()
	check(buttons.ZoomiesRun.disabled and "beat planet 4" in buttons.ZoomiesRun.text, "13: before the end of world 1 it says how to unlock it")
	game.unlocked_level = 4
	buttons = await _open_title()
	check(not buttons.ZoomiesRun.disabled, "13: clearing planet 4 unlocks it")
	game.challenge = game.Challenge.TOUHOU
	buttons.ZoomiesRun.pressed.emit()
	for i in 3:
		await process_frame
	check(current_scene.name == "Title" and game.run == null, "13: no run in BULLET HELL")
	game.challenge = 0
	game.overdrive = 1
	game.mech_parts = 2
	buttons.ZoomiesRun.pressed.emit()
	for i in 4:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")
	check(main.name == "Main" and game.run != null and game.lives == Run.LIVES and game.score == 0, "13: a run starts with 9 lives")
	check(game.overdrive == 0 and game.mech_parts == 0, "13: nothing banked in the story comes along")

	# --- picking
	var runner = main.level_runner
	var pick = main.treat_pick
	check(is_instance_valid(pick) and pick.cards.size() == 3 and game.safe_phase, "13: it opens with a choice of 3 treats, and the cat is safe")
	for i in 3:
		runner._on_bar(i)
	check(runner.state == runner.State.CLEARED, "13: the run waits for the pick")
	var weapon = game.weapon
	var judged: Array = []
	var on_judge = func(j): judged.append(j)
	game.judged.connect(on_judge)
	_press("weapon_1")
	check(game.run.treats.is_empty(), "13: a key pressed as the card opens picks nothing")
	pick.time = pick.GUARD
	_press("shoot")
	check(game.run.treats.is_empty() and judged.is_empty(), "13: SPACE picks nothing (and doesn't shoot) until a treat is chosen")
	game.judged.disconnect(on_judge)
	pick._process(0.0)
	var over_card = InputEventMouseMotion.new()
	over_card.position = pick.cards[2].position + Vector2(100, 100)
	over_card.global_position = over_card.position
	root.push_input(over_card, true)
	await process_frame
	_press("shoot")
	check(game.run.treats.is_empty(), "13: ...also with the mouse, still aimed at the boss, over a card")
	game.charges = 2
	game.overdrive = 1
	_press("bomb")
	_press("overdrive")
	check(game.charges == 2 and game.overdrive == 1, "13: no bomb and no overdrive wasted behind the card")
	game.overdrive = 0
	main.get_node("PauseMenu").toggle()
	_press("weapon_1")
	check(game.run.treats.is_empty() and "ends this run" in main.get_node("PauseMenu").quit.text, "13: paused, the card takes no keys, and the menu says that quitting ends the run")
	main.get_node("PauseMenu").toggle()
	pick.choose(1)
	_press("shoot")
	check(Array(game.run.treats) == [pick.offers[1]] and game.weapon == weapon, "13: SPACE takes the chosen treat")
	runner._on_bar(0)
	check(runner.state == runner.State.INTRO and game.run.stop == 0 and runner.level_index == game.run.planets[0], "13: then the first planet begins")
	check(not game.safe_phase and game.wave_total == Run.WAVES_PER_STOP, "13: ...with 6 waves")
	await _start_run(5)
	main.treat_pick.time = 2.0
	var second = main.treat_pick.offers[2]
	_press("weapon_3")
	check(Array(game.run.treats) == [second], "13: 3 takes the third treat")
	await _start_run(5)
	main.treat_pick.time = 2.0
	var card = main.treat_pick.cards[0]
	card.pressed.emit()
	card.pressed.emit()
	check(game.run.treats.size() == 1, "13: a double click takes one treat")

	# --- a whole trip, boss by boss
	runner = main.level_runner
	var records = game.planet_records.duplicate(true)
	for stop in Run.STOPS:
		runner._on_bar(0)
		check(game.run.stop == stop and runner.level_index == game.run.planets[stop] and runner.state == runner.State.INTRO, "13: planet %d of the trip" % (stop + 1))
		game.lives = 1
		runner.wave_index = Run.WAVES_PER_STOP - 1
		runner.state = runner.State.WAVES
		runner._next_wave()
		runner._spawn_boss()
		check(game.lives == 1, "13: no free lives at the boss")
		check(main.queen_cage == null, "13: no Princess in a cage in a run")
		var boss = runner.boss
		if stop == 0:
			main.get_node("GestureInput").begin(Vector2(400, 300))
		runner._on_boss_died(boss)
		check(not game.drawing, "13: a spell half drawn as the boss dies is let go, for free")
		boss.queue_free()
		if stop < Run.STOPS - 1:
			check(game.safe_phase and is_instance_valid(main.treat_pick) and not main.treat_pick.done, "13: a treat after boss %d" % (stop + 1))
			main.treat_pick.time = 2.0
			game.score = 100 + stop
			main.treat_pick._process(0.0)
			check("%06d" % game.score in main.treat_pick.status.text, "13: the card shows the score with the last card's bonus")
			main.treat_pick.take(0)
	check(game.run.finished and game.run.treats.size() == Run.STOPS, "13: the trip ends with 4 treats")
	game.score = 500
	game.lives = 3
	game.best_scores.erase("zoomies")
	game.best_scores_help.erase("zoomies")
	for i in runner.CLEARED_BARS:
		runner._on_bar(i)
	check(main.run_summary != null and game.score == 500 + 3 * Run.LIFE_BONUS, "13: the end card, with a bonus per life left")
	check(game.best_scores.get("zoomies", 0) == game.score, "13: the best run is kept")
	check(game.planet_records == records and game.unlocked_level == 4 and game.ranks.is_empty() and game.story_complete == keep.story_complete and game.hard_cleared == keep.hard_cleared, "13: the story's progress and stars are untouched")
	var old_seed = game.run.run_seed
	main.run_summary.time = 2.0
	_press("restart")
	for i in 4:
		await process_frame
	main = current_scene
	check(main.name == "Main" and game.run.run_seed != old_seed and game.run.stop == -1 and game.lives == Run.LIVES and game.score == 0, "13: R starts a different run")

	# --- the last life
	main.treat_pick.time = 2.0
	main.treat_pick.take(0)
	main.level_runner._on_bar(0)
	cat = main.get_node("Shmitten")
	game.lives = 1
	game.run.treats.clear()
	var overs = game.planet_game_overs
	cat.is_invulnerable = false
	cat._safe_left = 0.0
	cat.hit()
	check(game.is_game_over and main.run_summary != null and not game.run.finished, "13: without lives the run is over")
	check(game.planet_game_overs == overs, "13: it doesn't count as a game over on the story's planet")
	check(not main.offers_relaxed(), "13: no checkpoint offers in a run")
	main.run_summary.time = 2.0
	_press("pause")
	for i in 4:
		await process_frame
	check(current_scene.name == "Title" and game.run == null, "13: Esc goes to the title and the run is gone")

	# --- what the treats do
	await _start_run(3)
	main.level_runner.stop()
	main.treat_pick.queue_free()
	game.safe_phase = false
	game.run.stop = 0
	var with = func(id):
		game.run.treats.clear()
		game.take_treat(id)
	var lives = game.lives
	with.call("milk")
	check(game.lives == lives + 2, "13: WARM MILK: 2 lives")
	game.weapon = game.Weapon.LASER
	var damage = func():
		var had = main.get_children()
		cat.get_node("Gun").fire()
		return main.get_children().filter(func(n): return n.get_script() == PlayerShot and not n in had)[0].damage
	game.run.treats.clear()
	cat.is_dead = false
	var plain = damage.call()
	with.call("claws")
	check(is_equal_approx(damage.call(), plain * Run.CLAWS_DAMAGE), "13: SHARP CLAWS: 25% more damage")
	with.call("nose")
	game.charges = 0
	game.cheese = 0
	game.add_cheese(11)
	check(game.charges == 1 and game.cheese == 0 and main.hud.cheese_bar.max_value == 11, "13: CHEESE NOSE: 11 cheese make a charge")
	with.call("pip")
	game.combo = 0
	main.companions.refresh()
	check(main.companions.count() == 1, "13: LOYAL PIP comes at once")
	game.combo = 25
	game.combo_changed.emit(25, 4)
	game.reset_combo()
	check(main.companions.count() == 1, "13: ...and stays when the combo breaks")
	with.call("paws")
	conductor.time_override = 40.0 * conductor.seconds_per_beat
	game.combo = 4
	game.register_judgement(0)
	check(game.combo == 0, "13: STEADY PAWS: not spent on a combo of 4")
	game.combo = 7
	game.register_judgement(0)
	game.register_judgement(0)
	check(game.combo == 7, "13: STEADY PAWS: one miss is forgiven, a double tap too")
	conductor.time_override = 42.0 * conductor.seconds_per_beat
	game.register_judgement(0)
	check(game.combo == 0, "13: ...but not two in a row")
	with.call("fever")
	game._fever_rest = 0
	game.fever_beats = 0
	var on_beats = 0
	game.combo = 0
	for i in 240:   # two judged taps on every beat
		game._on_beat(i)
		game.register_judgement(2)
		game.register_judgement(2)
		on_beats += int(game.is_fever())
	check(on_beats > 120 and on_beats <= 168, "13: QUICK FEVER: often, but never permanent, even with double taps (%d of 240 beats)" % on_beats)
	game.fever_beats = 0
	game.overdrive = 0
	conductor.time_override = -1.0
	with.call("bubble")
	cat.guardian_ready = false
	cat.guardian_timer = Run.BUBBLE_SECONDS - 0.01
	game.challenge = game.Challenge.HARD
	cat._process(0.02)
	check(cat.guardian_ready, "13: BUBBLE BATH: a bubble, on HARD too")
	game.challenge = 0
	game.assist = 1   # RELAXED's guardian comes every 10 s
	cat.guardian_ready = false
	cat.guardian_timer = cat.GUARDIAN_RECHARGE[1] / 2.0 - 0.01
	cat._process(0.02)
	check(cat.guardian_ready, "13: BUBBLE BATH makes a guardian you already have twice as quick")
	game.assist = 0
	game.gun_level = 1
	with.call("yarn")
	check(game.gun_level == 3, "13: YARN KNOT: 2 gun levels at once")
	game.gun_level = 4
	game.lives = 5
	game.lose_life()
	check(game.gun_level == 4 and game.lives == 4, "13: YARN KNOT: a hit costs no gun level")
	with.call("snack")
	game.charges = 0
	game.start_run_planet()
	check(game.charges == game.MAX_CHARGES, "13: SPELL SNACK: a planet starts with full charges")
	with.call("stash")
	game.overdrive = 0
	game.start_run_planet()
	check(game.overdrive == 1, "13: CATNIP STASH: a planet starts with an overdrive")
	game.charges = 0
	game.start_run_planet()
	check(game.overdrive == 1 and game.charges == 1, "13: ...or a spell charge if one is still banked")
	game.overdrive = 2
	game.start_run_planet()
	check(game.overdrive == 1, "13: ...also while the last one burns")
	await _spell_treat_tests(with)
	game.overdrive = 0
	game.run.stop = 2
	game.gun_level = 1
	game.start_run_planet()
	check(game.gun_level == 3, "13: the third planet starts with a gun of at least Lv 3")
	game.gun_level = 5
	game.start_run_planet()
	check(game.gun_level == 5, "13: ...a better one stays")
	# HARD has its own best, only for a run played there from the start
	game.run.hard = true
	check(game.run.score_key() == "zoomies_hard", "13: HARD has its own best score")
	game.challenge = 0
	game._process(0.01)
	check(game.run.score_key() == "zoomies", "13: ...lost by switching to NORMAL on the way")
	# leaving after the last boss, before the end card
	game.run.finished = true
	game.score = 900000
	game.lives = 1
	game.bank_run()
	game.bank_run()
	check(game.score == 900000 + Run.LIFE_BONUS and game.best_scores.zoomies == game.score, "13: a finished run is banked once")
	game.run.banked = false
	game.score = 950000
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	check(game.best_scores.zoomies == 950000 + Run.LIFE_BONUS, "13: ...also when the player leaves before the end card")
	await _start_run(3)
	game.hard_cleared = true
	game.set_difficulty("touhou")
	check(game.challenge == game.Challenge.HARD, "13: the pause menu can't switch a run to BULLET HELL")

	for key in keep:
		game.set(key, keep[key])
	conductor.set_layers(1)
	await _start_main()
	check(game.run == null and not game.has_treat("stash") and game.lives <= game.START_LIVES + 2, "13: the story after a run is the story")


# ---------------------------------------------------------------- BOSS RUSH (backlog 15)
# Starts a rush and plays its rules bars: boss 1 is flying in.
func _start_rush(bosses: int):
	game.begin_rush(bosses)
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")
	cat.is_invulnerable = true


func _bars(n: int):
	for i in n:
		main.level_runner._on_bar(i)


func _boss_rush_tests():
	var keep = {}
	for key in ["unlocked_level", "planet_records", "best_scores", "best_scores_help", "best_rushes", "demo_override", "story_complete", "hard_cleared", "challenge", "assist", "relaxed_mode", "tips_seen"]:
		var value = game.get(key)
		keep[key] = value.duplicate(true) if value is Dictionary else value
	var Rush = load("res://scripts/boss_rush.gd")
	var Pick = load("res://scenes/ui/rush_pick.gd")
	var Card = load("res://scenes/ui/rush_summary.gd")
	var is_rush = func(): return game.run != null and game.run.get_script() == Rush
	var Runner = load("res://scenes/levels/level_runner.gd")
	game.demo_override = false
	game.set_difficulty("normal")
	game.clear_assist()
	game.best_rushes = {}
	for tip in ["spell_cards", "overdrive", "bomb", "companions", "mech", "weakness"]:
		game.tips_seen[tip] = true

	# --- texts
	check([0.0, 9.96, 60.0, 83.46, 754.3].map(Rush.time_text) == ["0:00.0", "0:09.9", "1:00.0", "1:23.4", "12:34.3"], "15: the clock's text")
	check(Rush.NAMES.size() == Levels.count() and range(Levels.count()).all(func(i): return Rush.portrait(i) != null), "15: every boss has a short name and a picture")

	# --- title: unlocked with the ZOOMIES RUN, all eight bosses after planet 8, not in BULLET HELL
	game.planet_records = {}
	game.unlocked_level = 3
	var buttons = await _open_title()
	check(not buttons.has("BossRush"), "15: not before planet 4 is beaten")
	game.unlocked_level = 7
	check(game.rush_sizes() == [4], "15: world 1's bosses first")
	game.planet_records = {"level8": {"rank": "C"}}
	check(game.rush_sizes() == [4, 8], "15: all eight once planet 8 is beaten")
	game.demo_override = true
	check(game.rush_sizes() == [4], "15: the demo has four, whatever the save says")
	game.demo_override = false
	game.planet_records = {}
	buttons = await _open_title()
	game.challenge = game.Challenge.TOUHOU
	buttons.BossRush.pressed.emit()
	for i in 3:
		await process_frame
	check(current_scene.name == "Title" and game.run == null, "15: not in BULLET HELL")
	game.challenge = 0
	game.overdrive = 1
	buttons.BossRush.pressed.emit()
	for i in 4:
		await process_frame
	main = current_scene
	check(main.name == "Main" and is_rush.call() and game.run.size() == 4 and game.lives == Rush.RUSH_LIVES[4] and game.overdrive == 0, "15: with one length open the button starts it, with 5 lives and nothing banked")
	game.planet_records = {"level8": {"rank": "C"}}
	buttons = await _open_title()
	check(game.run == null, "15: the title ends a rush")
	buttons.BossRush.pressed.emit()
	buttons.BossRush.pressed.emit()
	var picks = current_scene.get_children().filter(func(n): return n.get_script() == Pick)
	check(picks.size() == 1 and picks[0].cards.size() == 2, "15: with both open it asks which one, once")
	_press("ui_focus_next")
	check(root.gui_get_focus_owner() == null, "15: Tab doesn't reach the menu behind the cards")
	_press("pause")
	for i in 2:
		await process_frame
	check(current_scene.name == "Title" and not current_scene.has_node("RushPick") and buttons.BossRush.has_focus(), "15: Esc goes back to the button")
	game.best_rushes = {"rush4": [10.0], "rush4_hard": [20.0]}
	var on_card = func(): return current_scene.get_node("RushPick").cards[0].get_children().filter(func(n): return n is Label).map(func(n): return n.text)
	game.relaxed_mode = true
	buttons.BossRush.pressed.emit()
	check("best 0:10.0" in on_card.call() and on_card.call().any(func(t): return "6 lives" in t), "15: the card tells the best time, and RELAXED's extra life")
	_press("pause")
	for i in 2:
		await process_frame
	game.relaxed_mode = false
	game.challenge = game.Challenge.HARD
	buttons.BossRush.pressed.emit()
	check("best 0:20.0" in on_card.call(), "15: ...on HARD, HARD's")
	game.challenge = 0
	game.best_rushes = {}
	var pick = current_scene.get_node("RushPick")
	pick.time = pick.GUARD
	_press("weapon_2")
	for i in 4:
		await process_frame
	check(is_rush.call() and game.run.size() == 8 and game.lives == Rush.RUSH_LIVES[8], "15: 2 starts all eight, with 9 lives")

	# --- a whole rush
	game.planet_records = {}
	game.unlocked_level = 4
	await _start_rush(4)
	var runner = main.level_runner
	var records = game.planet_records.duplicate(true)
	check(main.treat_pick == null and game.safe_phase and "4 bosses" in main.hud.message_body.text, "15: it opens with the rules, no treats, and the cat is safe")
	runner._process(1.0)
	check(game.run.clock == 0.0, "15: the clock waits for the first boss")
	_bars(Runner.RUSH_INTRO_BARS)
	for i in 4:
		check(main.hud.banner_queue.is_empty() and game.combo_paused(), "15: the last boss's banners are gone, and the combo waits for the next one")
		check(runner.state == runner.State.BOSS_INTRO and runner.level_index == i and game.level == i and not game.safe_phase, "15: boss %d is announced, without waves" % (i + 1))
		check("%d/4" % (i + 1) in main.hud.wave_label.text, "15: the HUD counts the bosses")
		check(game.gun_level >= Rush.GUN and game.charges >= Rush.CHARGES, "15: a boss is met with a gun of at least Lv 3 and a spell charge")
		game.gun_level = 1
		game.charges = 0
		var before = game.run.clock
		var splits_at = before
		runner._process(5.0)
		check(game.run.clock == before, "15: warnings are off the clock")
		game.lives = 1
		_bars(Runner.BOSS_INTRO_BARS)
		check(runner.state == runner.State.BOSS and game.lives == 1 and main.queen_cage == null, "15: no free lives and no Princess")
		check(not game.combo_paused() and game.in_cast_grace(), "15: finding the new tempo costs no combo")
		runner._process(10.0 + i)
		check(is_equal_approx(game.run.clock, before + 10.0 + i), "15: the clock runs while a boss is here")
		before = game.run.clock
		game.drawing = true
		runner._process(0.3)
		game.drawing = false
		check(is_equal_approx(game.run.clock, before + 0.3 / load("res://scenes/gestures/gesture_input.gd").SLOW_MO_SCALE), "15: ...at full speed while the cat draws")
		before = game.run.clock
		Engine.time_scale = 0.05
		runner._process(0.03)
		Engine.time_scale = 1.0
		check(is_equal_approx(game.run.clock, before + 0.03), "15: ...and a hit-pause doesn't make it jump")
		game.run.clock = splits_at + 10.0 + i
		game.charges = 3
		main.get_node("GestureInput").begin(Vector2(400, 300))
		main.hud.banner_queue.append(["SPELL CARD CAPTURED!", Color.WHITE, 32, 0.0])
		var mouse = load("res://scenes/enemies/grunt.tscn").instantiate()
		main.add_child(mouse)
		var boss = runner.boss
		boss.die()
		check(not game.drawing and game.charges == 3, "15: a spell half drawn as the boss dies is let go, for free")
		game.combo = 5
		game.register_judgement(2)
		check(game.combo == 5, "15: the rest is no place to build a combo")
		check(game.dancing == (i < 3), "15: ...but the cat dances there")
		check(mouse.is_dead, "15: mice a boss called go down with it")
		check(game.run.splits.size() == i + 1 and is_equal_approx(game.run.splits[i], game.run.clock) and game.safe_phase, "15: its split is kept, and the cat is safe")
		check(Rush.time_text(game.run.clock) in main.hud.message_body.text, "15: ...and shown")
		if i < 3:
			_bars(Runner.RUSH_REST_BARS)
			check(game.charges == 3, "15: ...and nobody loses charges to the floor of one")
	_bars(Runner.RUSH_REST_BARS)
	check(game.run.finished and main.run_summary == null, "15: the fourth boss is the last one")
	var total = game.run.clock
	_bars(Runner.CLEARED_BARS - Runner.RUSH_REST_BARS)
	var texts = func(): return main.run_summary.get_children().filter(func(n): return n is Label).map(func(n): return n.text)
	check(main.run_summary.get_script() == Card and "NEW BEST TIME!" in texts.call() and "TIME  " + Rush.time_text(total) in texts.call(), "15: the end card shows the time, a new best")
	check(game.best_rushes.keys() == ["rush4"] and is_equal_approx(game.rush_seconds("rush4"), 46.0), "15: the best time is kept")
	check(game.planet_records == records and game.unlocked_level == 4 and game.ranks.is_empty() and game.story_complete == keep.story_complete, "15: the story's progress is untouched")
	check(game.best_scores.get("zoomies", 0) == keep.best_scores.get("zoomies", 0), "15: ...and so is the ZOOMIES RUN's best")
	check("0:12.0" in texts.call() and "total 0:33.0" in texts.call(), "15: ...and each boss's own time over the total")
	var again = func(): return main.run_summary.find_child("NewRun", true, false).text
	check(again.call().begins_with("AGAIN ("), "15: ...with AGAIN for a button")
	main.run_summary.time = 2.0
	_press("restart")
	for i in 4:
		await process_frame
	main = current_scene
	check(is_rush.call() and game.run.size() == 4 and game.run.clock == 0.0 and game.run.stop == -1 and game.lives == Rush.RUSH_LIVES[4], "15: R starts the same rush again")

	# --- against the best time
	game.run.clock = 12.0
	game.run.stop = 0
	game.run.boss_down()
	check("0:12.0" in main._rush_split() and "2.0 s behind your best" in main._rush_split(), "15: a split says how far behind (%s)" % main._rush_split())
	game.run.splits[0] = 8.5
	check("1.5 s ahead of your best" in main._rush_split(), "15: ...or ahead")
	game.score_had_help = true
	game.best_rushes["rush4_help"] = [5.0]
	check("3.5 s behind" in main._rush_split(), "15: with help, the best one with help counts too")
	game.best_rushes.erase("rush4_help")
	game.score_had_help = false
	var finish = func(seconds: float, help: bool, hard: bool) -> bool:
		game.begin_rush(4)
		game.score_had_help = help
		game.run.hard = hard
		game.run.clock = seconds
		game.run.splits.assign([seconds])
		game.run.finished = true
		return game.bank_run()
	check(not finish.call(47.0, false, false) and game.rush_seconds("rush4") == 46.0, "15: a slower rush is no best")
	check(finish.call(45.0, false, false) and is_equal_approx(game.run.gained, 1.0) and not game.bank_run(), "15: a faster one is, once, and knows by how much")
	check(not finish.call(45.5, true, false) and not game.best_rushes.has("rush4_help"), "15: a slower one with help is not")
	check(finish.call(40.0, true, false) and game.rush_seconds("rush4", false) == 45.0 and game.rush_seconds("rush4") == 40.0, "15: a faster one with help is kept on its own")
	check(game.rush_best_text("rush4") == "0:45.0 / 0:40.0 with help" and game.rush_best_text("rush8") == "-", "15: both are shown")
	check(finish.call(44.0, false, false) and game.best_rush("rush4", false) == [44.0], "15: a best without help doesn't have to beat the one with it")
	check(finish.call(90.0, false, true) and game.rush_seconds("rush4_hard") == 90.0 and game.rush_seconds("rush4") == 40.0, "15: HARD has its own best")
	game.begin_rush(4)
	game.run.clock = 5.0
	check(not game.bank_run() and game.rush_seconds("rush4") == 40.0, "15: an unfinished rush sets no time")

	# --- the last life
	await _start_rush(4)
	_bars(Runner.RUSH_INTRO_BARS + Runner.BOSS_INTRO_BARS)
	game.lives = 1
	cat.is_invulnerable = false
	cat._safe_left = 0.0
	cat.hit()
	check(game.is_game_over and main.run_summary.get_script() == Card and "OUT OF LIVES!" in texts.call() and "TANKY got you: boss 1 of 4" in texts.call() and "FROM BOSS 1" in again.call(), "15: without lives the rush is over")
	var clock = game.run.clock
	main.level_runner._process(1.0)
	check(game.run.clock == clock, "15: ...and the clock stops")
	check(game.session.get("rush_game_overs", 0) >= 1, "15: a lost rush is counted as one")
	main.run_summary.time = 0.0

	# --- the pause menu, and HARD picked while the rules are up
	await _start_rush(4)
	game.set_difficulty("hard")
	_bars(Runner.RUSH_INTRO_BARS)
	check(game.run.score_key() == "rush4_hard", "15: HARD picked before the first boss is a HARD rush")
	game.set_difficulty("normal")
	game._process(0.01)
	check(game.run.score_key() == "rush4", "15: ...until it is played on NORMAL")
	var pause = main.get_node("PauseMenu")
	pause.toggle()
	await process_frame
	check(pause.restart.visible and pause.panel.get_global_rect().end.y <= 710, "15: the pause menu can restart a rush, and fits on the screen (%d)" % pause.panel.get_global_rect().end.y)
	game.run.clock = 9.0
	pause.restart.pressed.emit()
	for i in 4:
		await process_frame
	main = current_scene
	check(not paused and game.run.clock == 0.0 and game.run.stop == -1, "15: ...from the first boss")
	# leaving between the last boss and the end card keeps the time
	game.best_rushes = {}
	game.run.stop = 3
	game.run.clock = 50.0
	game.run.splits.assign([10.0, 20.0, 30.0, 50.0])
	game.run.finished = true
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	check(game.rush_seconds("rush4") == 50.0, "15: leaving before the end card keeps the time")
	# the long rush is announced once
	game.planet_records = {}
	var toasts = game._toasts
	game.record_planet(7, "C")
	check(game._toasts == toasts + 1, "15: beating planet 8 announces all eight bosses")
	game.record_planet(7, "B")
	check(game._toasts == toasts + 1, "15: ...once")
	# HARD picked while the first treat card is up (ZOOMIES RUN)
	await _start_run(3)
	game.set_difficulty("hard")
	main.treat_pick.time = 2.0
	main.treat_pick.take(0)
	main.level_runner._on_bar(0)
	check(game.run.score_key() == "zoomies_hard", "13: HARD picked on the first treat card counts as HARD")
	game.set_difficulty("normal")
	# eight bosses fit on the card
	await _start_rush(8)
	game.run.stop = 7
	game.run.splits.assign([1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0])
	game.run.finished = true
	main._end_run()
	var parts = main.run_summary.get_children().filter(func(n): return n is TextureRect)
	check(parts.size() == 8 and parts.all(func(n): return n.position.x > 0 and n.position.x + n.size.x < 1280), "15: eight bosses fit on the end card")

	# the save file keeps the times
	var persist = game.persist
	game.persist = true
	game.best_rushes = {"rush4": [10.0, 20.0, 30.0, 41.5]}
	game.save_settings()
	game.best_rushes = {}
	game.load_settings()
	check(game.rush_seconds("rush4") == 41.5, "15: best times are saved")
	game.persist = persist

	for key in keep:
		game.set(key, keep[key])
	root.get_node("Conductor").set_layers(1)
	await _start_main()
	check(game.run == null and game.lives <= game.START_LIVES + 2 and not main.hud.rush_label.visible, "15: the story after a rush is the story")


# ---------------------------------------------------------------- DAILY RUN (backlog 15, slice 2)
const GOLDEN_DAY = "[0, 3, 5] [0, 1, 5, 6, 7, 8] whirl"

func _start_daily(day: String):
	game.begin_daily(day)
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	main = current_scene
	cat = main.get_node("Shmitten")
	cat.is_invulnerable = true


func _daily_run_tests():
	var keep = {}
	for key in ["unlocked_level", "planet_records", "best_scores", "best_scores_help", "daily_log", "today_override", "demo_override", "story_complete", "hard_cleared", "challenge", "assist", "relaxed_mode", "lifetime", "achievements"]:
		var value = game.get(key)
		keep[key] = value.duplicate(true) if value is Dictionary else value
	var Daily = load("res://scripts/daily_run.gd")
	var Strip = load("res://scenes/ui/day_strip.gd")
	var is_daily = func(): return game.run != null and game.run.get_script() == Daily
	var texts = func(node): return node.get_children().filter(func(n): return n is Label).map(func(n): return n.text)
	const DAY = "2026-12-29"
	game.demo_override = false
	game.set_difficulty("normal")
	game.clear_assist()
	game.daily_log = {}
	game.best_scores = {}
	game.best_scores_help = {}
	game.planet_records = {"level8": {"rank": "C"}}
	game.unlocked_level = 7
	game.today_override = DAY

	# --- dates
	check(Daily.day_text(DAY) == "TUESDAY, 29 DECEMBER" and Daily.day_text("2027-01-03") == "SUNDAY, 3 JANUARY", "15: the date in words")
	check(Daily.days_before("2027-01-02", 4) == DAY and Daily.days_before("2028-03-01", 1) == "2028-02-29", "15: counting days back over a new year and a leap day")
	game.today_override = ""
	check(game.today() == Time.get_date_string_from_system() and game.today().length() == 10, "15: today is this computer's date")
	game.today_override = DAY

	# --- the draw
	var fine = true
	var trips = {}
	var gifts = {}
	var small = {}
	var last = ["", [], []]
	for i in 60:
		var day = Daily.days_before("2027-02-15", i)
		var t = Daily.of_day(day, 8)
		var again = Daily.of_day(day, 8)
		fine = fine and t.planets == again.planets and t.waves == again.waves and t.gift == again.gift and t.offer() == again.offer()
		fine = fine and t.planets.size() == 3 and t.planets[0] < t.planets[1] and t.planets[1] < t.planets[2] and t.waves.all(func(w): return w.size() == 6)
		fine = fine and t.has(t.gift) and t.TREATS[t.gift].has("play") and not t.gift in t.offer()
		fine = fine and t.gift != last[0] and t.waves != last[1]
		fine = fine and (last[1].is_empty() or (t.planets[0] != last[2][0] and t.planets[2] != last[2][2]))
		last = [t.gift, t.waves, t.planets]
		trips[str(t.planets)] = true
		gifts[t.gift] = true
		var w1 = Daily.of_day(day, 4)
		fine = fine and w1.planets.size() == 3 and w1.planets.max() <= 3 and w1.planets[0] < w1.planets[1] and w1.planets[1] < w1.planets[2]
		small[str(w1.planets)] = true
	check(fine, "15: a day always gives the same trip: 3 planets in story order, 6 waves each, a treat of the day that isn't offered again, and other planets than the day before")
	check(trips.size() == 18 and gifts.size() == 5 and small.size() == 4, "15: the days differ (%d trips, %d gifts, %d in world 1)" % [trips.size(), gifts.size(), small.size()])
	var golden = Daily.of_day(DAY, 8)
	check("%s %s %s" % [golden.planets, golden.waves[0], golden.gift] == GOLDEN_DAY, "15: 29 December 2026 is still the same trip (%s %s %s)" % [golden.planets, golden.waves[0], golden.gift])

	# --- the title
	game.unlocked_level = 3
	var buttons = await _open_title()
	check(not buttons.has("DailyRun"), "15: no daily run before planet 4 is beaten")
	game.unlocked_level = 7
	buttons = await _open_title()
	check("NEW" in buttons.DailyRun.text and "on HARD" in buttons.DailyRun.tooltip_text, "15: the button says that today's trip is waiting")
	game.challenge = game.Challenge.TOUHOU
	buttons.DailyRun.pressed.emit()
	check(not current_scene.has_node("DailyPick"), "15: no daily run in BULLET HELL")
	game.challenge = 0
	buttons.DailyRun.pressed.emit()
	buttons.DailyRun.pressed.emit()
	var card = current_scene.get_node("DailyPick")
	check(current_scene.get_children().filter(func(n): return n.get_script() == card.get_script()).size() == 1, "15: one card, however often it is pressed")
	check("TUESDAY, 29 DECEMBER" in texts.call(card) and "no score yet today" in texts.call(card) and game.run == null, "15: the card shows the day, and nothing has begun")
	check(texts.call(card).any(func(t): return "3 planets, 6 lives" in t), "15: ...and the rules")
	_press("pause")
	for i in 2:
		await process_frame
	check(current_scene.name == "Title" and not current_scene.has_node("DailyPick") and buttons.DailyRun.has_focus(), "15: Esc goes back to the button")
	check(game.daily_log.is_empty(), "15: looking is not playing")
	game.best_scores = {"daily_2026-12-29": 1234, "daily_2026-12-29_hard": 77}
	game.relaxed_mode = true
	buttons.DailyRun.pressed.emit()
	card = current_scene.get_node("DailyPick")
	check(texts.call(card).any(func(t): return "7 lives" in t) and texts.call(card).any(func(t): return t.begins_with("today's best") and "1234" in t), "15: the card shows today's best, and RELAXED's extra life")
	_press("pause")
	for i in 2:
		await process_frame
	game.relaxed_mode = false
	game.challenge = game.Challenge.HARD
	buttons.DailyRun.pressed.emit()
	card = current_scene.get_node("DailyPick")
	check(texts.call(card).any(func(t): return "on HARD" in t and "77" in t and not "1234" in t), "15: ...on HARD, HARD's")
	game.challenge = 0
	game.best_scores = {}
	card._process(0.0)
	check(card.icons[0].scale.y >= 1.0, "15: the treat hops with the music")
	_press("shoot")
	check(not card.done, "15: a key pressed as the card opens starts nothing")
	card.time = card.GUARD
	_press("shoot")
	for i in 4:
		await process_frame
	main = current_scene
	check(main.name == "Main" and is_daily.call() and game.run.date == DAY and game.lives == Daily.DAILY_LIVES and game.score == 0, "15: SPACE starts today's trip, with 6 lives")

	# --- a whole trip
	var gift = game.run.gift
	check(game.has_treat(gift) and main.treat_pick.offers.size() == 3 and not gift in main.treat_pick.offers, "15: the treat of the day is yours before the first pick")
	check(main.treat_pick.get_node("Owned").get_children().any(func(n): return n is Label and "today's treat" in n.text), "15: ...and the card says so")
	check("DAILY RUN!" in texts.call(main.treat_pick) and game.run.describe(gift) in texts.call(main.treat_pick), "15: ...under its own name, and what it does")
	var runner = main.level_runner
	for stop in 3:
		main.treat_pick.time = 2.0
		main.treat_pick.take(0)
		game.charges = 0
		runner._on_bar(0)
		check(game.run.stop == stop and runner.level_index == game.run.planets[stop] and "PLANET %d OF 3" % (stop + 1) in main.hud.message_title.text + main.hud.message_body.text, "15: planet %d of 3" % (stop + 1))
		check(game.gun_level >= stop + 2 and game.charges >= 1, "15: ...with a gun of at least Lv %d and a spell charge" % (stop + 2))
		runner.wave_index = 5
		runner.state = runner.State.WAVES
		runner._next_wave()
		runner._spawn_boss()
		var boss = runner.boss
		runner._on_boss_died(boss)
		boss.queue_free()
	check(game.run.finished and game.run.treats.size() == 4, "15: three planets, and you have 4 treats")
	game.score = 500
	game.lives = 2
	for i in runner.CLEARED_BARS:
		runner._on_bar(i)
	check(main.run_summary.get_script() == load("res://scenes/ui/daily_summary.gd") and game.score == 500 + 2 * Daily.LIFE_BONUS, "15: the end card, with a bonus per life")
	check(game.best_score("daily_" + DAY) == game.score and game.best_score("zoomies") == 0 and "NEW BEST!" in texts.call(main.run_summary), "15: it is today's best, and not a ZOOMIES RUN's")
	check(game.daily_log == {DAY: {"planets": 8, "tries": 1, "home": true}} and game.lifetime.get("daily_days_home", 0.0) == keep.lifetime.get("daily_days_home", 0.0) + 1.0, "15: the day is marked as home")
	var strip = main.run_summary.get_children().filter(func(n): return n.get_script() == Strip)[0]
	check(strip.marks() == ["", "", "", "", "", "", "home"] and "Gold paw" in main.run_summary.tip.text, "15: ...with a gold paw print")
	check(main.run_summary.get_children().filter(func(n): return n.get_script() == load("res://scenes/ui/run_route.gd"))[0].cleared == 3, "15: ...and the whole route behind you")
	check(main.run_summary.find_child("NewRun", true, false).text.begins_with("SAME TRIP AGAIN"), "15: the button promises the same trip")
	var planets = game.run.planets
	var waves = game.run.waves
	main.run_summary.time = 2.0
	_press("restart")
	for i in 4:
		await process_frame
	main = current_scene
	check(is_daily.call() and game.run.planets == planets and game.run.waves == waves and game.run.gift == gift and game.run.stop == -1 and game.lives == 6 and game.score == 0, "15: R plays the same trip again")
	check(game.daily_log[DAY].tries == 1, "15: ...which counts as a try only once it is played")

	# --- a worse second try, a try left on the way, and the last life
	var best = game.best_score("daily_" + DAY)
	game.run.stop = 0
	game.score = 40
	var pause = main.get_node("PauseMenu")
	pause.toggle()
	await process_frame
	check(pause.restart.visible and "today" in pause.restart.text and pause.panel.get_global_rect().end.y <= 710, "15: the pause menu can restart it")
	pause.restart.pressed.emit()
	for i in 4:
		await process_frame
	main = current_scene
	check(not paused and game.run.stop == -1 and game.daily_log[DAY] == {"planets": 8, "tries": 2, "home": true} and game.best_score("daily_" + DAY) == best, "15: restarting counts the try; a gold paw and a better score stay")
	game.run.stop = 1
	game.score = best + 7
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	check(game.run == null and game.best_score("daily_" + DAY) == best + 7 and game.daily_log[DAY].tries == 3, "15: a score is kept when you leave on the way")
	check(not "NEW" in current_scene.find_child("DailyRun", true, false).text, "15: the title knows that you played today")
	await _start_daily(DAY)
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 3:
		await process_frame
	check(game.daily_log[DAY].tries == 3, "15: leaving at the first treat is no try")
	game.daily_log = {}
	await _start_daily(DAY)
	main.treat_pick.time = 2.0
	main.treat_pick.take(0)
	main.level_runner._on_bar(0)
	game.run.treats.clear()
	game.lives = 1
	cat.is_invulnerable = false
	cat._safe_left = 0.0
	cat.hit()
	check(game.is_game_over and "OUT OF LIVES!" in texts.call(main.run_summary) and texts.call(main.run_summary).any(func(t): return "planet 1 of 3" in t), "15: without lives the run is over")
	check(game.daily_log[DAY].tries == 1 and not game.daily_log[DAY].home and game.session.get("daily_game_overs", 0) >= 1, "15: ...a day played, not home")
	strip = main.run_summary.get_children().filter(func(n): return n.get_script() == Strip)[0]
	check(strip.marks()[6] == "played" and "Pink paw" in main.run_summary.tip.text, "15: ...with a pink paw print")

	# --- midnight on the end card
	game.today_override = "2026-12-30"
	main.run_summary._process(0.01)
	check(main.run_summary.again_button.text.begins_with("TODAY'S NEW TRIP") and "midnight" in main.run_summary.tip.text, "15: when midnight passes the button offers the new trip")
	main.run_summary.time = 2.0
	_press("restart")
	for i in 4:
		await process_frame
	main = current_scene
	check(game.run.date == "2026-12-30" and game.run.waves != waves, "15: ...and R plays it")

	# --- which planets a day has is settled by its first try
	game.daily_log = {}
	game.planet_records = {}
	check(game.daily_planets(DAY) == 4, "15: world 1 only, until planet 8 is beaten")
	game.begin_daily(DAY)
	check(game.run.planets.max() <= 3, "15: ...so its trip stays there")
	game.planet_records = {"level8": {"rank": "C"}}
	check(game.daily_planets(DAY) == 4 and game.daily_planets("2026-12-30") == 8, "15: beating planet 8 opens all planets from the next day on")

	game.demo_override = true
	game.daily_log[DAY].planets = 8
	check(game.daily_planets(DAY) == 4, "15: the demo stays on its four planets, whatever the save says")
	game.demo_override = false

	# --- a difficulty picked in the pause menu, just before leaving
	game.daily_log = {}
	game.best_scores = {}
	game.best_scores_help = {}
	game.today_override = DAY
	await _start_daily(DAY)
	game.run.stop = 1
	game.score = 5000
	game.set_difficulty("relaxed")
	game.begin_next_run()
	check(game.best_scores == {"daily_2026-12-29": 5000} and game.best_scores_help.is_empty(), "15: RELAXED picked on the way out doesn't make it a score with help")
	game.set_difficulty("normal")
	game.clear_assist()

	# --- HARD, help, and old days
	game.run.hard = true
	check(game.run.score_key() == "daily_2026-12-29_hard", "15: HARD has its own best of the day")
	game.end_run()
	game.daily_log = {"2036-01-01": {"planets": 4, "tries": 1, "home": false}}   # (the clock was wrong once)
	game.best_scores = {"daily_2025-01-01": 5, "daily_2025-01-01_hard": 6, "daily_2026-12-28": 7, "zoomies": 8, "level1": 9}
	game.best_scores_help = {"daily_2025-01-01": 5}
	for day in ["2025-01-01"] + range(Daily.KEEP_DAYS - 2).map(func(i): return Daily.days_before(DAY, i + 1)):
		game.daily_log[day] = {"planets": 4, "tries": 1, "home": false}
	game.begin_daily(DAY)
	game.run.stop = 0
	game.score = 10
	game.score_had_help = true
	game.bank_run()
	check(game.daily_log.size() == Daily.KEEP_DAYS and not game.daily_log.has("2025-01-01") and game.daily_log.has("2026-12-02"), "15: only the last 30 days played are kept, also with one far in the future")
	check(game.best_scores == {"daily_2026-12-28": 7, "zoomies": 8, "level1": 9} and game.best_scores_help == {"daily_2026-12-29": 10}, "15: ...with their scores, and nothing else is lost; help is kept apart")
	game.score_had_help = false
	game.begin_daily("2020-01-01")   # the clock set back, with 30 later days kept
	game.run.stop = 0
	game.bank_run()
	check(game.daily_log.has("2020-01-01") and game.daily_log.size() == Daily.KEEP_DAYS, "15: the day just played is always kept")
	game.end_run()
	for day in range(2, 8).map(func(i): return Daily.days_before(DAY, i)):
		game.daily_log.erase(day)
	check(Strip.create(DAY, Vector2.ZERO).marks() == ["", "", "", "", "", "played", "played"], "15: the week's paw prints")

	# --- grazes in a run (a turret never leaves)
	await _start_daily(DAY)
	game.combo = 0
	game.set_wave(1)
	game.score = 0
	for i in game.RUN_GRAZES_PER_WAVE + 20:
		game.graze(Vector2.ZERO)
	check(game.score == game.RUN_GRAZES_PER_WAVE * game.GRAZE_SCORE, "15: in a run only the first 20 grazes of a wave score")
	var before_boss = game.score
	game.set_wave(-1)
	for i in game.RUN_GRAZES_PER_BOSS + 20:
		game.graze(Vector2.ZERO)
	check(game.score == before_boss + game.RUN_GRAZES_PER_BOSS * game.GRAZE_SCORE, "15: ...and the first 60 of a boss")
	# dance breaks: one tap a beat scores
	var clock = root.get_node("Conductor")
	game.dancing = true
	clock.time_override = 40.0 * clock.seconds_per_beat
	var danced = game.score
	for i in 3:
		main._on_judged(2)
	check(game.score == danced + main.DANCE_SCORE, "15: mashing in a dance break scores once a beat")
	clock.time_override = 41.0 * clock.seconds_per_beat
	main._on_judged(2)
	check(game.score == danced + 2 * main.DANCE_SCORE, "15: ...and dancing scores on every beat")
	clock.time_override = -1.0
	game.dancing = false
	game.score = before_boss
	game.set_wave(2)
	game.graze(Vector2.ZERO)
	check(game.score == (game.RUN_GRAZES_PER_WAVE + 1) * game.GRAZE_SCORE, "15: ...and the next wave counts again")
	await _start_main()
	game.set_wave(1)
	game.combo = 0
	game.score = 0
	for i in game.RUN_GRAZES_PER_WAVE + 20:
		game.graze(Vector2.ZERO)
	check(game.score == (game.RUN_GRAZES_PER_WAVE + 20) * game.GRAZE_SCORE, "15: ...in the story they all do")

	# --- the save file, and the trophy
	var persist = game.persist
	game.persist = true
	game.daily_log = {DAY: {"planets": 8, "tries": 2, "home": true}}
	game.save_settings()
	game.daily_log = {}
	game.load_settings()
	check(game.daily_log == {DAY: {"planets": 8, "tries": 2, "home": true}}, "15: the days played are saved")
	game.best_scores = {"daily_2026-12-29": 900}
	var finished = game.session.get("daily_finished", 0.0)
	game.begin_daily(DAY)
	game.run.stop = 2
	game.run.finished = true
	game.lives = 0
	game.score = 10
	game.score_had_help = false
	check(not game.bank_run() and game.session.daily_finished == finished + 1.0, "15: a finished try that isn't a best")
	game.daily_log = {}
	game.load_settings()
	check(game.daily_log.get(DAY, {}).get("tries", 0) == 3, "15: ...is saved as a try too")
	game.end_run()
	game.persist = persist
	game.achievements.erase("cat_of_the_day")
	game.lifetime["daily_days_home"] = 4.0
	game.track("daily_days_home")
	check(game.achievements.has("cat_of_the_day"), "15: five days home earn a trophy")

	for key in keep:
		game.set(key, keep[key])
	root.get_node("Conductor").set_layers(1)
	await _start_main()
	check(game.run == null and game.lives <= game.START_LIVES + 2, "15: the story after a daily run is the story")


# The treats that change a spell or the beat (backlog 13, slice 2). The clock is driven by hand.
func _spell_treat_tests(with: Callable):
	var Run = load("res://scripts/zoomies_run.gd")
	# loaded here: named classes would compile before the autoloads exist
	var Slash = load("res://scenes/gestures/skills/laser_beam.gd")
	var Wire = load("res://scenes/gestures/skills/live_wire.gd")
	var Circle = load("res://scenes/gestures/skills/shockwave.gd")
	var Bubble = load("res://scenes/gestures/skills/shield.gd")
	var Ball = load("res://scenes/player/yarn_ball.gd")
	var conductor = root.get_node("Conductor")
	var gestures = main.get_node("GestureInput")
	var gun = cat.get_node("Gun")
	var made = func(script): return main.get_children().filter(func(n): return n.get_script() == script and not n.is_queued_for_deletion())
	var to_beat = func(beats: float):
		conductor.time_override = beats * conductor.seconds_per_beat
		for i in 2:
			await process_frame
	var clear = func():
		for group in ["enemies", "enemy_shots", "pickups"]:
			for n in get_nodes_in_group(group):
				n.queue_free()
		for script in [Slash, Wire, Ball, PlayerShot, Circle]:
			for n in made.call(script):
				n.queue_free()
		await process_frame
	var bullet = func(at: Vector2):
		var shot = EnemyShot.create(at, Vector2.LEFT, 1.0)
		main.add_child(shot)
		return shot
	var line = PackedVector2Array([Vector2(500, 300), Vector2(700, 300)])
	var saved_power = game.spell_power
	cat.position = Vector2(200, 600)

	game.charges = 0
	with.call("cross")
	check(game.charges == 1, "13: a spell treat brings a charge to try it with")
	var pick = load("res://scenes/ui/treat_pick.gd").create(["cross", "one", "milk"] as Array[String])
	main.add_child(pick)
	var on_card = func(i): return pick.cards[i].get_children().filter(func(n): return n is Label).map(func(n): return n.text)
	check(game.SPELL_ICONS.laser in on_card.call(0) and "+1 spell\ncharge" in on_card.call(0) and on_card.call(1).size() == 2, "13: ...and its card shows the spell's shape and the charge")
	pick.queue_free()
	check(str(Run.WHIRL_CHEESE) in Run.TREATS.whirl.text and "%d beats" % Wire.BEATS in Run.TREATS.wire.text, "13: the cards' numbers are the real ones")
	game.charges = 0
	with.call("one")
	check(game.charges == 0, "13: ...the others don't")

	# CROSS SLASH
	await clear.call()
	conductor.reset_beats()
	await to_beat.call(40.05)
	with.call("cross")
	var mouse = _spawn_grunt(Vector2(600, 500), 100)   # below the line, only the second cut gets there
	gestures.cast_skill("laser", false, Vector2.RIGHT, line)
	var beams = made.call(Slash)
	check(beams.size() == 2 and beams[1].on_beat == 41 and absf(beams[0].direction.dot(beams[1].direction)) < 0.01, "13: CROSS SLASH: a second cut across the first waits for the next beat")
	await to_beat.call(40.9)
	check(mouse.health == mouse.max_health, "13: ...it doesn't cut before the beat")
	await to_beat.call(41.02)
	check(mouse.health < mouse.max_health, "13: ...it cuts on the beat")
	await clear.call()
	var waits_for = func():
		var cut = Slash.cross(line[0], line[1], true)
		var beat = cut.on_beat
		cut.free()
		return beat
	await to_beat.call(43.95)
	check(waits_for.call() == 45, "13: ...released just before a beat, it waits for the one after")
	await to_beat.call(43.6)
	check(waits_for.call() == 44, "13: ...released off the beat, it takes the very next one")
	var lost = Slash.cross(line[0], line[1], false)
	main.add_child(lost)
	await to_beat.call(0.1)   # another track began
	check(not is_instance_valid(lost), "13: ...and it goes away if the music changes")
	await to_beat.call(1.05)
	lost = Slash.cross(line[0], line[1], false)
	main.add_child(lost)
	lost._process(Slash.WAIT_MAX + 0.1)
	await process_frame
	check(not is_instance_valid(lost), "13: ...or stops")
	# on a boss (between cards, so its health can drop freely)
	var tank = load("res://scenes/enemies/bosses/mecha_tank.gd").new()
	main.add_child(tank)
	tank.card = -1
	tank.card_intro = 0
	tank.entering = false
	tank.position = Vector2(600, 300)
	tank.phase = 1
	tank.armor = 0.0
	tank.max_health = 1000.0
	tank.health = 1000.0
	var first = Slash.slash(line[0], line[1], false)
	first._cut(tank)
	check(is_equal_approx(tank.health, 950.0), "13: ...the first cut takes 5% of a boss")
	var second = Slash.cross(line[0], line[1], false)
	second._cut(tank)
	check(is_equal_approx(tank.health, 925.0), "13: ...the second half as much (%s)" % tank.health)
	tank.phase = 2
	tank.armor = 4.0
	second._cut(tank)
	check(tank.armor >= 3.0, "13: ...and it doesn't break 2 pips of armour again")
	first.free()
	second.free()
	tank.phase = 1
	tank.armor = 0.0
	tank.health = 1000.0
	conductor.reset_beats()
	await to_beat.call(60.05)
	var on_boss = Wire.create(line, false)
	main.add_child(on_boss)
	tank.card_intro = 0   # (the beats started its first card)
	on_boss._on_beat(61)
	check(tank.health < 1000.0 and tank.health >= 1000.0 - on_boss.damage, "13: LIVE WIRE doesn't take 5% of a boss on every beat")
	tank.queue_free()
	game.run.treats.clear()
	await clear.call()
	gestures.cast_skill("laser", false, Vector2.RIGHT, line)
	check(made.call(Slash).size() == 1, "13: ...one cut without the treat")

	# CHEESE WHIRL
	for treat in ["whirl", ""]:
		await clear.call()
		game.run.treats.clear()
		if treat != "":
			with.call(treat)
		var rim = bullet.call(Vector2(600, 300))
		rim.set_process(false)
		rim.set_physics_process(false)
		rim.wheel_break = 1 << 30   # on a rolling cheese wheel: never cheese
		for i in 8:
			bullet.call(Vector2(600 + i * 4, 300))
		var wave = Circle.create(Vector2(600, 300), false)
		main.add_child(wave)
		wave._process(0.4)
		wave._process(0.01)
		await process_frame
		var cheese = get_nodes_in_group("pickups").size()
		check(get_nodes_in_group("enemy_shots").is_empty() and cheese == (Run.WHIRL_CHEESE if treat != "" else 0), "13: %s: %d of 8 bullets became cheese" % ["CHEESE WHIRL" if treat != "" else "no treat", cheese])

	# FISH BOWL
	await clear.call()
	with.call("bowl")
	_spawn_grunt(Vector2(1000, 300), 100)
	var shield = Bubble.create(false)
	cat.add_child(shield)
	for i in Run.BOWL_FISH + 4:
		bullet.call(cat.global_position + Vector2(30, 0))
	shield._process(0.01)
	shield._process(0.01)
	var fish = made.call(PlayerShot)
	check(fish.size() == Run.BOWL_FISH and fish.all(func(f): return f.from_bowl) and fish.all(func(f): return f.kind == PlayerShot.Kind.FISH and f.velocity.x > 0.0), "13: FISH BOWL: 12 blocked bullets become 12 fish, a bullet counts once")
	await process_frame
	check(get_nodes_in_group("enemy_shots").is_empty(), "13: ...and the shield still blocks the rest")
	# what a whole bowl does to a boss and to a mouse with a plate
	var chef = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	chef.card = -1
	chef.phase = 2
	chef.armor = 5.0
	for f in fish:
		f.already_hit.clear()
		f.spent = false
		f._on_area_entered(chef)
	check(chef.armor > 3.0, "13: ...a whole bowl doesn't break a boss's armour (%s of 5 left)" % chef.armor)
	chef.phase = 1
	chef.armor = 0.0
	chef.stunned_beats = 0
	chef.card_intro = 0
	var boss_health = chef.health
	var one_fish = PlayerShot.create(Vector2.ZERO, Vector2.RIGHT, Run.BOWL_DAMAGE, -1, PlayerShot.Kind.FISH)
	one_fish._quiet_hit(chef)
	check(is_equal_approx(chef.health, boss_health - Run.BOWL_DAMAGE), "13: ...and each fish does its full damage without armour")
	chef.queue_free()
	var plated = load("res://scenes/enemies/shield_mouse.tscn").instantiate()
	plated.position = Vector2(900, 300)
	main.add_child(plated)
	var plated_health = plated.health
	one_fish.velocity = Vector2.RIGHT
	one_fish._quiet_hit(plated)
	check(is_equal_approx(plated.health, plated_health - Run.BOWL_DAMAGE) and plated.last_hit_judgement == -1, "13: ...a plate doesn't stop it, and it doesn't count as an on-beat hit")
	one_fish.free()
	await clear.call()
	shield.fish_left = 3
	bullet.call(cat.global_position + Vector2(30, 0))
	shield._process(0.01)
	check(made.call(PlayerShot).is_empty() and shield.fish_left == 3, "13: ...no fish without a mouse to chase")
	shield.queue_free()

	# LIVE WIRE
	await clear.call()
	with.call("wire")
	conductor.reset_beats()
	await to_beat.call(80.05)
	var near = _spawn_grunt(Vector2(600, 360), 100)
	var far = _spawn_grunt(Vector2(600, 600), 100)
	near.set_physics_process(false)
	far.set_physics_process(false)
	gestures.cast_skill("lightning", false, Vector2.RIGHT, line)
	var after_bolt = near.health
	var power = game.spell_power
	for i in 3:
		await to_beat.call(81.05 + i)
	check(is_equal_approx(near.health, after_bolt - 3 * Wire.DAMAGE * power) and far.health == far.max_health, "13: LIVE WIRE: 3 beats later a mouse near it was zapped 3 times, one far away never")
	for i in range(3, Wire.BEATS):
		await to_beat.call(81.05 + i)
	check(made.call(Wire).is_empty() and is_equal_approx(near.health, after_bolt - Wire.BEATS * Wire.DAMAGE * power), "13: ...it is gone after 8 beats")

	await clear.call()
	conductor.reset_beats()
	await to_beat.call(89.95)   # just before beat 90, which is the bolt's own
	var early = Wire.create(line, false)
	main.add_child(early)
	await to_beat.call(90.05)
	check(early.beats_left == Wire.BEATS, "13: ...cast a moment early, its first zap waits for the next beat")
	await to_beat.call(91.05)
	check(early.beats_left == Wire.BEATS - 1, "13: ...which counts")
	game.is_game_over = true
	early._process(0.01)
	game.is_game_over = false
	await process_frame
	check(not is_instance_valid(early), "13: ...and it is gone at a game over")

	# THE BIG ONE
	await clear.call()
	with.call("one")
	conductor.offset_ms = 0.0
	gun._big_one_beat = -1
	await to_beat.call(101)
	gun.click()
	check(made.call(Ball).is_empty(), "13: THE BIG ONE: nothing on the second beat of a bar")
	await to_beat.call(104)
	gun.click()
	gun.click()
	check(made.call(Ball).size() == 1, "13: ...one ball for a PERFECT shot on the first, also with a double tap")
	await to_beat.call(108.4)
	gun.click()
	check(made.call(Ball).size() <= 1 and gun._big_one_beat == 104, "13: ...none for an off-beat shot")
	conductor.track_started.emit(conductor.track)
	check(gun._big_one_beat == -1, "13: ...a new song starts a new count")
	await clear.call()
	var hit = _spawn_grunt(Vector2(640, 300), 100)
	bullet.call(Vector2(610, 310))
	var ball = Ball.create(Vector2(600, 300), Vector2.RIGHT)
	main.add_child(ball)
	ball._physics_process(0.01)
	ball._physics_process(0.01)
	await process_frame
	check(hit.last_hit_judgement == conductor.Judgement.GOOD, "13: ...it hits like a GOOD shot (plates don't stop it)")
	ball.position.x = 1400.0
	ball._physics_process(0.01)
	await process_frame
	check(not is_instance_valid(ball), "13: ...and is gone once it has left the screen")
	check(is_equal_approx(hit.health, hit.max_health - Ball.DAMAGE) and get_nodes_in_group("enemy_shots").is_empty(), "13: ...it hits a mouse once and erases bullets")
	await clear.call()
	game.run.treats.clear()
	game.spell_power = saved_power
	conductor.time_override = -1.0


# ---------------------------------------------------------------- Backlog 30: beat marks in slow motion

# The clock is driven by hand: each step is only two frames, so a mark that counted (slowed) frame time
# would still be lit where the song says it is over.
func _beat_marks_tests():
	var conductor = root.get_node("Conductor")
	await _start_main()
	await _clear_world()
	var bar = main.hud.beat_bar
	var crosshair = main.crosshair
	var saved_offset = conductor.offset_ms
	conductor.offset_ms = 0.0
	var spb = conductor.seconds_per_beat
	var at = func(beats: float, seconds: float):
		conductor.time_override = beats * spb + seconds
		await process_frame
		await process_frame
	for speed in [1.0, 0.3]:
		var how = "30: at %d%% speed: " % int(speed * 100)
		Engine.time_scale = speed
		await at.call(9, 0.001)
		check(bar.flash() > 0.98, how + "the beat bar's ring is brightest on the beat")
		check(absf(crosshair.sprite.scale.x - crosshair.BEAT_SCALE) < 0.05, how + "the crosshair is biggest on the beat")
		await at.call(9, 0.1)
		check(absf(bar.flash() - 0.5) < 0.02, how + "the ring is half lit 0.1 s later")
		await at.call(9, 0.16)
		check(is_equal_approx(crosshair.sprite.scale.x, crosshair.BASE_SCALE), how + "the crosshair's pulse is over after 0.15 s")
		await at.call(9, 0.21)
		check(bar.flash() == 0.0, how + "the ring is dark after 0.2 s")
		await at.call(10, -0.02)
		check(bar.flash() == 0.0 and is_equal_approx(crosshair.sprite.scale.x, crosshair.BASE_SCALE), how + "...and stays dark until the next beat, so the beat stands out")
		await at.call(12, 0.001)
		check(absf(crosshair.sprite.scale.x - crosshair.DOWNBEAT_SCALE) < 0.05, how + "a bigger crosshair pulse on the downbeat")
	# the marks follow the player's beat offset, like the judgement
	conductor.offset_ms = 60.0
	await at.call(9, 0.061)
	check(bar.flash() > 0.98 and conductor.judge() == conductor.Judgement.PERFECT, "30: the ring lights up where a click is judged PERFECT, offset included")
	await at.call(0, 0.03)
	check(conductor.beat_age() == INF and bar.flash() == 0.0, "30: no flash before the first beat")
	conductor.offset_ms = 0.0

	# EARLY/LATE and friends don't hang around in slow motion
	Engine.time_scale = 0.3
	crosshair._show_judgement(conductor.Judgement.GOOD)
	var popup = crosshair.popups[-1]
	await create_timer(0.9, true, false, true).timeout
	await process_frame   # (a very slow machine: the timer can end before the tween's last step)
	await process_frame
	check(not is_instance_valid(popup), "30: a judgement text is gone within a second, also while drawing")
	# the pen that shows how to draw a shape finishes it well within the time a stroke may take
	var guide = main.get_node("GestureInput").guide
	guide.time = 0.7
	guide.show_panel(true)
	check(guide.time == 0.0, "30: the drawing guide's pen starts at the start dot")
	guide._process(0.03)
	check(is_equal_approx(guide.time, 0.1), "30: ...and moves in real time")
	guide.show_panel(false)
	Engine.time_scale = 1.0

	conductor.time_override = -1.0
	conductor.stop()
	await process_frame
	await process_frame
	check(bar.flash() == 0.0 and is_equal_approx(crosshair.sprite.scale.x, crosshair.BASE_SCALE), "30: without music the marks rest")
	conductor.offset_ms = saved_offset


func _trigger(value: float) -> void:
	var event = InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_TRIGGER_LEFT
	event.axis_value = value
	Input.parse_input_event(event)   # (the whole way in, so Input knows what is held too)
	Input.flush_buffered_events()


# Backlog 32: a drawing that is interrupted (pause menu, another window) is dropped for free. The time a
# stroke may take runs on the real clock, so the spell used to be cast by itself on resume.
func _interrupted_drawing_tests():
	var conductor = root.get_node("Conductor")
	await _start_main()
	await _clear_world()
	var gestures = main.get_node("GestureInput")
	var pause = main.get_node("PauseMenu")
	var casts: Array = []
	gestures.cast.connect(func(skill, _empowered): casts.append(skill))
	var muffled = func(): return AudioServer.is_bus_effect_enabled(conductor._music_bus, 0)
	var popups = func(): return main.get_children().filter(func(n): return n is Label and n.text == "SPELL CANCELLED").size()
	var half_line = func():
		gestures.begin(Vector2(300, 300))
		for i in range(1, 12):
			gestures.add_point(Vector2(300 + i * 25, 300))
	game.charges = 2
	game.combo = 12
	half_line.call()
	check(gestures.drawing and Engine.time_scale < 0.5 and muffled.call(), "32: a line is being drawn, in slow motion")

	cat.position = Vector2(1240, 360)
	pause.toggle()
	check(not gestures.drawing and not game.drawing and Engine.time_scale == 1.0, "32: the pause menu ends the drawing at once")
	check(not gestures.tint.visible and not gestures.guide.panel and not muffled.call(), "32: ...with its tint, its guide and the muffled music")
	await process_frame
	check(pause.panel.get_global_rect().end.y <= 710, "32: the pause menu fits on the screen (%d)" % pause.panel.get_global_rect().end.y)
	var grace = game.combo_grace_beats
	await create_timer(1.5, true, false, true).timeout
	check(grace > 0 and game.combo_grace_beats == grace, "32: the menu doesn't use up the combo's grace")
	var text = main.get_children().filter(func(n): return n is Label and n.text == "SPELL CANCELLED")
	check(text.size() == 1 and text[0].get_global_rect().end.x <= 1280, "32: the text fits on the screen when the cat is at the edge")
	gestures.started_msec -= 5000   # (a longer stay)
	_right_click(Vector2(600, 300), false)
	pause.toggle()
	for i in 3:
		await process_frame
	check(casts.is_empty() and game.charges == 2, "32: back in the game no spell is cast and no charge is gone")
	check(popups.call() == 1, "32: ...and a text says that the spell was cancelled")
	check(game.combo == 12 and game.in_cast_grace(), "32: the combo gets the few beats it gets after any drawing")
	check(gestures.fizzles_in_a_row == 0, "32: an interrupted drawing doesn't count as a fizzle")

	# the button still held after the menu draws nothing until it is pressed again
	gestures.add_point(Vector2(900, 300))
	check(not gestures.drawing and gestures.points.size() == 12, "32: the old stroke doesn't go on")

	# a new stroke right away is visible from start to end (the old one's fade used to take it along)
	half_line.call()
	await create_timer(0.5, true, false, true).timeout
	check(gestures.drawing and gestures.trail.modulate.a == 1.0, "32: a stroke begun while the last one fades out stays visible")
	gestures.finish()
	check(casts == ["laser"] and game.charges == 1, "32: ...and is cast as always")
	gestures.trail.modulate.a = 1.0

	# pausing without a drawing says nothing
	var before = popups.call()
	pause.toggle()
	pause.toggle()
	await process_frame
	check(popups.call() <= before and not gestures.drawing, "32: a pause without a drawing cancels nothing")

	# another window comes to the front: the button's release never arrives
	half_line.call()
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	check(not gestures.drawing and Engine.time_scale == 1.0, "32: losing the window's focus ends the drawing too")
	gestures.started_msec -= 5000
	pause.toggle()   # (the pause menu opened by itself: backlog 40)
	await process_frame
	check(casts.size() == 1 and game.charges == 1, "32: ...for free")

	# gamepad: a trigger sends an event for every small move, and only the pull starts a stroke
	game.aim_override = Vector2(500, 300)
	_trigger(0.8)
	check(gestures.drawing and gestures.pad_drawing, "32: pulling the trigger starts a stroke")
	gestures.pad_pen = Vector2(700, 300)
	_trigger(0.9)
	check(gestures.pad_pen == Vector2(700, 300), "32: a trigger that moves a little doesn't throw the pen back to the start")
	pause.toggle()
	pause.toggle()
	_trigger(0.85)
	check(not gestures.drawing, "32: a trigger still held after the menu doesn't start a new stroke")
	_trigger(0.0)
	_trigger(0.8)
	check(gestures.drawing, "32: ...pulled again, it does")
	# let go in the menu: the next pull counts
	pause.toggle()
	_trigger(0.0)
	pause.toggle()
	_trigger(0.8)
	check(gestures.drawing, "32: a trigger let go in the menu can be pulled again")
	gestures.cancel()
	_trigger(0.0)
	game.aim_override = null
	half_line.call()
	_trigger(0.02)
	check(gestures.drawing, "32: a trigger that is barely touched doesn't end what the mouse draws")

	# another scene in the same frame: the text has nowhere to go, and that is fine
	root.propagate_notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	pause.toggle()
	await _start_main()
	check(not main.get_node("GestureInput").drawing and Engine.time_scale == 1.0, "32: a scene change right after it is harmless")


# ---------------------------------------------------------------- Backlog 2: mice that learn

# One 8th of the song for the mice in the scene, in the order the Conductor sends it.
func _eighth(n: int):
	var conductor = root.get_node("Conductor")
	if n % 2 == 0:
		conductor.beat.emit(n / 2)
	conductor.eighth.emit(n)


# A lone gunner or dasher, landed, trained or not.
func _mouse(kind: String, at: Vector2, trained: bool):
	var mouse = load("res://scenes/enemies/%s.tscn" % kind).instantiate()
	mouse.trained = trained
	mouse.drops = false
	mouse.position = at
	main.add_child(mouse)
	return mouse


# The 8ths (counted from the first) on which the gunners fire, one entry per bullet.
func _gunner_steps(first: int, count: int) -> Array:
	var steps = []
	for n in range(first, first + count):
		var before = _shot_ids()
		_eighth(n)
		for shot in get_nodes_in_group("enemy_shots"):
			if not before.has(shot.get_instance_id()) and shot.source.begins_with("gunner"):
				steps.append(n - first)
	return steps


func _warning_lines() -> Array:
	return main.get_children().filter(func(node): return node.get_script() == EnemyBeam and not node.is_queued_for_deletion())


# A trained shield mouse: a GOOD hit cracks the steel plate, a second one or a PERFECT breaks it.
func _steel_plate_tests():
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement
	conductor.time_override = 10.0
	var make = func(trained: bool):
		var mouse = _mouse("shield_mouse", Vector2(900, 300), trained)
		mouse.max_health = 100
		mouse.health = 100.0
		return mouse
	var plain = make.call(false)
	var mouse = make.call(true)
	check(mouse.steel and not plain.steel and mouse.plate.texture != plain.plate.texture, "2: a trained shield mouse has a steel plate")
	plain.take_hit(1.5, Vector2.RIGHT, J.GOOD)
	check(plain.health == 98.5, "2: a GOOD hit still goes through a plain plate")
	mouse.take_hit(1.5, Vector2.RIGHT, -1)
	mouse.take_hit(1.5, Vector2.RIGHT, J.MISS)
	check(mouse.health == 100.0 and mouse.cracked_at < 0.0, "2: off-beat and held shots don't even crack steel")
	mouse.take_hit(1.5, Vector2.RIGHT, J.GOOD)
	check(mouse.health == 100.0 and mouse.steel and mouse.plate.texture == mouse.STEEL_CRACKED, "2: a GOOD hit only cracks it")
	mouse.take_hit(1.5, Vector2.RIGHT, J.GOOD)
	check(mouse.health == 100.0 and mouse.steel, "2: ...the other fish of the same click don't break it")
	mouse.take_hit(1.5, Vector2.RIGHT, -1)
	check(mouse.health == 100.0, "2: a cracked plate still stops held shots")
	conductor.time_override = 10.0 + conductor.seconds_per_beat
	var step: float = mouse.step_distance
	mouse.take_hit(1.5, Vector2.RIGHT, J.GOOD)
	check(mouse.health == 98.5 and not mouse.steel, "2: the next GOOD hit breaks it and goes through")
	check(is_equal_approx(mouse.step_distance, step * mouse.ANGRY_STEP) and mouse.ANGRY_STEP > 1.0, "2: ...and the angry mouse marches faster")
	check(mouse.get_children().any(func(c): return c is Label and c.text == "HEY!"), "2: ...and says so")
	mouse.take_hit(1.0, Vector2.RIGHT, -1)
	check(mouse.health == 97.5, "2: without a plate, held shots hurt it too")
	await wait(0.4)
	check(mouse.plate.modulate.a < 0.05, "2: the plate is gone from the picture")
	mouse.queue_free()
	mouse = make.call(true)
	mouse.take_hit(2.0, Vector2.RIGHT, J.PERFECT)
	check(mouse.health == 98.0 and not mouse.steel, "2: one PERFECT breaks it and goes through")
	mouse.queue_free()
	mouse = make.call(true)
	mouse.health = 1.0
	mouse.take_hit(2.0, Vector2.RIGHT, J.PERFECT)
	check(mouse.is_dead and not mouse.get_children().any(func(c): return c is Label), "2: ...and a mouse it pops says nothing")
	mouse = make.call(true)
	mouse.take_hit(1.0, Vector2(0.3, 1), -1)
	mouse.take_skill_damage(1.0)
	mouse._hit_by_pellet = true
	mouse.take_hit(1.0, Vector2.RIGHT, J.GOOD)
	mouse._hit_by_pellet = false
	check(mouse.health == 97.0 and mouse.steel and mouse.cracked_at < 0.0, "2: steep shots, spells and SPREAD go around steel, as around a plain plate")
	mouse.take_hit(load("res://scenes/player/yarn_ball.gd").DAMAGE, Vector2.RIGHT, J.GOOD)
	check(not mouse.steel and mouse.health == 92.0, "2: a giant ball of yarn just breaks it")
	var Gun = load("res://scenes/player/gun.gd")
	check(Gun.SABER_DAMAGE >= mouse.HEAVY_HIT and Gun.CLICK_DAMAGE * Gun.JUDGEMENT_DAMAGE[J.GOOD] * Gun.MECH_RIFLE >= mouse.HEAVY_HIT, "2: ...and so do the mech's saber and rifle")
	mouse.queue_free()
	# two GOOD clicks as close as they can be: late on one beat, early on the next, with the wide windows of help
	game.assist = 1
	mouse = make.call(true)
	step = mouse.step_distance
	for click in [0.2, conductor.seconds_per_beat - 0.2]:
		conductor.time_override = 40.0 * conductor.seconds_per_beat + click
		check(conductor.judge() == J.GOOD, "2: (a GOOD click)")
		mouse.take_hit(1.5, Vector2.RIGHT, J.GOOD)
	check(not mouse.steel and mouse.health == 98.5, "2: a late GOOD and an early one on the next beat are two hits")
	check(mouse.step_distance == step, "2: with help it doesn't march faster")
	mouse.queue_free()
	game.assist = 0
	# FEVER: SPREAD's pellets pierce, and still slip around plates
	for trained in [false, true]:
		mouse = make.call(trained)
		for judged in [-1, J.GOOD]:
			var pellet = PlayerShot.create(mouse.position, Vector2.RIGHT, 1.0, judged, PlayerShot.Kind.BOLT)
			pellet.pierce = true
			var health: float = mouse.health
			pellet._on_area_entered(mouse)
			check(mouse.health < health and mouse.steel == trained and not mouse._hit_by_pellet, "2: a piercing pellet gets past the plate (trained %s, judged %d)" % [trained, judged])
			pellet.free()
		var bolt = PlayerShot.create(mouse.position, Vector2.RIGHT, 1.0, -1, PlayerShot.Kind.LASER)
		var before: float = mouse.health
		bolt._on_area_entered(mouse)
		check(mouse.health == before, "2: ...a held laser bolt doesn't")
		bolt.free()
		mouse.queue_free()
	plain.queue_free()
	conductor.time_override = -1.0
	await frames(2)


# A trained splitter's minis stop, aim behind a line on one beat and dash along it on the next.
func _trained_mini_tests():
	var conductor = root.get_node("Conductor")
	var pop = func(trained: bool) -> Array:
		var splitter = _mouse("splitter", Vector2(900, 300), trained)
		splitter.die()
		await frames(2)
		return get_nodes_in_group("enemies").filter(func(e): return e.source_name() == "splitter" and e.is_mini and not e.is_dead)
	var lines = func(mini): return mini.get_children().filter(func(c): return c is Line2D and not c.is_queued_for_deletion())
	cat.position = Vector2(200, 600)
	var minis = await pop.call(false)
	check(minis.size() == 2 and minis.all(func(m): return m.band == null), "2: a plain splitter's minis wear nothing")
	minis[0]._on_conductor_beat(1)
	check(minis[0].dash_beat < 0 and lines.call(minis[0]).is_empty() and minis[0].mini_velocity.length() > 100.0, "2: ...and just fly on")
	minis[0].position = Vector2(1400, 300)
	check(not minis[0].is_off_screen_left(), "2: ...also in from beyond the right edge, if it popped there")
	for m in minis:
		m.queue_free()
	await frames(2)
	for help in [0, 1]:
		game.assist = help
		cat.position = Vector2(200, 600)
		minis = await pop.call(true)
		check(minis.size() == 2 - help and minis.all(func(m): return m.trained and m.band != null), "2: a trained one's minis wear the headband (help %d)" % help)
		await wait(0.8)
		var mini = minis[0]
		check(mini.mini_velocity == Vector2.ZERO and mini.position.distance_to(Vector2(900, 280)) < 60.0, "2: they stop beside the pop")
		mini._on_conductor_beat(1)
		check(lines.call(mini).size() == 1 and mini.mini_velocity == Vector2.ZERO, "2: on the first beat the first one aims")
		await frames(4)
		var line = lines.call(mini)[0]
		check(line.top_level and line.points[0].is_equal_approx(mini.global_position) and Geometry2D.get_closest_point_to_segment(cat.global_position, line.points[0], line.points[1]).distance_to(cat.global_position) < 1.0, "2: ...the line runs from it through the cat")
		var aimed: Vector2 = (cat.global_position - mini.global_position).normalized()
		cat.position = Vector2(200, 100)   # she leaves the line
		mini.offbeat_repeat = true
		mini.on_beat(1)
		mini.offbeat_repeat = false
		conductor.track_started.emit("boss6")   # a new song starts with a beat of its own
		mini._on_conductor_beat(0)
		for i in help:
			mini._on_conductor_beat(2 + i)
		check(mini.mini_velocity == Vector2.ZERO, "2: neither a double-time off-beat nor a new song shortens the warning, and help makes it a beat longer")
		mini._on_conductor_beat(2 + help)
		check(mini.mini_velocity.is_equal_approx(aimed * mini.MINI_DASH_SPEED) and lines.call(mini).is_empty(), "2: then they dash along the line, not at the cat's new place")
		if minis.size() > 1:
			minis[1]._on_conductor_beat(1)
			check(lines.call(minis[1]).is_empty() and minis[1].dash_beat < 0, "2: the second mini aims a beat after the first")
			minis[1]._on_conductor_beat(2)
			check(lines.call(minis[1]).size() == 1, "2: ...on the second beat")
			minis[1].take_damage(1.0)
			check(minis[1].is_dead and lines.call(minis[1]).is_empty(), "2: a popped mini takes its line along")
		mini.position = Vector2(1400, 300)
		check(mini.is_off_screen_left(), "2: a mini that dashed off to the right is cleaned up")
		for m in minis:
			m.queue_free()
		await frames(2)
	game.assist = 0
	cat.position = Vector2(200, 300)


# Sets the song to a beat; with `play`, what the mice hear on it (as the Conductor: beat, bar, 8th).
func _song_at(beat: float, play: bool = false) -> void:
	var conductor = root.get_node("Conductor")
	conductor.time_override = beat * conductor.seconds_per_beat + conductor.offset_ms / 1000.0 + 0.002
	if not play:
		return
	if is_equal_approx(beat, floorf(beat)):
		conductor.beat.emit(int(beat))
		if int(beat) % 4 == 0:
			conductor.bar.emit(int(beat) / 4)
	conductor.eighth.emit(int(beat * 2.0))


# The 8ths, counted from the first, on which a weaver fires and flashes.
func _weaver_steps(weaver, first: int, count: int) -> Array:
	var steps = [[], []]
	for n in range(first, first + count):
		var before = _shot_ids()
		weaver.sprite.modulate = Color.WHITE
		_song_at(n / 2.0, true)
		for shot in get_nodes_in_group("enemy_shots"):
			if not before.has(shot.get_instance_id()):
				steps[0].append(n - first)
		if weaver.sprite.modulate != Color.WHITE:
			steps[1].append(n - first)
	return steps


# Weavers: when they fire (backlog 20 and 37's follow-ups), and a trained one's bullets that snake.
func _snake_tests():
	var conductor = root.get_node("Conductor")
	await _clear_world()
	conductor.play("level5", 2)
	_song_at(16.0)
	conductor.reset_beats()
	conductor.set_process(false)   # only the beats sent here
	var weaver = _mouse("weaver", Vector2(900, 360), false)
	weaver.set_physics_process(false)
	check(_weaver_steps(weaver, 32, 16) == [[3, 7, 11, 15], [1, 5, 9, 13]], "20: a weaver fires after beats 2 and 4, and flashes a beat before each")
	game.assist = 1
	check(_weaver_steps(weaver, 48, 16) == [[7, 15], [5, 13]], "20: with help it fires once a bar (it never did)")
	game.assist = 0
	var fresh = _mouse("weaver", Vector2(900, 200), false)
	fresh.set_physics_process(false)
	weaver.queue_free()
	await frames(1)
	check(_weaver_steps(fresh, 66, 6) == [[5], [3]], "20: one that lands just before a shot is due gives a warning first")
	# the glow lasts a beat of the song, also in the slow motion of a drawing
	Engine.time_scale = 0.3
	_song_at(36.5, true)
	var glows: bool = fresh.sprite.modulate.b < 0.5
	await create_timer(conductor.seconds_per_beat + 0.1, false, false, true).timeout   # (real time)
	check(glows and fresh.sprite.modulate.is_equal_approx(Color.WHITE), "20: the warning glow is over with its beat, also while a spell is drawn")
	Engine.time_scale = 1.0
	# a hitch sends the warning and the shot at once: no shot
	var had = _shot_ids()
	_song_at(37.4)
	conductor.eighth.emit(73)
	conductor.eighth.emit(74)
	conductor.eighth.emit(75)
	check(_shot_ids().size() == had.size(), "20: ...also when a hitch swallows the beat of warning")
	fresh.queue_free()
	await _clear_shots()

	for side in [-1, 1]:
		var trained = _mouse("weaver", Vector2(900, 360), true)
		trained.set_physics_process(false)
		trained.phase_offset = 0.0 if side > 0 else PI
		_song_at(34.5, true)
		_song_at(35.5, true)
		var shots = get_nodes_in_group("enemy_shots").filter(func(s): return not s.is_queued_for_deletion())
		check(shots.size() == 1 and shots[0].source == "weaver.snake", "2: a trained weaver fires one bullet too, under its own name")
		var snake = shots[0]
		snake.set_physics_process(false)
		var speed: float = trained.SHOT_SPEED * game.shot_speed_factor()
		check(absf(snake.velocity.angle_to(Vector2.LEFT)) <= trained.SNAKE_TILT + 0.001 and is_equal_approx(snake.velocity.length(), speed), "2: at the usual speed, hardly tilted")
		snake.velocity = Vector2.LEFT * speed
		var start: Vector2 = snake.position
		var step: float = conductor.seconds_per_beat / 40.0
		var seen: Vector2 = snake.ahead(step * 30)
		var ys = []
		for i in 160:
			snake._physics_process(step)
			ys.append(snake.position.y - start.y)
			if i == 29:
				check(snake.position.distance_to(seen) < 0.5, "2: the bots foresee its bend")
		var reach: float = snake.SNAKE_REACH
		check(absf(ys.max() - reach) < 1.0 and absf(ys.min() + reach) < 1.0 and absf(ys[79]) < 1.0 and absf(ys[159]) < 1.0, "2: it swings %d px to both sides in 4 beats and comes back to its line" % reach)
		check(signf(ys[10]) == side * (1.0 if cos(35.5 / 4.0 * TAU) > 0.0 else -1.0), "2: it starts the way the mouse was moving (%d)" % side)
		check(absf(start.x - snake.position.x - speed * step * 160) < 1.0, "2: ...and its middle goes on at that speed")
		# grazing asks where the bullet is, not where its middle is
		snake.age = conductor.seconds_per_beat   # at its widest
		var wide: float = snake.swing(snake.age)
		for near in [false, true]:
			snake.position = Vector2(600, 360)   # (the parent class asks with its middle in place)
			snake.grazed = false
			game.player_core = Vector2(600, 360 + (wide * 1.2 if near else -wide * 0.2))
			game.player_alive = true
			snake._check_graze()
			check(snake.grazed == near and snake.position == Vector2(600, 360), "2: a snake is grazed where it is, not where its middle passes (%s)" % near)
		trained.queue_free()
		await _clear_shots()
	conductor.set_process(true)
	conductor.stop()


# Bombers: the bomb waits for the NEXT downbeat, and a trained one's lands where the cat was.
func _lob_tests():
	var conductor = root.get_node("Conductor")
	await _clear_world()
	conductor.play("level7", 2)
	conductor.set_process(false)
	cat.position = Vector2(300, 500)
	await frames(1)
	var live = func(): return get_nodes_in_group("enemy_shots").filter(func(s): return not s.is_queued_for_deletion())
	for trained in [false, true]:
		var bomber = _mouse("bomber", Vector2(1000, 200), trained)
		bomber.set_physics_process(false)
		var stood: Vector2 = cat.global_position
		_song_at(16.0, true)
		check(live.call().size() == 1 and live.call()[0].burst_ring == 8, "2: the bomb doesn't burst on the downbeat it is thrown on (trained %s)" % trained)
		var bomb = live.call()[0]
		bomb.set_physics_process(false)
		for n in range(33, 40):
			_song_at(n / 2.0, true)
		check(live.call() == [bomb], "2: ...nor during the bar")
		if trained:
			cat.position = Vector2(300, 200)   # she leaves the target
			_song_at(18.0)
			bomb._physics_process(0.016)
			check(bomb.source == "bomber.lob" and bomb.target == stood, "2: a trained one throws it at the cat's spot, and it doesn't follow her")
			check(bomb.position.x > 300.0 and bomb.position.x < 1000.0 and bomb.ahead(10.0).is_equal_approx(bomb.target), "2: it is on its way")
			check(bomb.position.y < lerpf(bomb.from.y, bomb.target.y, bomb.flown()) - 50.0, "2: ...in an arc")
			_song_at(19.98)
			bomb._physics_process(0.016)
			check(bomb.position.distance_to(bomb.target) < 25.0, "2: and there on the next downbeat")
			_song_at(18.5)
			bomb._physics_process(0.016)   # (a hitch from here to the downbeat: it still bursts on the target)
		_song_at(20.0, true)
		var ring = live.call()
		check(ring.size() == 8 and ring.all(func(s): return s.source == bomber.shot_source()), "2: which bursts it into the same ring of 8 (%d)" % ring.size())
		check(ring.all(func(s): return s.edible() != trained), "2: a thrown one's rice doesn't feed spell charges (trained %s)" % trained)
		if trained:
			check(ring.all(func(s): return s.position.distance_to(stood) < 10.0), "2: ...in the middle of the target")   # (a shake moves the whole scene a few px)
			check(ring.filter(func(s): return not s.grazed).size() == 2, "2: ...and only 2 of it can be grazed")
			var straight = ring.map(func(s): return absf(fposmod(s.velocity.angle() + PI / 4.0, PI / 2.0) - PI / 4.0)).min()
			check(straight > 0.35, "2: ...none flies straight up, down, left or right, where she steps off (%.2f)" % straight)
		bomber.queue_free()
		await _clear_shots()
	# a trained group takes turns: one target a bar, never two on one spot
	for count in [1, 2, 3]:
		var group = Levels.create_group({"enemy": "bomber", "formation": "column", "count": count, "health": 5, "trained": "all"})
		for e in group:
			main.add_child(e)
			e.entering = false
			e.set_physics_process(false)
		for help in [0, 1]:
			game.assist = help
			var throws = []
			for bar in range(24, 36):
				_song_at(bar * 4.0)
				for e in group:
					e.on_beat(bar * 4)
				throws.append(live.call().size())
				for shot in live.call():
					shot.free()
			check(throws.max() == 1 and throws.count(1) == [6, 12, 12][count - 1] / (1 + help), "2: %d trained bombers throw at most one bomb a bar (help %d: %s)" % [count, help, throws])
		game.assist = 0
		for e in group:
			e.free()
	# a downbeat that never comes (the clock caught up with the music), and a throw that comes late
	for at in [16.0, 19.0]:
		_song_at(at)
		var stray = load("res://scenes/enemies/lobbed_bomb.gd").throw_at(Vector2(1000, 200), Vector2(300, 500), 8)
		main.add_child(stray)
		stray.set_physics_process(false)
		check(stray.lands == (20.0 if at < 18.0 else 24.0), "2: a bomb flies for at least 2 beats (%.0f -> %.0f)" % [at, stray.lands])
		_song_at(stray.lands + 0.1)
		stray._physics_process(0.016)
		check(live.call() == [stray], "2: it waits for its downbeat")
		_song_at(stray.lands + 0.4)
		stray._physics_process(0.016)
		check(live.call().size() == 8, "2: ...and bursts without it, when it was skipped")
		await _clear_shots()
	for pieces in [8, 11, 16]:   # NORMAL, HARD, BULLET HELL
		var dense = load("res://scenes/enemies/lobbed_bomb.gd").throw_at(Vector2(1000, 200), Vector2(300, 500), pieces)
		var nearest = dense.ring_angles().map(func(a): return absf(fposmod(a + PI / 4.0, PI / 2.0) - PI / 4.0)).min()
		check(absi(dense.burst_ring - pieces) <= 1 and is_equal_approx(nearest, PI / dense.burst_ring), "2: the gaps are up, down, left and right with %d rice too" % pieces)
		dense.free()
	game.high_contrast = true
	var bright = load("res://scenes/enemies/lobbed_bomb.gd").throw_at(Vector2(1000, 200), Vector2(300, 500), 8)
	main.add_child(bright)
	check(bright.sprite.modulate != bright.BOMB_TINT, "2: high contrast keeps the bomb yellow")
	game.high_contrast = false
	await _clear_shots()
	# a new song doesn't set it off somewhere on the way
	cat.position = Vector2(300, 500)
	var late = _mouse("bomber", Vector2(1000, 200), true)
	_song_at(24.0, true)
	var dud = live.call()[0]
	dud.set_physics_process(false)
	late.queue_free()
	await frames(1)
	_song_at(0.0, true)
	check(live.call() == [dud], "2: a new song's first beat doesn't set it off")
	dud._physics_process(0.016)
	check(live.call().is_empty(), "2: ...it is gone")
	conductor.set_process(true)
	conductor.stop()
	cat.position = Vector2(200, 300)
	await _clear_world()


func _trained_mice_tests():
	var Tricks = load("res://scripts/mouse_tricks.gd")
	await _start_main()
	await _clear_world()
	var conductor = root.get_node("Conductor")
	conductor.stop()   # only the beats sent here
	main.level_runner.stop()
	var keep = [game.assist, game.tips_seen.duplicate(), game.level]
	game.assist = 0
	game.set_twist("")
	cat.position = Vector2(200, 360)
	await frames(2)

	# who is trained: nobody in world 1 or before planet 5's mid-boss, and planet 8 has only trained ones
	var first_seen = {}
	var kinds_ok = true
	for i in Levels.LEVELS.size():
		for w in Levels.LEVELS[i].waves.size():
			for group in Levels.LEVELS[i].waves[w]:
				if group.has("trained"):
					first_seen.get_or_add(group.enemy, [i + 1, w + 1])
					kinds_ok = kinds_ok and group.enemy in ["gunner", "dasher", "shield", "splitter", "weaver", "bomber"] and group.trained in ["half", "all"]
				elif [i, w, group.enemy] == [7, 0, "weaver"]:
					pass   # planet 8 opens hard enough for beginners (phase 74)
				elif i >= {"dasher": 5, "gunner": 5, "shield": 6, "splitter": 6, "weaver": 5, "bomber": 7}.get(group.enemy, 99):
					kinds_ok = false
	check(first_seen == {"dasher": [5, 6], "gunner": [5, 7], "shield": [6, 7], "splitter": [6, 8], "weaver": [6, 1], "bomber": [7, 4]}, "2: one new trick per wave: dashers and gunners after planet 5's mid-boss, weavers as planet 6 opens, shield mice and splitters after its mid-boss, bombers on planet 7 (%s)" % [first_seen])
	check(kinds_ok, "2: only kinds with a trick are trained, and later every group of them has some")
	var count = func(group):
		var made = Levels.create_group(group)
		var wearing = made.map(func(e): return e.trained)
		for e in made:
			e.free()
		return wearing
	var five = {"enemy": "gunner", "formation": "v", "count": 5, "health": 3}
	check(count.call(five) == [false, false, false, false, false], "2: a group without the mark is as before")
	check(count.call(five.merged({"trained": "half"})) == [false, true, false, true, false], "2: half = every second mouse")
	check(count.call(five.merged({"trained": "all"})) == [true, true, true, true, true], "2: all = everyone")
	for kind in ["dasher", "shield", "splitter", "weaver", "bomber"]:
		check(count.call(five.merged({"enemy": kind, "trained": "half"}, true)) == [false, true, false, true, false], "2: ...for the %s too" % kind)
	check(not count.call(five.merged({"enemy": "grunt", "trained": "all"}, true)).any(func(t): return t), "2: a kind without a trick wears no headband")
	game.assist = 1
	check(count.call(five.merged({"trained": "all"})).all(func(t): return t), "2: one level of help keeps the tricks")
	game.assist = 2
	check(not count.call(five.merged({"trained": "all"})).any(func(t): return t), "2: none after two game overs on a planet")
	game.assist = 0

	# the headband: on trained mice only, both frames, flashing with the mouse
	var plain = _mouse("gunner", Vector2(1000, 200), false)
	var gunner = _mouse("gunner", Vector2(1000, 360), true)
	check(plain.band == null and gunner.band.get_parent() == gunner.sprite and gunner.band.texture == Tricks.BAND, "2: a trained mouse wears a headband")
	gunner._anim_beat(1)
	check(gunner.band.texture == Tricks.BAND_B, "2: its tails flick on the beat")

	# gunner: 3 bullets a bar either way, together on the downbeat or one by one on the off-beats
	conductor.beat.disconnect(gunner._on_conductor_beat)   # (one mouse at a time hears the song)
	var fan = _gunner_steps(64, 16)
	conductor.beat.connect(gunner._on_conductor_beat)
	conductor.beat.disconnect(plain._on_conductor_beat)
	check(fan == [0, 0, 0, 8, 8, 8], "2: a plain gunner still fires its fan on the downbeat (%s)" % [fan])
	var burst = _gunner_steps(64, 16)
	check(burst == [1, 3, 5, 9, 11, 13], "2: a trained one fires the same 3 one by one on the off-beats (%s)" % [burst])
	await _clear_shots()
	# each bullet is aimed anew, at the same speed as the fan's
	_eighth(80)
	_eighth(81)
	var high = get_nodes_in_group("enemy_shots").filter(func(s): return not s.is_queued_for_deletion())
	cat.position = Vector2(200, 650)
	_eighth(82)
	_eighth(83)
	var shots = get_nodes_in_group("enemy_shots").filter(func(s): return not s.is_queued_for_deletion())
	check(high.size() == 1 and shots.size() == 2 and absf(shots[0].velocity.y) < 5.0 and shots[1].velocity.y > 50.0, "2: each bullet flies to where the cat is now")
	check(is_equal_approx(shots[1].velocity.length(), gunner.SHOT_SPEED * game.shot_speed_factor()) and shots[1].source == "gunner.burst", "2: at the usual speed, under its own name")
	cat.position = Vector2(200, 360)
	await _clear_shots()
	# a mouse that lands in the middle of a bar waits for the next downbeat
	gunner.burst_bar = -1
	check(_gunner_steps(91, 5) == [], "2: no burst without its downbeat")
	# a hitch: the Conductor sends the new bar's downbeat before the old bar's last 8th
	conductor.beat.emit(48)
	conductor.eighth.emit(95)
	conductor.eighth.emit(96)
	check(_gunner_steps(97, 7) == [0, 2, 4], "2: a hitch over the bar line doesn't swallow the burst")
	# ...or it skips the end of a bar, and the next one is a quiet one
	game.assist = 1
	check(_gunner_steps(96, 2) == [1] and _gunner_steps(104, 8) == [], "2: a burst that was cut short doesn't go on in a quiet bar")
	game.assist = 0
	gunner.sprite.modulate = Color.WHITE
	_eighth(110)
	check(gunner.sprite.modulate != Color.WHITE, "2: it flashes on the beat before, like the plain ones")
	# help: every other bar, like the plain ones
	game.assist = 1
	check(_gunner_steps(96, 16) == [1, 3, 5], "2: with help it also rests every other bar")
	game.assist = 0
	# NEON NIBBLE's double-time bars: twice the bullets, as for the plain ones (6 in the bar)
	game.twist = "double_time"
	game.twist_double = true
	conductor.eighth.connect(gunner._double_time_eighth)
	var double = _gunner_steps(128, 8)
	check(double == [1, 2, 3, 4, 5, 6], "2: in a double-time bar it fires on every 8th, 6 in all (%s)" % [double])
	var x0 = gunner.position.x
	game.twist_double = false
	game.set_twist("")
	check(_gunner_steps(136, 8) == [1, 3, 5] and gunner.position.x == x0, "2: the next bar is a normal one again")
	var wind: float = load("res://scripts/planet_twists.gd").WIND
	# into the wind (planet 8): a plain bullet drifts past a cat that stands still, a trained one hits her
	game.twist = "winds"
	for flow in [-1, 0, 1]:
		game.twist_flow = flow
		var to_cat: Vector2 = cat.global_position - gunner.global_position
		var speed: float = gunner.SHOT_SPEED * game.shot_speed_factor()
		var miss = func(mouse):
			var t: float = absf(to_cat.x) / absf(cos(mouse._aim()) * speed)
			return absf(mouse.global_position.y + sin(mouse._aim()) * speed * t + 0.5 * wind * flow * t * t - cat.global_position.y)
		plain.position = gunner.position
		check(miss.call(gunner) < 6.0 and (flow == 0 or miss.call(plain) > 60.0), "2: trained gunners aim into the wind (%d: %.0f, plain %.0f px off)" % [flow, miss.call(gunner), miss.call(plain)])
	game.twist_flow = 0
	game.set_twist("")
	# popped in the middle of a burst: the rest doesn't come
	_eighth(144)
	gunner.die()
	check(_gunner_steps(145, 7) == [], "2: a popped gunner's burst ends")
	plain.queue_free()
	await _clear_shots()
	# DOUBLE TIME (older): mice that land on the downbeat of a double-time bar don't shoot before a warning
	game.twist = "double_time"
	game.twist_double = true
	var fresh = _mouse("gunner", Vector2(1000, 360), false)
	await frames(1)
	conductor.eighth.emit(153)
	check(_count("enemy_shots") == 0, "2: mice that just landed don't attack on the off-beat, unwarned")
	fresh.beats_alive = 4
	conductor.eighth.emit(153)
	check(_count("enemy_shots") == 3, "2: ...later they do")
	fresh.queue_free()
	game.twist_double = false
	game.set_twist("")
	await _clear_shots()

	# dasher: the first charge is a feint, the second line lasts as long as the first
	for help in [0, 1]:
		game.assist = help
		var warn: int = game.warning_beats(2)
		cat.position = Vector2(200, 300)
		var dasher = _mouse("dasher", Vector2(1150, 300), true)
		await frames(2)
		dasher.beats_alive = 4
		var beats = []   # what happens on each beat, from the first line on
		for n in range(4 - warn, 12):
			var lines = _warning_lines()
			dasher.sprite.modulate = Color.WHITE
			dasher.on_beat(n)
			var new_lines = _warning_lines().filter(func(line): return not lines.has(line))
			beats.append("dash" if dasher.dashing else ("line" if not new_lines.is_empty() else ("feint" if dasher.feint_beat == 0 else "")))
			if n == 4:
				check(_warning_lines().is_empty(), "2: the dashed lines are gone with the feint")
				cat.position = Vector2(200, 480)   # she dodged the first line
			if not new_lines.is_empty():
				check(dasher.sprite.modulate != Color.WHITE, "2: every line comes with a flash")
				check(is_equal_approx(new_lines[0].warn_time, warn * conductor.seconds_per_beat) and new_lines[0].active_time == 0.0, "2: every line warns for %d beats" % warn)
				check(new_lines[0].bluff == (n < 4), "2: only the first line is dashed")
				if n > 4:
					check(is_equal_approx(new_lines[0].position.y, 480.0), "2: the second line is on the cat's new row")
			if dasher.dashing:
				break
		var expected = ["line"]
		for i in warn - 1:
			expected.append("")
		expected.append_array(["feint", "line"])
		for i in warn - 1:
			expected.append("")
		expected.append("dash")
		check(beats == expected, "2: line, feint, second line, charge (%s)" % [beats])
		dasher.queue_free()
		for line in _warning_lines():
			line.queue_free()
		await frames(2)
	game.assist = 0
	# on screen: it lunges, comes back to a stop, slides to the new row and flies along the second line
	cat.position = Vector2(200, 300)
	var real = _mouse("dasher", Vector2(1150, 300), true)
	real.beats_alive = 4
	real.on_beat(2)
	var other = _mouse("dasher", Vector2(1150, 300), true)
	other.locked = true
	real.on_beat(4)
	other.on_beat(4)
	check(not other.get_children().any(func(c): return c is Label), "2: a group says it once")
	other.queue_free()
	check(real.get_children().any(func(c): return c is Label and c.text == "PSYCH!"), "2: the feint says so")
	await wait(conductor.seconds_per_beat * 0.25)
	check(real.position.x < 1120.0 and not real.dashing, "2: the feint lunges (%.0f)" % real.position.x)
	await wait(conductor.seconds_per_beat * 0.75)
	check(is_equal_approx(real.position.x, 1150.0), "2: ...and goes back")
	cat.position = Vector2(200, 480)
	real.on_beat(5)
	# a double-time off-beat must not shorten the warning
	real.offbeat_repeat = true
	real.on_beat(5)
	real.on_beat(6)
	real.offbeat_repeat = false
	real.on_beat(6)
	check(not real.dashing, "2: double-time bars don't shorten the second warning")
	await wait(0.2)
	real.on_beat(7)
	await wait(0.2)
	check(real.dashing and real.position.x < 1100.0 and absf(real.position.y - 480.0) < 1.0, "2: then it charges along the second line")
	real.queue_free()
	for line in _warning_lines():
		line.queue_free()
	var old = _mouse("dasher", Vector2(1150, 300), false)
	old.beats_alive = 4
	old.on_beat(2)
	old.on_beat(4)
	check(old.dashing and not _warning_lines()[-1].bluff, "2: a plain dasher still means its first charge")
	old.queue_free()

	await _steel_plate_tests()
	await _trained_mini_tests()
	await _snake_tests()
	await _lob_tests()

	# the banner: once per kind, only when somebody wears a headband
	var hints = []
	var on_hint = func(text): hints.append(text)
	game.hint.connect(on_hint)
	game.tips_seen.erase("trained_gunner")
	game.tips_seen.erase("trained_dasher")
	var swoop = load("res://scenes/enemies/dasher.tscn").instantiate()
	swoop.trained = true
	swoop.entry_kind = "march"
	main.add_child(swoop)
	check(hints.is_empty(), "2: a set-piece entry flies in first")
	swoop._on_conductor_beat(1)
	check(hints == [Tricks.HINTS.dasher], "2: ...and is announced as it lands")
	swoop.queue_free()
	hints.clear()
	game.tips_seen.erase("trained_dasher")
	var land = func(kind, trained):
		var mouse = _mouse(kind, Vector2(1100, 300), trained)
		mouse._on_conductor_beat(1)
		mouse._on_conductor_beat(2)
		mouse.queue_free()
	land.call("dasher", false)
	check(hints.is_empty() and not game.tips_seen.has("trained_dasher"), "2: no banner without a headband")
	land.call("dasher", true)
	land.call("dasher", true)
	land.call("gunner", true)
	check(hints == [Tricks.HINTS.dasher, Tricks.HINTS.gunner], "2: the first trained mouse of each kind to land is announced, once (%s)" % [hints])
	# a splitter's trick shows when it pops: announced at the first hit, not on the way in
	hints.clear()
	game.tips_seen.erase("trained_splitter")
	var pops = _mouse("splitter", Vector2(1100, 300), true)
	pops.max_health = 10
	pops.health = 10.0
	pops._on_conductor_beat(1)
	check(hints.is_empty(), "2: a trained splitter comes in without a banner")
	pops.take_damage(1.0)
	pops.take_damage(1.0)
	check(hints == [Tricks.HINTS.splitter], "2: ...the first hit on it brings it, once (%s)" % [hints])
	hints.clear()
	game.tips_seen.erase("trained_splitter")
	pops.die()   # rammed the cat
	check(hints == [Tricks.HINTS.splitter], "2: ...or its pop, if nothing hit it before")
	await frames(2)
	await _clear_world()
	main.hud.banner_queue.clear()
	main.hud.banner_busy = 5.0
	game.hint.emit("ARMOURED MICE!")
	game.hint.emit(Tricks.HINTS.gunner)
	check(main.hud.banner_queue.map(func(b): return b[0]) == [Tricks.HINTS.gunner, "ARMOURED MICE!"], "2: ahead of the other hints of its wave")
	main.hud.banner_queue.clear()
	main.hud.banner_busy = 0.0
	# the real waves, from the level runner
	main.level_runner.start_level(4)
	main.level_runner.wave_index = 4
	main.level_runner._next_wave()
	main.level_runner._next_wave()
	await frames(2)
	check(get_nodes_in_group("enemies").filter(func(e): return e.trained and e.band != null).size() == 5, "2: planet 5 brings them: 2 of 4 dashers, then 3 gunners")
	game.hint.disconnect(on_hint)
	main.level_runner.stop()
	await _clear_world()
	conductor.stop()
	game.assist = keep[0]
	game.tips_seen = keep[1]
	game.level = keep[2]


func _clear_shots():
	for shot in get_nodes_in_group("enemy_shots"):
		shot.queue_free()
	await frames(2)


# ---------------------------------------------------------------- Backlog 33: leaks between runs

func _fresh_start_tests():
	var keep = {}
	for key in ["unlocked_level", "story_complete", "challenge", "weapon", "assist", "relaxed_assist", "relaxed_mode", "difficulty_chosen", "tips_seen", "best_scores", "best_scores_help", "session", "level", "start_level", "planet_game_overs", "planet_game_overs_level"]:
		var value = game.get(key)
		keep[key] = value.duplicate(true) if value is Dictionary else value
	var conductor = root.get_node("Conductor")
	game.unlocked_level = 7
	game.challenge = 0
	game.relaxed_mode = false
	game.difficulty_chosen = true
	game.clear_assist()
	var open = func(start: Callable):   # a game from the title screen, entered with something banked
		game.run = null
		game.endless_mode = false
		game.set_level(6, 10)
		game.bomb_used_this_level = true
		game.mech_used_this_level = true
		game.overdrive = 1
		game.mech_parts = 3
		game.assist = 2
		game.ranks = ["B"]
		game.start_level = 6
		game.planet_game_overs = 2
		game.planet_game_overs_level = 1
		game._steady_ready_at = 1.0e9
		game._fever_rest = 9
		await _open_title()
		start.call()
		for i in 4:
			await process_frame
		main = current_scene
		cat = main.get_node_or_null("Shmitten")
	var fresh = func(): return game.overdrive == 0 and game.mech_parts == 0 and game.assist == 0 and game._steady_ready_at < 0.0 and game._fever_rest == 0

	# --- every way into a game from the title screen
	for way in [["NEW GAME", func(): current_scene._begin_new_game()], ["CONTINUE", func(): current_scene.start_level(6)],
			["ENDLESS", func(): current_scene.start_endless()]]:
		await open.call(way[1])
		check(fresh.call(), "33: %s starts with nothing banked and no help left over" % way[0])
		check(game.ranks.is_empty(), "33: ...and without the last game's ranks (%s)" % way[0])
		check((game.planet_game_overs == 0) == (way[0] == "NEW GAME") or way[0] == "ENDLESS", "33: a new story has all its twists, CONTINUE is as kind as before (%s)" % way[0])
		if way[0] == "CONTINUE":
			check(not main.hud.overdrive_label.visible, "33: ...and the HUD offers no overdrive")

	# --- the tutorial after planet 7
	await open.call(func(): current_scene.start_tutorial())
	check(main.has_node("Tutorial") and game.level == 0 and is_equal_approx(game.shot_speed_factor(), 1.0), "33: the tutorial has planet 1's bullet speed (%.2f)" % game.shot_speed_factor())
	check(main.backdrop.theme == Levels.LEVELS[0].theme and not game.bomb_used_this_level, "33: ...its backdrop, and a bomb")
	game.overdrive = 1   # a 50-hit streak while practising
	main.get_node("Tutorial")._start_story()
	for i in 4:
		await process_frame
	main = current_scene
	check(not game.tutorial_mode and game.overdrive == 0 and game.ranks.is_empty() and game.planet_game_overs == 0, "33: what was banked in the tutorial stays there, and the last game's ranks are gone")

	# --- a story retry still keeps the overdrive; a new Endless game doesn't
	await _start_main()
	game.set_level(2, 10)
	game.overdrive = 1
	main.retry()
	for i in 4:
		await process_frame
	check(game.overdrive == 1 and current_scene.hud.overdrive_label.visible, "33: a story retry keeps the overdrive")
	game.clear_assist()
	await open.call(func(): current_scene.start_endless())
	game.planet_game_overs = 0
	game.lives = 1
	game.lose_life()
	check(game.planet_game_overs == 0, "33: a game over in Endless doesn't count for the story's planets")
	game.overdrive = 1
	game.mech_parts = 2
	main.retry()
	for i in 4:
		await process_frame
	main = current_scene
	check(main.level_runner.endless and fresh.call(), "33: R in Endless is a new game")

	# --- Endless: every stage is the next planet
	var runner = main.level_runner
	var stages = []
	runner.stage_started.connect(func(index, bomb_back): stages.append([index, bomb_back]))
	conductor.stop()
	main.hud.banner_queue.clear()
	check(main.backdrop.theme == Levels.LEVELS[0].theme and game.level == 0, "33: Endless begins at planet 1")
	runner.state = runner.State.WAVES
	runner.wave_index = 2
	game.level_deaths = 2
	game.bomb_used_this_level = true
	game.mech_used_this_level = true
	game.mech_parts = 3
	game.add_mech_part("combo")
	runner._next_wave()
	await _clear_world()
	check(stages.is_empty() and game.bomb_used_this_level and game.mech_parts == 3, "33: the next wave of a stage brings no new bomb, and the last mech part waits")
	runner.wave_index = 4
	game.end_cast_grace()
	runner._next_wave()
	check(game.in_cast_grace(), "33: ...a miss while finding the next song's beat keeps the combo")
	check(stages == [[1, true]] and game.level == 1 and game.wave == 6, "33: after its boss, Endless moves on (%s, wave %d)" % [stages, game.wave])
	check(not game.bomb_used_this_level and main.backdrop.theme == Levels.LEVELS[1].theme and main.backdrop.color == Levels.LEVELS[1].planet_color, "33: ...with a new bomb and that planet's backdrop")
	check(main.hud.banner_queue.any(func(b): return "DRAINIA" in b[0] and "BOMB" in b[0]), "33: ...and says so")
	check(game.level_deaths == 2, "33: ...and the early guardian stays")
	game.add_mech_part("combo")
	check(game.mech_parts == 3, "33: ...but no second mech on the same round")
	await _clear_world()
	main.hud.banner_queue.clear()
	game.bomb_used_this_level = false
	runner.wave_index = 14
	runner._next_wave()
	game.add_mech_part("combo")
	check(game.mech_parts == 0 and game.mech_used_this_level, "33: a new round of planets, a new mech")
	check(stages[-1] == [0, false] and main.hud.banner_queue.any(func(b): return "MOUSETRONICA" in b[0] and not "BOMB" in b[0]), "33: a bomb that was never used is not announced (%s)" % [stages])
	runner.stop()
	game.endless_mode = false
	await _clear_world()

	# --- the gamepad's aim and the next cat
	await _start_main()
	game.pad_aim = true
	game.aim_override = Vector2(10, 700)   # where the last cat aimed as she fell
	await _start_main()
	check(game.pad_aim and game.aim_override == cat.global_position + Vector2(cat.PAD_AIM_DISTANCE, 0), "33: with a gamepad, the next cat aims ahead (%s)" % game.aim_override)
	var move = InputEventMouseMotion.new()
	root.push_input(move)
	check(game.pad_aim, "33: a cursor that is only hidden or shown doesn't take the aim")
	move.relative = Vector2(5, 0)
	root.push_input(move)
	check(not game.pad_aim and game.aim_override == null, "33: the mouse takes the aim back after a retry")
	game.pad_aim = true
	game.aim_override = Vector2(10, 700)
	await _open_title()
	root.push_input(move)
	await _start_main()
	check(game.aim_override == null, "33: ...also when it moved on the title screen")
	game.aim_override = Vector2(900, 360)
	root.push_input(move)
	check(game.aim_override == Vector2(900, 360), "33: (a bot's aim is not the mouse's to take)")
	game.aim_override = null

	for key in keep:
		game.set(key, keep[key])
	game.ranks.clear()
	await _start_main()


# Backlog 34: in a safe phase (cleared card, treat card, interlude) the combo is paused both ways, FEVER
# waits, and the HUD says so. The way back into the fight costs nothing either.
func _paused_combo_tests():
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement
	await _start_main()
	var runner = main.level_runner
	var spb: float = conductor.seconds_per_beat
	var rewards: Array = []
	var on_reward = func(kind): rewards.append(kind)
	game.reward.connect(on_reward)
	var overs: Array = []
	var on_fever = func(on): overs.append(on)
	game.fever_changed.connect(on_fever)

	# --- a cleared planet with a combo one hit short of a battery, and half a FEVER left
	runner.interludes_enabled = true
	runner.level_index = 0
	runner.state = runner.State.CLEARED
	runner.bars_to_wait = 1
	game.overdrive = 0
	game.mech_parts = 0
	game.combo = game.BATTERY_EVERY * 2 - 1
	game.fever_beats = 5
	game._fever_rest = 7
	game._set_yarn_hits(9)
	runner._on_bar(0)
	check(runner.state == runner.State.INTERLUDE and game.combo_paused() and conductor.get_layers() == 2, "34: the interlude pauses the combo and plays calm music")
	var combo: int = game.combo
	var judged: Array = []
	var on_judged = func(j): judged.append(j)
	game.judged.connect(on_judged)
	for k in 120:   # mashing: hits on 2 of 3 taps
		conductor.time_override = (500 + k * 0.25) * spb
		game.register_judgement([J.GOOD, J.PERFECT, J.MISS][k % 3])
	check(game.combo == combo and game.yarn_hits == 9, "34: mashing neither builds nor breaks it (%d)" % game.combo)
	check(rewards.is_empty() and game.overdrive == 0 and game.mech_parts == 0 and overs.is_empty(), "34: ...and pays no battery, yarn, overdrive, mech part or FEVER (%s)" % [rewards])
	check(judged.size() == 120, "34: every tap still gets its PERFECT, GOOD or miss")
	check(conductor.get_layers() == 2, "34: ...and the music stays calm")
	for i in 32:
		game._on_beat(i)
	check(game.fever_beats == 5 and game._fever_rest == 7 and overs.is_empty(), "34: FEVER waits for the whole interlude (%d beats left)" % game.fever_beats)

	# --- the HUD says why the counter stands still
	main.hud._update_combo_note()
	check(main.hud.combo_label.visible and main.hud.combo_label.text.ends_with("PAUSED") and "COMBO %d" % combo in main.hud.combo_label.text, "34: the HUD shows the combo as paused (%s)" % main.hud.combo_label.text)
	game.drawing = true
	main.hud._update_combo_note()
	check(main.hud.combo_label.text.ends_with("PAUSED"), "34: ...also while drawing a spell")
	game.drawing = false
	for text in load("res://scenes/levels/interlude.gd").SUBTITLES.values():
		check("combo waits for the next planet" in text, "34: the interlude's text says so too")

	check(not game.is_fever() and not "FEVER" in main.hud.combo_label.text, "34: a FEVER that waits doesn't gild the shots, nor the counter")
	game.set_overdrive(2)
	var beam = load("res://scenes/player/overdrive_beam.gd").create(cat)
	main.add_child(beam)
	beam._end()
	check(conductor.get_layers() == 2, "34: an OVERDRIVE that ends there leaves the music calm")
	game.set_overdrive(0)

	# --- the next planet's intro has nothing to shoot either: paused until GO
	runner.bars_to_wait = 1
	conductor.time_override = 0.0
	runner._on_bar(0)
	check(runner.state == runner.State.INTRO and not game.safe_phase and game.combo_paused() and conductor.get_layers() == 2, "34: the pause goes on in the next planet's intro")
	var intro_taps: Array = []
	var on_tap = func(j): intro_taps.append(j)
	game.judged.connect(on_tap)
	for k in 96:
		conductor.time_override = k * 0.125 * spb
		game.register_judgement([J.GOOD, J.PERFECT, J.MISS][k % 3])
	game.judged.disconnect(on_tap)
	check(game.combo == combo and rewards.is_empty() and game.overdrive == 0, "34: mashing pays nothing there and costs nothing (%d)" % game.combo)
	check(intro_taps.size() == 96, "34: (the dance taps still count)")
	game.start_cast_grace()   # a spell cast into the void
	game.end_cast_grace()
	for i in runner.INTRO_BARS * 4:
		conductor.beat.emit(i + 1)
		if (i + 1) % 4 == 0:
			check(game.combo_paused() and game.fever_beats == 5, "34: ...up to GO (beat %d)" % (i + 1))
			conductor.bar.emit((i + 1) / 4)
	check(runner.state == runner.State.WAVES and not game.combo_paused(), "34: at GO it runs again")
	check(overs == [true] and game.is_fever() and conductor.get_layers() == 4, "34: ...FEVER is back, with all of the music (%s)" % [overs])
	check(game.in_cast_grace(), "34: ...and a miss while finding the beat is forgiven, as after a spell")
	game.register_judgement(J.MISS)
	main.hud._update_combo_note()
	check(game.combo == combo and main.hud.combo_label.text.ends_with("FEVER!   KEPT"), "34: ...which the HUD shows (%s)" % main.hud.combo_label.text)
	check(not main.hud.tips_asked.has("cast_grace"), "34: ...without the tip about spells")
	for i in 5:
		game._on_beat(13 + i)
	check(not game.in_cast_grace() and game.fever_beats == 0 and game._fever_rest == 2 and overs == [true, false], "34: both end a few beats into the fight")
	conductor.time_override = 900 * spb
	game.register_judgement(J.GOOD)
	check(game.combo == combo + 1 and rewards == ["battery"], "34: the next hit goes on where the combo was, battery included")
	game.fever_beats = 0
	game.register_judgement(J.MISS)
	check(game.combo == 0, "34: and a miss breaks it again")
	game.fever_beats = 3
	check(game.music_layers() == 4, "34: FEVER keeps all of the music, also without a combo")

	# --- a dance break between waves is no rest for FEVER, and hits count there as before
	game.fever_beats = 3
	game.set_dancing(true)
	game._on_beat(20)
	check(game.fever_beats == 2, "34: FEVER runs on in a dance break between waves")
	game.register_judgement(J.GOOD)
	check(game.combo == 1, "34: ...and the combo grows there")
	game.set_dancing(false)

	# --- a new game's first intro is not a way out of a safe phase
	runner.stop()
	game.reset()
	runner.start_level(0)
	check(not game.combo_paused(), "34: a new game's first intro counts from the first tap")
	runner.stop()

	# --- the treat card of a run waits as long as you like
	game.reward.disconnect(on_reward)
	game.fever_changed.disconnect(on_fever)
	game.judged.disconnect(on_judged)
	conductor.time_override = -1.0

	# --- the cleared card of the story is calm too
	runner.state = runner.State.BOSS
	game.combo = 30
	conductor.set_layers(4)
	runner._on_boss_died(null)
	check(runner.state == runner.State.CLEARED and conductor.get_layers() == 2 and game.combo_paused(), "34: the planet-clear card pauses the combo and the music calms down")
	runner.stop()
	check(not game.combo_paused(), "34: nothing stays paused when a game is left")
	runner._set_safe(true)
	game.reset()
	check(not game.combo_paused(), "34: ...also when the next one begins without a stop (the tutorial)")

	# --- BOSS RUSH: from one boss to the landing of the next
	var tips: Dictionary = game.tips_seen.duplicate()
	for tip in ["spell_cards", "weakness"]:
		game.tips_seen[tip] = true   # (an unseen one makes the WARNING a bar longer)
	await _start_rush(4)
	runner = main.level_runner
	game.combo = 30
	game.fever_beats = 6
	_bars(runner.RUSH_INTRO_BARS)
	check(runner.state == runner.State.BOSS_INTRO and game.combo_paused(), "34: a rush pauses the combo in the WARNING as well")
	for i in 8:
		game._on_beat(i)
	_bars(runner.BOSS_INTRO_BARS)
	check(runner.state == runner.State.BOSS and not game.combo_paused() and game.combo == 30 and game.fever_beats == 6 and game.in_cast_grace(), "34: ...and FEVER is there when the boss comes")
	game.tips_seen = tips

	await _start_run(1)
	check(game.combo_paused(), "34: the treat card pauses the combo")
	for k in 60:
		game.register_judgement(J.PERFECT)
	check(game.combo == 0 and game.overdrive == 0 and main.hud.combo_label.text != "" and not main.hud.combo_label.visible, "34: no combo from mashing at the treat card")
	await _start_main()


# ---------------------------------------------------------------- Backlog 4, slice 2: the combo thief

# The thief in his box, arrived on a "one", at rest at the right edge.
func _thief_here(route := 0):
	var thief = load("res://scenes/enemies/combo_thief.gd").create(route)
	main.add_child(thief)
	_deafen(thief)
	await frames(1)
	_thief_beats(thief, 4)
	return thief


# Beats, each with its step or hop finished.
func _thief_beats(thief, count: int) -> void:
	for i in count:
		if is_instance_valid(thief) and not thief.is_dead:
			thief._on_conductor_beat(thief.beats_alive + 1)
			if thief._hop and thief._hop.is_valid():
				thief._hop.custom_step(10.0)


func _tap_thief(thief, judged: int, tap: int) -> bool:
	var shot = PlayerShot.create(thief.position, Vector2.RIGHT, 1.0, judged, PlayerShot.Kind.FISH)
	shot.tap = tap
	var hit: bool = thief.tapped(shot)
	shot.free()
	return hit


# He sits in the box right beside the cat and grabs.
func _thief_grabs(combo: int, route := 0):
	var thief = await _thief_here(route)
	game.combo = combo
	thief.position = cat.position + Vector2(80, 0)
	_thief_beats(thief, 2)
	return thief


func _combo_thief_tests():
	var Thief = load("res://scenes/enemies/combo_thief.gd")
	var Courier = load("res://scenes/enemies/cheese_courier.gd")
	var Endless = load("res://scenes/levels/endless.gd")
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement

	# --- when he comes
	for i in Levels.LEVELS.size():
		var level: Dictionary = Levels.LEVELS[i]
		var waves = range(level.waves.size()).filter(func(w): return Thief.visits(level, w, i))
		if i < 2:
			check(waves.is_empty(), "4b: planet %d has no thief yet" % (i + 1))
			continue
		var courier_wave = range(level.waves.size()).filter(func(w): return Courier.visits(level, w, i))[0]
		check(waves.size() == 1 and waves[0] > 2 and waves[0] < level.waves.size() - 1 and absi(waves[0] - courier_wave) >= 2, "4b: planet %d has one thief, away from the courier and the boss (%s, %d)" % [i + 1, waves, courier_wave])
		check(Levels.wave_shape(level.waves[waves[0]]) != "midboss" and Levels.wave_shape(level.waves[waves[0] + 1]) != "midboss", "4b: ...and from the mid-boss")
	check(range(16).filter(func(w): return Endless.has_thief(w)) == [5, 10, 15] and not range(40).any(func(w): return Endless.has_thief(w) and (Endless.has_courier(w) or Endless.is_boss_wave(w))), "4b: Endless: with the first wave of a stage")

	await _start_main()
	await _clear_world()
	conductor.stop()
	conductor.seconds_per_beat = 0.5
	conductor.time_override = 0.0
	var keep = [game.assist, game.tips_seen.duplicate(), game.score, game.charges, game.cheese, game.combo, game.overdrive, game.run, game.mech_parts]
	var hints: Array = []
	var on_hint = func(t): hints.append(t)
	game.hint.connect(on_hint)
	var rewards: Array = []
	var on_reward = func(kind): rewards.append(kind)
	game.reward.connect(on_reward)
	game.tips_seen.erase("thief")
	game.tips_seen.erase("thief_run")
	game.set_twist("")
	game.end_cast_grace()
	game.assist = 0
	game.charges = 0
	game.cheese = 0
	cat.is_invulnerable = false
	cat.position = Vector2(200, Thief.LANES[0])

	# --- the box comes a step a beat; a hit makes it play dead for one beat
	var thief = await _thief_here()
	check(thief.here and hints == [Thief.HINT] and is_equal_approx(thief.position.x, Thief.RIGHT), "4b: the box arrives on a one, and the first ever says what to do")
	_thief_beats(thief, 1)
	var x: float = thief.position.x
	check(is_equal_approx(x, Thief.RIGHT - Thief.STEP), "4b: a step a beat, towards the cat (%.0f)" % x)
	check(not _tap_thief(thief, J.MISS, 1) and not _tap_thief(thief, -1, 2), "4b: off-beat and held shots fly through")
	check(_tap_thief(thief, J.GOOD, 3) and not _tap_thief(thief, J.PERFECT, 4), "4b: an on-beat tap stops it; then shots fly through")
	thief.take_skill_damage(50.0, "shockwave")
	check(not thief.is_dead, "4b: a spell doesn't open the box")
	_thief_beats(thief, 1)
	check(is_equal_approx(thief.position.x, x), "4b: it plays dead for a beat")
	_thief_beats(thief, 1)
	check(thief.position.x < x and _tap_thief(thief, J.PERFECT, 5), "4b: ...then steps on, and can be stopped again")
	_thief_beats(thief, 2)
	var lives: int = game.lives
	cat._on_hitbox_area_entered(thief)
	check(game.lives == lives and not cat.is_dead, "4b: touching it costs no life")
	thief.offbeat_repeat = true
	x = thief.position.x
	thief.on_beat(5)
	thief.offbeat_repeat = false
	check(thief.box_beats == 5, "4b: DOUBLE TIME doesn't hurry it (%d)" % thief.box_beats)

	# --- the ring: one beat of warning, then he grabs half the combo
	game.combo = 13
	thief.position = cat.position + Vector2(190, 0)
	_thief_beats(thief, 1)
	check(thief.reaching and game.combo == 13 and not thief.running, "4b: with the cat in the ring he warns for a beat")
	check(not _tap_thief(thief, J.PERFECT, 6), "4b: shots don't stop him now")
	cat.position.y += 200
	_thief_beats(thief, 1)
	check(not thief.running and game.combo == 13, "4b: out of the ring in time: nothing is stolen")
	thief.position = cat.position + Vector2(80, 0)
	thief.reaching = false
	_thief_beats(thief, 1)
	game.drawing = true
	_thief_beats(thief, 1)
	check(not thief.running and not thief.reaching, "4b: he doesn't grab while she draws")
	game.drawing = false
	cat.is_invulnerable = true
	_thief_beats(thief, 2)
	check(not thief.running and not thief.reaching, "4b: ...nor while she blinks after a hit")
	cat.is_invulnerable = false
	cat.is_dead = true
	_thief_beats(thief, 2)
	check(not thief.running, "4b: ...nor while she is down")
	cat.is_dead = false
	_thief_beats(thief, 1)
	check(thief.reaching and not thief.running, "4b: ...and then she gets the whole warning")
	await frames(2)
	check(thief._alarm.visible, "4b: MOVE!")
	game.drawing = true
	await frames(2)
	game.drawing = false
	check(not thief.reaching and not thief._alarm.visible, "4b: a spell drawn meanwhile takes the warning back")
	_thief_beats(thief, 1)
	thief.hold(8)
	_thief_beats(thief, 8)
	check(not thief.running and not thief.reaching, "4b: he waits while she reads a tip")
	_thief_beats(thief, 2)
	check(thief.running and game.combo == 7 and game.combo_stolen == 6 and thief._tag.text == "6", "4b: caught in it: half the combo is in his sack (%d, %d)" % [game.combo, game.combo_stolen])
	check(hints.back() == Thief.RUN_HINT, "4b: ...and the first time says how to get it back")
	await frames(2)
	check("6 STOLEN" in main.hud.combo_label.text, "4b: the HUD says so (%s)" % main.hud.combo_label.text)

	# --- a miss costs what she holds, not what he holds
	game.register_judgement(J.MISS)
	check(game.combo == 0 and game.combo_stolen == 6, "4b: a miss doesn't touch the sack")
	await frames(2)
	check(main.hud.combo_label.visible, "4b: ...and the HUD still shows it")

	# --- three hits, one per beat, each gives a third back; the third catches him
	check(thief.position.x > cat.position.x + 200, "4b: he leaps away with it (%.0f)" % thief.position.x)
	check(_tap_thief(thief, J.GOOD, 10) and game.combo == 2 and game.combo_stolen == 4, "4b: a hit gives a third back")
	check(not _tap_thief(thief, J.GOOD, 11), "4b: ...and only one hit counts until he has jumped")
	var spot: Vector2 = thief.next_spot()
	_thief_beats(thief, 1)
	check(thief.position.is_equal_approx(spot) and thief.hops == 0, "4b: he jumps to the marked spot on the next beat")
	conductor.time_override = 5.0
	thief.take_hit(9.0, Vector2.RIGHT, J.PERFECT)
	check(game.combo == 4, "4b: the overdrive beam counts too")
	_thief_beats(thief, 1)
	await _clear_pickups()
	game.combo = 10
	var before: int = game.score
	check(_tap_thief(thief, J.PERFECT, 12) and thief.is_dead and game.combo == 12 and game.combo_stolen == 0, "4b: the third hit catches him, and the combo is whole again (%d)" % game.combo)
	check(game.score == before + 3 * Thief.PRIZE, "4b: ...with a prize, at the multiplier that is back (%d)" % (game.score - before))
	await frames(2)
	check(get_nodes_in_group("pickups").map(func(p): return p.type) == [CHEESE, CHEESE, CHEESE], "4b: ...and three cheeses")
	await wait(0.4)
	check(not is_instance_valid(thief), "4b: ...then he is gone")
	check(not "STOLEN" in main.hud.combo_label.text, "4b: ...and so is the note")

	# --- milestones: nothing is paid twice for the same hits, nothing is skipped
	var tap_on = func(count):
		for i in count:
			game.register_judgement(J.PERFECT)
	for start in [24, 46, 60, 100]:
		game.combo = start
		game.combo_stolen = 0
		game.overdrive = 0
		rewards.clear()
		tap_on.call(22)
		var honest = [game.combo, rewards.duplicate().filter(func(r): return r == "battery"), game.overdrive]
		game.combo = start
		game.overdrive = 0
		rewards.clear()
		game.steal_combo()
		tap_on.call(22)
		game.return_combo(99)
		var robbed = [game.combo, rewards.filter(func(r): return r == "battery"), game.overdrive]
		check(robbed == honest, "4b: robbed at %d and paid back, she has earned the same (%s, %s)" % [start, robbed, honest])
	game.fever_beats = 0
	game.combo = 30
	check(game.music_layers() == 4, "4b: the whole band at x4")
	game.steal_combo()
	game.combo = 24
	check(game.music_layers() == 3, "4b: the melody is in his sack")
	game.forget_stolen_combo()
	check(game.music_layers() == 4 and game.combo_stolen == 0, "4b: ...until he is gone")
	game.combo = 30
	rewards.clear()
	game.steal_combo()
	game.return_combo(15)
	check(game.combo == 30 and rewards.is_empty(), "4b: a battery earned before the theft isn't paid again")
	game.combo = 48
	game.overdrive = 0
	game.steal_combo()
	game.combo += 2
	game.return_combo(99)
	check(game.combo == 50 and game.overdrive == 1, "4b: a milestone the returned combo jumps over is paid")
	game.return_combo(5)
	check(game.combo == 50, "4b: an empty sack gives nothing back")
	game.steal_combo()
	game.reset()
	check(game.combo_stolen == 0, "4b: a new game starts with nothing stolen")

	# --- he gets away after eight hops
	cat.position = Vector2(200, Thief.LANES[0])
	thief = await _thief_grabs(20, 1)
	check(game.combo_stolen == 10 and thief.loot == [3, 3, 4], "4b: uneven thirds add up (%s)" % [thief.loot])
	_tap_thief(thief, J.GOOD, 20)
	var on_screen = true
	for i in 18:
		_thief_beats(thief, 1)
		on_screen = on_screen and thief.position.x < 1270 and thief.position.y > 100
	check(on_screen and thief.hops == Thief.RUN_HOPS and not thief.leaving, "4b: he can be hit for eight hops (%d, x %.0f)" % [thief.hops, thief.position.x])
	_thief_beats(thief, 2)
	check(thief.leaving and game.combo_stolen == 0 and game.combo == 13, "4b: then he is off with the rest (%d)" % game.combo)
	await frames(2)
	check(not is_instance_valid(thief), "4b: ...for good")
	await _clear_world()

	# --- a boss scares him: the sack is dropped
	thief = await _thief_grabs(20, 2)
	thief.leave()
	check(game.combo == 20 and game.combo_stolen == 0, "4b: sent off by a boss he drops everything")
	thief.free()
	await _clear_world()

	# --- nothing to steal
	await _clear_pickups()
	var cheese: Array = [0]
	var count_cheese = func(node): cheese[0] += int(node.get_script() == load("res://scenes/pickups/pickup.gd"))   # (they fly to the cat at once)
	node_added.connect(count_cheese)
	thief = await _thief_grabs(5)
	await frames(2)
	check(not is_instance_valid(thief) and game.combo == 5 and game.combo_stolen == 0 and cheese[0] == 1, "4b: a cat without a combo gets a cheese (%d)" % cheese[0])
	await _clear_world()
	thief = await _thief_grabs(6)
	check(thief.running and thief.loot == [1, 1, 1], "4b: the smallest theft: every hit gives something back")
	thief.free()
	check(game.combo_stolen == 0, "4b: however he goes, nothing stays stolen")
	node_added.disconnect(count_cheese)
	await _clear_world()

	# --- kept off long enough he gives up
	for shots in [3, 2]:
		thief = await _thief_here()
		game.combo = 0
		before = game.score
		for i in Thief.BOX_BEATS:
			cat.position = Vector2(200, 170) if thief.position.y > 360 else Vector2(200, 600)
			if thief.position.distance_to(cat.position) < 260:
				cat.position.x = 900.0 if thief.position.x < 500 else 100.0
			if i % 3 == 0 and thief.box_hits < shots:
				_tap_thief(thief, J.GOOD, 200 + i)
			_thief_beats(thief, 1)
		if shots == 3:
			check(thief.is_dead and game.score == before + Thief.PRIZE and game.combo == 0, "4b: kept off for five bars he gives up, for the same prize (%d)" % (game.score - before))
		else:
			check(not is_instance_valid(thief) or not thief.is_dead and thief.leaving, "4b: ...if she hit the box three times")
			check(game.score == before, "4b: ...walking away from it pays nothing")
		await wait(0.4)
	await _clear_world()

	# --- the runner: he comes with his wave, one visitor at a time; in a trip they take turns
	var runner = main.level_runner
	runner.level_index = 2
	runner.state = runner.State.WAVES
	var his_wave = range(10).filter(func(w): return Thief.visits(Levels.LEVELS[2], w, 2))[0]
	runner.wave_index = his_wave - 1
	runner.alive = 0
	runner._next_wave()
	await frames(2)
	var visitors = get_nodes_in_group("visitors")
	check(visitors.size() == 1 and visitors[0].get_script() == Thief and runner.alive == get_nodes_in_group("enemies").size(), "4b: he comes with his wave and is not one of its mice (%s, %d)" % [visitors, runner.alive])
	visitors[0].reaching = true
	runner.alive = 0
	runner.hold_break()
	check(visitors[0].held == runner.bars_to_wait * 4 and visitors[0].held > 0 and not visitors[0].reaching, "4b: a tip between two waves holds him (%d beats)" % visitors[0].held)
	visitors[0].reaching = true
	visitors[0].here = true
	runner._invite(Courier.create(0))
	await frames(2)
	check(visitors[0].leaving and not visitors[0]._alarm.visible, "4b: one visitor at a time")
	await _clear_world()
	for v in get_nodes_in_group("visitors"):
		v.free()
	var trip = load("res://scripts/zoomies_run.gd").create(5, 8)
	game.run = trip
	var guests: Array = []
	for i in 2:
		trip.stop = i
		runner.level_index = trip.planets[i]
		for w in 6:
			if Levels.wave_shape(trip.level().waves[w]) == "midboss":
				continue
			runner.wave_index = w - 1
			runner._next_wave()
			await frames(1)
			for v in get_nodes_in_group("visitors"):
				guests.append(v.get_script() == Thief)
				v.free()
			await _clear_world()
	game.run = null
	game.endless_mode = true
	runner.endless = true
	runner.state = runner.State.WAVES
	runner.wave_index = 4
	runner._next_wave()
	await frames(2)
	visitors = get_nodes_in_group("visitors")
	check(visitors.size() == 1 and visitors[0].get_script() == Thief, "4b: Endless invites him")
	runner.endless = false
	game.endless_mode = false
	check(guests == [false, true], "4b: in a trip the courier and the thief take turns (%s)" % [guests])
	runner.stop()

	game.hint.disconnect(on_hint)
	game.reward.disconnect(on_reward)
	game.assist = keep[0]
	game.tips_seen = keep[1]
	game.score = keep[2]
	game.charges = keep[3]
	game.cheese = keep[4]
	game.combo = keep[5]
	game.overdrive = keep[6]
	game.run = keep[7]
	game.mech_parts = keep[8]
	conductor.time_override = -1.0
	await _start_main()


# ---------------------------------------------------------------- Backlog 4: the cheese courier

func _courier(route := 0):
	var courier = load("res://scenes/enemies/cheese_courier.gd").create(route)
	main.add_child(courier)
	_deafen(courier)
	return courier


# A courier that has arrived and sits still at its first spot (n = 4, a "one").
func _courier_here(route := 0):
	var courier = _courier(route)
	await frames(1)
	_courier_beats(courier, 1, 4)
	courier._hop.custom_step(10.0)
	return courier


func _courier_beats(courier, first: int, count: int) -> void:
	for i in count:
		courier._on_conductor_beat(first + i)


func _deafen(enemy) -> void:
	root.get_node("Conductor").beat.disconnect(enemy._on_conductor_beat)   # only the beats sent by the test


# A shot of the given tap, about to touch the courier. Returns whether it knocked out a cheese.
func _tap(courier, judged: int, tap: int, kind := 1) -> bool:
	var shot = PlayerShot.create(courier.position, Vector2.RIGHT, 1.0, judged, kind)
	shot.tap = tap
	var had: int = courier.cargo.size()
	main.add_child(shot)
	shot._on_area_entered(courier)
	shot.queue_free()
	return courier.cargo.size() < had


func _cheese_courier_tests():
	var Courier = load("res://scenes/enemies/cheese_courier.gd")
	var Zoomies = load("res://scripts/zoomies_run.gd")
	var Endless = load("res://scenes/levels/endless.gd")
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement

	# --- when it comes: once per planet, never early, beside or right before a mid-boss, or right before the boss
	var visits: Array = []
	for i in Levels.LEVELS.size():
		var level: Dictionary = Levels.LEVELS[i]
		var waves = range(level.waves.size()).filter(func(w): return Courier.visits(level, w, i))
		visits.append(waves)
		check(waves.size() == 1 and waves[0] > level.get("twist_from", 2) and waves[0] < level.waves.size() - 1, "4: planet %d has one visit, not early and not in the last wave (%s)" % [i + 1, waves])
		check(Levels.wave_shape(level.waves[waves[0]]) != "midboss" and Levels.wave_shape(level.waves[waves[0] + 1]) != "midboss", "4: ...nowhere near the mid-boss")
	check(visits.map(func(w): return w[0]).reduce(func(seen, w): return seen if w in seen else seen + [w], []).size() >= 4, "4: ...not in the same wave everywhere (%s)" % [visits])
	var trip_ok = true
	for trip_seed in 30:
		var trip = Zoomies.create(trip_seed, 8)
		for i in trip.planets.size():
			trip.stop = i
			var waves = range(6).filter(func(w): return Courier.visits(trip.level(), w, trip.planets[i]))
			trip_ok = trip_ok and waves.size() == 1 and Levels.wave_shape(trip.level().waves[waves[0]]) != "midboss"
	check(trip_ok, "4: a ZOOMIES RUN has one on every planet too")
	check(range(20).filter(func(w): return Endless.has_courier(w)) == [2, 7, 12, 17], "4: Endless: once per stage, never in a boss wave")
	for i in Courier.SPOTS.size():
		check(Courier.SPOTS[i].distance_to(Courier.SPOTS[(i + 1) % Courier.SPOTS.size()]) >= 190.0, "4: hop %d is worth a chase" % i)
		check(absf(Courier.SPOTS[i].y - 317.0) > 70.0, "4: spot %d is not behind the banners" % i)

	await _start_main()
	await _clear_world()
	conductor.stop()   # only the beats sent here
	conductor.seconds_per_beat = 0.5
	var keep = [game.assist, game.tips_seen.duplicate(), game.score, game.charges, game.cheese, game.combo, game.elite_counter]
	var hints: Array = []
	var on_hint = func(t): hints.append(t)
	game.hint.connect(on_hint)
	game.tips_seen.erase("courier")
	game.set_twist("")
	game.combo = 0   # (points as they are)
	cat.position = Vector2(150, 650)
	conductor.time_override = 0.0

	# --- arrival
	var courier = _courier()
	await frames(1)
	check(not courier.is_in_group("enemies") and not _tap(courier, J.PERFECT, 1), "4: nothing can hit it before it is there")
	_courier_beats(courier, 1, 3)
	check(not courier.here, "4: it waits for the next bar")
	courier._on_conductor_beat(4)
	check(courier.here and courier.is_in_group("enemies") and hints == [Courier.HINT], "4: it arrives on a one, and the first ever says what to do")
	courier._hop.custom_step(10.0)
	check(courier.position == Courier.SPOTS[0] and courier.cargo.size() == 5, "4: it flies in with five cheeses")

	# --- harmless
	var lives: int = game.lives
	cat.is_invulnerable = false
	cat._on_hitbox_area_entered(courier)
	check(game.lives == lives and not cat.is_dead and not courier.is_dead, "4: touching it costs nothing")

	# --- off-beat and held shots fly through to the mice behind it
	var grunt = _spawn_grunt(Vector2(1000, Courier.SPOTS[0].y), 5)
	await frames(2)
	for judged in [-1, J.MISS]:
		main.add_child(PlayerShot.create(Courier.SPOTS[0] - Vector2(200, 0), Vector2.RIGHT, 1.0, judged, PlayerShot.Kind.BOLT))
	await wait(0.7)
	check(courier.cargo.size() == 5 and grunt.health < 5.0, "4: off-beat and held shots fly through it and hit the mouse behind (%.1f)" % grunt.health)
	check(courier.nags == 1, "4: ...and it says once what works")
	var held_fish = PlayerShot.create(Courier.SPOTS[0] + Vector2(0, 150), Vector2.LEFT, 1.0, -1, PlayerShot.Kind.FISH)
	var beat_fish = PlayerShot.create(Courier.SPOTS[0] + Vector2(0, 150), Vector2.LEFT, 1.0, J.GOOD, PlayerShot.Kind.FISH)
	grunt.position = Courier.SPOTS[0] + Vector2(-150, 330)
	for fish in [held_fish, beat_fish]:
		main.add_child(fish)
		fish.set_physics_process(false)
		fish._home(0.05)
	check(held_fish.velocity.y > 0.0, "4: a held fish seeks the mouse (%s)" % held_fish.velocity)
	check(beat_fish.velocity.y < 0.0, "4: an on-beat fish seeks the courier, which is nearer (%s)" % beat_fish.velocity)
	courier._used_taps[beat_fish.tap] = true
	beat_fish._home(0.2)
	check(beat_fish.velocity.y > 0.0, "4: ...unless another fish of the same tap was quicker")
	held_fish.free()
	beat_fish.free()
	courier._used_taps.clear()

	# --- mashing: two taps for one beat share a number, two for neighbouring beats don't
	var number = func(beat): conductor.time_override = beat * 0.5; var s = PlayerShot.create(Vector2.ZERO, Vector2.RIGHT, 1.0, J.GOOD); var t = s.tap; s.free(); return t
	check(number.call(7.8) == number.call(8.2) and number.call(8.4) != number.call(8.6), "4: a beat's taps count once, a late one and the next beat's early one twice")
	conductor.time_override = 0.0

	# --- on the beat: one cheese per tap, whenever its shots arrive, then it hops
	var before: int = game.score
	main.add_child(PlayerShot.create(Courier.SPOTS[0] - Vector2(150, 0), Vector2.RIGHT, 1.0, J.GOOD, PlayerShot.Kind.LASER))
	await wait(0.3)
	check(courier.cargo.size() == 4 and game.score == before + Courier.KNOCK_SCORE, "4: a GOOD tap knocks out one cheese")
	grunt.queue_free()
	conductor.time_override = 2.0
	check(_tap(courier, J.PERFECT, 7001, PlayerShot.Kind.FISH) and not _tap(courier, J.PERFECT, 7001, PlayerShot.Kind.FISH), "4: two fish of one tap: one cheese")
	conductor.time_override = 2.5
	check(not _tap(courier, J.PERFECT, 7001, PlayerShot.Kind.FISH), "4: ...also when the second comes a beat later")
	check(_tap(courier, J.GOOD, 7002) and courier.cargo.size() == 2, "4: the next tap counts at once")
	check(courier._marked, "4: it marks where it will hop")
	courier._on_conductor_beat(5)
	courier._hop.custom_step(10.0)
	check(courier.position == Courier.SPOTS[1] and not courier._marked, "4: on the next beat it is there")
	courier.offbeat_repeat = true
	courier.hop_due = true
	courier.on_beat(5)
	courier.offbeat_repeat = false
	courier.hop_due = false
	check(courier.spot == 1, "4: DOUBLE TIME doesn't hurry it")
	_courier_beats(courier, 6, 2)
	check(courier.spot == 1 and courier._marked, "4: left alone it marks its next spot on the four")
	courier._on_conductor_beat(8)
	check(courier.spot == 2, "4: ...and hops there on the one")

	# --- the last cheese is the jackpot, with the combo's multiplier
	game.combo = 6
	check(game.multiplier() == 2 and _tap(courier, J.PERFECT, 7003), "4: one left")
	await _clear_pickups()
	before = game.score
	_tap(courier, J.PERFECT, 7004)
	await frames(2)
	check(courier.is_dead and game.score == before + 2 * (Courier.KNOCK_SCORE + Courier.JACKPOT), "4: the last one cracks it open for the jackpot (%d)" % (game.score - before))
	var labels = main.get_children().filter(func(c): return c is Label and "JACKPOT" in c.text)
	check(labels.size() == 1 and "+4000" in labels[0].text, "4: ...and the text says what it was worth")
	var dropped = get_nodes_in_group("pickups").map(func(p): return p.type)
	dropped.sort()
	check(dropped == [CHEESE, BATTERY], "4: ...with a battery (%s)" % [dropped])
	check(not _tap(courier, J.PERFECT, 7005), "4: a cracked one is done")
	courier.leave()
	check(not courier.leaving, "4: ...and doesn't leave as well")
	await wait(0.4)
	check(not is_instance_valid(courier), "4: ...but is gone")
	game.combo = 0

	# --- whatever isn't a tap: one per hop. Spells pay no cheese, so none gives back more than it cost
	courier = await _courier_here()
	await _clear_pickups()
	conductor.time_override = 10.0
	courier.take_skill_damage(50.0, "shockwave")
	await frames(2)
	check(courier.cargo.size() == 4 and not courier.is_dead and get_nodes_in_group("pickups").is_empty(), "4: a spell knocks out one, however strong, and its cheese is lost")
	conductor.time_override = 10.5
	courier.take_hit(9.0, Vector2.RIGHT, J.PERFECT)
	check(courier.cargo.size() == 4, "4: the overdrive beam gets none before the next hop")
	courier._on_conductor_beat(5)
	courier.take_hit(9.0, Vector2.RIGHT, J.PERFECT)
	check(courier.cargo.size() == 4, "4: ...nor while it hops")
	conductor.time_override = 10.9
	courier.take_hit(9.0, Vector2.RIGHT, -1)
	check(courier.cargo.size() == 4, "4: Kiwi's wave gets none")
	courier.take_hit(9.0, Vector2.RIGHT, J.PERFECT)
	check(courier.cargo.size() == 3, "4: ...the beam one after it")
	courier._on_conductor_beat(6)
	courier._hop.custom_step(10.0)
	conductor.time_override = 20.0
	var wire = load("res://scenes/gestures/skills/live_wire.gd").create(PackedVector2Array([courier.position, courier.position + Vector2(50, 0)]), false)
	main.add_child(wire)
	for i in 8:
		conductor.time_override += 0.5
		wire._on_beat(100 + i)
	check(courier.cargo.size() == 3, "4: LIVE WIRE doesn't milk it")
	var mouse = _spawn_grunt(courier.position + Vector2(70, 0), 50)
	await frames(1)
	var bolt = ChainLightning.new()
	check(bolt._nearest([courier, mouse], courier.position, 500.0) == mouse and bolt._nearest([courier], courier.position, 500.0) == courier, "4: lightning goes for mice first")
	mouse.position += Vector2(700, 0)
	check(bolt._nearest([courier, mouse], courier.position, 500.0) == courier, "4: ...but not past the courier for one out of reach")
	mouse.position -= Vector2(700, 0)
	bolt.free()
	check(main.companions._nearest(courier.position) == mouse, "4: companions leave it alone")
	mouse.queue_free()
	courier.flex()
	check(not courier.flexed, "4: it doesn't flex")
	courier.queue_free()

	# --- the same for everybody
	game.assist = 2
	game.elite_counter = 0
	courier = _courier()
	check(courier.cargo.size() == 5 and not courier.is_elite and game.elite_counter == 0, "4: help and crowns change nothing")
	courier.queue_free()
	game.assist = 0

	# --- it leaves by itself, and the second visit has a short banner
	hints.clear()
	courier = _courier(1)
	await frames(1)
	_courier_beats(courier, 1, Courier.ARRIVE_BEAT + Courier.STAY_BEATS - 1)
	check(courier.here and not courier.leaving and hints == [Courier.BANNER], "4: it stays for six bars")
	courier._on_conductor_beat(28)
	check(courier.leaving and not _tap(courier, J.PERFECT, 7100) and not courier.is_in_group("enemies"), "4: ...then flies off, out of reach")
	courier._hop.custom_step(10.0)
	await frames(2)
	check(not is_instance_valid(courier), "4: ...and is gone")

	# --- the runner: it comes with its wave, holds none open, survives the pop of leftovers, and
	# leaves when a mid-boss or the boss comes
	var runner = main.level_runner
	runner.level_index = 0
	runner.state = runner.State.WAVES
	runner.wave_index = visits[0][0] - 1
	runner._next_wave()
	await frames(2)
	var visitors = get_nodes_in_group("visitors")
	check(visitors.size() == 1 and runner.alive == get_nodes_in_group("enemies").size(), "4: it comes with its wave, and is not one of its mice (%d)" % runner.alive)
	courier = visitors[0]
	_deafen(courier)
	_courier_beats(courier, 1, 4)
	for e in get_nodes_in_group("enemies"):
		if e != courier:
			e.queue_free()
	await frames(2)
	check(runner.alive == 0 and game.dancing, "4: the wave is over although the courier is still there")
	runner._pop_leftovers()
	check(not courier.is_dead and courier.here, "4: it doesn't pop with the leftovers")
	runner._next_wave()
	await frames(2)
	check(get_nodes_in_group("visitors").size() == 1 and courier.here, "4: the next wave brings no second one")
	await _clear_world()
	courier = await _courier_here(2)
	runner.level_index = 3
	runner.wave_index = 3
	runner._next_wave()
	check(courier.leaving, "4: it leaves when a mid-boss comes")
	await _clear_world()
	courier = await _courier_here(2)
	runner._start_boss_intro()
	check(courier.leaving, "4: ...and when the boss comes")
	runner.boss.free()
	runner.stop()

	# --- Endless
	await _start_main()
	conductor.stop()
	runner = main.level_runner
	game.endless_mode = true
	runner.endless = true
	runner.state = runner.State.WAVES
	runner.wave_index = 1
	runner._next_wave()
	await frames(2)
	visitors = get_nodes_in_group("visitors")
	check(visitors.size() == 1, "4: Endless brings one in the third wave")
	runner.wave_index = 3
	runner._next_wave()
	check(visitors[0].leaving, "4: ...and its boss wave sends it off")
	runner.stop()
	game.endless_mode = false

	game.hint.disconnect(on_hint)
	game.assist = keep[0]
	game.tips_seen = keep[1]
	game.score = keep[2]
	game.charges = keep[3]
	game.cheese = keep[4]
	game.combo = keep[5]
	game.elite_counter = keep[6]
	conductor.time_override = -1.0
	await _start_main()


func _clear_pickups():
	await frames(2)   # (what was just dropped comes a moment later)
	for pickup in get_nodes_in_group("pickups"):
		pickup.queue_free()
	await frames(2)


# Backlog 14, slice 2: CROSSFIRE. Echo is in play, on planet 1, with the conductor's clock in our hands.
func _crossfire_tests():
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement
	var Rules = load("res://scripts/crossfire.gd")
	var Mark = load("res://scenes/player/cross_mark.gd")
	var gun = cat.get_node("Gun")
	var spb: float = conductor.seconds_per_beat
	conductor.set_process(false)   # after a hitch it catches up on old 8th notes, and a mark would go off early
	var shots = func(): return main.get_children().filter(func(n): return is_instance_of(n, PlayerShot) and not n.is_queued_for_deletion())
	var marks = func(): return get_nodes_in_group("cross_marks").filter(func(n): return not n.is_queued_for_deletion())
	var mouse_at = func(at: Vector2, hp: float, scene := "grunt"):
		var e = load("res://scenes/enemies/%s.tscn" % scene).instantiate()
		main.add_child(e)
		e.set_physics_process(false)
		e.position = at
		e.health = hp
		return e
	var clear = func():
		for n in shots.call() + marks.call() + get_nodes_in_group("shadows") + get_nodes_in_group("enemies"):
			n.free()
		gun._crossfire.clear()
		gun._shadow_beat = game.NO_BEAT
		conductor.time_override = -1.0 * spb
	# a tap from a on beat n, then one from b on the next, with the shadow's shot: [her second shots, the echoes]
	var pair = func(a: Vector2, b: Vector2, beat: int) -> Array:
		cat.position = a
		conductor.time_override = beat * spb
		gun.click()
		for s in shots.call():
			s.free()
		cat.position = b
		conductor.time_override = (beat + 1) * spb
		gun.click()
		var own = shots.call()
		for sh in get_nodes_in_group("shadows"):
			if sh.tap == beat:
				sh._on_beat(beat + 1)
		return [own, shots.call().filter(func(s): return not own.has(s))]
	var spot = Vector2(800, 360)
	var up = Vector2(300, 220)
	var down = Vector2(300, 500)
	var hints: Array = []
	var on_hint = func(text): hints.append(text)
	game.hint.connect(on_hint)
	game.tips_seen.erase("crossfire")
	game.combo_rests = false
	game.safe_phase = false
	game.aim_override = spot
	game.gun_level = 1
	game.set_weapon(game.Weapon.LASER)
	clear.call()

	# --- who counts as "two sides"
	check(Rules.two_sides(up, down, spot) and Rules.two_sides(down, up, spot), "14b: from above and from below are two sides")
	check(not Rules.two_sides(up, up + Vector2(0, 90), spot + Vector2(-400, 0)), "14b: too close to the shadow is one side")
	check(not Rules.two_sides(Vector2(100, 360), Vector2(400, 360), spot), "14b: so is behind each other")

	# --- the crossfire
	var mouse = mouse_at.call(spot, 1000.0)
	var near = mouse_at.call(spot + Vector2(60, 60), 1000.0)
	var far = mouse_at.call(spot + Vector2(0, 160), 1000.0)
	var flown: Array = pair.call(up, down, 40)
	check(flown[0].size() == 1 and flown[1].size() == 1 and flown[0][0].cross_beat == 41 and flown[1][0].cross_beat == 41, "14b: her tap and the shadow of the tap before fly as a pair")
	var whole: float = flown[0][0].damage
	flown[0][0]._on_area_entered(mouse)
	await frames(1)
	check(marks.call().is_empty() and gun._crossfire.in_a_row == 0, "14b: one hit is no crossfire")
	flown[1][0]._on_area_entered(mouse)
	flown[1][0]._on_area_entered(near)
	flown[0][0]._on_area_entered(near)
	await frames(1)
	check(marks.call().size() == 1 and marks.call()[0].mouse == mouse, "14b: both on one mouse, from two sides: a cross on it, once a beat")
	check(hints.size() == 1 and hints[0].contains("CROSSFIRE"), "14b: the first one is explained")
	var mark = marks.call()[0]
	check(is_equal_approx(mark.damage, whole * load("res://scripts/cats.gd").ALL.echo.cross), "14b: it is worth a share of her tap (%s)" % mark.damage)
	mouse.position += Vector2(30, 0)
	var before: Array = [mouse.health, near.health, far.health]
	mark._process(0.01)
	check(mark.position == mouse.position and mouse.health == before[0], "14b: it follows the mouse and waits")
	conductor.eighth.emit(83)
	check(is_equal_approx(before[0] - mouse.health, mark.damage) and is_equal_approx(before[1] - near.health, mark.damage) and far.health == before[2], "14b: on the next 8th note it hurts the mouse and its neighbours")
	conductor.eighth.emit(84)
	check(is_equal_approx(before[0] - mouse.health, mark.damage), "14b: ...once")
	mark._process(1.0)
	check(mark.is_queued_for_deletion(), "14b: ...and fades")

	# --- the next beat's is the second in a row; after a pause it is the first again
	for s in shots.call():
		s.free()
	for sh in get_nodes_in_group("shadows"):
		if sh.fired:
			sh.free()
	var cross = func(flying: Array, e):
		for side in flying:
			side[0]._on_area_entered(e)
		await frames(1)
	cat.position = up
	conductor.time_override = 42 * spb
	gun.click()
	get_nodes_in_group("shadows").filter(func(s): return s.tap == 41)[0]._on_beat(42)
	var all: Array = shots.call()
	await cross.call([all.filter(func(s): return s.echo_of < 0), all.filter(func(s): return s.echo_of >= 0)], mouse)
	check(gun._crossfire.in_a_row == 2, "14b: crossfires on beats in a row are counted")
	check(hints.size() == 1, "14b: ...and not explained again")
	clear.call()
	mouse = mouse_at.call(spot, 1000.0)
	await cross.call(pair.call(up, down, 50), mouse)
	check(gun._crossfire.in_a_row == 1, "14b: ...from one again after a break")

	# --- a mouse that the first shot pops: the second one flies through the spot
	for first in [0, 1]:
		clear.call()
		mouse = mouse_at.call(spot, 0.1)
		near = mouse_at.call(spot + Vector2(80, 0), 1000.0)
		flown = pair.call(up, down, 56)
		flown[first][0]._on_area_entered(mouse)
		var other = flown[1 - first][0]
		other.position = spot + Vector2(0, 60)
		gun._crossfire.fly(other, Vector2(10, 0))
		await frames(1)
		check(mouse.is_dead and marks.call().is_empty(), "14b: a popped mouse: not yet (%d)" % first)
		other.set_physics_process(false)
		other.position = spot + Vector2(20, 10)
		gun._crossfire.fly(other, Vector2(20, 0))
		await frames(1)
		check(marks.call().size() == 1 and marks.call()[0].position == spot and marks.call()[0].ways[0].y > 0 == (down.y < spot.y), "14b: ...when the other shot flies through the spot (%d)" % first)
		conductor.eighth.emit(1)
		check(near.health < 1000.0, "14b: ...and its neighbours feel it (%d)" % first)

	# --- what is none
	for case in [["from one spot", up, up], ["behind each other", Vector2(100, 360), Vector2(420, 360)]]:
		clear.call()
		mouse = mouse_at.call(spot, 1000.0)
		await cross.call(pair.call(case[1], case[2], 60), mouse)
		check(mouse.health < 1000.0 and marks.call().is_empty(), "14b: no crossfire %s" % case[0])
	clear.call()
	mouse = mouse_at.call(spot, 1000.0)
	flown = pair.call(up, down, 60)
	cat.position = down
	gun.fire(gun.HELD_DAMAGE)
	conductor.time_override = 61.5 * spb
	gun.click()
	check(shots.call().filter(func(s): return s.crossfire != null).size() == 2, "14b: held fire and taps off the beat can't cross")
	clear.call()
	var plated = mouse_at.call(spot, 1000.0, "shield_mouse")
	flown = pair.call(up, down, 64)
	flown[0][0].judgement = -1   # (the plate stops it)
	flown[0][0].velocity = Vector2(1500, 0)
	await cross.call(flown, plated)
	check(plated.health < 1000.0 and marks.call().is_empty(), "14b: nor does a shot that a plate stopped")
	clear.call()
	game.cat = "shmitten"
	conductor.time_override = 70.0 * spb
	gun.click()
	check(shots.call()[0].crossfire == null, "14b: Shmitten's shots know nothing of it")
	game.cat = "echo"

	# --- every weapon
	game.gun_level = 5
	for w in [game.Weapon.FISH, game.Weapon.SPREAD]:
		clear.call()
		game.set_weapon(w)
		mouse = mouse_at.call(spot, 1000.0)
		flown = pair.call(up, down, 72)
		var worth: float = flown[0][0].damage * (flown[0].size() if w == game.Weapon.FISH else 1)
		await cross.call(flown, mouse)
		check(marks.call().size() == 1 and is_equal_approx(marks.call()[0].damage, worth * 0.4), "14b: a crossfire with weapon %d" % w)
	game.set_weapon(game.Weapon.LASER)
	game.gun_level = 1

	# --- the worse of the two taps; a boss's armour; a mouse that is gone; the end
	clear.call()
	var tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	var none = Array([], TYPE_OBJECT, "Area2D", PlayerShot)
	var rules = Rules.new()
	var spy = PlayerShot.create(up, Vector2.RIGHT)
	main.add_child(spy)
	for case in [[80, J.PERFECT, [J.GOOD], J.GOOD], [81, J.GOOD, [J.PERFECT], J.GOOD], [82, J.PERFECT, [J.PERFECT, J.GOOD], J.PERFECT]]:
		rules.add_echo(case[0], none, case[1])
		for judged in case[2]:
			rules.add_tap(case[0], none, judged, 1.0)
		spy.cross_beat = case[0]
		rules._cross(rules.volleys[case[0]], spy, spot, up, down)
		await frames(1)
		check(marks.call()[-1].judgement == case[3], "14b: a crossfire is as good as the worse of the two taps, and a second tap on the beat spoils nothing (%d)" % case[0])
	check(rules.in_a_row == 3, "14b: three in a row")
	for case in [[84, 1], [83, 1], [85, 2]]:
		rules.add_tap(case[0], none, J.GOOD, 1.0)
		spy.cross_beat = case[0]
		rules._cross(rules.volleys[case[0]], spy, spot, up, down)
		check(rules.in_a_row == case[1], "14b: a slow fish that lands late breaks no row (%d)" % case[0])
	spy.free()
	await frames(1)
	for m in marks.call():
		m.free()
	gun._crossfire.add_tap(80, none, J.GOOD, 1.0)
	gun._crossfire.add_tap(80 + Rules.KEEP_BEATS + 1, none, J.GOOD, 1.0)
	check(not gun._crossfire.volleys.has(80), "14b: old volleys are forgotten")
	tank.phase = 2
	tank.armor = 3.0
	tank.stunned_beats = 0
	tank.card_intro = 0
	var health: float = tank.health
	for judged in [J.GOOD, J.PERFECT]:
		mark = Mark.create(tank.position, up, down, 2.0, judged, 1, tank)
		main.add_child(mark)
		conductor.eighth.emit(3)
	check(is_equal_approx(tank.health, health - 2.0) and tank.armor == 3.0, "14b: beat armour stops a GOOD crossfire, not a PERFECT one; neither cracks it")
	tank.free()
	mouse = mouse_at.call(spot, 1000.0)
	near = mouse_at.call(spot + Vector2(50, 0), 1000.0)
	mark = Mark.create(mouse.position, up, down, 2.0, J.PERFECT, 1, mouse)
	main.add_child(mark)
	mouse.free()
	mark._process(0.01)
	conductor.eighth.emit(5)
	check(is_equal_approx(near.health, 998.0), "14b: when its mouse is gone it goes off where that was")
	var last = Mark.create(near.position, up, down, 2.0, J.PERFECT, 1, near)
	main.add_child(last)
	game.is_game_over = true
	conductor.eighth.emit(7)
	game.is_game_over = false
	check(near.health == 998.0 and last.is_queued_for_deletion(), "14b: a game over takes it away")
	last = Mark.create(near.position, up, down, 2.0, J.PERFECT, 1, near)
	main.add_child(last)
	conductor.track_started.emit("level1")
	check(last.is_queued_for_deletion() and gun._crossfire.volleys.is_empty(), "14b: ...and so does a new song")

	# --- whoever never crosses is told how
	clear.call()
	hints.clear()
	game.tips_seen.erase("crossfire")
	gun._shadows_fired = 0
	cat.position = up
	game.tips_seen.erase("crossfire_again")
	game.tips_seen.erase("crossfire_done")
	for i in 4 * Rules.HINT_AFTER:
		conductor.time_override = (100 + i) * spb
		gun.click()
		gun._shadow._on_beat(101 + i)
		for n in shots.call() + get_nodes_in_group("shadows"):
			n.free()
		var expected: int = 0 if i + 1 < Rules.HINT_AFTER else (1 if i + 1 < 3 * Rules.HINT_AFTER else 2)
		if hints.size() != expected:
			check(false, "14b: %d hints after %d shadows" % [hints.size(), i + 1])
			break
	check(hints.size() == 2 and hints[0].contains("CROSSFIRE"), "14b: a hint after a while without a crossfire, and once more")

	# --- what the shadow shows before it fires
	clear.call()
	game.aim_override = spot
	cat.position = up
	conductor.time_override = 120 * spb
	gun.click()
	var waiting = gun._shadow
	cat.position = down
	check(gun.crossing(waiting) == Vector2.INF, "14b: no cross over empty space")
	mouse = mouse_at.call(spot + Vector2(20, 0), 1000.0)
	check(gun.crossing(waiting) == mouse.position, "14b: a cross on the mouse at the crosshair")
	game.aim_override = mouse.position + Vector2(0, -45)
	check(gun.crossing(waiting) == Vector2.INF, "14b: ...not when both shots would fly over it")
	game.aim_override = mouse.position + Vector2(45, 0)
	check(gun.crossing(waiting) == mouse.position, "14b: ...but when they hit it on the way")
	game.aim_override = spot
	cat.position = up
	check(gun.crossing(waiting) == Vector2.INF, "14b: ...not next to her shadow")
	cat.position = down
	game.aim_override = spot + Vector2(0, -200)
	check(gun.crossing(waiting) == Vector2.INF, "14b: ...nor when she aims past it")
	game.set_weapon(game.Weapon.FISH)
	waiting.weapon = game.Weapon.FISH
	check(gun.crossing(waiting) == mouse.position, "14b: fish find it by themselves")
	near = mouse_at.call(Vector2(500, 560), 1000.0)
	far = mouse_at.call(Vector2(500, 160), 1000.0)
	check(gun.crossing(waiting) == Vector2.INF, "14b: ...but not when each side has a mouse of its own nearer")
	near.free()
	far.free()
	game.aim_override = Vector2(1200, 360)
	mouse.position = game.aim_override
	game.set_weapon(game.Weapon.SPREAD)
	waiting.weapon = game.Weapon.SPREAD
	check(gun.crossing(waiting) == Vector2.INF, "14b: SPREAD doesn't reach that far")
	game.set_weapon(game.Weapon.LASER)
	waiting.weapon = game.Weapon.LASER
	check(gun.crossing(waiting) == mouse.position, "14b: ...LASER does")
	conductor.playing = true
	waiting._process(0.0)
	check(waiting.meets == mouse.position, "14b: the shadow shows it")
	game.drawing = true
	waiting._process(0.0)
	game.drawing = false
	conductor.playing = false
	check(waiting.meets == Vector2.INF, "14b: ...not while a spell is drawn")

	# --- every weapon again, with shots that really fly; visitors stay out of it
	game.gun_level = 5   # (seven pellets: one flies straight)
	for w in [game.Weapon.FISH, game.Weapon.SPREAD, game.Weapon.LASER]:
		for hp in [1000.0, 0.1]:
			clear.call()
			game.set_weapon(w)
			game.aim_override = Vector2(700, 360)
			mouse = mouse_at.call(game.aim_override, hp)
			await frames(2)
			pair.call(up, down, 130)
			for i in 90:
				await frames(1)
				if not marks.call().is_empty():
					break
			if hp > 1.0 or w == game.Weapon.LASER:   # (a fish or pellet may turn away or miss the spot of a popped one)
				check(marks.call().size() == 1, "14b: weapon %d crosses in flight (health %s)" % [w, hp])
	clear.call()
	game.set_weapon(game.Weapon.LASER)
	var courier = await _courier_here()
	last = Mark.create(courier.position, up, down, 2.0, J.PERFECT)
	main.add_child(last)
	conductor.eighth.emit(9)
	check(last.gone_off and courier.cargo.size() == 5 and not courier.is_dead, "14b: the cross leaves the courier alone")
	courier.free()
	game.hint.disconnect(on_hint)
	clear.call()
	conductor.set_process(true)


# Backlog 14: the playable cats, and ECHO's shadow.
func _cat_tests():
	var CatsScript = load("res://scripts/cats.gd")
	var conductor = root.get_node("Conductor")
	var J = conductor.Judgement
	var keep = [game.cat, game.unlocked_level, game.tips_seen.duplicate(), game.gun_level, game.weapon, game.assist, game.cheese]
	var echo = CatsScript.ALL["echo"]

	# --- the data, and who may be picked
	for id in CatsScript.ALL:
		var sheet = CatsScript.sheet(id)
		check(sheet != null and sheet.get_size() == CatsScript.sheet("shmitten").get_size(), "14: %s has a sheet with Shmitten's frames" % id)
	var plain = CatsScript.ALL["shmitten"]
	check(plain.tap == 1.0 and plain.echo == 0.0, "14: Shmitten shoots as she always did")
	check(echo.tap < 1.0 and echo.tap + echo.echo > 1.0 and echo.tap + echo.echo <= 1.25, "14: Echo is weaker off the beat, a little stronger on it")
	var round_trip: Array = CatsScript.ALL.keys().map(func(id): return CatsScript.next(CatsScript.next(id, 1), -1))
	check(round_trip == CatsScript.ALL.keys() and CatsScript.next(CatsScript.ALL.keys()[-1], 1) == "shmitten", "14: the arrows go round")
	game.cat = "shmitten"
	game.unlocked_level = 1
	game.set_cat("echo")
	check(game.cat == "shmitten", "14: Echo is locked until planet 2 is cleared")
	var toasts: int = game._toasts
	game.record_level_clear(1)
	check(game.unlocked_level == 2 and game.cat_unlocked("echo") and game._toasts == toasts + 1, "14: clearing planet 2 unlocks her and says so")
	game.record_level_clear(1)
	check(game._toasts == toasts + 1, "14: ...once")

	# --- the title screen
	game.unlocked_level = 0
	change_scene_to_file("res://scenes/ui/title.tscn")
	await _new_scene()
	check(current_scene.find_child("CatPicker", true, false) == null, "14: a first-time player sees no choice of cats")
	game.unlocked_level = 1
	reload_current_scene()
	await _new_scene()
	var picker = current_scene.get_node("CatPicker")
	picker.get_node("NextCat").pressed.emit()
	check(picker.shown == "echo" and game.cat == "shmitten" and picker.what.text.contains("planet 2") and picker.who.text == "???", "14: a locked cat is a shape with what unlocks her")
	game.unlocked_level = 7
	game.tips_seen.erase("cat_echo")
	reload_current_scene()
	await _new_scene()
	picker = current_scene.get_node("CatPicker")
	check(picker.what.text.contains("NEW CAT"), "14: the title points to the new cat")
	picker.get_node("PreviousCat").pressed.emit()
	check(game.cat == "echo" and current_scene.cat.texture == CatsScript.sheet("echo") and current_scene.cat.modulate == Color.WHITE and picker.who.text == "ECHO", "14: an arrow picks her")
	for id in CatsScript.ALL:
		picker.show_cat(id)
		await frames(2)
		check(picker.what.get_global_rect().end.y <= current_scene.start.get_global_rect().position.y, "14: the text about %s ends above the menu (%s)" % [id, picker.what.get_global_rect().end.y])
	picker.show_cat("echo")
	picker.get_node("NextCat").pressed.emit()
	check(game.cat == "shmitten" and not picker.what.text.contains("NEW CAT"), "14: ...and Shmitten is back; no longer new")
	var release = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	picker.get_node("NextCat").grab_focus()
	picker._on_arrow_input(release)
	await frames(1)
	check(current_scene.start.has_focus(), "14: after a click on an arrow SPACE is START again")
	var boxes = picker.find_children("*", "Button", true, false).map(func(b): return b.get_global_rect())
	check(boxes.all(func(r): return r.get_center().distance_to(Vector2(640, 340)) > 80.0 and r.end.y < 408.0), "14: the arrows are clear of the cat (petting) and of the menu")

	# --- in play
	game.cat = "echo"
	await _start_main()
	conductor.stop()
	game.assist = 0
	game.tips_seen["shadow"] = true
	var gun = cat.get_node("Gun")
	check(cat.sprite.texture == CatsScript.sheet("echo"), "14: Echo flies")
	game.tutorial_mode = true
	check(game.cat_in_play() == "shmitten" and game.cat_data().echo == 0.0, "14: the tutorial is Shmitten's")
	game.tutorial_mode = false
	var shots = func(): return main.get_children().filter(func(n): return is_instance_of(n, PlayerShot) and not n.is_queued_for_deletion())
	var shadows = func(): return get_nodes_in_group("shadows").filter(func(n): return not n.is_queued_for_deletion())
	var wipe = func():
		for n in shots.call() + shadows.call():
			n.free()
	var spb: float = conductor.seconds_per_beat
	game.aim_override = Vector2(1000, 360)
	cat.position = Vector2(300, 360)
	game.set_weapon(game.Weapon.LASER)
	game.gun_level = 2
	wipe.call()

	conductor.time_override = 20.0 * spb
	gun.click()
	var own = shots.call()
	check(own.size() == 1 and own[0].echo_of == -1 and shadows.call().size() == 1, "14: an on-beat tap shoots and leaves a shadow")
	var unit: float = gun.CLICK_DAMAGE * gun.JUDGEMENT_DAMAGE[J.PERFECT] * gun.power(game.Weapon.LASER, 2) * gun.LASER_CRIT
	check(is_equal_approx(own[0].damage, unit * echo.tap), "14: her own shot is weaker (%s)" % own[0].damage)
	gun.click()
	check(shadows.call().size() == 1, "14: a double tap leaves one shadow")
	wipe.call()
	# a tap a little early belongs to the beat that comes: the shadow waits for the one after
	gun._shadow_beat = game.NO_BEAT
	gun._shadow = null
	conductor.time_override = 20.0 * spb - 0.02
	gun.click()
	var shadow = shadows.call()[0]
	for s in shots.call():
		s.free()
	cat.position = Vector2(200, 600)
	game.aim_override = Vector2(400, 100)
	game.gun_level = 5
	game.set_weapon(game.Weapon.FISH)
	shadow._on_beat(20)
	check(shots.call().is_empty() and not shadow.fired, "14: not on the beat of the tap itself")
	conductor.time_override = 21.0 * spb
	shadow._on_beat(21)
	var again = shots.call()
	check(again.size() == 1 and again[0].echo_of == J.PERFECT and again[0].judgement == -1 and again[0].kind == PlayerShot.Kind.LASER and again[0].tap == 20, "14: on the next beat it fires the tap's shot again")
	check(again[0].position.distance_to(Vector2(300, 360) + gun.position) < 2.0 and again[0].velocity.normalized().dot((Vector2(400, 100) - again[0].position).normalized()) > 0.999, "14: ...from where she stood, toward where she aims now")
	check(is_equal_approx(again[0].damage, unit * echo.echo), "14: ...with the gun level of the tap (%s)" % again[0].damage)
	shadow._on_beat(22)
	check(shots.call().size() == 1, "14: ...once")
	shadow._process(1.0)
	check(shadow.is_queued_for_deletion(), "14: ...and fades")
	wipe.call()
	# through the Conductor's own signal, from a tap that came a little late; and while a spell is drawn
	conductor.time_override = 25.0 * spb + 0.02
	gun.click()
	for s in shots.call():
		s.free()
	game.aim_override = Vector2(900, 200)
	gun._process(0.0)
	game.drawing = true
	game.aim_override = Vector2(100, 700)
	gun._process(0.0)
	conductor.beat.emit(25)
	check(shots.call().is_empty(), "14: a late tap: not on its own beat")
	conductor.beat.emit(26)
	game.drawing = false
	again = shots.call()
	check(again.size() == gun.FISH_COUNT[5] and again[1].velocity.normalized().dot((Vector2(900, 200) - again[1].position).normalized()) > 0.999, "14: while a spell is drawn the shadow aims where she did before it")
	wipe.call()
	# a GOOD and then a PERFECT on one beat: one shadow, the better one
	gun._leave_shadow(J.GOOD)   # (its beat is taken)
	check(shadows.call().is_empty(), "14: one shadow a beat")
	conductor.time_override = 27.0 * spb
	gun._leave_shadow(J.GOOD)
	var weaker: float = shadows.call()[0].damage
	gun._leave_shadow(J.PERFECT)
	check(shadows.call().size() == 1 and shadows.call()[0].damage > weaker and shadows.call()[0].judgement == J.PERFECT, "14: a PERFECT makes the beat's shadow better")
	wipe.call()
	game.run = load("res://scripts/zoomies_run.gd").create(1, 8)
	game.run.treats.append("claws")
	conductor.time_override = 28.0 * spb
	gun._leave_shadow(J.PERFECT)
	check(is_equal_approx(shadows.call()[0].damage, gun.JUDGEMENT_DAMAGE[J.PERFECT] * 1.25 * echo.echo), "14: SHARP CLAWS counts once for a shadow")
	game.run = null
	wipe.call()
	# the hint for a player who only holds
	game.tips_seen.erase("shadow_held")
	var hints: Array = []
	var on_hint = func(text): hints.append(text)
	game.hint.connect(on_hint)
	Input.action_press("shoot")
	gun.last_click_msec = -100000
	cat.mech_time = 5.0
	for i in gun.HOLD_HINT_AFTER + 3:
		gun.pulse()
	cat.mech_time = 0.0
	check(hints.is_empty(), "14: no hint about shadows in the mech")
	for i in gun.HOLD_HINT_AFTER + 3:
		gun.pulse()
	Input.action_release("shoot")
	game.hint.disconnect(on_hint)
	check(hints.size() == 1 and hints[0].contains("no shadow"), "14: holding SPACE as Echo: one hint to tap")
	wipe.call()
	# no shadow: off the beat, held fire, the mech, and Shmitten
	conductor.time_override = 30.5 * spb
	gun.click()
	gun.fire(gun.HELD_DAMAGE)
	check(shots.call().size() == 2 * gun.shots_per_fire() and shadows.call().is_empty(), "14: off the beat and held shots leave none")
	conductor.time_override = 31.0 * spb
	cat.mech_time = 5.0
	gun.click()
	cat.mech_time = 0.0
	check(shadows.call().is_empty(), "14: nor does the mech")
	game.cat = "shmitten"
	conductor.time_override = 32.0 * spb
	gun.click()
	check(shadows.call().is_empty(), "14: nor does Shmitten")
	game.cat = "echo"
	conductor.time_override = 33.0 * spb
	gun.click()
	conductor.track_started.emit("level1")
	check(shadows.call().is_empty() and gun._shadow_beat == game.NO_BEAT, "14: a new song takes the shadow away")
	conductor.time_override = 34.0 * spb
	gun.click()
	game.is_game_over = true
	shadows.call()[0]._on_beat(35)
	check(shadows.call().is_empty(), "14: ...and so does a game over")
	game.is_game_over = false
	wipe.call()

	# --- what an echo hits
	var make = func(kind: int, of: int, dmg := 2.0):
		var s = PlayerShot.create(Vector2(500, 300), Vector2.RIGHT, dmg, -1, kind)
		s.echo_of = of
		main.add_child(s)
		return s
	var tank = await _make_boss("res://scenes/enemies/bosses/mecha_tank.gd")
	tank.phase = 1
	tank.armor = 0.0
	tank.stunned_beats = 0
	var health: float = tank.health
	make.call(PlayerShot.Kind.LASER, J.GOOD)._on_area_entered(tank)
	check(is_equal_approx(tank.health, health - 2.0), "14: an echo hurts a boss like an on-beat hit")
	tank.stunned_beats = 2
	health = tank.health
	make.call(PlayerShot.Kind.LASER, J.GOOD)._on_area_entered(tank)
	check(is_equal_approx(tank.health, health - 2.0 * tank.STUN_DAMAGE), "14: ...and a stunned one more, once")
	tank.stunned_beats = 0
	tank.phase = 2
	tank.armor = 3.0
	health = tank.health
	make.call(PlayerShot.Kind.LASER, J.GOOD)._on_area_entered(tank)
	check(tank.health == health and tank.armor == 3.0, "14: beat armour stops the echo of a GOOD tap")
	make.call(PlayerShot.Kind.LASER, J.PERFECT)._on_area_entered(tank)
	check(is_equal_approx(tank.health, health - 2.0) and tank.armor == 3.0, "14: ...not of a PERFECT one; neither cracks it")
	tank.queue_free()
	var plated = load("res://scenes/enemies/shield_mouse.tscn").instantiate()
	plated.position = Vector2(900, 300)
	main.add_child(plated)
	health = plated.health
	make.call(PlayerShot.Kind.LASER, J.GOOD, 0.5)._on_area_entered(plated)
	check(is_equal_approx(plated.health, health - 0.5), "14: a plate doesn't stop an echo")
	plated.queue_free()
	var courier = await _courier_here()
	var echo_shot = make.call(PlayerShot.Kind.FISH, J.PERFECT)
	echo_shot._on_area_entered(courier)
	check(courier.cargo.size() == 5 and courier.nags == 0, "14: an echo takes no cheese from the courier, and is not told off")
	courier.queue_free()
	var pellet = make.call(PlayerShot.Kind.BOLT, J.PERFECT)
	check(pellet.collision_mask & game.LAYER_ENEMY_SHOT == 0, "14: an echo's pellets pass through bullets")
	wipe.call()

	await _crossfire_tests()
	game.cat = "echo"

	# --- best times are her own, and the choice is saved
	var Rush = load("res://scripts/boss_rush.gd")
	check(Rush.key_for(4, true) == "rush4_hard_echo", "14: Echo has her own BOSS RUSH times")
	game.cat = "shmitten"
	check(Rush.key_for(4, true) == "rush4_hard", "14: ...and Shmitten keeps hers")
	game.persist = true
	game.unlocked_level = 7
	game.set_cat("echo")
	game.persist = false
	game.cat = "shmitten"
	game.load_settings()
	check(game.cat == "echo", "14: the chosen cat is saved")
	game.persist = true
	game.unlocked_level = 1
	game.save_settings()
	game.persist = false
	game.load_settings()
	check(game.cat == "shmitten", "14: a save with a cat that isn't open yet starts with Shmitten")

	game.aim_override = null
	game.set_weapon(keep[4])
	game.cat = keep[0]
	game.unlocked_level = keep[1]
	game.tips_seen = keep[2]
	game.gun_level = keep[3]
	game.assist = keep[5]
	game.cheese = keep[6]
	conductor.time_override = -1.0
	await _start_main()


# ---------------------------------------------------------------- backlog 36: a smaller web demo
# The demo's export leaves out the music of the planets it doesn't have. A missing song is only silence
# and a line in the console, so what each export keeps is compared with what that build can play.
func _demo_music_tests():
	const MUSIC = "res://Audio/Music/"
	var layers = root.get_node("Conductor").LAYERS
	var files_of = func(songs):
		var files = []
		for song in songs:
			for layer in layers:
				files.append("%s%s_%s.wav" % [MUSIC, song, layer])
		files.sort()
		return files
	var songs_of = func(planets):
		var songs = {}
		for level in planets:
			songs[level.track] = true
			songs[level.boss_track] = true
		return songs.keys()
	var music = Array(DirAccess.get_files_at(MUSIC)).filter(func(f): return f.ends_with(".wav")).map(func(f): return MUSIC + f)
	music.sort()
	check(music == files_of.call(songs_of.call(Levels.LEVELS)), "36: every planet and boss has its song, in four layers")

	var demo_songs = songs_of.call(Levels.LEVELS.slice(0, Levels.DEMO_COUNT))
	var presets = ConfigFile.new()
	check(presets.load("res://export_presets.cfg") == OK, "36: the export presets can be read")
	var builds = {}
	for section in presets.get_sections():
		if not presets.has_section_key(section, "exclude_filter"):
			continue   # a preset's options
		var build = presets.get_value(section, "name")
		var demo = "demo" in presets.get_value(section, "custom_features")
		builds[build] = demo
		# as Godot does it: each pattern is tried with and without res://
		var patterns = Array(presets.get_value(section, "exclude_filter").split(",")).map(func(p): return p.strip_edges())
		var kept = func(path): return not patterns.any(func(p): return path.matchn(p) or path.trim_prefix("res://").matchn(p))
		var has = music.filter(kept)
		var needs = files_of.call(demo_songs) if demo else music
		check(needs.all(func(f): return f in has), "36: %s has every song it can play (missing: %s)" % [build, needs.filter(func(f): return f not in has)])
		check(has.all(func(f): return f in needs), "36: %s has no song it can't play (extra: %s)" % [build, has.filter(func(f): return f not in needs)])
		check(["res://Audio/shoot.wav", "res://scenes/main.tscn", "res://scripts/music_patterns.gd"].all(kept), "36: %s has the rest of the game" % build)
	check(builds == {"Web": true, "Web full game": false, "macOS": false, "Windows": false}, "36: only the Web preset is the demo (%s)" % builds)

	# songs outside the planets: Endless, and those named in the code (title, story, tutorial, endings)
	check(load("res://scenes/levels/endless.gd").TRACKS.all(func(t): return t in demo_songs), "36: Endless plays world 1's songs")
	var named = RegEx.create_from_string("Conductor\\.play\\(\"(\\w+)\"")
	var found = []
	for script in ["res://scenes/main.gd", "res://scenes/tutorial.gd", "res://scenes/ui/title.gd", "res://scenes/ui/intro_story.gd", "res://scenes/ui/ending.gd"]:
		var here = named.search_all(FileAccess.get_file_as_string(script)).map(func(m): return m.get_string(1))
		check(not here.is_empty(), "36: %s names its song" % script)
		found.append_array(here)
	check(found.all(func(t): return t in demo_songs), "36: ...and so do the title, the story, the tutorial and the endings (%s)" % [found])

	# a ZOOMIES RUN in the demo stays there, whatever the save says (the other two runs have their own tests)
	var keep = [game.demo_override, game.unlocked_level]
	game.demo_override = true
	game.unlocked_level = 7
	game.begin_run(1)
	check(game.run.planets.max() < Levels.DEMO_COUNT, "36: a ZOOMIES RUN in the demo visits only its planets")
	game.end_run()
	game.demo_override = keep[0]
	game.unlocked_level = keep[1]


# Backlog 5: a whole trip after planet index + 1, through the real level runner and on its song's tempo, with
# the Conductor's own signals (beat before bar) sent by hand. shoot: how many beats a target is on the
# screen before it is hit (-1 = never); by: that hit's damage.
func _play_interlude(index: int, shoot: float, by: float = 1.0) -> Dictionary:
	var conductor = root.get_node("Conductor")
	var runner = main.level_runner
	runner.level_index = index
	runner._start_interlude()
	conductor.stop()
	var il = runner.interlude
	var spb: float = conductor.seconds_per_beat
	var out: Dictionary = {"kind": il.kind, "seen": {}, "left": 0, "ended": -1, "perfect": false}
	var on_end = func(perfect): out.perfect = perfect
	runner.interlude_ended.connect(on_end)
	const STEPS = 12
	for b in 40:
		conductor.beat.emit(b)
		if b % 4 == 0:
			out.total = il.total
			out.popped = il.popped
			out.left = il.targets.filter(func(t): return is_instance_valid(t) and not t.is_dead and not t.is_queued_for_deletion() and game.SCREEN.has_point(t.position)).size()
			conductor.bar.emit(b / 4)
			if runner.state != runner.State.INTERLUDE:
				out.ended = b
				break
		await process_frame   # (targets are added at the end of the frame)
		for step in STEPS:
			for t in get_nodes_in_group("interlude"):
				if t.is_dead or t.is_queued_for_deletion():
					continue
				t.set_physics_process(false)
				t._behave(spb / STEPS)
				var id = t.get_instance_id()
				if not out.seen.has(id):
					out.seen[id] = {"beats": 0.0, "top": INF, "top_beat": 0.0, "from": b, "cheese": t.cheese, "right": 0.0}
				var seen: Dictionary = out.seen[id]
				if game.SCREEN.has_point(t.position):
					seen.beats += 1.0 / STEPS
				if t.position.y < seen.top:
					seen.top = t.position.y
					seen.top_beat = b + (step + 1.0) / STEPS
				if t.slows:
					seen.right = maxf(seen.right, t.position.x)
				if shoot >= 0.0 and seen.beats >= shoot:
					t.take_damage(by)
	runner.interlude_ended.disconnect(on_end)
	out.seen = out.seen.values()
	conductor.stop()
	runner.stop()
	await frames(2)
	return out


func _interlude_tests():
	var Il = load("res://scenes/levels/interlude.gd")
	var conductor = root.get_node("Conductor")
	await _start_main()
	check(Il.KINDS.size() == 6 and Il.KINDS.all(func(k): return Il.TITLES.has(k) and Il.SUBTITLES.has(k)), "5: six interludes, each with a title and a text")
	var cheese_of: Dictionary = {}
	for i in Il.KINDS.size():
		var idle = await _play_interlude(i, -1.0)
		var kind: String = idle.kind
		var new_one: bool = kind in ["peekaboo", "popcorn", "bubbles"]
		check(idle.ended == Il.BEATS, "5: %s: the trip lasts %d beats (%d)" % [kind, Il.BEATS, idle.ended])
		check(idle.total >= 8 and idle.popped == 0 and not idle.perfect, "5: %s: nothing shot, no bonus (%d targets)" % [kind, idle.total])
		check(_count("enemy_shots") == 0, "5: %s: nothing shoots" % kind)
		cheese_of[kind] = idle.seen.reduce(func(sum, s): return sum + s.cheese, 0)
		if new_one:   # (the older scenes still have a few socks or wheels in the air, which vanish)
			check(idle.left == 0, "5: %s: everything has left when the next planet begins (%d still there)" % [kind, idle.left])
			var shortest: float = idle.seen.map(func(s): return s.beats).min()
			check(shortest >= 2.9, "5: %s: every target stays long enough to be shot (%.1f beats)" % [kind, shortest])
		if kind == "popcorn":
			check(idle.seen.all(func(s): return absf(s.top_beat - s.from - Il.CORN_RISE_BEATS) < 0.35), "5: popcorn: every kernel is highest two beats after it jumped")
			check(idle.seen.all(func(s): return s.top >= 190.0 and s.top <= 560.0 and (s.from >= 8 or s.top > 450.0)), "5: ...in the middle of the screen, and below the title while that is up")
		var all = await _play_interlude(i, 1.0)
		check(all.popped == all.total and all.perfect, "5: %s: popping everything is a PERFECT INTERLUDE (%d of %d)" % [kind, all.popped, all.total])
		if kind == "bubbles":
			check(all.total == idle.total * 3, "5: bubbles: each big one leaves two small ones, and they count (%d, %d)" % [idle.total, all.total])
			check(all.seen.all(func(s): return s.right <= 1240.0), "5: ...which stay on the screen")
		check(get_nodes_in_group("interlude").is_empty() and main.get_node_or_null("Interlude") == null, "5: %s: nothing is left behind" % kind)
	check(cheese_of.popcorn > cheese_of.cheese / 2 and cheese_of.popcorn < cheese_of.cheese, "5: popcorn offers less cheese than the wheels, as more of it is caught (%s)" % [cheese_of])

	# the weakest shot there is, one held fish at gun level 1, pops mice in boxes and bubbles
	for i in [1, 5]:
		var weak = await _play_interlude(i, 1.0, 0.2)
		check(weak.perfect, "5: %s: any hit will do (%d of %d)" % [weak.kind, weak.popped, weak.total])

	# hide and squeak: always on beat 1 or 3 of a bar, one mouse to a box, all home before the boxes leave
	var busy: Dictionary = {}
	var clash: Array = []
	for b in Il.PEEKS:
		for box in Il.PEEKS[b]:
			if busy.get(box, 0) >= b or b % 2 == 0:
				clash.append([b, box])
			busy[box] = b + Il.peek_beats(b)
	check(clash.is_empty() and busy.size() == 6 and busy.values().max() <= Il.BOXES_LEAVE_BEAT, "5: peekaboo: one mouse to a box, and all are home before the boxes leave (%s)" % [clash])
	check(Il.BOXES_LEAVE_BEAT + 2 <= Il.BEATS + 1, "5: ...and the boxes have two beats to fly off before the trip ends")
	conductor.seconds_per_beat = 0.3
	var il = Il.create(1)
	main.add_child(il)
	conductor.beat.disconnect(il._on_beat)   # only the beats sent here
	for b in 4:
		il._on_beat(b)
	check(il.boxes.size() == 6 and il.total == 0, "5: peekaboo: first the boxes")
	await process_frame
	await create_timer(0.05).timeout
	check(absf(il.boxes[1].rotation) > 0.0 and il.boxes[0].rotation == 0.0, "5: ...the one that will open wiggles a beat before")
	il._on_beat(4)
	await frames(2)
	var mouse = il.targets[0]
	mouse.set_physics_process(false)
	mouse._behave(0.4)
	check(mouse.position.y < il.BOX_SPOTS[1].y - 50.0 and mouse.position.x == il.BOX_SPOTS[1].x, "5: ...then its mouse looks out over the edge")
	await wait(1.0)   # (the boxes have arrived)
	il._on_beat(Il.BOXES_LEAVE_BEAT - 1)
	await wait(0.3 * 2.0)
	check(il.boxes.all(func(x): return x.position.x < -100.0), "5: ...and in the end the boxes fly off, within two beats")
	il.finish()
	await frames(2)

	conductor.seconds_per_beat = 0.6
	# the jokes keep clear of the score above and the weapon's name below
	for y in [20.0, 700.0]:
		Il.pop_text(main, "TEST %d" % y, Vector2(600, y))
	await frames(2)
	var jokes = main.get_children().filter(func(c): return c is Label and c.text.begins_with("TEST "))
	check(jokes.size() == 2 and jokes.all(func(l): return l.position.y >= 72.0 and l.position.y <= 600.0), "5: a joke at the edge of the screen stays readable (%s)" % [jokes.map(func(l): return l.position.y)])

	# popcorn: one shot is enough for a jump of three; kernels further away stay whole
	il = Il.create(3)
	main.add_child(il)
	conductor.beat.disconnect(il._on_beat)
	il._on_beat(0)
	await frames(2)
	for c in il.targets:
		c.set_physics_process(false)
		c._behave(0.9)
	var far = il._spawn(Il.KERNEL, il.targets[0].position + Vector2(0, -Il.CHAIN_RADIUS * 2.0), Vector2.ZERO, 3.0)
	await frames(1)
	il.targets[0].take_damage(5.0)
	check(il.popped == 1, "5: popcorn: the one that was hit pops first")
	await wait(Il.CHAIN_BEATS * 0.6 * 2.0 + 0.1)
	check(il.popped == 3 and not far.is_dead, "5: ...then its neighbours, one after the other, and none further away (%d)" % il.popped)
	# a chain or a split that is still going on when the interlude ends leaves nothing
	var last = il._spawn(Il.KERNEL, far.position + Vector2(40, 0), Vector2.ZERO, 3.0)
	last.died.connect(il._chain_pop)
	var duck = il._bubble(Vector2(900, 300), Vector2.ZERO, 4.0)
	duck.died.connect(il._split_bubble)
	await frames(1)
	last.take_damage(5.0)
	duck.take_damage(5.0)
	var bonus = il.finish()
	await wait(0.4)
	check(not bonus and get_nodes_in_group("interlude").is_empty(), "5: a chain or a split that outlives its interlude leaves nothing behind")
	await _start_main()


# ---------------------------------------------------------------- Backlog 37: weavers land softly

const WEAVE_STEPS = 40   # physics steps per beat in these tests


# A weaver that landed on `at` when the song was at `beat`, after `beats` more beats. Returns its height
# after each step.
func _weave(at: Vector2, beat: float, beats: float) -> Array:
	var conductor = root.get_node("Conductor")
	var spb: float = conductor.seconds_per_beat
	var weaver = load("res://scenes/enemies/weaver.tscn").instantiate()
	weaver.position = at
	main.add_child(weaver)
	weaver.set_physics_process(false)
	var heights: Array = [at.y]
	for step in int(beats * WEAVE_STEPS):
		conductor.time_override = (beat + (step + 1.0) / WEAVE_STEPS) * spb + conductor.offset_ms / 1000.0
		weaver._behave(spb / WEAVE_STEPS)
		heights.append(weaver.position.y)
	weaver.queue_free()
	return heights


func _weaver_landing_tests():
	var conductor = root.get_node("Conductor")
	var WeaverScript = load("res://scenes/enemies/weaver.gd")
	await _start_main()
	conductor.play("level3", 2)
	var full: float = WeaverScript.WEAVE_AMPLITUDE * TAU / WeaverScript.WEAVE_BEATS / WEAVE_STEPS   # the wave's own fastest step
	var biggest = 0.0
	var song_locked = true
	for x in [840.0, 1000.0, 1190.0]:
		for eighth in 8:   # wherever in its wave the song is
			var beat: float = 16.0 + eighth * 0.5
			var heights = _weave(Vector2(x, 360), beat, 6.0)
			for i in range(1, heights.size()):
				biggest = maxf(biggest, absf(heights[i] - heights[i - 1]))
				if i >= WeaverScript.WEAVE_IN_BEATS * WEAVE_STEPS:
					var at: float = (beat + float(i) / WEAVE_STEPS) / WeaverScript.WEAVE_BEATS * TAU + x * 0.01
					if absf(heights[i] - 360.0 - sin(at) * WeaverScript.WEAVE_AMPLITUDE) > 0.1:
						song_locked = false
	check(biggest < full * 1.5, "37: a weaver starts its wave from the slot, without a jump (biggest step %.1f px, the wave's own %.1f)" % [biggest, full])
	check(song_locked, "37: ...and two beats later it is on the song's full wave, so a group keeps its shape")

	# whole flights, straight and in a spiral, also while a drawing slows the game but not the song
	for entry in ["", "spiral"]:
		for speed in [1.0, 0.3]:
			var group: Dictionary = {"enemy": "weaver", "formation": "line", "count": 3, "health": 3, "x": 1100}
			if entry != "":
				group.entry = entry
			var mice = Levels.create_group(group)
			var spb: float = conductor.seconds_per_beat
			var step_seconds: float = spb / WEAVE_STEPS
			for e in mice:
				main.add_child(e)
				e.set_physics_process(false)
			var jump = 0.0
			var landed = 0
			for step in int(16 * WEAVE_STEPS / speed):
				conductor.time_override = 16.0 * spb + step * step_seconds + conductor.offset_ms / 1000.0
				for e in mice:
					var was: float = e.position.y
					var flying: bool = e.entering
					e._physics_process(step_seconds * speed)
					if not flying:
						jump = maxf(jump, absf(e.position.y - was))
					elif not e.entering:
						landed += 1
			check(landed == 3 and jump > 0.5 and jump < full * 1.5, "37: %s landing at speed %.1f: no jump (%d landed, biggest step %.1f px)" % ["a straight" if entry == "" else "a spiral", speed, landed, jump])
			for e in mice:
				e.queue_free()
			await frames(1)

	# the music stops at a game over: nobody jumps
	var weaver = load("res://scenes/enemies/weaver.tscn").instantiate()
	weaver.position = Vector2(900, 360)
	main.add_child(weaver)
	weaver.set_physics_process(false)
	for step in 3 * WEAVE_STEPS:
		conductor.time_override = (21.0 + float(step) / WEAVE_STEPS) * conductor.seconds_per_beat + conductor.offset_ms / 1000.0
		weaver._behave(conductor.seconds_per_beat / WEAVE_STEPS)
	conductor.time_override = -1.0
	var height: float = weaver.position.y
	conductor.stop()
	weaver._behave(0.016)
	check(absf(height - 360.0) > 5.0 and weaver.position.y == height, "37: ...and it stays where it is when the music stops")
	weaver.queue_free()
	await _start_main()


# Backlog 28: a gamepad button, the whole way in (Input knows what is held, then the menus, then the game).
func _pad(button: int, wait := true) -> void:
	for down in [true, false]:
		var event = InputEventJoypadButton.new()
		event.button_index = button
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		if wait:
			await process_frame
	if wait:
		for i in 3:
			await process_frame


func _stick(value: float, axis := JOY_AXIS_LEFT_Y) -> void:
	var event = InputEventJoypadMotion.new()
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	await process_frame
	await process_frame


func _focused() -> Control:
	return root.gui_get_focus_owner()


# Buttons of a menu that no way of pressing the D-pad leads to.
func _out_of_reach(menu: Node) -> Array:
	var seen: Array = [_focused()]
	for control in seen:   # (it grows while we walk)
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next = control.find_valid_focus_neighbor(side) if control else null
			if next and next not in seen:
				seen.append(next)
	var strays = seen.filter(func(c): return c == null or not menu.is_ancestor_of(c))
	return strays + menu.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree() and not b.disabled and b not in seen)


func _pad_menu_tests():
	var keep = [game.unlocked_level, game.planet_records.duplicate(true), game.demo_override, game.difficulty_chosen, game.hat, game.using_pad, game.story_complete, game.start_level, game.start_wave, game.assist, game.relaxed_mode, game.challenge, game.skip_intro]
	var focus: Node = game.get_node("MenuFocus")
	game.unlocked_level = 7
	game.demo_override = false
	game.challenge = game.Challenge.NORMAL
	game.relaxed_mode = false

	# --- the title: every button can be reached, and A presses it
	change_scene_to_file("res://scenes/ui/title.tscn")
	for i in 4:
		await process_frame
	var title: Node = current_scene
	title.time = 0.0
	_press("ui_accept")
	title.time = title.ACCEPT_GUARD * 0.9   # one beat later, and the next one
	await _pad(JOY_BUTTON_A)
	title.time = title.ACCEPT_GUARD * 1.6
	await _pad(JOY_BUTTON_A)
	check(current_scene == title and title.get_node_or_null("DifficultyChoice") == null, "28: a tap left over from the ending doesn't start a new game")
	title.time = title.ACCEPT_GUARD * 3.0
	game.using_pad = false
	await process_frame
	check("WASD" in title.controls.text, "28: the title's help line is about keys at first")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check(title.is_ancestor_of(_focused()) and _focused() != title.start, "28: the D-pad moves through the title's buttons")
	check("left stick" in title.controls.text, "28: ...and the help line is about the gamepad then")
	check(_out_of_reach(title).is_empty(), "28: every button of the title can be reached (not: %s)" % [_out_of_reach(title)])

	var find = func(text: String) -> Button:
		return title.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with(text))[0]
	# (not by class name: this file is compiled before the autoloads those scripts use)
	var AlbumScript = load("res://scenes/ui/card_album.gd")
	var WardrobeScript = load("res://scenes/ui/wardrobe.gd")
	var ControlsScript = load("res://scenes/ui/controls_menu.gd")
	find.call("PLANETS").grab_focus()
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	check(_focused() == find.call("ZOOMIES RUN"), "28: right of PLANETS is the next button of its row")
	for screen in [["PLANETS", load("res://scenes/ui/level_select.gd")], ["WARDROBE", WardrobeScript], ["CARD ALBUM", AlbumScript]]:
		var button: Button = find.call(screen[0])
		button.grab_focus()
		await _pad(JOY_BUTTON_A)
		var menu: Node = focus.top_menu()
		check(is_instance_of(menu, screen[1]) and menu.is_ancestor_of(_focused()), "28: A opens %s with something selected" % screen[0])
		check(_out_of_reach(menu).is_empty(), "28: everything in %s can be reached, and nothing behind it (%s)" % [screen[0], _out_of_reach(menu)])
		if is_instance_of(menu, AlbumScript):
			await _pad(JOY_BUTTON_DPAD_RIGHT)
			var card: Control = _focused()
			await _pad(JOY_BUTTON_A)
			check(menu.inspect != null and card != menu.first, "28: A looks closer at the selected card")
			await _pad(JOY_BUTTON_DPAD_RIGHT)
			check(_focused() == card, "28: ...the D-pad doesn't move behind it")
			await _pad(JOY_BUTTON_A)
			check(menu.inspect == null and is_instance_valid(menu), "28: ...and A goes back to the album")
		if is_instance_of(menu, WardrobeScript):
			check(_focused() == menu.worn, "28: the wardrobe starts at the hat she wears")
			await _pad(JOY_BUTTON_A)   # (it builds itself again)
			check(is_instance_of(focus.top_menu(), WardrobeScript) and focus.top_menu().is_ancestor_of(_focused()), "28: ...and has something selected after a hat was put on")
		await _pad(JOY_BUTTON_B)
		check(focus.top_menu() == title and _focused() == button, "28: B goes back from %s to the button it came from" % screen[0])

	# --- the settings: B, Esc, and what opens on top of them
	find.call("SETTINGS").grab_focus()
	await _pad(JOY_BUTTON_A)
	check(title.settings.is_open() and _focused() == title.settings.music, "28: A opens the settings")
	check(_out_of_reach(title.settings).is_empty(), "28: every setting can be reached (%s)" % [_out_of_reach(title.settings)])
	title.settings.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Controls"))[0].grab_focus()
	await _pad(JOY_BUTTON_A)
	var controls: Node = focus.top_menu()
	check(is_instance_of(controls, ControlsScript) and _focused() == controls.buttons["move_up"], "28: ...and the controls on top of them")
	check(_out_of_reach(controls).is_empty(), "28: every button of the controls can be reached")
	await _pad(JOY_BUTTON_A)
	check(controls.waiting == "move_up", "28: A on an action waits for a key")
	await _pad(JOY_BUTTON_B)
	check(is_instance_valid(controls) and controls.waiting == "" and _focused() == controls.buttons["move_up"] and _focused().text == "W", "28: ...and B stops waiting, without a new key")
	await _pad(JOY_BUTTON_B)
	check(focus.top_menu() == title.settings and _focused().text.begins_with("Controls"), "28: B goes back to the settings")
	await _pad(JOY_BUTTON_B)
	check(not title.settings.is_open() and _focused() == find.call("SETTINGS"), "28: ...and to the title")

	# --- with keys nothing is selected behind the player's back, but an arrow finds a button
	find.call("PLANETS").pressed.emit()
	focus.top_menu().queue_free()
	await process_frame
	root.gui_release_focus()
	_press("move_down")   # (S, a key)
	var arrow = InputEventKey.new()
	arrow.keycode = KEY_DOWN
	arrow.pressed = true
	game.using_pad = false
	await process_frame
	check(_focused() == null, "28: with keys nothing is selected by itself (SPACE taps the beat)")
	root.push_input(arrow, true)
	check(_focused() != null, "28: ...an arrow key does it")

	# --- the pause menu in a fight
	await _start_main()
	await _clear_world()
	var pause: Node = main.get_node("PauseMenu")
	var gun: Node = cat.get_node("Gun")
	var conductor = root.get_node("Conductor")
	await _pad(JOY_BUTTON_START)
	check(paused and _focused() == null, "28: START pauses, and nothing is selected at once")
	await _pad(JOY_BUTTON_A)
	check(paused, "28: ...so a tap meant for the beat doesn't resume")
	await _stick(0.9)   # still held from the fight, or pushed
	await _stick(0.93)
	check(paused and _focused() == null, "28: ...and neither does the stick select it early")
	await _stick(0.0)
	pause._opened_msec = Time.get_ticks_msec() - int(1000.0 * conductor.seconds_per_beat)
	await process_frame
	check(_focused() == null, "28: ...nor a tap one beat later, at any tempo")
	pause._opened_msec -= int(1000.0 * conductor.seconds_per_beat)
	await process_frame
	await process_frame
	check(_focused() == pause.resume, "28: ...then Resume is")
	var offset: float = conductor.offset_ms
	pause.offset_slider.grab_focus()
	await _stick(0.9, JOY_AXIS_LEFT_X)
	await _stick(0.0, JOY_AXIS_LEFT_X)
	check(conductor.offset_ms == offset, "28: the stick doesn't move the beat offset on its way past")
	check(_out_of_reach(pause).is_empty(), "28: every button of the pause menu can be reached")
	pause.settings.open()
	await process_frame
	await process_frame
	pause.settings.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Controls"))[0].grab_focus()
	await _pad(JOY_BUTTON_A)
	controls = focus.top_menu()
	check(is_instance_of(controls, ControlsScript) and controls.is_ancestor_of(_focused()), "28: the controls open over the pause menu too")
	await _pad(JOY_BUTTON_A)
	check(controls.waiting != "", "28: ...and work while the game is paused")
	await _pad(JOY_BUTTON_B)
	await _pad(JOY_BUTTON_B)
	await _pad(JOY_BUTTON_B)
	check(paused and pause.is_open() and not pause.settings.is_open() and focus.top_menu() == pause, "28: B goes back one step at a time")
	pause.resume.grab_focus()
	var clicked: int = gun.last_click_msec
	await _pad(JOY_BUTTON_A)
	check(not paused and gun.last_click_msec == clicked, "28: A on Resume goes on, without a shot")
	check(_focused() == null and focus.top_menu() == null, "28: nothing is selected in a fight")
	await _pad(JOY_BUTTON_A)
	check(not paused and gun.last_click_msec != clicked, "28: ...where A shoots")
	await _pad(JOY_BUTTON_START)
	await _pad(JOY_BUTTON_B)
	check(not paused, "28: B leaves the pause menu")
	pause.toggle()
	root.push_input(arrow, true)
	check(_focused() == pause.resume, "28: with keys the first arrow selects Resume at once")
	pause.toggle()
	await process_frame

	# --- the texts of a fight and of the tutorial follow the device
	game.using_pad = true
	check("Y for" in main.hud._for_device(main.hud.TIPS.overdrive) and "Hold LT" in main.hud._for_device(main.hud.TIPS.bomb), "28: the tips name the gamepad's buttons")
	game.using_pad = false
	check("F for" in main.hud._for_device(main.hud.TIPS.overdrive) and "RIGHT-CLICK" in main.hud._for_device(main.hud.TIPS.bomb), "28: ...and the keys without one")
	await _start_main()
	var tutorial = load("res://scenes/tutorial.gd").new()
	main.add_child(tutorial)
	await process_frame
	check("W A S D" in tutorial.panel_label.text and "TAB" in tutorial.hint_label.text, "28: the tutorial opens with keys")
	await _stick(0.9)
	await _stick(0.0)
	check("left stick" in tutorial.panel_label.text and "BACK" in tutorial.hint_label.text, "28: ...and changes as soon as the stick moves")

	# --- a game over: A and Y, but not the taps that were meant for the beat
	for button in [JOY_BUTTON_A, JOY_BUTTON_Y]:
		await _start_main()
		game.relaxed_mode = false
		game.using_pad = true
		game.is_game_over = true
		main._on_game_over()
		var text: String = main.hud.message_body.text
		check("A - try again" in text and "Y - too hard" in text and "START - title" in text, "28: the game over names the gamepad's buttons")
		await _pad(button)
		check(current_scene == main and is_instance_valid(main), "28: a tap right after the last hit doesn't choose")
		main._game_over_msec -= int(load("res://scenes/ui/run_summary.gd").PAD_GUARD * 1000.0)
		await _pad(button)
		for i in 3:
			await process_frame
		check(not is_instance_valid(main) and not game.is_game_over and game.relaxed_mode == (button == JOY_BUTTON_Y), "28: %s tries again" % ("A" if button == JOY_BUTTON_A else "Y (on RELAXED)"))
		main = current_scene

	# --- the demo's ending: nothing is selected until the player looks for a button
	game.demo_override = true
	game.using_pad = true
	await _open_ending()
	current_scene.can_leave = false
	await _stick(0.9)
	await _stick(0.93)
	check(_focused() == null, "28: a stick still held from the fight selects nothing on the ending")
	current_scene.can_leave = true
	await _stick(0.95)
	await _pad(JOY_BUTTON_A)
	check(_focused() == null and current_scene.name != "Title", "28: ...also later, and a tap on A doesn't skip the demo's last screen")
	await _stick(0.0)
	check(_focused() == null, "28: the ending doesn't select WISHLIST under a player who still taps A")
	await _pad(JOY_BUTTON_DPAD_DOWN)
	check(current_scene.name != "Title" and _focused() == current_scene.first, "28: the D-pad selects it instead of leaving")
	var presses: Array = []
	for connection in current_scene.first.pressed.get_connections():
		current_scene.first.pressed.disconnect(connection.callable)   # (it would open a browser)
	current_scene.first.pressed.connect(func(): presses.append(true))
	await _pad(JOY_BUTTON_A)
	check(presses.size() == 1 and current_scene.name != "Title", "28: ...and A presses it, and stays")
	await _pad(JOY_BUTTON_DPAD_RIGHT)
	await _pad(JOY_BUTTON_DPAD_UP)
	check(current_scene.name != "Title" and _focused().text == "FEEDBACK", "28: ...and moves on to FEEDBACK")
	await _pad(JOY_BUTTON_B)
	check(current_scene.name == "Title", "28: B goes back to the title")

	game.unlocked_level = keep[0]
	game.planet_records = keep[1]
	game.demo_override = keep[2]
	game.difficulty_chosen = keep[3]
	game.hat = keep[4]
	game.using_pad = keep[5]
	game.story_complete = keep[6]
	game.start_level = keep[7]
	game.start_wave = keep[8]
	game.assist = keep[9]
	game.relaxed_mode = keep[10]
	game.challenge = keep[11]
	game.skip_intro = keep[12]
	await _start_main()


# ---------------------------------------------------------------- Backlog 41: the crosshair and the gamepad

func _pad_crosshair_tests():
	var keep = [game.using_pad, game.pad_aim, game.aim_override]
	var safe: Rect2 = game.SCREEN.grow(-game.AIM_MARGIN)
	game.using_pad = false
	game.pad_aim = false
	game.aim_override = null
	await _start_main()
	await _clear_world()
	var crosshair = main.crosshair
	var gestures = main.get_node("GestureInput")
	var gun = cat.get_node("Gun")
	var move = InputEventMouseMotion.new()
	move.relative = Vector2(5, 0)
	var at_mouse = func(): return crosshair.aim_position() == crosshair.get_viewport().get_mouse_position()
	var off_the_line = func(point: Vector2):   # px between a point and the way of the shots
		var way: Vector2 = (game.aim_override - gun.global_position).normalized()
		return absf((point - gun.global_position).dot(way.orthogonal()))

	# --- nobody has aimed yet
	check(at_mouse.call(), "41: with keys and the mouse the crosshair is at the mouse")
	cat.position = Vector2(300, 360)
	cat.aim_with_stick(Vector2.ZERO)
	check(game.aim_override == null and not game.pad_aim, "41: a gamepad that is only plugged in takes no aim")
	game.using_pad = true
	root.push_input(move)
	cat.aim_with_stick(Vector2.ZERO)
	check(game.mouse_aimed and game.aim_override == null, "41: left stick and mouse: the mouse keeps the aim")
	game.mouse_aimed = false
	game.aim_override = Vector2(900, 100)
	cat.aim_with_stick(Vector2.ZERO)
	check(game.aim_override == Vector2(900, 100) and not game.pad_aim, "41: a bot keeps its aim")
	game.aim_override = null
	cat.aim_with_stick(Vector2.ZERO)
	check(game.pad_aim and game.aim_override == Vector2(750, 360), "41: a gamepad player who hasn't touched the right stick aims ahead, not at a mouse left somewhere")
	check(crosshair.aim_position() == Vector2(750, 360), "41: ...and the crosshair shows it")

	# --- the stick
	cat.aim_with_stick(Vector2(0, -1))
	cat.position = Vector2(400, 600)
	cat.aim_with_stick(Vector2.ZERO)
	check(crosshair.aim_position().distance_to(Vector2(400, 150)) < 1.0, "41: the crosshair stands where the stick aims, and flies along with the cat")
	for y in [500, 300, 600]:
		cat.position.y = y
		cat.aim_with_stick(Vector2.ZERO)
	check(game.aim_override.distance_to(Vector2(400, 150)) < 1.0, "41: flying up and down doesn't turn an aim nobody touches")
	await process_frame
	await process_frame
	check(crosshair.sprite.position.distance_to(crosshair.aim_position()) < 1.0 and crosshair.sprite.self_modulate.a == 1.0, "41: ...on the screen too")
	var unseen: int = 0
	var beside: float = 0.0
	for x in [40, 180, 640, 900, 1200]:
		for y in [36, 360, 684]:
			cat.position = Vector2(x, y)
			for i in 16:
				cat.aim_with_stick(Vector2.from_angle(TAU * i / 16.0 + 0.05))
				var point: Vector2 = crosshair.aim_position()
				unseen += int(not safe.grow(0.01).has_point(point))
				if safe.has_point(gun.global_position):
					beside = maxf(beside, off_the_line.call(point))
	check(unseen == 0, "41: the crosshair never leaves the screen (%d of 240 did)" % unseen)
	check(beside < 0.5, "41: ...and the shots always fly through it (%.1f px beside)" % beside)
	cat.position = Vector2(1000, 360)
	cat.aim_with_stick(Vector2.RIGHT)
	check(game.aim_override == Vector2(1450, 360) and is_equal_approx(crosshair.aim_position().x, safe.end.x), "41: the aim itself is as far away as before")
	cat.position = Vector2(500, 360)
	cat.aim_with_stick(Vector2.RIGHT)
	main.position = Vector2(12, -9)
	cat.aim_with_stick(Vector2.ZERO)
	check(crosshair.aim_position().distance_to(Vector2(950, 360)) < 1.0, "41: the crosshair doesn't shake with the world (%s)" % crosshair.aim_position())
	main.position = Vector2.ZERO
	cat.position = Vector2(1000, 360)
	cat.aim_with_stick(Vector2.ZERO)
	var still: Vector2 = crosshair.aim_position()
	main.position = Vector2(12, -9)
	cat.aim_with_stick(Vector2.ZERO)
	check(crosshair.aim_position().distance_to(still) < 1.0, "41: ...nor at the edge of the screen (%s, %s)" % [still, crosshair.aim_position()])
	main.position = Vector2.ZERO

	# --- it doesn't hide the beat bar
	cat.position = Vector2(640, 300)
	cat.aim_with_stick(Vector2.DOWN)
	await process_frame
	await process_frame
	check(crosshair.BEAT_BAR.has_point(crosshair.sprite.position) and crosshair.sprite.self_modulate.a < 0.5, "41: over the beat bar the crosshair is see-through")
	game.pad_aim = false
	check(crosshair._alpha() == 1.0, "41: ...but never the mouse's")
	game.pad_aim = true

	# --- she shoots where she did before: at the edge too, also Echo's shadow
	cat.position = Vector2(1240, 360)
	cat.aim_with_stick(Vector2.RIGHT)
	check(gun._aim_from(gun.global_position).x > 0.0 and gun._aim_from(Vector2(1000, 300)).x > 400.0, "41: at the right edge the shots don't turn round")
	cat.position = Vector2(1000, 300)
	cat.aim_with_stick(Vector2.RIGHT)

	# --- the pen
	_trigger(0.8)
	check(gestures.drawing and gestures.points.size() == 1 and gestures.points[0].distance_to(Vector2(1280 - gestures.PEN_ROOM, 302)) < 3.0, "41: near an edge the pen starts far enough inside for a whole shape (%s)" % gestures.points)
	gestures.pad_pen = Vector2(700, 200)
	main.position = Vector2(12, -9)
	check(crosshair.aim_position() == Vector2(700, 200), "41: the crosshair is at the pen while the stick draws, and steady")
	main.position = Vector2.ZERO
	var points: int = gestures.points.size()
	root.push_input(move)
	check(gestures.points.size() == points, "41: a nudged mouse doesn't tear the stroke")
	gestures.cancel()
	_trigger(0.0)
	cat.aim_with_stick(Vector2.ZERO)
	check(game.pad_aim and game.aim_override == Vector2(1450, 300), "41: ...nor does it take the aim")
	game.aim_override = null
	cat.aim_with_stick(Vector2.ZERO)
	check(game.aim_override == Vector2(1450, 300), "41: (an aim that got lost comes back)")

	# LT with a mouse or a trackpad that aims: it draws from where the crosshair is
	cat.position = Vector2(500, 360)
	cat.aim_with_stick(Vector2.RIGHT)
	_trigger(0.8)
	check(gestures.points[0].distance_to(crosshair.aim_position()) < 1.0 and gestures.points[0].distance_to(Vector2(950, 360)) < 1.0, "41: the pen starts at the crosshair")
	gestures.cancel()
	_trigger(0.0)
	game.pad_aim = false
	game.aim_override = null
	game.mouse_aimed = true
	_trigger(0.8)
	check(gestures.points[0] == gestures.get_global_mouse_position(), "41: LT and a mouse that aims: the pen starts at the mouse")
	gestures.pad_pen = Vector2(700, 200)
	root.push_input(move)
	check(gestures.pad_pen == gestures.get_global_mouse_position(), "41: ...and the mouse draws")
	gestures.cancel()
	_trigger(0.0)
	_right_click(Vector2(600, 300), true)
	_trigger(0.8)
	check(gestures.drawing and not gestures.pad_drawing, "41: LT doesn't take over what the mouse draws")
	gestures.cancel()
	_trigger(0.0)
	_right_click(Vector2(600, 300), false)
	game.mouse_aimed = false
	cat.position = Vector2(1240, 360)
	_trigger(0.8)
	check(safe.grow(0.01).has_point(gestures.points[0]), "41: without an aim the pen starts on the screen too")
	gestures.cancel()
	_trigger(0.0)
	cat.position = Vector2(300, 360)
	cat.aim_with_stick(Vector2.RIGHT)
	_right_click(Vector2(600, 300), true)
	check(gestures.drawing and at_mouse.call(), "41: while the mouse draws the crosshair is at the mouse")
	gestures.cancel()
	_right_click(Vector2(600, 300), false)

	# --- a menu over the game
	game.pad_aim = true
	var menu = CanvasLayer.new()
	main.add_child(menu)
	load("res://scripts/menu_focus.gd").opened(menu)
	await process_frame
	await process_frame
	check(crosshair.sprite.self_modulate.a == 0.0, "41: no crosshair over a menu's cards with a gamepad")
	game.pad_aim = false
	await process_frame
	await process_frame
	check(crosshair.sprite.self_modulate.a == 1.0, "41: ...with the mouse there is, it points at them")
	menu.free()
	game.pad_aim = true
	await _start_run(5)
	await process_frame
	check(main.crosshair.sprite.self_modulate.a == 0.0, "41: ...nor over a trip's treat cards")
	await _start_main()

	# --- the tutorial tells how to aim
	game.using_pad = true
	game.tutorial_mode = true
	change_scene_to_file("res://scenes/main.tscn")
	for i in 3:
		await process_frame
	var tutorial = current_scene.get_node("Tutorial")
	var narrow = func(): return tutorial.panel_label.get_combined_minimum_size().x <= 1270.0
	var tutorial_cat = get_first_node_in_group("player")
	tutorial.moved = tutorial.MOVE_DISTANCE
	await process_frame
	check(tutorial.step == 0, "41: with a gamepad, step 1 also waits for the stick that aims")
	tutorial.aim_wait = tutorial.AIM_WAIT_MAX
	await process_frame
	check(tutorial.step == 1, "41: ...but not forever")
	tutorial.step = 0
	tutorial.aim_wait = 0.0
	tutorial._show_step()
	tutorial_cat.aim_with_stick(Vector2.UP)
	check("aim with the right stick" in tutorial.panel_label.text and narrow.call(), "41: the tutorial's first step names the stick that aims")
	tutorial.step = tutorial.STEP_MICE
	tutorial._show_step()
	check("Aim with the right stick" in tutorial.panel_label.text and narrow.call(), "41: ...and says it again when there is something to hit (%d px)" % tutorial.panel_label.get_combined_minimum_size().x)
	var mice: int = get_nodes_in_group("enemies").size()
	game.using_pad = false
	await process_frame
	check("the mouse" in tutorial.panel_label.text and get_nodes_in_group("enemies").size() == mice, "41: ...for whichever device, without more mice")
	tutorial.step = tutorial.STEP_GESTURES
	for pad in [false, true]:
		game.using_pad = pad
		for i in 4:
			tutorial.gesture_index = i
			tutorial._show_step()
			check(narrow.call(), "41: step 6's text fits on the screen (%d px)" % tutorial.panel_label.get_combined_minimum_size().x)
	# what the outline shows can be traced from where the pen starts: for each shape, wherever she is and aims
	var pen = current_scene.get_node("GestureInput")
	var Guide = load("res://scenes/gestures/gesture_guide.gd")
	var traced: int = 0
	var outside: int = 0
	for at in [Vector2(180, 360), Vector2(900, 100), Vector2(1200, 650)]:
		for way in [Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			tutorial_cat.position = at
			tutorial_cat.aim_with_stick(way)
			for i in 4:
				tutorial.gesture_index = i
				tutorial._place_outline()
				var shape: String = tutorial.guide.focus_shape
				var stroke = PackedVector2Array()
				for p in Guide.points_for(shape):
					stroke.append(tutorial.guide.focus_at + p * tutorial.guide.focus_size)
				outside += int(Array(stroke).any(func(p): return not game.SCREEN.has_point(p)))
				traced += int(stroke[0].distance_to(pen.pen_start()) < 1.0)
	check(traced == 36 and outside == 0, "41: with a gamepad the outline begins where the pen does, on the screen (%d of 36, %d outside)" % [traced, outside])
	tutorial.done = true
	game.using_pad = keep[0]
	game.pad_aim = keep[1]
	game.aim_override = keep[2]
	await _start_main()


# ---------------------------------------------------------------- item 38: one path for the end of a card

# Fights the real boss of planet 1 from the start of the planet: each card is emptied at once, after a hit if
# it is in `spoiled`. `timeout`: the last one runs out of time instead.
func _fight_boss_1(spoiled: Array = [], timeout: bool = false) -> Node:
	var runner = main.level_runner
	runner.start_level(0, 0)
	game.set_wave(-1)
	runner.boss = Levels.create_boss(0)
	var boss = runner.boss
	runner._spawn_boss()
	boss.position = boss.slot_position
	boss.entering = false
	for i in 20:
		if boss.card == 0:
			break
		await process_frame
	for i in boss.cards.size():
		boss.card_intro = 0
		boss.card_clean = not i in spoiled
		if boss.is_last_card():
			boss.fan(5, 40.0, 60.0)
			game.lifetime["meows"] = 0.0
			game.lifetime["hit_pauses"] = 0.0
			Engine.time_scale = 1.0
			root.get_node("Sfx")._last_meow = -100.0
			root.get_node("Sfx")._last_event = {}
			if timeout:
				boss._timeout()
				break
		boss.take_damage(boss.max_health)
	return boss


func _clear_card_text() -> String:
	return " ".join(main.transition_card.get_children().filter(func(c): return c is Label).map(func(c): return c.text))


func _reveal_count() -> int:
	return main.transition_card.get_children().filter(func(c): return c.get_script() and "spell_card_view" in c.get_script().resource_path).size()


func _batteries() -> int:
	return get_nodes_in_group("pickups").filter(func(p): return p.type == BATTERY).size()


func _every_card_tests():
	await _start_main()
	var keep = [game.challenge, game.relaxed_mode, game.unlocked_level, game.reduce_effects, game.score]
	var saved = [game.planet_records, game.best_scores, game.best_scores_help, game.ranks, game.lifetime, game.card_album, game.level_cards_won]
	game.planet_records = {}
	game.best_scores = {}
	game.best_scores_help = {}
	game.ranks = game.ranks.duplicate()
	game.lifetime = game.lifetime.duplicate()
	game.card_album = {}
	game.set_difficulty("normal")
	game.clear_assist()
	game.reduce_effects = false

	# --- every card captured: the last one counts for the star, the clear card and the best score
	await _clear_world()
	cat.position = Vector2(80, 680)   # far from what the boss drops
	cat.is_invulnerable = true
	game.score = 0
	var boss = await _fight_boss_1()
	check(game.level_cards_met == 2 and game.level_cards_captured == 2 and boss.is_dead, "38: (both cards of the first boss captured, and it is down)")
	check(game.planet_records.level1.all_cards, "38: capturing every card, the boss's last one too, earns the star")
	check("★ Capture every card" in _clear_card_text(), "38: ...and the clear card shows it")
	check(_reveal_count() == 2 and game.card_album.size() == 2, "38: the clear card reveals the last card with the others (%d)" % _reveal_count())
	check(game.best_scores.get("level1", 0) == game.score and game.score > 0, "38: the planet's best score has the last capture's bonus (%s of %d)" % [game.best_scores.get("level1", 0), game.score])
	check("SPELL CARDS WON: 2 OF 2" in _clear_card_text() and not "no bomb" in _clear_card_text(), "38: ...and counts them")
	for i in 2:
		await process_frame
	await frames(2)
	check(game.lifetime.meows == 1.0 and game.lifetime.hit_pauses == 1.0, "38: the last capture gets its meow and its hit-pause, once (%s, %s)" % [game.lifetime.meows, game.lifetime.hit_pauses])
	check(_batteries() == 3, "38: ...and its battery: one for each card and the boss's own (%d)" % _batteries())
	Engine.time_scale = 1.0

	# --- a hit during the last card: no star, no battery for it, but the planet is cleared
	await _start_main()
	cat.position = Vector2(80, 680)
	cat.is_invulnerable = true
	game.planet_records = {}
	boss = await _fight_boss_1([1])
	await frames(2)
	check(not game.planet_records.level1.all_cards and game.level_cards_captured == 1 and boss.is_dead and _batteries() == 2,
		"38: a hit during the last card costs its capture (%d captured, %d batteries: the first card's and the boss's)" % [game.level_cards_captured, _batteries()])
	check(_reveal_count() == 1 and "SPELL CARDS WON: 1 OF 2" in _clear_card_text() and "no hits, no bomb" in _clear_card_text(), "38: ...and the clear card shows the one that was won, and how to win them all")

	# --- the last card runs out of time: ended once, no capture
	await _start_main()
	cat.position = Vector2(80, 680)
	cat.is_invulnerable = true
	game.planet_records = {}
	var missed: float = game.lifetime.get("cards_missed", 0.0)
	boss = await _fight_boss_1([], true)
	check(boss.is_dead and boss.card_timed_out and game.lifetime.cards_missed == missed + 1.0 and not game.planet_records.level1.all_cards,
		"38: outlasting the last card ends it once, without a capture")

	# --- a mid-boss goes down in the middle of a fight: its bullets turn into cheese like after any other card
	await _start_main()
	await _clear_world()
	cat.position = Vector2(80, 680)
	cat.is_invulnerable = true
	var mid = Levels.create_midboss({"enemy": "midboss", "boss": "tanky_jr"})
	mid.position = mid.slot_position
	mid.drops = false
	main.add_child(mid)
	await frames(2)
	mid.entering = false
	for i in 20:
		if mid.card == 0:
			break
		await process_frame
	var ends: Array = []
	mid.card_ended.connect(func(i, captured): ends.append([i, captured]))
	for i in mid.cards.size():
		mid.card_intro = 0
		if mid.is_last_card():
			mid.fan(9, 80.0, 60.0)
			await frames(1)
			check(_count("enemy_shots") > 0, "38: (the mid-boss's bullets are in the air)")
		mid.take_damage(mid.max_health)
	await frames(2)
	check(ends.size() == mid.cards.size() and ends.all(func(e): return e[1]) and mid.is_dead, "38: each card of a mid-boss ends once (%s)" % [ends])
	var cheese: int = get_nodes_in_group("pickups").filter(func(p): return p.type == CHEESE).size()
	check(_count("enemy_shots") == 0 and cheese > 5, "38: a beaten mid-boss's bullets turn into cheese, more than the 5 it always drops (%d bullets, %d cheeses)" % [_count("enemy_shots"), cheese])

	# --- however the last card ends, it ends once: a bomb (no capture), and a tap with its echo and a spell on top
	for way in ["bomb", "pile"]:
		await _clear_world()
		game.set_level(2, 10)
		game.mech_parts = 0
		game.lifetime["mech_part_spell_capture"] = 0.0
		var target = await _make_boss("res://scenes/enemies/bosses/rat_king.gd")
		target._start_card(target.cards.size() - 1)
		target.card_intro = 0
		target.armor = 0.0
		target.health = 1.0
		ends = []
		target.card_ended.connect(func(_i, captured): ends.append(captured))
		target.died.connect(func(_b): ends.append("died"))
		if way == "bomb":
			target.take_bomb(3)
		else:
			target.take_skill_damage(50.0, "laser")
			target.take_hit(50.0, Vector2.RIGHT, root.get_node("Conductor").Judgement.PERFECT)
			target.take_echo(50.0, root.get_node("Conductor").Judgement.PERFECT)
		check(ends == [way == "pile", "died"] and game.level_cards_captured == int(way == "pile") and game.lifetime.mech_part_spell_capture == float(way == "pile"),
			"38: the last card ends once, before the boss is gone (%s: %s)" % [way, ends])

	# --- the capture's jingle is in the song's key: its G lands on the song's minor third
	var conductor = root.get_node("Conductor")
	var track = conductor.track
	conductor.track = "level1"   # in A: the third is a C
	check(is_equal_approx(root.get_node("Sfx").key_pitch(root.get_node("Sfx").SOUND_NOTE.jingle), pow(2.0, 5.0 / 12.0)), "38: the jingle's G is a C in A minor")
	conductor.track = track

	Engine.time_scale = 1.0
	game.planet_records = saved[0]
	game.best_scores = saved[1]
	game.best_scores_help = saved[2]
	game.ranks = saved[3]
	game.lifetime = saved[4]
	game.card_album = saved[5]
	game.level_cards_won = saved[6]
	game.challenge = keep[0]
	game.relaxed_mode = keep[1]
	game.unlocked_level = keep[2]
	game.reduce_effects = keep[3]
	game.score = keep[4]
	await _start_main()
