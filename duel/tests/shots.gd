extends SceneTree
# Real screenshots (needs a display or xvfb): OUT=dir $GODOT --rendering-driver opengl3 --audio-driver Dummy
#   --fixed-fps 60 --resolution 1560x720 --path . -s duel/tests/shots.gd -- menus | fights | call | chorus | memory | breath | hud | cards | ammo | powers
var g
func _initialize(): _go.call_deferred()
func snap(n):
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [OS.get_environment("OUT"), n])
func wait(n): for i in n: await physics_frame
func _go():
	var S = load("res://duel/save.gd"); S.keep = false
	g = load("res://duel/game.tscn").instantiate(); root.add_child(g); current_scene = g
	await wait(5)
	S.data.stars = [3, 2, 3, 1, 3, 2, 0, 0]; S.data.best = [15318, 13060, 0, 9000, 0, 0, 0, 0]; S.data.unlocked = 6; S.data.taught = true; S.data.jam = 8123; S.data.flops = [0, 2, 1, 2, 0, 1, 0, 0]; S.data.hat = "hat_party"
	var what = OS.get_cmdline_user_args()
	if "menus" in what:
		await snap("title")
		g.planet = 6; g._to_map(); await wait(10); await snap("map")
		g.show_screen("story"); await wait(200); await snap("story")
		g.planet = 0; g.show_screen("story"); await wait(200); await snap("story1")
		g.show_screen("settings"); await wait(5); await snap("settings")
		g.show_screen("hats"); await wait(5); await snap("hats")
		var r = {"won": true, "planet": 3, "kind": "planet", "score": 15318, "accuracy": 0.86, "stats": {"perfect_turns": 7, "best_combo": 23, "medal": 1, "tunes": 14, "dodged": 10}, "stars": 2, "kos": 0, "wave": 17, "at_boss": true, "side_b": false, "encore": true, "powers": []}
		g.result = r; g.better = true
		g.show_screen("results"); await wait(60); await snap("results_early")
		for s in ["results", "ko", "jam_over", "ending"]:
			g.show_screen(s); await wait(200); await snap(s)
		r.stats.medal = 0; r.stats.lit = 1; r.planet = 2; g.show_screen("results"); await wait(200); await snap("results_lights")
		# the third star, one thing missing at a time, and the longest words there can be
		for job in [["dodge", 0.97, 2, 14, 0, 2], ["all", 0.8, 3, 21, 1, 2], ["three", 0.97, 11, 14, 0, 3], ["ko", 0.97, 11, 14, 1, 2]]:   # name, played, dodged, tunes, knock-outs, stars
			g.better = job[5] == 3
			g.result = {"won": true, "planet": 7, "kind": "planet", "score": 28498, "accuracy": job[1], "stats": {"perfect_turns": 11, "best_combo": 48, "memory": 16, "giants": 8, "extra": 12 if job[1] < 0.9 else 0, "tunes": job[3], "dodged": job[2]}, "stars": job[5], "kos": job[4], "at_boss": true, "side_b": false, "encore": true, "powers": []}
			g.show_screen("results"); await wait(200); await snap("results_star_" + job[0])
		g.planet = 2; S.data.told = ["trip_claps"]; g._to_map(); await wait(10); await snap("map_lights")
	if "fights" in what:
		for job in [[0, 0, 0], [4, 1, 0]]:   # planet, boss?
			g.planet = job[0]; g.bot = {"sd": 0.02, "miss": 0.1, "dodge": 1.0, "seed": 4}
			g.fight("planet", {"powers": ["singers", "tiny"]} if job[1] else {})
			var done = {}
			for f in 60 * 130:
				await physics_frame
				var b = g.battle
				if b == null: break
				var key = b.turn + b.mode
				if b.turn == "mine" and b.held != null: key = "held"
				if b.choosing: key = "cards"
				if b.tracing: key = "trace"
				if b.encore: key = "encore"
				if not g.ui.title_.is_empty() and g.song.beat() < 6 and g.song.beat() > 4: key = "title"
				if not g.ui.bigs.is_empty() and g.ui.bigs[0].sub != "" and g.song.beat() > 9 and g.song.beat() < 13: key = "twist"
				if g.ui.bars > 0.9 and not b.tracing: key = "bars"
				if key == "" or done.has(key): continue
				if done.get("_" + key, 0) < (25 if key != "held" else 12): done["_" + key] = done.get("_" + key, 0) + 1; continue
				done[key] = true; await snap("p%d_%s" % [job[0] + 1, key])
	if OS.get_environment("LEVEL") != "": S.data.level = int(OS.get_environment("LEVEL"))
	if "call" in what:   # CALL THE TUNE, every boss's weak spot; PLANET=1-8 for one of them, DARK=1 with the lights out (2: he has the medal), LEVEL=0-2
		for p in ([int(OS.get_environment("PLANET")) - 1] if OS.get_environment("PLANET") != "" else range(8)):
			g.planet = p; S.data.called = p > 0; S.data.flops[p] = int(OS.get_environment("DARK")); S.data.told = ["trip_" + load("res://duel/worlds.gd").LIST[p].boss.trip] if S.data.flops[p] > 0 else []; g.bot = {"sd": 0.02, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 5}
			g.fight("planet", {"powers": []})
			for f in 60 * 130:
				await physics_frame
				var b = g.battle
				if b == null: break
				RenderingServer.render_loop_enabled = b.called and f % 30 > 26 or f % 30 == 0   # much faster; needs --fixed-fps
				if b.called and f % 30 == 0: await snap("call_p%d_%05d_%s" % [p + 1, f, b.turn if b.mode == "call" else "around"])
				if b.called and b.turn == "theirs" and b.mode != "call": break
		RenderingServer.render_loop_enabled = true
	if "chorus" in what:   # LAST CHORUS: the boss plays the called tune; PLANET=1-8
		g.planet = maxi(int(OS.get_environment("PLANET")), 1) - 1; g.bot = {"sd": 0.02, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 4}
		g.fight("planet", {"powers": []})
		var own = 0
		for f in 60 * 200:
			await physics_frame
			var b = g.battle
			if b == null or b.encore: break
			RenderingServer.render_loop_enabled = b.own_turn or b.over   # much faster; needs --fixed-fps
			if b.over and f % 45 == 0: await snap("chorus_%05d_won" % f)
			if b.own_turn and not b.over and f % 25 == 0: own += 1; await snap("chorus_%05d_%s" % [f, b.turn])
			if own > 40: b.hp = minf(b.hp, 1.0)
		RenderingServer.render_loop_enabled = true
	if "memory" in what:   # FROM MEMORY: the first explanation, then circles that melt, some forgotten; PLANET=2-8
		g.planet = maxi(int(OS.get_environment("PLANET")), 2) - 1; g.bot = {"sd": 0.02, "miss": 0.0, "dodge": 1.0, "seed": 4, "ear": 0.5}
		g.fight("planet", {"powers": []})
		var shot = 0
		for f in 60 * 90:
			await physics_frame
			var b = g.battle
			if b == null or b.over or shot > 40: break
			var on = b.melt > 0.0 or g.ui.bigs.any(func(x): return x.t == "FROM MEMORY!")
			RenderingServer.render_loop_enabled = on   # much faster; needs --fixed-fps
			if on and f % 25 == 0: shot += 1; await snap("memory_p%d_%05d_%s" % [g.planet + 1, f, b.turn])
		RenderingServer.render_loop_enabled = true
	if "cards" in what:   # the power-ups after the mice, for a player on a phone: still dark, opening, open, taken (PLANET=1-8)
		g.planet = maxi(int(OS.get_environment("PLANET")), 1) - 1; g.touch = true
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4}
		g.fight("planet")
		var b = g.battle
		RenderingServer.render_loop_enabled = false   # much faster; needs --fixed-fps
		while not b.choosing: await physics_frame
		RenderingServer.render_loop_enabled = true
		b.bot = {}
		for at in [-1.6, -0.8, -0.1, 0.06, 0.3, 1.0]:
			await b.until(b.cards_open + at); await snap("cards_p%d_%+.2f" % [g.planet + 1, at])
		b.choose(1); await wait(20); await snap("cards_p%d_taken" % (g.planet + 1))
	if "powers" in what:   # what the power-ups do: every card, one flying to its place, and the pause screen with 0 to 4 of them
		var P = load("res://duel/worlds.gd").POWERS
		g.touch = true
		for job in [["planet", [0, 1, 2]], ["planet", [3, 4, 5]], ["planet", [6, 7, 1]], ["planet", [0, 1, 2], "fly"], ["jam", [6, 3, 4], "fly"]]:
			g.bot = {}; g.planet = 1
			g.fight(job[0]); var b = g.battle; b.next_beat = 0.0
			if job.size() > 2 and job[0] == "jam": b.powers.assign(["chance", "metronome", "lives"])
			b._pick_power()
			while not b.choosing: await physics_frame
			g.ui.title_ = []   # they come much too early here
			b.offer = job[1].map(func(i): return P[i])
			await b.until(b.cards_open + 1.0)
			if job.size() == 2: await snap("powers_cards_%d" % job[1][0]); continue
			b.choose(0)
			for n in 14: await wait(5); await snap("powers_fly_%s_%02d" % [job[0], n])
		for job in [["planet", []], ["planet", ["echo"]], ["planet", ["singers", "lives"]], ["planet", ["mic", "crescendo"]], ["jam", ["chance", "metronome", "lives", "tiny"]]]:
			g.bot = {}; g.planet = 4
			g.fight(job[0], {"powers": job[1]} if job[0] == "planet" else {}); g.battle.powers.assign(job[1])
			await wait(120); await snap("powers_hud_%s_%d" % [job[0], job[1].size()])
			g.set_paused(true); await process_frame; await snap("powers_pause_%s_%s" % [job[0], "_".join(job[1])]); g.set_paused(false)
	if "ammo" in what:   # YOUR BULLETS NOW: they freeze, line up, are thrown back, fall; PLANET=1-8, BOSS=1, MISS=share of notes missed, STILL=1 the cat gets hit, SEED, TURNS=how many
		g.planet = maxi(int(OS.get_environment("PLANET")), 1) - 1; g.bot = {"sd": 0.02, "miss": float(OS.get_environment("MISS")), "dodge": 1.0 if OS.get_environment("STILL") == "" else 0.0, "seed": maxi(int(OS.get_environment("SEED")), 1) if OS.get_environment("SEED") != "" else 4}
		g.fight("planet", {"powers": []} if OS.get_environment("BOSS") != "" else {})
		var b = g.battle
		RenderingServer.render_loop_enabled = false   # much faster; needs --fixed-fps
		for turn in maxi(int(OS.get_environment("TURNS")), 1):
			while b.turn != "ready": await physics_frame
			RenderingServer.render_loop_enabled = true
			var n = 0
			while b.turn != "" or n % 6 != 0 or not b.ammo.is_empty():
				if n % 6 == 0: await snap("ammo_p%d_%d_%03d_%s" % [g.planet + 1, turn, n, b.turn])
				await physics_frame; n += 1
			RenderingServer.render_loop_enabled = false
		RenderingServer.render_loop_enabled = true
	if "breath" in what:   # mashing: the warning, out of breath, and the tips it leads to
		for job in [[4, "planet"], [5, "planet"], [0, "lesson"]]:
			g.planet = job[0]; g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "mash": 7.0}
			g.fight(job[1], {"powers": []} if job[1] == "planet" else {})
			var shot = 0
			for f in 60 * 60:
				await physics_frame
				var b = g.battle
				if b == null or shot > 5: break
				b.hearts = 5
				if shot > 1 and b.turn == "" and f % 14 == 0 and g.ui.pops.any(func(p): return "HEART" in p.t): shot = 9; await snap("breath_p%d_%s_end" % [job[0] + 1, job[1]])
				if shot < 5 and b.turn == "mine" and (b.breath <= 1 or b.winded) and f % 14 == 0: shot += 1; await snap("breath_p%d_%s_%d" % [job[0] + 1, job[1], f])
		var r = {"won": true, "planet": 3, "kind": "planet", "score": 5318, "accuracy": 0.46, "stats": {"perfect_turns": 0, "best_combo": 4, "winded": 9, "extra": 21, "tunes": 17, "dodged": 13}, "stars": 1, "kos": 1, "at_boss": true, "side_b": false, "encore": false, "powers": []}
		g._end_fight(); g.ui.clear(); g.result = r; g.better = false
		for s in ["results", "ko"]:
			g.show_screen(s); await wait(200); await snap("breath_" + s)
	if "hud" in what:   # the fullest top of the screen there can be, the fewest hearts, the jam, and the finale's words (PLANET=1-8)
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4}
		for job in [["full", 0, 3, ["singers", "lives"]], ["ten", 0, 2, ["tiny"]], ["nine", 0, 1, []], ["low", 2, 3, []], ["jam", 0, 0, ["lives", "chance", "metronome", "tiny"]], ["finale", 1, 0, []]]:   # name, level, knock-outs, power-ups
			S.data.level = job[1]; g.kos = job[2]; g.planet = maxi(int(OS.get_environment("PLANET")), 5) - 1 if job[0] != "finale" else (int(OS.get_environment("PLANET")) if OS.get_environment("PLANET") != "" else 4) - 1   # 4: the longest words
			g.fight("jam" if job[0] == "jam" else "planet", {"powers": job[3]})
			var b = g.battle
			if job[0] == "jam": b.powers.assign(job[3]); b.hearts_max = 11
			var ends = -1
			RenderingServer.render_loop_enabled = false   # much faster; needs --fixed-fps
			for f in 60 * 60:
				await physics_frame
				if not is_instance_valid(b): break
				if job[0] == "finale" and b.in_boss and b.turn == "mine": b.hp = 0.0
				if job[0] == "finale" and b.hp <= 0.0 and b.hp_max > 1.0 and not b.in_boss:
					ends += 1
					RenderingServer.render_loop_enabled = ends % 20 > 14 or ends % 20 == 0
					if ends % 20 == 0 and ends > 60: await snap("hud_finale_p%d_%03d" % [b.planet + 1, ends])
					if ends > 420: break
				elif job[0] != "finale" and b.turn == "mine" and (b.in_boss or b.kind == "jam"):
					b.score = 123456; b.combo = 24; b.hearts = 1 if job[0] == "low" else b.hearts_max - 2; b.meter = b.METER_FULL * 0.6
					RenderingServer.render_loop_enabled = true
					await wait(20); await snap("hud_" + job[0]); break
		RenderingServer.render_loop_enabled = true
	quit()
