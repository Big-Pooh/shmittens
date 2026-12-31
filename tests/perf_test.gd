extends SceneTree
# SPRINT 7 performance check: a BULLET HELL boss fight as it is, and with 600 bullets on top.
# Times the work of each frame with a real clock: one physics tick and all scripts, no drawing.
#
#   Godot --headless --fixed-fps 60 --path . -s tests/perf_test.gd     (prints PERF lines)
#
# --fixed-fps matters: every frame then holds exactly one physics tick and the next one starts at once,
# so the time between two frames is the time the frame took. Without it frames wait for the clock.
# The song runs on simulated time, as in the bot runs, so the boss attacks to the beat while it is timed.
# Not timed: drawing, sound, and what the web build costs on top.
# (Until item 38 this read Performance.TIME_PROCESS, the worst frame of the last second: it said 13 ms
# with no bullets and 15 with 600.) The debug build and the machine count too: compare two builds on the
# same machine, or look at what the bullets add to the line without any.
#   PERF_BULLETS=0,150,600   how many bullets on top of the boss's own, one line each (default 0,600)
#   PERF_FRAMES=1200         frames timed for each line (20 seconds of the fight)

const WARM_UP = 240   # frames before the clock starts: the boss flies in and shows its card's name


func _initialize():
	_start.call_deferred()


func _start():
	for i in 10:
		await process_frame
		if i > 2 and not is_equal_approx(root.get_process_delta_time(), 1.0 / 60.0):   # (OS.get_cmdline_args() doesn't show the option)
			print("PERF needs --fixed-fps 60: without it a frame waits for the clock, and the wait would be timed")
			quit(1)
			return
	var game = root.get_node("Game")
	game.persist = false
	game.skip_intro = true
	game.tutorial_mode = false
	game.challenge = 2
	game.hard_cleared = true
	var conductor = root.get_node("Conductor")
	conductor.sim_clock = true
	conductor.time_override = 0.0
	change_scene_to_file("res://scenes/main.tscn")
	create_timer(0.5).timeout.connect(_run)


func _setting(key: String, fallback: String) -> String:
	var value: String = OS.get_environment(key)
	return value if value != "" else fallback


func _run():
	seed(1)
	var main = current_scene
	main.level_runner.stop()
	main.get_node("Shmitten").is_invulnerable = true
	var boss = load("res://scenes/enemies/bosses/sho_max.gd").new()
	boss.position = Vector2(1060, 360)
	main.add_child(boss)
	for bullets in _setting("PERF_BULLETS", "0,600").split(","):
		await _measure(main, boss, int(bullets), int(_setting("PERF_FRAMES", "1200")))
	quit()


func _measure(main: Node, boss: Node, bullets: int, frames: int):
	for shot in get_nodes_in_group("enemy_shots"):
		shot.queue_free()
	for i in bullets:
		var shot = load("res://scenes/enemies/enemy_shot.gd").create(Vector2(200 + randf() * 900, 40 + randf() * 640), Vector2.from_angle(randf() * TAU), 20.0, i % 3)
		shot.pulse = true
		shot.skin = "gear" if i % 2 == 0 else ""   # backlog H1: half of them themed (gear candies and orbs tick with the beat)
		main.add_child(shot)
	for f in WARM_UP:
		await process_frame
	boss.card_time = 1.0e6   # a card that runs out takes the bullets with it
	var times: Array[float] = []
	var peak: int = 0
	var last: int = Time.get_ticks_usec()
	for f in frames:
		await process_frame
		var now: int = Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		peak = maxi(peak, get_nodes_in_group("enemy_shots").size())
		last = Time.get_ticks_usec()   # (counting the bullets is not the game's work)
	times.sort()
	var avg: float = times.reduce(func(a, b): return a + b, 0.0) / times.size()
	print("PERF extra_bullets=%d peak=%d avg_ms=%.2f median_ms=%.2f p95_ms=%.2f max_ms=%.2f" % [
		bullets, peak, avg, times[times.size() / 2], times[int(times.size() * 0.95)], times[-1]])
