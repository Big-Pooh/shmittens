extends SceneTree
# Musical Duel's tests: $GODOT --headless --fixed-fps 60 --path . -s duel/tests/run.gd
# (must end "N passed, 0 failed"). Nothing is written to the player's save.

var passed = 0
var failed = 0
var g
var Save
var Worlds


func _initialize() -> void:
	_go.call_deferred()


func check(ok: bool, name_: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", name_)


func frames(n: int) -> void:
	for i in n:
		await process_frame


func _go() -> void:
	Save = load("res://duel/save.gd")
	Worlds = load("res://duel/worlds.gd")
	Save.keep = false
	_worlds()
	_saves()
	g = load("res://duel/game.tscn").instantiate()
	root.add_child(g)
	current_scene = g
	await frames(3)
	await _judging()
	await _breath()
	await _memory()
	await _thumb()
	await _dodging()
	await _blind()
	await _third_star()
	await _ammo()
	await _giant()
	await _reviewed()
	_weak_spots()
	_silence()
	await _call()
	await _lights()
	await _chorus()
	await _top()
	await _cards()
	await _what_powers_do()
	await _screens()
	await _stopping()
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func _worlds() -> void:
	var t = Worlds.parse("0==.x.3 5")
	check(t.size() == 4 and t[0].hold == 1.0 and t[0].w == "BWOOO" and t[1].fake and t[2].b == 3.0 and t[3].w == "ba", "a tune's notes, holds, fakes and spaces are read")
	check(Worlds.beats("0.3.5.3. 5...3...") == 8.0 and Worlds.beats("0.33") == 2.0, "a tune's length")
	var r = Worlds.parse("0...3.5.")
	Worlds.reverse(r)
	check(r[2].m == 0.0 and r[1].m == 1.0 and r[0].m == 3.0, "back to front, the last note lands on the first beat")
	var h = Worlds.parse("0==.3...")
	Worlds.reverse(h)
	check(h[1].m == 0.0 and h[0].m == 1.0, "back to front with a held note")
	var sound = load("res://duel/song.gd")
	for i in 8:
		var w = Worlds.LIST[i]
		for stem in sound.STEMS:
			var s = load("res://duel/audio/p%d_%s.wav" % [i + 1, stem])
			check(s != null and absf(s.get_length() - 32.0 * 60.0 / w.bpm) < 0.01, "planet %d %s lasts 32 beats" % [i + 1, stem])
		for side in [w, Worlds.side_b(i)]:
			var tunes = side.waves.map(func(x): return x) + side.phrases.map(func(x): return Worlds.phrase(x))
			for p in tunes:
				var notes = Worlds.parse(p.t)
				var real = notes.filter(func(x): return not x.fake)
				var ok = Worlds.beats(p.t) in [2.0, 4.0, 8.0] and real.size() >= 2 and p.get("mode", "") in ["", "blind", "reverse"]
				for k in notes.size():
					ok = ok and notes[k].p <= 8 and notes[k].b + notes[k].hold < Worlds.beats(p.t)
					if k > 0:   # time to lift the finger after a held note
						ok = ok and notes[k].b >= notes[k - 1].b + notes[k - 1].hold + 0.5
				if p.get("mode", "") == "reverse":
					ok = ok and not Worlds.same_backwards(p.t)
				if p.has("mice"):
					ok = ok and p.mice.size() <= mini(real.size(), 4)
				check(ok, "%s: tune %s can be played" % [side.name, p.t])
	check(str(Worlds.side_b(3).phrases) == str(Worlds.side_b(3).phrases), "side B is the same every time")
	var rng = RandomNumberGenerator.new()
	var fine = true
	for level in 40:
		for n in 40:
			var p = Worlds.invent(level, rng)
			var notes = Worlds.parse(p.t)
			fine = fine and Worlds.beats(p.t) in [2.0, 4.0, 8.0] and notes.filter(func(x): return not x.fake).size() >= 2 and not notes[0].fake
			for k in notes.size():
				fine = fine and notes[k].b + notes[k].hold < Worlds.beats(p.t) and (k == 0 or notes[k].b >= notes[k - 1].b + notes[k - 1].hold + 0.5)
	check(fine, "1600 made-up jam tunes can all be played")


func _saves() -> void:
	Save.data = Save.DEFAULTS.duplicate(true)
	check(Save.finish(0, 2, 500) and Save.data.unlocked == 1 and Save.data.stars[0] == 2, "winning a planet opens the next")
	check(not Save.finish(0, 1, 400) and Save.data.stars[0] == 2 and Save.data.best[0] == 500, "a worse run changes nothing")
	Save.finish(7, 3, 900)
	check(Save.data.ended and Save.data.unlocked == 7 and Save.total_stars() == 5, "the last planet ends the story")
	Save.finish(2, 1, 100, true)
	check(Save.data.b_stars[2] == 1 and Save.data.stars[2] == 0 and Save.total_stars() == 6, "side B has its own stars")
	check(Save.DEFAULTS.stars[0] == 0, "the defaults stay clean")
	Save.data = Save.DEFAULTS.duplicate(true)


# One phrase in a fight without coroutines: set the turn by hand and tap at exact beats.
func _turn(tune: String, mode: String = ""):
	g.planet = 0
	g.bot = {}
	g.fight("planet")
	var b = g.battle
	b.hearts = 5
	b._enter(["grunt"])
	b.notes = Worlds.parse(tune)
	if mode == "reverse":
		Worlds.reverse(b.notes)
	for n in b.notes:
		n.state = "sung"
	b.mode = mode
	b.mine_start = 100.0
	b.turn_len = Worlds.beats(tune)
	b.turn = "mine"
	return b


func _judging() -> void:
	var b = _turn("0.3.x.5.")
	var s = g.song.spb
	b.tap(100.0 + 0.05 / s)
	b.tap(101.0 - 0.15 / s)
	b.tap(102.0)
	check(b.notes[0].state == "perfect" and b.notes[1].state == "good" and b.notes[2].state == "miss" and b.wrong, "perfect, good and a fake")
	b.tap(102.5)
	check(b.notes[3].state == "sung" and b.combo == 0, "a tap far from every note hits nothing")
	b._judge_turn()
	check(b.streak == 0, "a fake or a stray tap spoils the perfect turn")

	b = _turn("0==.3...")
	b.tap(100.0)
	check(b.held == b.notes[0] and b.notes[0].state == "holding" and b.stats.perfect == 0, "a long note is held, not hit at once")
	b.release(101.0 - 0.1 / s)
	check(b.held == null and b.notes[0].state == "perfect" and b.stats.perfect == 1, "letting go at its end counts")
	b = _turn("0==.3...")
	b.tap(100.0)
	b.release(100.6)
	check(b.notes[0].state == "good", "letting go a little early still counts")
	b = _turn("0===3...")
	b.tap(100.0)
	b.release(100.3)
	check(b.notes[0].state == "miss" and b.stats.miss == 1, "letting go at once is a miss")

	b = _turn("0...3...", "reverse")
	b.tap(100.0)
	check(b.notes[1].state == "perfect" and b.notes[0].state == "sung", "backwards, the last note is first")

	b = _turn("0.3.5.7.")
	b.planet = 4
	b.hearts = 2
	b.tap(100.0)
	for n in b.notes:
		if n.state == "sung":
			b._miss(n)
	b._judge_turn()
	check(b.hearts == 1, "a turn with most notes missed costs a heart")
	b._ouch()
	check(b.over and g.result.won == false, "no hearts left: knocked out")
	await frames(90)
	check(g.screen == "ko" and g.battle == null, "the knock-out screen opens")
	g.press("retry")
	check(g.screen == "battle" and g.battle.hearts == 6, "and leads back into the fight, with one more heart")


# A turn has a tap for each note and a few to spare, so mashing never pays (2026-12-29: tapping as fast
# as you can hit every note, three stars on every planet).
func _breath() -> void:
	var s = g.song.spb
	for job in [["0.3.5.7.", 0.05], ["0.3.5.7.", 0.09], ["0.3.5.7.", 0.12], ["0.3.5.7.", 0.2], ["0.35", 0.1], ["0.2.3.2. 5...3...", 0.12]]:
		var b = _turn(job[0])
		b.planet = 4
		b._breathe()
		var t = -0.4 * s
		while t < b.turn_len * s:
			b.tap(100.0 + t / s)
			t += job[1]
		var hits = b.stats.perfect + b.stats.good
		check(b.winded and b.stats.winded == 1 and hits * 2 <= b.notes.size(), "mashing %s every %d ms runs out of breath (%d hits)" % [job[0], int(job[1] * 1000), hits])
		b._judge_turn()
		check(b.hearts == 4 and b.streak == 0, "and costs a heart from planet 5 on")
		b.hearts = 3
		b.planet = 0
		b._judge_turn()
		check(b.hearts == 3, "on the first planets it costs none, but wins none back")
	var b = _turn("0.3.5.7.")
	b._breathe()
	for i in 4:   # a finger that bounces on every note
		b.tap(100.0 + i)
		b.tap(100.0 + i + 0.05 / s)
	check(b.stats.perfect == 4 and not b.wrong and not b.winded and b.combo == 4, "a bouncing finger costs nothing")
	# what the reviews found (2026-12-29)
	b = _turn("0.35....")
	b._breathe()
	b.tap(101.0 + 0.09 / s)
	b.tap(101.0 + 0.14 / s)
	check(b.notes[1].state == "good" and b.notes[2].state == "sung" and not b.wrong and b.breath == 4, "a bounce doesn't eat the next note either")
	b = _turn("0.3.5.7.")   # a missed note stays open till the end of the turn
	b.planet = 4
	b.clean = false
	b._breathe()
	for t in [100.5, 101.0, 101.5, 102.0, 102.5, 103.0]:
		b.tap(t)
	b.tap(103.6)
	check(b.breath == 0 and not b.winded, "a tap after the last note never leaves the cat out of breath")
	b._judge_turn()
	check(b.hearts == 5 and b.stats.extra == 2, "three of four notes cost no heart; strays after the first count as misses")
	check(absf(b._result().accuracy - 3.0 / 5.0) < 0.001, "and lower the share of notes")
	b = _turn("0.3.5.7.")
	b.planet = 4
	b.clean = false
	b._breathe()
	b.drift = [0.01, 0.02]
	b.drift_from = 2
	g.bot = {}
	for t in [100.0, 100.5, 101.0, 101.5, 101.75, 102.0, 102.5, 103.0]:
		b.tap(t)
	b._judge_turn()
	check(b.winded and b.hearts == 5 and b.drift.size() == 2, "winded with three of four notes: no heart lost, and the delay isn't measured")
	b = _turn("0.x.5.7.")
	b._breathe()
	g.ui.clear()
	b.tap(100.5)
	b.tap(101.0)
	b.tap(102.0)
	check(g.ui.pops.filter(func(p): return p.has("stays")).map(func(p): return p.t) == ["FAKED OUT! Skip the red crosses"], "one hint at a time, and a hit leaves the one about fakes")
	b.tap(102.5)
	b.tap(103.0)
	check(not g.ui.pops.any(func(p): return p.has("stays")), "a hit clears the others")
	b = _turn("0.2.3.2. 5...3...")
	b._breathe()
	check(b.breath == 6 + 2 * b.SPARE[1], "two bars have twice the spare taps")
	b = _turn("0.35....")
	b.tap(101.0 + 0.13 / s)
	b.tap(101.0 + 0.17 / s)
	check(b.notes[2].state != "sung" and b.notes[1].state != "sung", "two hasty taps on two close notes both count")
	b = _turn("0.3.5.7.")
	b._breathe()
	for t in [100.0, 100.5, 101.0, 101.5, 102.0, 103.0, 103.5]:
		b.tap(t)
	check(b.stats.perfect == 4 and b.wrong and not b.winded, "two spare taps don't stop the tune, and a tap after its end is harmless")
	b = _turn("0.3.5.7.")
	b._breathe()
	b.forgive = 1
	b.tap(100.5)
	check(b.breath == 6 and not b.wrong, "SECOND CHANCE gives the tap back")
	b = _turn("0==.3...")
	b._breathe()
	b.tap(100.0)
	b.release(101.0)
	b.tap(102.0)
	check(b.stats.perfect == 2 and b.breath == b.SPARE[1], "a held note is one tap")
	# in a real fight the count starts again every turn, and tapping along with 3-2-1 is free
	for mash in [0.0, 9.0]:
		Save.data.level = 1
		g.planet = 0
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 5, "mash": mash}
		g.fight("planet")
		b = g.battle
		var full = true
		var old = ""
		for f in 60 * 40:
			await process_frame
			if g.battle != b or b.choosing:
				break
			if b.turn != old and b.turn == "ready":
				b.tap(b.mine_start - 2.0)
				full = full and b.breath == b.notes.size() + b.SPARE[1] and not b.winded
			old = b.turn
		check(full and b.stats.turns >= 3, "every turn starts with a full breath")
		check((b.stats.winded == 0) if mash == 0.0 else (b.stats.winded >= 3 and b.stats.perfect_turns == 0), "taps a second %d: out of breath %d times" % [int(mash), b.stats.winded])
	g.bot = {}
	g._end_fight()


# FROM MEMORY: after a perfect turn the next circles melt before they are played (2026-12-30: with the
# answer always on the track, nobody had to listen to the tune he was dodging).
func _memory() -> void:
	var s = g.song.spb
	var b = _turn("0.3.5.7.")
	Save.data.level = 1
	b.in_boss = true
	var by_streak = []
	for job in [[4, 0], [4, 1], [4, 2], [4, 6], [1, 3], [7, 3], [0, 3]]:   # planet, perfect turns in a row
		b.planet = job[0]
		b.streak = job[1]
		by_streak.append(b._melting(4.0, ""))
	check(by_streak == [0.0, 2.0, 3.0, 3.0, 2.0, 3.0, 0.0], "circles melt after a perfect turn, earlier with every one and on every planet, never on the first (%s)" % [by_streak])
	b.planet = 7
	b.streak = 3
	check(b._melting(2.0, "") == 1.5, "a short tune has a short count-in: they go later")
	check(b._melting(8.0, "") == 3.0, "two bars like one")
	b.in_boss = false
	check(b._melting(4.0, "") == 0.0, "the mice's circles stay")
	b.in_boss = true
	b.hearts = 2
	check(b._melting(4.0, "") == 0.0, "on the last two hearts the circles stay")
	b.hearts = 5
	b.melt_rest = true
	check(b._melting(4.0, "") == 0.0, "the turn after a mistake has its circles")
	b.melt_rest = false
	for w in range(1, 8):
		check(b.MELT[w] <= b.MELT_MOST and b.MELT[w] >= b.MELT[w - 1], "never less on a later planet, and a first note can always be seen in the count-in (%d)" % w)
	check(b._melting(4.0, "blind") == 0.0 and b._melting(4.0, "reverse") == 0.0, "not on top of another twist")
	b.own_turn = true
	check(b._melting(4.0, "") == 0.0, "nor in the cat's own tune")
	b.own_turn = false
	b.level = 0
	check(b._melting(4.0, "") == 0.0, "CHILL always shows them")
	b.level = 2
	b.planet = 1
	check(b._melting(4.0, "") == 3.0, "EXPERT one beat earlier")
	for what in ["jam", "lesson"]:
		b.kind = what
		check(b._melting(4.0, "") == 0.0, "never in the " + what)
	b = _turn("0.3.5.7.")
	check(b.seen(b.notes[3], -4.0) == 1.0 and b.seen(b.notes[3], 2.9) == 1.0, "without it a circle stays")
	b.melt = 2.0
	var n = b.notes[3]
	check(b.seen(n, 0.0) == 1.0 and b.seen(n, 0.6) < 1.0 and b.seen(n, 0.6) > 0.0 and b.seen(n, 1.0) == 0.0 and b.seen(n, 3.0) == 0.0, "with it, it is gone two beats before its time")
	check(b.seen(n, 3.0 + 0.2 / s) > 0.0, "and shows where it was once it is too late")
	# worth more, and nothing to lose
	var got = []
	for melt in [0.0, 3.0]:
		b = _turn("0.3.5.7.")
		b.boss = b.singers[0]
		b.in_boss = true
		b.hp_max = 100.0
		b.hp = 100.0
		b.melt = melt
		for t in [100.0, 101.0, 102.0, 103.0]:
			b.tap(t)
		var score = b.score
		b._judge_turn()
		got.append([100.0 - b.hp, b.score - score, b.stats.memory, b.streak])
	check(absf(got[1][0] - got[0][0] * b.MELT_HIT) < 0.001 and got[1][1] == got[0][1] + 400 and got[0][2] == 0 and got[1][2] == 4 and got[1][3] == 1, "notes from memory hit harder and pay more (%s)" % [got])
	for job in [[0.0, 1], [3.0, 1], [3.0, 3], [0.0, 3]]:   # melt, notes hit of four
		b = _turn("0.3.5.7.")
		b.planet = 4
		b.clean = false
		b.streak = 5
		b.combo = 9
		b.melt = job[0]
		b._breathe()
		g.ui.clear()
		b.tap(100.5)
		b.tap(100.51)
		for k in job[1]:
			b.tap(100.0 + k)
		for x in b.notes:
			if x.state == "sung":
				b._miss(x)
		b._judge_turn()
		var free = job[0] > 0.0
		check(b.melt_rest == free and b.streak == (2 if free and job[1] == 3 else 0), "a mistake brings the circles back; from memory half the streak stays (%s: %d)" % [job, b.streak])
		check(b.hearts == (5 if free or job[1] == 3 else 4) and b.combo == (9 + job[1] if free else 0), "and it costs no heart and no combo (%s: %d hearts, %d in a row)" % [job, b.hearts, b.combo])
		check(absf(b._result().accuracy - (1.0 if free and job[1] == 3 else job[1] / 4.0)) < 0.001, "a slip is free for the stars, not playing isn't (%s: %.2f)" % [job, b._result().accuracy])
		if free:
			check(g.ui.pops.filter(func(p): return "NICE TRY" in p.t).size() == 1 and not g.ui.pops.any(func(p): return p.has("stays")), "with a kind word instead of a scolding")
	b = _turn("0.3.5.7.")
	b.melt = 3.0
	b.forgive = 1
	for t in [100.0, 101.0, 102.0]:
		b.tap(t)
	b._miss(b.notes[3])
	g.ui.clear()
	b._judge_turn()
	check(g.ui.pops.any(func(p): return p.t == "FROM MEMORY!  +300"), "a note SECOND CHANCE forgave isn't paid as remembered")
	g.bot = {}
	b = _turn("0.3.5.7.")
	b.melt = 3.0
	b.drift.clear()
	b.tap(100.0 + 0.28 / s)
	b.tap(101.0 + 0.1 / s)
	check(b.drift.size() == 1, "a rhythm remembered wrong is not taken for a slow phone")
	# whole fights: a perfect bot on planets 2 and 1, and on planet 2 on CHILL
	for job in [[1, 1], [0, 1], [1, 0]]:   # planet, level
		Save.data.level = job[1]
		Save.data.told = []
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 5}
		g.fight("planet", {"powers": []})
		b = g.battle
		var melted = 0
		var plain = 0
		var said = 0
		var fine = true
		var start = -1.0
		var bang = null
		for f in 60 * 80:
			await process_frame
			if g.battle != b or b.over:
				break
			b.hearts = 5
			for x in g.ui.bigs:
				if x.t == "FROM MEMORY!" and not is_same(x, bang):
					bang = x
					said += 1
					fine = fine and x.len >= 5.0 and g.ui.bigs.size() == 1
			if b.turn == "theirs" and b.turn_start != start and b.mode != "call":
				start = b.turn_start
				if b.melt > 0.0:
					melted += 1
					fine = fine and b.streak > 0 and b.in_boss and not b.own_turn
				else:
					plain += 1
			if b.turn == "mine" and b.mode == "call":
				fine = fine and b.melt == 0.0
		if job == [1, 1]:
			check(melted >= 2 and plain >= 1 and said == 1 and fine and b.stats.memory > 0 and "memory" in Save.data.told, "a perfect player gets circles that melt, explained once, with time to read it (%d of %d turns, %d times)" % [melted, melted + plain, said])
		else:
			check(melted == 0 and said == 0 and plain >= 2, "planet %d, level %d: they never melt" % [job[0] + 1, job[1]])
	Save.data.level = 1
	Save.data.told = []
	g.bot = {}
	g._end_fight()


# A phone player: steers while the mice play, needs 0.35 s after that to lift and tap, taps 0.09 s
# late (owner, first phone test: "it cuts too soon and I can't get the first note").
func _thumb() -> void:
	Save.data.level = 1
	g.planet = 3   # holds
	g.fight("planet")
	var b = g.battle
	var firsts = 0
	var hit = 0
	var changed = 0.0
	var old = ""
	var counted = null
	var down = null
	for f in 60 * 70:
		await process_frame
		if g.battle != b or b.choosing:
			break
		b.hearts = 5
		var t = g.song.time
		var beat = g.song.beat()
		if b.turn != old:
			if old == "theirs":
				changed = t
			old = b.turn
		if down != null and beat >= b.mine_start + down.m + down.hold:
			_touch(false)
			down = null
		if b.turn in ["ready", "mine"] and t - changed > 0.35 and down == null:
			for n in b.notes:
				if n.state == "sung" and not n.fake and not n.has("tapped") and beat >= b.mine_start + n.m + 0.09 / g.song.spb:
					n.tapped = true
					_touch(true)
					if n.hold > 0.0:
						down = n
					else:
						_touch(false)
					break
		if b.turn == "mine" and beat > b.mine_start + b.notes.filter(func(x): return not x.fake)[0].m + 0.42 and (counted == null or counted != b.mine_start):
			counted = b.mine_start
			firsts += 1
			var first = b.notes.filter(func(x): return not x.fake)[0]
			hit += 1 if first.state in ["perfect", "good", "holding"] else 0
	check(firsts >= 4 and hit == firsts, "a thumb that was steering gets the first note every time (%d of %d)" % [hit, firsts])


# Dodging has to matter on every planet, and must never be a wall (2026-12-28: a cat that stood still
# was never hit on planet 4, and lost four hearts in one turn on planet 5).
func _dodging() -> void:
	for planet in 8:
		var b = _turn("0...3...")
		b.planet = planet
		b.world = Worlds.LIST[planet]
		b.cat_pos = b.CAT_HOME
		var from = Vector2(900, 230)
		var ok = true
		for tune in ["0.......", "1.......", ".0......", ".1......"]:
			b.bullets.clear()
			b._fire(from, Worlds.parse(tune)[0])
			ok = ok and b.bullets.any(func(s): return absf(s.v.angle_to(b.cat_pos - from)) < 0.001)
		check(ok, "planet %d: every volley of the mice has a bullet for a cat that stands still" % (planet + 1))
		if planet == 0:
			b.hearts = 1
			b.bullets.clear()
			b._fire(from, Worlds.parse("0.......")[0])
			check(b.bullets.size() == 3 and not b.bullets.any(func(s): return absf(s.v.angle_to(b.cat_pos - from)) < 0.1), "but not on the last heart of the first worlds")
	var b2 = _turn("0...3...")   # the Saucer's ring and wave spare the last heart too
	b2.planet = 1
	b2.world = Worlds.LIST[1]
	b2.in_boss = true
	b2.hearts = 1
	b2.cat_pos = b2.CAT_HOME
	b2._fire(Vector2(940, 290), Worlds.parse("0.......")[0])
	b2._fire(Vector2(940, 290), Worlds.parse(".0......")[0])
	check(not b2.bullets.any(func(s): return absf(s.v.angle_to(b2.cat_pos - Vector2(940, 290))) < 0.1), "a boss of the first worlds spares the last heart as well")
	b2.hearts = 5
	for level in 3:
		b2.level = level
		b2.bullets.clear()
		b2._fire(Vector2(940, 290), Worlds.parse("0.......")[0])
		check(b2.bullets.size() > 10 and b2.bullets.any(func(s): return absf(s.v.angle_to(b2.cat_pos - Vector2(940, 290))) < 0.001), "the Saucer's ring has a bullet for a cat that stands still, on level %d" % level)
	for hits in [0, 1, 2]:   # of two notes, after a clean dodge
		b2 = _turn("0...3...")
		b2.hearts = 3
		for n in b2.notes.slice(0, hits):
			n.state = "perfect"
		b2._judge_turn()
		check(b2.hearts == (4 if hits else 3), "a clean dodge and %d of 2 notes" % hits)
	b2 = _turn("0.3.")
	b2.hearts = 3
	for n in b2.notes:
		n.state = "perfect"
	b2._judge_turn()
	check(b2.hearts == 3, "RAPID FIRE is too short to win a heart")
	for job in [[3, 0.0], [4, 0.0], [4, 1.0]]:   # planet, share of turns dodged
		Save.data.level = 1
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": job[1], "seed": 5}
		g.fight("planet")
		var b = g.battle
		var worst = 0
		var healed = 0
		var spoiled = 0
		var before = 4
		var old = ""
		for f in 60 * 45:
			await process_frame
			if g.battle != b or b.choosing:
				break
			if b.turn != old:
				if b.turn == "theirs":
					b.hearts = 4
					before = 4
				elif b.turn == "ready":
					worst = maxi(worst, before - b.hearts)
				elif b.turn == "" and old == "mine":
					healed += 1 if b.clean and b.hearts == 5 else 0
					spoiled += 1 if b.clean == (b.hearts < 5) else 0
				old = b.turn
		if job[1] == 0.0:
			check(worst == 1 and b.stats.hurt >= 2, "planet %d, standing still: hit (%d times), but one heart a turn at most (%d)" % [job[0] + 1, b.stats.hurt, worst])
		else:
			check(healed >= 2, "dodging a whole turn wins a heart back (%d times)" % healed)
		check(spoiled == 0, "and only then")
	g.bot = {}
	g._end_fight()


# Flying up and down the edge without looking, or parking a TINY CAT in a corner, used to win three stars.
func _blind() -> void:
	Save.data = Save.DEFAULTS.duplicate(true)
	var b = _turn("0...3...")
	var area = b.AREA
	var from = Vector2(940, 290)
	# where it is going: by finger or by keys, never outside, and only every other note
	b.arrived = true
	b.steering = true
	b.turn = "theirs"
	b.cat_pos = b.CAT_HOME
	for f in 20:
		b.drag = Vector2(0, -5)
		b.cat_vel = Vector2.ZERO
		b._process(1.0 / 60.0)
	check(b.going.distance_to(Vector2(0, -300)) < 20.0, "the finger's speed is known (%s)" % b.going)
	var ok = true
	for x in 9:
		for y in 9:
			b.cat_pos = area.position + area.size * Vector2(x, y) / 8.0
			for way in 8:
				b.going = Vector2.from_angle(TAU * way / 8.0) * b.CAT_SPEED
				ok = ok and area.grow(0.1).has_point(b._ahead(1.3))
	check(ok, "it is never expected outside its part of the screen")
	b.powers = ["singers"]
	b.cat_pos = Vector2(400, 330)
	b.going = Vector2(-560, 0)
	check(b._ahead(0.4).x >= 230.0 and b._ahead(0.303).x < 231.0, "nor among the backup singers")
	b.powers = []
	b.cat_pos = b.CAT_HOME
	b.going = Vector2(0, -90)
	var first = Worlds.parse("0.......")[0]
	first.n = 0
	b._fire(from, first)
	check(b.bullets.any(func(s): return absf(s.v.angle_to(b.cat_pos - from)) < 0.001) and not b.bullets.any(func(s): return s.ahead), "the very first mice don't do it yet")
	b.planet = 1
	for n in 2:
		b.bullets.clear()
		var note = Worlds.parse("0.......")[0]
		note.n = n
		b._fire(from, note)
		var hits = false
		for s in b.bullets:
			var t = from.distance_to(b.CAT_HOME) / s.v.length()
			for k in 40:   # around the time it passes the cat
				var at_ = t + (k - 20) * 0.01
				hits = hits or (s.p + s.v * at_).distance_to(b.cat_pos + b.going * at_) < s.r + b.CAT_CORE
		check(hits == (n == 0), "note %d %s a cat that flies straight on" % [n + 1, "meets" if n == 0 else "is aimed at where it was, and misses"])
		check(b.bullets.any(func(s): return absf(s.v.angle_to(b.cat_pos - from)) < 0.001) == (n == 1), "...and the other way round for one that stops")
	b.going = Vector2.ZERO
	# walls and rain: right at the cat, with the way out one step beside it, wherever it is
	for job in [[2, "0", "wall"], [2, "1", "wall"], [6, "0", "rain"], [6, "1", "rain"]]:
		b.world = Worlds.LIST[job[0]]
		b.planet = job[0]
		b.in_boss = true
		b.powers = ["tiny"]
		var hit = 0
		var free = 0
		var spots = 0
		var quick = INF
		for x in 6:
			for y in 8:
				b.cat_pos = area.position + area.size * Vector2(x / 5.0, y / 7.0)
				b.bullets.clear()
				b._fire(from, Worlds.parse(job[1] + ".......")[0])
				var side = Vector2(0, 75.0 * 1.5) if job[2] == "wall" else Vector2(82.0 * 1.5, 0)
				var near = {"it": INF, "a": INF, "b": INF}
				if job[2] == "rain":
					var soon = b.bullets.map(func(s): return (b.cat_pos.y - s.p.y) / s.v.y).min()
					quick = minf(quick, soon)
				for f in 200:
					for s in b.bullets:
						var p = s.p + s.v * f / 60.0
						near.it = minf(near.it, p.distance_to(b.cat_pos) - s.r)
						near.a = minf(near.a, p.distance_to(b.cat_pos + side) - s.r)
						near.b = minf(near.b, p.distance_to(b.cat_pos - side) - s.r)
				spots += 1
				hit += 1 if near.it < b.CAT_CORE * 0.55 else 0
				free += 1 if (near.a > b.CAT_CORE and area.grow(0.1).has_point(b.cat_pos + side)) or (near.b > b.CAT_CORE and area.grow(0.1).has_point(b.cat_pos - side)) else 0
		check(hit == spots and free == spots, "%s, pitch %s: hits a TINY CAT that stands still on %d of %d spots, a way out on %d" % [job[2], job[1], hit, spots, free])
		check(quick >= 0.44, "...and at least %.2f s to see it" % quick)
	# with a cat on the move the way out is still near
	b.powers = []
	for job in [[2, "wall", Vector2(0, 560)], [2, "wall", Vector2(0, -560)], [6, "rain", Vector2(560, 0)], [6, "rain", Vector2(-560, 0)]]:
		b.world = Worlds.LIST[job[0]]
		b.planet = job[0]
		var worst = 0.0
		for x in 6:
			for y in 8:
				b.cat_pos = area.position + area.size * Vector2(x / 5.0, y / 7.0)
				b.going = job[2]
				b.bullets.clear()
				var note = Worlds.parse("0.......")[0]
				note.n = 0
				b._fire(from, note)
				var row = b.bullets.map(func(s): return s.p.y if job[1] == "wall" else s.p.x + s.v.x * (b.cat_pos.y - s.p.y) / s.v.y)
				var at_ = b.cat_pos.y if job[1] == "wall" else b.cat_pos.x
				var lo = area.position.y if job[1] == "wall" else area.position.x
				var hi = area.end.y if job[1] == "wall" else area.end.x
				var best = INF
				for spot in range(int(lo), int(hi) + 1, 2):
					if row.all(func(q): return absf(q - spot) > 28.0):
						best = minf(best, absf(spot - at_))
				worst = maxf(worst, best)
		check(worst < 300.0, "%s, flying %s: a gap at most %.0f away" % [job[1], job[2], worst])
	b.going = Vector2.ZERO
	# a last heart is spared at the usual speed, and the Saucer's wave, which aims at nobody, gives no lecture
	b.world = Worlds.LIST[2]
	b.planet = 2
	b.hearts = 1
	b.cat_pos = b.CAT_HOME
	b.bullets.clear()
	b._fire(from, Worlds.parse("0.......")[0])
	check(b.bullets.size() < 6 and b.bullets.all(func(s): return s.v.length() < 600.0), "Ratbert's shot at a last heart is no faster")
	b.hearts = 5
	b.world = Worlds.LIST[1]
	b.planet = 1
	b.going = Vector2(0, 400)
	b.bullets.clear()
	var ba = Worlds.parse(".0......")[0]
	ba.n = 0
	b._fire(from, ba)
	check(b.bullets.size() == 3 and not b.bullets.any(func(s): return s.ahead), "the wave aims at nobody")
	b.going = Vector2.ZERO
	# far away is not later, and the gaps are no wider
	b.in_boss = false
	var times = []
	b.turn_len = 4.0
	for at_ in [b.CAT_HOME, area.position]:
		b.cat_pos = at_
		b.bullets.clear()
		b._fire(from, Worlds.parse("......0.")[0])
		times.append(from.distance_to(at_) / b.bullets[0].v.length())
		times.append(absf(b.bullets[0].v.angle_to(b.bullets[1].v)) * from.distance_to(at_))
	check(times[2] < times[0] * 1.02 and times[3] < times[1] * 1.02, "the corner buys no time (%.2f s, %.2f at home) and no room (%.0f, %.0f)" % [times[2], times[0], times[3], times[1]])
	# told twice why it hit, not in the count-in and not in RAPID FIRE
	for job in [["0...3...", 0.9, 1], ["0...3...", 2.6, 1], ["0.3.", 0.5, 1], ["0...3...", 0.9, 2], ["0...3...", 0.9, 2]]:
		b = _turn(job[0])
		b.turn = "theirs"
		b.turn_len = Worlds.beats(job[0])
		b.turn_start = g.song.beat() - job[1]
		b.hearts = 5
		b._why_it_hit()
		check(Save.data.told.count("ahead") == job[2], "hit %.1f beats into %s: told %d times" % [job[1], job[0], Save.data.told.count("ahead")])
	# whole planets: no third star for either of them
	for job in [[1, {"blind": 1.0}, 1], [5, {"blind": 1.0}, 1], [5, {"blind": 2.0, "tiny": 1.0}, 0]]:   # planet, how, level
		Save.data = Save.DEFAULTS.duplicate(true)
		Save.data.level = job[2]
		g.kos = 0
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 0.0, "seed": 5}
		g.bot.merge(job[1])
		g.fight("planet")
		b = g.battle
		g.bot = {}
		var stats = {}
		for f in 60 * 240:
			await process_frame
			if not is_instance_valid(b) or g.battle != b:
				break
			b.hearts = b.hearts_max
			stats = b.stats.duplicate()
		check(stats.tunes >= 6 and not b.dodged_enough(stats), "planet %d without looking (%s): %d of %d tunes dodged, no third star" % [job[0] + 1, job[1], stats.dodged, stats.tunes])
	g._end_fight()
	Save.data = Save.DEFAULTS.duplicate(true)


# Playing well while standing still used to be worth three stars: now half of the tunes have to be dodged.
func _third_star() -> void:
	var b = _turn("0...3...")
	for job in [[0.97, 7, 14, 0, 3], [0.97, 6, 14, 0, 2], [0.97, 7, 13, 0, 3], [0.97, 14, 14, 1, 2], [0.8, 14, 14, 0, 2], [0.8, 0, 14, 0, 2], [0.5, 14, 14, 0, 1], [0.97, 0, 0, 0, 3]]:   # played, dodged, tunes, knock-outs, stars
		b.stats.perfect = int(round(job[0] * 100.0))
		b.stats.miss = 100 - b.stats.perfect
		b.stats.dodged = job[1]
		b.stats.tunes = job[2]
		b.kos = job[3]
		var r = b._result()
		check(r.stars == job[4], "%d%% played, %d of %d dodged, %d knock-outs: %d stars" % [int(job[0] * 100), job[1], job[2], job[3], r.stars])
	check(b.dodged_enough({}), "numbers from before this rule are fine")
	b = _turn("0.3.")
	b._count_dodge()
	check(b.stats.tunes == 0, "RAPID FIRE is over before its bullets arrive: it doesn't count")
	for turn in ["theirs", "mine"]:
		b = _turn("0...3...")
		b.turn = turn
		b.clean = false
		b.hearts = 1
		b._lose_heart()
		b._count_dodge()
		check(b.over and b.stats.tunes == (1 if turn == "theirs" else 0) and b.stats.dodged == 0, "the tune that knocks the cat out counts once (%s)" % turn)
	# stars from before it stay
	Save.data.stars[0] = 3
	Save.finish(0, 2, 1)
	check(Save.data.stars[0] == 3, "a star once won is kept")
	Save.data = Save.DEFAULTS.duplicate(true)
	# every tune he shoots counts once, the boss's copy too, the lesson and the encore don't
	for job in [["planet", 1.0], ["planet", 0.0], ["lesson", 1.0]]:
		Save.data.level = 0
		g.kos = 0
		g.planet = 2   # with a call; the bot gets through nearly all of its boss's bullets
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": job[1], "seed": 5, "call": 1}
		g.fight(job[0], {"powers": ["lives"]} if job[0] == "planet" else {})
		b = g.battle
		g.bot = {}   # the fight has its own copy; the game closes after a bot's last screen
		var shot = 0
		var hit = 0
		var old = ""
		var before = 0
		var copied = 0
		var won = false
		var stats = {}
		for f in 60 * 240:
			await process_frame
			if not is_instance_valid(b) or g.battle != b:
				break
			stats = b.stats.duplicate()
			if b.encore:   # to its end
				won = true
				continue
			b.hearts = b.hearts_max
			if b.turn == "theirs" and old != "theirs":
				before = b.stats.hurt
				copied += 1 if b.mode == "call" else 0
			if old == "theirs" and b.turn != "theirs":
				shot += 1
				hit += 1 if b.stats.hurt > before else 0
			old = b.turn
		if job[0] == "lesson":
			check(shot > 0 and stats.tunes == 0, "the lesson counts nothing")
			continue
		check(won and copied == 1 and stats.tunes == shot and stats.dodged == shot - hit, "dodge %.0f: %d tunes shot, %d hit: %s" % [job[1], shot, hit, stats])
		check(g.screen == "results" and g.result.accuracy > 0.99 and g.result.stars == (3 if job[1] == 1.0 else 2), "...%d of %d dodged: %d stars, %.2f played, on screen %s" % [stats.dodged, stats.tunes, g.result.stars, g.result.accuracy, g.screen])
	g._end_fight()
	g.bot = {}
	Save.data = Save.DEFAULTS.duplicate(true)


# YOUR BULLETS NOW: one bullet for every note the cat got past, thrown back by that note.
func _ammo() -> void:
	var b = _turn("0.3.x.5.")
	b.turn = "theirs"
	b.cat_pos = b.CAT_HOME
	for i in b.notes.size():
		b.notes[i].n = i
		if not b.notes[i].fake:
			b._fire(Vector2(900, 230), b.notes[i])
	check(b.bullets.all(func(s): return s.n in [0, 1, 3]), "every bullet knows its note")
	b._step_bullets(0.05)
	b.bullets = b.bullets.filter(func(s): return s.n != 0)   # the first volley has left the screen
	b.lost.append(1)   # the second one hit the cat
	b._take_bullets()
	check(b.ammo.map(func(a): return [a.n, a.state]) == [[0, "mine"], [1, "lost"], [3, "mine"]], "one for each volley, also when it is gone from the screen; not the one that hit, none for a fake")
	b._bullets_to_sparks()
	check(b.bullets.is_empty() and b.ammo.size() == 3, "they stay when the others burst")
	check("ammo" in Save.data.told, "said once")
	g.ui.pops.clear()
	b._take_bullets()
	check(g.ui.pops.is_empty(), "...and never again")
	b.turn = "mine"
	var at = b.ammo_at(0, 3)
	check(b.ammo[0].land == floorf(b.ammo[0].land) and b.ammo[0].land - b.ammo[0].b >= b.AMMO_FLY, "in their places on a beat")
	b._step_ammo(0.01, b.ammo[0].land)
	check(b.ammo[0].p.distance_to(at) < 1.0, "they line up in front of the cat")
	b.steering = false
	b.score = 0
	b.tap(100.0)
	var thrown = b.score
	check(b.ammo[0].state == "thrown" and b.ammo[2].state == "mine" and b.ammo[0].to == b.singers[0].position, "a note throws its own bullet at the one who shot it")
	b.tap(101.0)
	check(b.notes[1].state == "perfect" and b.ammo[1].state == "lost" and b.ammo[2].state == "mine", "a note whose bullet hit the cat still counts, but throws nothing")
	check(thrown == int(100 * (1.0 + 1.0 / 25.0)) + b.AMMO_SCORE and b.score - thrown == int(100 * (1.0 + 2.0 / 25.0)), "a bullet thrown back pays %d" % b.AMMO_SCORE)
	b._step_ammo(b.AMMO_THROW + 0.01, 101.1)
	check(b.ammo.size() == 1, "and is gone when it lands, the empty ring with it")
	b._step_ammo(0.01, 103.0 + b.good_window() * 0.9 / g.song.spb)
	check(b.ammo[0].state == "mine", "a note that can still be hit keeps its bullet")
	b._step_ammo(0.01, 103.0 + b.good_window() * 1.1 / g.song.spb)
	check(b.ammo[0].state == "dropped" and b.notes[3].state == "sung", "when it is too late, it falls")
	b._step_ammo(0.7, 104.0)
	check(b.ammo.is_empty(), "...out of sight")
	# both halves of the duel have a name
	for clean in [true, false]:
		b = _turn("0...3...")
		b.shots = {0: {}}
		b.clean = clean
		for n in b.notes:
			n.state = "perfect"
		b._judge_turn()
		check(g.ui.pops.any(func(p): return p.t.begins_with("ALL SENT BACK!" if clean else "PERFECT TURN!")), "a perfect turn, everything dodged: %s" % clean)
	# always on the screen, off the hearts and the bar, one next to the other
	for of in range(1, 13):
		var ok = true
		for cat in [b.AREA.position, b.AREA.end, Vector2(b.AREA.position.x, b.AREA.end.y), b.CAT_HOME]:
			b.cat_pos = cat
			for i in of:
				var p = b.ammo_at(i, of)
				ok = ok and p.y - 21.0 > 100.0 and p.y + 21.0 < g.ui.TRACK_AT.position.y - 42.0 and p.x > 100.0 and p.x < 860.0
				ok = ok and (i == 0 or p.distance_to(b.ammo_at(i - 1, of)) > 26.0)
		check(ok, "%d bullets fit in front of the cat, wherever it is" % of)
	# held and back to front
	b = _turn("0==.3...", "reverse")
	for i in 2:
		b.notes[i].n = i
		b._fire(Vector2(900, 230), b.notes[i])
	b._step_bullets(0.01)
	b._take_bullets()
	check(b.ammo.map(func(a): return a.n) == [1, 0], "back to front they line up as they are played")
	b.tap(100.0)
	b.tap(101.0)
	check(b.ammo[1].state == "mine" and b.held != null, "a held note keeps its bullet")
	b.release(102.0)
	check(b.ammo[1].state == "thrown", "...until it is let go")
	# a whole planet: as many bullets as notes when nothing hit, all of them back after a turn without a miss
	for job in [[0, 1.0, 0.0], [0, 0.0, 0.0], [3, 1.0, 0.3]]:   # planet, dodges, misses
		Save.data.level = 1
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": job[2], "dodge": job[1], "seed": 5}
		g.fight("planet")
		b = g.battle
		var full = 0
		var short = 0
		var wrong = 0
		var left = 0
		var old = ""
		for f in 60 * 40:
			await process_frame
			if g.battle != b or b.choosing:
				break
			b.hearts = 5
			if b.turn == "ready" and old == "theirs":
				var real = b.notes.filter(func(x): return not x.fake).size()
				var mine = b.ammo.filter(func(a): return a.state == "mine").size()
				full += 1 if mine == real else 0
				short += 1 if mine == real - 1 else 0
				wrong += 1 if mine != real - (0 if b.clean else 1) or b.ammo.filter(func(a): return a.state == "lost").size() != real - mine else 0
			if b.turn == "" and old == "mine":
				left += b.ammo.filter(func(a): return a.state in ["mine", "lost"]).size()
				if job[2] == 0.0:
					left += b.ammo.filter(func(a): return a.state == "dropped").size()
			old = b.turn
		check(wrong == 0 and left == 0 and (full if job[1] == 1.0 else short) >= 3, "planet %d, dodge %.0f: %d full turns, %d with one missing, %d wrong, %d left over" % [job[0] + 1, job[1], full, short, wrong, left])
	# knocked out just before the flip: nothing lines up on a beaten cat. Beaten in the middle of a turn: the last bullet still lands
	for ko in [true, false]:
		Save.data.told.erase("ammo")
		g.planet = 0
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 5}
		g.fight("planet", {"powers": []} if not ko else {})
		b = g.battle
		while not (b.turn == "theirs" and song_past(b, b.turn_len - 0.3)):
			await process_frame
		if ko:
			b.hearts = 1
			b._lose_heart()
			var seen = 0
			for f in 50:
				await process_frame
				seen += b.ammo.size() if is_instance_valid(b) else 0
			check(seen == 0 and not "ammo" in Save.data.told, "knocked out just before the flip: no bullets, no tip")
		else:
			while b.turn != "mine":
				await process_frame
			b.hp = 0.5
			b.hp_floor = 0.0
			while b.hp > 0.0:
				await process_frame
			await frames(3)
			check(b.over and b.ammo.any(func(a): return a.state == "thrown"), "the bullet that beats the boss is seen")
	g.bot = {}
	g._end_fight()


# THE GIANT: dodge it all, play it all, and the last bullet of the line is a big one.
func _line_up(tune: String, hit: bool = false, mode: String = ""):
	var b = _turn(tune, mode)
	b.steering = false
	b.cat_pos = b.CAT_HOME
	b.turn = "ready"
	b.clean = not hit
	for i in b.notes.size():
		b.notes[i].n = i
		if not b.notes[i].fake:
			b._fire(Vector2(900, 230), b.notes[i])
	b._step_bullets(0.01)
	b.lost = [0] if hit else []
	b._take_bullets()
	b._bullets_to_sparks()
	b.turn = "mine"
	return b


func _boomed() -> bool:
	return g.ui.pops.any(func(p): return p.t == "KA-BOOM!")


func _giant() -> void:
	Save.data.told = ["ammo"]
	var b = _line_up("0.3.x.5.")
	check(b.giant and Save.data.told.count("giant") == 1 and g.ui.pops.any(func(p): return "gold one" in p.t), "a tune dodged: the last bullet is chosen, and the cat is told")
	g.song.time = (100.0 + 0.0) * g.song.spb + g.song.offset
	b.tap(100.0)
	check(b.giant_grown(100.1) == 0.5 and not _boomed(), "it grows with every note")
	b._step_ammo(1.0, 100.4)
	var last = b.ammo.filter(func(a): return a.i == 2)[0]
	check(last.grow > 0.49 and b.ammo.all(func(a): return a == last or a.grow == 0.0), "...only the last one")
	var score = b.score
	b.tap(101.0)
	b._step_ammo(0.01, 101.1)
	check(b.giant_grown(101.1) == 1.0 and not _boomed(), "all but the last are played: full size, a fake doesn't count")
	g.song.time = 103.0 * g.song.spb + g.song.offset
	score = b.score
	b.tap(103.0)
	check(last.state == "thrown" and last.big and b.stats.giants == 1 and _boomed() and not b.giant, "the last note throws THE GIANT")
	check(b.score - score == int(100 * (1.0 + 3.0 / 25.0)) + b.AMMO_SCORE + 3 * b.GIANT_SCORE + 200, "...and it pays")
	b._step_ammo(b.AMMO_THROW + 0.01, 103.2)
	check(not last in b.ammo and b.shake > 20.0, "it lands")
	# what costs it: a hit, a stray tap, a missed note, a short tune; what doesn't: a forgiven tap
	b = _line_up("0.3...5.", true)
	check(not b.giant, "hit by a bullet: no giant")
	b = _line_up("0.55")
	check(not b.giant, "RAPID FIRE: no giant")
	b = _line_up("0...5...")
	check(not b.giant, "two notes: no giant")
	for forgiven in [true, false]:
		b = _line_up("0.3...5.")
		b.forgive = 1 if forgiven else 0
		b.tap(100.0)
		b.tap(102.0)   # nothing there
		b.tap(101.0)
		b._step_ammo(1.0, 101.1)
		check(b.giant == forgiven and (b.ammo[-1].grow > 0.9) == forgiven, "a stray tap costs it, unless it is forgiven: %s" % forgiven)
		g.song.time = 103.0 * g.song.spb + g.song.offset
		b.tap(103.0)
		check(_boomed() == forgiven and b.stats.giants == (1 if forgiven else 0), "...boom: %s" % forgiven)
	b = _line_up("0.3...5.")
	b.tap(100.0)
	b._step_ammo(1.0, 101.0 + b.good_window() * 0.9 / g.song.spb)
	check(b.giant, "a note that can still be hit costs nothing yet")
	b._step_ammo(1.0, 101.0 + b.good_window() * 1.1 / g.song.spb)
	check(not b.giant and b.ammo.filter(func(a): return a.state == "mine")[0].grow < 0.01, "a missed note: it shrinks back")
	g.song.time = 103.0 * g.song.spb + g.song.offset
	b.tap(103.0)
	check(not _boomed() and b.stats.giants == 0 and b.notes[2].state == "perfect", "...and the last note is a note like the others")
	# back to front, the last one held
	b = _line_up("0==.3.5.", false, "reverse")
	for k in [100.0, 101.0]:
		b.tap(k)
	g.song.time = 102.0 * g.song.spb + g.song.offset
	b.tap(102.0)
	check(not _boomed() and b.giant and b.held != null, "a held note: not before it is let go")
	b.release(103.0)
	check(_boomed() and b.stats.giants == 1, "...then it flies")
	# the last one is held, but not to its end: nothing stays behind
	for job in [[102.2, false, "miss"], [102.2, true, "good"], [102.6, false, "good"]]:   # let go, SECOND CHANCE, what the note is worth
		b = _line_up("0.3.5==.")
		b.forgive = 1 if job[1] else 0
		for k in 3:
			b.tap(100.0 + k)
		b._step_ammo(1.0, 102.1)
		b.release(job[0])
		b._step_ammo(1.0, 102.7)
		check(not b.giant and not _boomed() and b.notes[2].state == job[2] and b.ammo.all(func(a): return a.grow < 0.05), "a last note let go early (%s): no giant, none left standing" % str(job))
	# SECOND CHANCE forgives one missed note, here too
	b = _line_up("0.3.5.3.")
	b.forgive = 1
	b.tap(100.0)
	b.tap(102.0)
	b._step_ammo(1.0, 102.1)
	check(b.giant and b.giant_grown(102.1) == 1.0, "SECOND CHANCE: a missed note is forgiven")
	g.song.time = 103.0 * g.song.spb + g.song.offset
	b.tap(103.0)
	check(_boomed() and b.flew == 4 * b.GIANT_SCORE, "...and the giant flies")
	# a stray just before the last note: that bullet is an ordinary one at once
	b = _line_up("0.3.5.3.")
	for k in 3:
		b.tap(100.0 + k)
	b._step_ammo(1.0, 102.3)
	b.tap(102.55)
	g.song.time = 103.0 * g.song.spb + g.song.offset
	b.tap(103.0)
	check(not _boomed() and b.ammo[-1].state == "thrown" and b.ammo[-1].grow == 0.0, "spoiled at the last moment: an ordinary bullet flies")
	# one headline for one thing
	b = _line_up("0.3.5.3.")
	for k in 4:
		g.song.time = (100.0 + k) * g.song.spb + g.song.offset
		b.tap(100.0 + k)
	b._judge_turn()
	check(g.ui.pops.any(func(p): return p.t.begins_with("GIANT HIT!  +200")) and not g.ui.pops.any(func(p): return "ALL SENT" in p.t), "it has its own headline")
	# he stays up for it; when it is lost he falls at once; a floor of the fight holds as before
	for job in [["all", 0.0], ["lost", 0.0], ["none", 0.0], ["lost", 1.0]]:
		b = _line_up("0.3.5.3.")
		b.in_boss = true
		b.boss = b.singers[0]
		b.hp_max = 100.0
		b.hp = 2.0
		b.hp_floor = job[1]
		for k in 3:
			b.tap(100.0 + k)
		check(b.hp == 1.0 and b.spared == (job[1] == 0.0), "nearly down: he waits for the giant")
		if job[0] == "all":
			g.song.time = 103.0 * g.song.spb + g.song.offset
			b.tap(103.0)
			check(b.hp == 0.0 and _boomed(), "...it beats him")
		else:
			if job[0] == "lost":
				b.wrong = true
				b._step_ammo(0.1, 102.5)
			else:
				b._lose_giant()
			check(b.hp == job[1] and not b.giant, "...or he falls when it is lost, unless the fight keeps him up")
		b.in_boss = false
		b.boss = null
	b = _line_up("0.3.57..")   # the last note before the one before it
	b.in_boss = true
	b.boss = b.singers[0]
	b.hp = 2.0
	b.hp_floor = 0.0
	b.tap(100.0)
	b.tap(101.0)
	g.song.time = 102.4 * g.song.spb + g.song.offset
	b.tap(102.4)
	check(not b.giant and not _boomed() and b.hp == 0.0, "the last note too early: no giant, nobody waits for one")
	b.in_boss = false
	b.boss = null
	# through a real turn: he is down after two notes, the giant never comes, and what is missed after that costs nothing
	g.planet = 0
	g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 5}
	g.fight("planet", {"powers": []})
	b = g.battle
	while not (b.turn == "mine" and b.giant):
		await process_frame
		b.hearts = 5
	b.hp = 0.5
	b.hp_floor = 0.0
	b.bot_plan = b.bot_plan.slice(0, 1)
	var missed = b.stats.miss
	while b.turn == "mine":
		await process_frame
	check(b.hp == 0.0 and b.stats.miss == missed and b.stats.giants == 0, "he falls, and the notes after that are no misses")
	g.bot = {}
	# what it does to a boss: a little more than the same notes without it
	var hurt = []
	for hit in [false, true]:
		b = _line_up("0.3.5.3.", hit)
		b.in_boss = true
		b.boss = b.singers[0]
		b.hp_max = 100.0
		b.hp = 100.0
		b.hp_floor = 0.0
		for k in 4:
			g.song.time = (100.0 + k) * g.song.spb + g.song.offset
			b.tap(100.0 + k)
		hurt.append(100.0 - b.hp)
		b.in_boss = false
		b.boss = null
	check(absf(hurt[0] - hurt[1] - 4 * b.GIANT_HIT) < 0.001 and hurt[0] < hurt[1] * 1.25, "a giant of 4 notes hits %.1f harder than %.1f" % [hurt[0] - hurt[1], hurt[1]])
	# full size: on the screen, off the bar below, wherever the cat is
	for of in range(3, 13):
		var ok = true
		for cat in [b.AREA.position, b.AREA.end, Vector2(b.AREA.position.x, b.AREA.end.y), b.CAT_HOME]:
			b.cat_pos = cat
			var p = b.ammo_at(of - 1, of) + b._giant_room({"i": of - 1, "of": of, "grow": 1.0})
			var r = b.AMMO_SIZE * b._giant_size(of) * 0.62 * 1.14
			ok = ok and p.y + r < g.ui.TRACK_AT.position.y and p.x + r < 950.0 and p.y - r > 100.0
		check(ok, "a giant of %d notes has room" % of)
	# not in the lesson; told twice, then never again
	Save.data.told = ["ammo", "giant", "boom"]
	b = _line_up("0.3...5.")
	check(b.giant and Save.data.told.count("giant") == 1 and g.ui.pops.is_empty(), "told until one has flown, then never again")
	b.lesson = {"step": 4}
	b._take_bullets()
	check(not b.giant, "not in the lesson")
	# a whole planet: who dodges and plays gets them, on the beat of the last note; who stands still doesn't
	for dodge in [1.0, 0.0]:
		g.planet = 0
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": dodge, "seed": 5}
		g.fight("planet", {"powers": []})
		b = g.battle
		var seen = 0
		var late = 0.0
		var due = 0
		var old = ""
		for f in 60 * 60:
			await process_frame
			if g.battle != b or b.over or b.stats.calls > 0:
				break
			b.hearts = 5
			b.hp = maxf(b.hp, b.hp_max * 0.7) if b.in_boss else b.hp
			b.meter = 0.0
			if b.turn == "mine" and old == "ready" and b.giant:
				due += 1
			if b.stats.giants > seen:
				seen = b.stats.giants
				late = maxf(late, absf(g.song.beat() - b.mine_start - b.notes.filter(func(x): return not x.fake).map(func(x): return x.m).max()) * g.song.spb)
			old = b.turn
		check((seen >= 3 and due - seen <= 1 and late < 0.04) if dodge == 1.0 else seen == 0, "dodge %.0f: %d giants of %d, %.3f s off the last note" % [dodge, seen, due, late])
	g.bot = {}
	g._end_fight()
	Save.data.told = []


func _touch(pressed: bool) -> void:
	var e = InputEventScreenTouch.new()
	e.index = 0
	e.pressed = pressed
	e.position = Vector2(900, 300)
	g._unhandled_input(e)


func _screens() -> void:
	g._end_fight()
	Save.data = Save.DEFAULTS.duplicate(true)
	g.press("title")
	await frames(2)
	check(g.ui.hit(Vector2(640, 360)) == "play", "the title's big button")
	g.press("play")
	check(g.screen == "battle" and g.battle.kind == "lesson", "the first PLAY is the lesson")
	await frames(3)
	g.press("skip")
	await frames(80)
	check(g.screen == "map" and Save.data.taught, "skipping it leads to the map")
	await frames(2)
	check(g.ui.hit(g.ui.node_at(0)) == "planet0" and g.ui.hit(g.ui.node_at(1)) == "", "only open planets can be picked")
	g.press("go")
	check(g.screen == "story", "a new planet starts with its story")
	g.press("fight")
	check(g.screen == "battle" and g.battle.planet == 0, "then the fight")
	await frames(2)
	g.press("pause")
	var at = g.song.time
	await frames(20)
	check(paused and g.song.time == at, "pausing stops the music and the fight")
	g.press("resume")
	await frames(30)
	check(paused and g.song.time == at, "KEEP PLAYING counts 3-2-1 first")
	await frames(90)
	check(not paused and g.song.time > at, "and they go on together")
	g.press("quit")
	check(g.screen == "map", "leaving goes to the map")
	for s in ["settings", "hats", "story", "title", "map"]:
		g.show_screen(s)
		await frames(3)
		check(not g.ui.buttons.is_empty(), "the %s screen has a way on" % s)
	Save.data.ended = true
	Save.data.unlocked = 7
	g.show_screen("map")
	g.press("side")
	g.planet = 5
	g.press("go")
	check(g.screen == "battle" and g.battle.world.twist == "SIDE B", "side B after the ending")
	g.press("quit")
	g.press("side")


# The top of the screen: nothing covers anything else.
func _top() -> void:
	var U = load("res://duel/ui.gd")
	var bar = U.BOSS_BAR.grow(3.0)
	Save.data.level = 0
	g.kos = 9
	g.bot = {}
	g.fight("planet", {"powers": ["lives"]})
	var most: int = g.battle.hearts_max
	g.kos = 0
	Save.data.level = 1
	check(most == 14, "CHILL, NINE LIVES and three knock-outs: 14 hearts, the most there can be")
	var fine = true
	for of in range(1, most + 1):
		var seen: Array = []
		for i in of:
			var h = U.heart_at(i, of)
			var box = Rect2(h[0] + Vector2(-15.5, -13) * h[1], Vector2(31, 30) * h[1])
			fine = fine and not box.intersects(bar) and box.position.x >= 20.0 and box.position.y >= 8.0 and box.end.y <= 72.0
			fine = fine and seen.all(func(x): return not x.intersects(box)) and h[1] >= 0.8
			seen.append(box)
	check(fine, "1 to 14 hearts: all to be seen, left of the boss's bar and over the POWER SOLO")
	check(U.heart_at(4, 5)[0].y == U.heart_at(0, 5)[0].y and U.heart_at(0, 5)[1] == 1.0, "a normal fight has one row of big hearts")
	fine = true
	var friend = Rect2(105 - 40, 130, 80, 80)   # the first backup singer, with its sway
	for job in [["planet", 2], ["jam", 4]]:   # the most power-ups you can have there
		for i in job[1]:
			var box = Rect2(U.power_at(i, job[0]) - Vector2(17, 17), Vector2(34, 34))
			fine = fine and not box.intersects(bar) and not box.intersects(friend) and box.position.y >= 68.0 and (job[0] == "jam" or not box.intersects(Rect2(26, 74, 250, 24)))
	check(fine, "power-up icons are clear of the bars and the backup singers")
	var u = g.ui
	for i in 8:
		g._end_fight()
		g.bot = {}
		g.planet = i
		g.fight("planet", {"powers": []})
		var b = g.battle
		await b.until(1.0)
		var now = g.song.beat()
		u.say("boss", b.world.boss.last, now, 4.0)
		u.big("ENCORE!", now, 3.0, Color.WHITE)
		await frames(2)
		var head = Rect2(640 - 160, u.big_y(u.bigs[-1], b) - 30, 320, 60)
		check(not head.intersects(u.bubble_at(u.says[-1])), "planet %d: his last words leave room for ENCORE!" % (i + 1))
	u.says.clear()
	u.big("DUEL!", g.song.beat(), 3.0, Color.WHITE)
	await frames(2)
	var y = u.big_y(u.bigs[-1], g.battle)
	u.say("boss", "x".repeat(50), g.song.beat(), 4.0)
	await frames(2)
	check(y == 168.0 and u.big_y(u.bigs[-1], g.battle) == y, "a headline keeps its usual place without a bubble, and never jumps")
	g._end_fight()
	g.planet = 0
	g.fight("planet", {"powers": []})
	g.battle.next_beat = 4.0
	g.battle._phrase(Worlds.parse("0.3.5..."), 4.0, "blind")
	u.say("boss", "x".repeat(50), 0.0, 8.0)
	await g.battle.until(4.2)
	check(u.says.is_empty() and u.bigs.any(func(x): return x.t == "LISTEN!" and x.lower == 0.0), "how to play a tune comes before his last remark, in its usual place")
	g._end_fight()
	g.planet = 0


# The power-ups come up right after a tune: a tap that belongs to it takes none.
func _cards() -> void:
	Save.data = Save.DEFAULTS.duplicate(true)
	var ways = {
		"a finger": func(i): g._down(g.ui.card_rect(i, 3).get_center(), 0),
		"a number key": func(i): g._key(_key_press(KEY_1 + i)),
		"the beat key": func(_i): g._key(_key_press(KEY_SPACE)),
		"the pad": func(_i): g._beat_button(true, -3),
	}
	for way in ways:
		for i in ([0, 1, 2] if way in ["a finger", "a number key"] else [0]):
			for planet in ([0, 7] if way == "a finger" else [1]):   # the first fight, and the fastest song
				g.planet = planet
				g.bot = {}
				g.fight("planet")
				var b = g.battle
				b.next_beat = 0.0
				b._pick_power()
				while not b.choosing:
					await process_frame
				var early = 0
				var dead = b.queue.any(func(e): return e[0] == b.cards_open and e[2])   # the sound they open with
				while g.song.beat() < b.cards_open + 0.1:   # a tap on the beat they open on, too
					ways[way].call(i)
					early += 1
					await process_frame
					dead = dead and not g.ui.buttons.any(func(x): return x[0].begins_with("card"))
				check(dead, "dark cards are no buttons, so they don't click either")
				check(early >= 55 and b.picked == -1 and b.powers.is_empty() and b.choosing, "%s that is still tapping takes no power-up (planet %d, %d frames)" % [way, planet + 1, early])
				check(b.cards_open - g.ui.cards_at <= 2.2 and is_zero_approx(fmod(b.cards_open, 2.0)), "the cards open on the beat, a moment later")
				await b.until(b.cards_open + b.CARDS_LIT)
				await frames(2)
				ways[way].call(i)
				check(b.picked == i and b.powers == [b.offer[i].id], "then %s takes card %d" % [way, i + 1])
				ways[way].call((i + 1) % 3)
				check(b.powers.size() == 1, "and only that one")
	# late to the table (a slow phone): still time to look, and all three have landed
	g.planet = 0
	for start in [3.0, 3.42, 3.55]:
		g.fight("planet")
		var late = g.battle
		await late.until(start)
		late.next_beat = 0.0
		late._pick_power()
		check(late.cards_open - g.ui.cards_at >= 1.5 and late.cards_open - g.ui.cards_at <= 2.5 and late.cards_open == roundf(late.cards_open), "cards that come up late open later too, on the beat")
	# a phone call while the cards are up: they are still there, and still open
	g.fight("planet")
	var f = g.battle
	f.next_beat = 0.0
	f._pick_power()
	await f.until(1.0)
	g.set_paused(true)
	await frames(150)
	g._key(_key_press(KEY_1))
	check(f.picked == -1 and f.choosing, "a pause doesn't open the cards")
	g.set_paused(false)
	await f.until(f.cards_open + 0.4)
	g.set_paused(true)
	g._key(_key_press(KEY_2))
	check(f.picked == -1, "a number key takes nothing under the pause menu")
	g.set_paused(false)
	await frames(2)
	g._down(g.ui.card_rect(2, 3).get_center(), 0)
	check(f.picked == 2, "and after it they open as always")
	g._end_fight()
	g.planet = 0


# What a power-up does can be read on its card and, for the whole fight, on the pause screen.
func _what_powers_do() -> void:
	var U = load("res://duel/ui.gd")
	var B = load("res://duel/battle.gd")
	var wide = func(t, size): return g.ui.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	check(U.POWER_SIZE >= 26, "what a power-up does is big enough for a phone")
	for p in Worlds.POWERS:
		var lines = p.text.split("\n")
		check(lines.size() <= 2 and Array(lines).all(func(l): return wide.call(l, U.POWER_SIZE) <= 270.0) and wide.call(p.name, 27) <= 270.0, "%s fits on its card" % p.name)
		check(wide.call(U.power_line(p), U.POWER_SIZE) <= U.powers_box(1).size.x - 122.0 - 20.0 and not "\n" in U.power_line(p), "%s fits on the pause screen" % p.name)
		check(Worlds.power(p.id) == p and U.art(p.icon) != null, "%s is found by its id" % p.name)
	check(U.power_line(Worlds.power("lives")) != Worlds.power("lives").text.replace("\n", " "), "later on, NINE LIVES doesn't say that the hearts are full")
	for job in [["planet", []], ["planet", ["echo"]], ["planet", ["singers", "lives"]], ["jam", ["chance", "lives", "metronome", "tiny"]]]:
		g.bot = {}
		g.fight(job[0], {"powers": job[1]} if job[0] == "planet" else {})
		g.battle.powers.assign(job[1])
		await frames(2)
		g.press("pause")
		await frames(2)
		var box = U.powers_box(job[1].size())
		var ids = g.ui.buttons.map(func(x): return x[0])
		check(ids == ["resume", "restart", "quit"] and g.ui.buttons.all(func(x): return x[1].position.x >= 0.0 and x[1].end.x <= 1280.0 and (job[1].is_empty() or not x[1].grow(6.0).intersects(box))), "%d power-ups: the pause buttons are clear of the list" % job[1].size())
		check(box.position.x >= 0.0 and box.position.y >= 130.0 and box.end.y <= 710.0, "and all of it is on the screen")
		for at in g.ui.buttons.map(func(x): return x[1].get_center()):
			g._down(at, 0)
		check(paused and g.resuming == 0.0 and g.screen == "battle", "a tap meant for a note, right after it stopped, presses nothing")
		await frames(20)
		g._down(g.ui.buttons[0][1].get_center(), 0)
		check(g.resuming > 0.0, "KEEP PLAYING is where it is drawn")
		await frames(3)
		g._end_fight()
	# taken: its picture lands among the others when the show goes on
	g.planet = 1
	g.fight("planet")
	var b = g.battle
	b.next_beat = 0.0
	b._pick_power()
	while not b.choosing:
		await process_frame
	await b.until(b.cards_open + B.CARDS_LIT)
	check(g.ui.landed_at < g.ui.clock - 5.0, "nothing has landed yet")
	b.choose(0)
	var from = g.song.beat()
	await b.until(from + 1.1)   # a phone call while the picture flies
	g.set_paused(true)
	var up = g.song.beat()
	await frames(30)
	check(b.choosing and g.song.beat() == up, "a pause holds the flying picture")
	g.set_paused(false)
	while b.choosing:
		await process_frame
	check(g.song.beat() - from < 1.5 and g.ui.clock - g.ui.landed_at < 0.1, "the new power-up lands in its place as the cards go")
	g._end_fight()
	g.ui.clear()
	check(g.ui.landed_at < 0.0, "and not again in the next fight")
	g.planet = 0


func _key_press(code: int) -> InputEventKey:
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


# Every boss trips on something else, and it is told in a way that fits and is true.
func _weak_spots() -> void:
	var Battle = load("res://duel/battle.gd")
	var count = func(rule, tune): return Worlds.stumbles(rule, tune).size()
	for job in [["march", [0, 4], 2], ["march", [0, 2, 4, 6], 0], ["march", [0, 2, 4], 1], ["march", [0], 1], ["march", [6], 0], ["march", [2, 6], 1], ["march", [0, 6], 1], ["follow", [0, 1, 3, 4], 1], ["claps", [2, 6], 1], ["claps", [0, 2, 6], 2], ["reps", [0, 2, 4], 0], ["naps", [0, 2, 4], 0], ["loops", [0, 1, 4], 0], ["claps", [0, 1, 2, 3, 6], 2], ["reps", [0, 1, 3, 4], 0], ["reps", [2, 3, 4], 1], ["naps", [0, 2, 4, 6], 0], ["naps", [0, 3, 6], 2],
			["loops", [0, 1, 4, 5], 0], ["loops", [0, 1, 6, 7], 2], ["loops", [4, 5], 0], ["ice", [0, 1, 2], 0], ["ice", [1, 2, 5, 6], 2], ["mirror", [0, 1, 6, 7], 2], ["mirror", [0, 2, 4], 0]]:
		check(count.call(job[0], job[1]) == job[2], "%s: %s trips him %d times" % job)
	var all = []   # every call there is
	for bits in range(1, 256):
		var tune = range(8).filter(func(k): return bits & (1 << k))
		if tune.size() <= Battle.CALL_NOTES:
			all.append(tune)
	var wide = func(t, size): return g.ui.bold.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	for rule in Worlds.TRIPS:
		var way = Worlds.TRIPS[rule]
		var gaps = Worlds.gaps(rule)   # he trips over what is left empty: every note is a bullet
		var bullets = func(t): return t.size() - (0 if gaps else count.call(rule, t))
		var there = all.filter(func(t): return t.size() <= way.get("notes", Battle.CALL_NOTES) and t.all(func(k): return k % way.get("step", 1) == 0))
		if gaps:
			check(count.call(rule, way.demo) == 2 and wide.call("Last hint: " + way.dark, 30) <= 540.0 and wide.call(way.dark.to_upper(), 25) <= 430.0 and wide.call(way.once, 25) <= 760.0, "%s: his demo shows both falls, and its words fit" % rule)
		else:
			check(count.call(rule, way.demo) == 1 and count.call(rule, way.demo.slice(0, -1)) == 0, "%s: the last note of the demo is the one that trips him" % rule)
		check(way.call in there and count.call(rule, way.call) >= 2 and bullets.call(way.call) >= 1 and way.call.size() >= way.get("tune", Battle.OWN_NOTES), "%s: there is a call that floors him, with something to dodge" % rule)
		check(there.all(func(t): return count.call(rule, t) <= 3 and bullets.call(t) >= 1), "%s: never more than three trips, never without a bullet" % rule)
		check(wide.call(way.short, 25) <= 430.0 and wide.call(way.tip, 30) <= 540.0 and wide.call(way.phew, 25) <= 760.0, "%s: its words fit" % rule)
	var rules = Worlds.LIST.map(func(w): return w.boss.trip)
	for w in Worlds.LIST:
		check(Worlds.TRIPS.has(w.boss.trip) and w.boss.brag != "" and g.ui.bold.get_string_size(w.boss.brag, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x <= 760.0, "%s gives his weak spot away" % w.boss.name)
	check(range(rules.size()).all(func(i): return rules.count(rules[i]) == 1), "every boss has his own")
	var most = all.map(func(t): return rules.filter(func(r): return count.call(r, t) >= 2).size()).max()
	check(most <= 4, "no call floors them all (the best: %d of 8)" % most)


# Tanky, the first boss, only knows the beats, and trips over the ones the cat leaves empty.
func _silence() -> void:
	Save.data = Save.DEFAULTS.duplicate(true)
	# the taps; what he sings; what he falls into; the tune he learns
	for job in [[[0, 4], [0, 4], [2, 6], "0...1..."], [[0, 2, 4], [0, 2, 4], [6], "0.3.1..."], [[2, 4, 6], [2, 4, 6], [], "..3.1.5."], [[0], [0], [2], ""], [[6], [6], [], ""], [[], [], [], ""],
			[[0, 1, 4], [0, 4], [2, 6], "0...1..."], [[0, 1, 3, 4], [0], [2], ""], [[0, 2, 4, 6], [0, 2, 4], [6], "0.3.1..."]]:   # a tap between the beats is lost, a fourth note too
		var b = _turn("0...3...")
		b.boss = b.singers[0]
		b.in_boss = true
		b.hp_max = 30.0
		b.hp = 30.0
		b.mode = "call"
		b.notes = []
		b.queue.clear()
		b.turn_start = 104.0
		b.call_left = b.call_most()
		b.cat_pos = b.CAT_HOME
		check(b.call_left == 3, "Tanky: three notes")
		for k in job[0]:
			b.tap(100.0 + k * 0.5)
		var got = b.notes.map(func(x): return int(x.b * 2.0))
		b._find_gaps()
		var holes = b.notes.filter(func(x): return x.has("gap"))
		check(got == job[1] and holes.map(func(x): return int(x.b * 2.0)) == job[2] and b._written() == job[3], "Tanky, taps %s: he sings %s, falls into %s, learns '%s'" % [job[0], got, holes.map(func(x): return x.b), b._written()])
		check(b.queue.filter(func(e): return e[0] >= 104.0).size() == 2 * (got.size() + holes.size()) and b.queue.all(func(e): return fmod(e[0], 1.0) == 0.0), "...all on the beat")
		b.turn = "theirs"
		b.clean = true
		b.hp = 30.0
		b.notes.sort_custom(func(x, y): return x.b < y.b)
		for n in b.notes:
			var hp = b.hp
			var shots = b.bullets.size()
			b._copy(n)
			check((b.hp < hp) == n.has("gap") and (b.bullets.size() > shots) != n.has("gap") and n.state == ("trip" if n.has("gap") else "sung"), "...a note is a bullet, a hole hurts him")
		g.ui.says.clear()
		b._call_verdict()
		var line = g.ui.says[-1].t
		check(b.stats.trips == job[2].size() and Save.data.flops[0] == (1 if job[2].size() == 2 else 0), "...%d trips count" % job[2].size())
		check((line.contains("LIGHTS OUT") if job[2].size() == 2 else line == Worlds.TRIPS.march.once if job[2].size() == 1 else line == Worlds.TRIPS.march.phew if got.size() > 1 else line.begins_with("That's all") if got.size() == 1 else line.begins_with("Cat got")), "...and he says so (%s)" % line)
		Save.data.flops[0] = 0
	# a beginner's thumb: a good part of a beat either side, but never two circles
	var b = _turn("0...3...")
	b.boss = b.singers[0]
	b.in_boss = true
	b.mode = "call"
	for off in [[-0.28, true], [0.28, true], [0.36, false], [-0.36, false]]:
		b.notes = []
		b.call_left = 3
		b.tap(102.0 + off[0])
		check((b.notes.size() == 1 and b.notes[0].b == 2.0) == off[1] and b.call_left == 2, "Tanky: a tap %.2f beats off %s" % [off[0], "lands" if off[1] else "is lost"])
	b.notes = []
	b.call_left = 3
	b.tap(99.65)
	check(b.notes.is_empty() and b.call_left == 3, "Tanky: a tap just before the bar costs nothing")
	for at in [100.0, 101.0, 102.0]:
		b.tap(at)
	check(b.call_left == 0 and b.trap(6), "Tanky: the hole on 4 is there when the notes are used up")
	# tapping blindly must not floor him
	var worst = 0
	for rate in range(20, 100, 3):
		for start in 4:
			b.notes = []
			b.call_left = 3
			var at = 99.7 + start * 0.1
			while at < 104.0:
				b.tap(at)
				at += 10.0 / rate / g.song.spb
			worst = maxi(worst, Worlds.stumbles("march", b._eighths()).size())
	check(worst <= 1, "Tanky: tapping 2 to 10 times a second trips him %d times at most" % worst)
	Save.data = Save.DEFAULTS.duplicate(true)


# CALL THE TUNE: the cat goes first, the boss copies and trips where he is weak.
func _call() -> void:
	check(load("res://duel/audio/trip.wav") != null, "the sound of a boss tripping")
	Save.data = Save.DEFAULTS.duplicate(true)
	Save.data.level = 1
	var s = 0.0
	for job in ["tune", "mash", "sloppy", "gold", "silent"]:
		g.planet = 1
		g.bot = {}
		g.fight("planet", {"powers": []})
		var b = g.battle
		b.queue.clear()
		s = g.song.spb
		b._enter(["grunt"])
		b.boss = b.singers[0]
		b.in_boss = true
		b.hp_max = 100.0
		b.hp = 100.0
		b.mode = "call"
		b.notes = []
		b.turn_len = 4.0
		b.mine_start = 100.0
		b.turn_start = 104.0
		b.call_left = b.CALL_NOTES
		b.turn = "mine"
		match job:
			"tune":
				b.tap(99.7)
				check(b.call_left == 5 and b.notes.is_empty(), "a tap before the bar costs nothing")
				for at in [100.0, 100.5 + 0.04 / s, 101.0, 102.5]:
					b.tap(at)
				b.tap(102.5 + 0.02 / s)
				check(b.notes.map(func(x): return x.b) == [0.0, 0.5, 1.0, 2.5] and b.call_left == 1, "taps on the grid become the cat's tune, the same spot counts once")
				check(b.hp < 100.0 and b.stats.perfect == 0 and b.combo == 0, "they hurt the boss, and leave the accuracy alone")
				var hp = b.hp
				b.cat_pos = b.CAT_HOME
				b._copy(b.notes[0])   # still in "mine": a long frame must not swallow the first note
				b.turn = "theirs"
				check(b.notes[0].state == "sung" and not b.bullets.is_empty() and b.hp == hp, "the boss copies a note on the beat: bullets")
				b.bullets.clear()
				b._copy(b.notes[1])
				check(b.notes[1].state == "trip" and b.bullets.is_empty() and b.hp < hp, "and trips over one between the beats: no bullets, it hurts")
				check(b.queue.filter(func(e): return e[0] >= 104.0 and e[2]).size() == 4, "every note of the tune is copied one bar later")
			"mash":
				for k in 60:
					b.tap(100.0 + k * 0.11 / s)
				check(b.notes.size() < 5 and b.call_left == 0, "mashing runs out of notes (%d landed)" % b.notes.size())
				b.hp = 0.0
				b.hearts = 1
				b._lose_heart()
				check(b.hearts == 1 and not b.over, "a beaten boss can't knock the cat out any more")
				b.hp = 50.0
			"sloppy":
				b.tap(100.25)
				check(b.notes.is_empty() and b.call_left == 4 and b.hp == 100.0, "a tap off the grid wastes a note")
				b.tap(101.0 + 0.6 * b.CALL_GRID[1] * 0.5)
				check(b.notes.size() == 1 and b.notes[0].b == 1.0, "a tap a little late still lands")
				g.song.offset_goal = g.song.offset + 0.1
				b.tap(102.0 + 0.1 / s)
				g.song.offset_goal = g.song.offset
				check(b.notes.size() == 2 and b.notes[1].b == 2.0, "a delay the game is still tuning to is taken off")
			"gold":
				var best = {}
				for tune in [[0, 1], [1, 3, 5, 7], [0, 2, 4, 6], [0, 1, 2, 3, 5]]:
					b.notes = []
					b.call_left = 5
					b.turn = "mine"
					b.hp = 100.0
					b.hearts = 3
					b.clean = true
					for slot in tune:
						b.tap(100.0 + slot * 0.5)
					b.turn = "theirs"
					for n in b.notes:
						b._copy(n)
					best[tune.size() * 10 + tune[0]] = 100.0 - b.hp
					check(b.notes.all(func(n): return n.state in ["sung", "trip"]), "what he can copy is a bullet, off-beats too")
					b._call_verdict()
					check(b.hearts == (3 if tune.size() == 2 else 4), "a clean dodge of two copied notes wins a heart, one doesn't (%s)" % [tune])
				check(best[50] > best[41] * 1.5 and best[50] > best[40] * 1.5, "beats and half beats together hit hardest (%s)" % best)
				b.notes = []   # five in a row for Sho: three trips, the third counts half
				b.world = b.world.duplicate(true)
				b.world.boss.trip = "reps"
				b.call_left = 5
				b.turn = "mine"
				for slot in 5:
					b.tap(100.0 + slot * 0.5)
				b.boss.position = Vector2(1010, 300)
				var costs = []
				g.ui.pops.clear()
				for n in b.notes:
					var hp = b.hp
					b._copy(n)
					costs.append(snappedf(hp - b.hp, 0.01))
				check(costs == [0.0, 0.0, 4.0, 4.0, 2.0], "a trip costs him a share of his health, the third one half (%s)" % [costs])
				var said = g.ui.pops.filter(func(p): return p.t in ["OOPS!", "WHOA!", "OOF!", "EEK!"])
				check(said.size() == 3 and said[0].t != said[1].t and said[0].p.distance_to(said[1].p) > 100.0, "two trips in a row don't write over each other")
				# the last notes get time to arrive, but not for ever
				for job2 in [[true, 1.7], [false, 0.9]]:
					b.bullets.clear()
					if job2[0]:
						b._bullet(b.cat_pos + Vector2(300, -200), Vector2(-1, 0), "royal_orb", 3.0, 5.0)
					var end = g.song.beat()
					await b._last_bullets(end)
					check(absf(g.song.beat() - end - job2[1]) < 0.1, "waits %.1f beats for the last bullets" % job2[1])
				# they may fly into the count-in: tapping along counts all the same
				b.mode = ""
				b.own_turn = true
				b.turn = "theirs"
				b.meter = 0.0
				b.counted = -1
				b.turn_start = 100.0
				b.mine_start = 108.0
				b.tap(102.0)
				check(b.meter == 0.0, "a tap while he plays counts for nothing")
				b.tap(105.0)
				check(b.meter == 1.0, "a tap on the 3 counts while his last bullet is in the air")
				# and before the call nothing is lost by tapping
				b.own_turn = false
				b.turn = ""
				b.mode = "call"
				b.showing = true
				b.notes = []
				b.call_left = 5
				b.tap(101.0)
				check(b.meter == 1.0 and b.notes.is_empty() and b.call_left == 5, "tapping during his example costs nothing")
				b.showing = false
			"silent":
				b.turn = "theirs"
				b._call_verdict()
				check(b.stats.hurt == 0 and b.hp == 100.0 and b.ui.says[-1].t.begins_with("Cat got"), "a cat that plays nothing is only teased")
	# ways it can end in the middle: the boss lives until he copies, then may fall; a knock-out has no verdict;
	# a knock-out by misses just before it doesn't use up the explanation; leaving and pausing are clean
	for job in ["dies", "echo", "knocked out", "misses", "leave", "explained"]:
		Save.data.called = false
		Save.data.told = []
		g.planet = 4
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 4}
		g.fight("planet", {"powers": ["echo"] if job == "echo" else []})
		var b = g.battle
		var copied = false
		var done = false
		for f in 60 * 200:
			await process_frame
			if g.battle != b or b.encore:
				break
			b.meter = 0.0
			if b.over and g.result.get("won") == false and job in ["misses", "knocked out"]:
				done = true
				b.ui.says.clear()
				await frames(60)
				break
			b.hearts = 5
			if job == "misses" and b.in_boss and b.stats.turns >= 1 and b.turn == "mine":
				b.hp = b.hp_max * 0.5
				b.hearts = 1
				b.melt = 0.0   # a turn from memory costs no heart
				b.bot_plan.clear()
			if job == "explained" and b.showing:   # pausing and leaving while he shows his weak spot
				g.press("pause")
				await frames(20)
				g.press("quit")
				await frames(30)
				done = g.screen == "map" and g.battle == null and not Save.data.told.any(func(x): return str(x).begins_with("trip_"))
				break
			if job in ["dies", "echo"] and b.in_boss and b.stats.turns >= 1 and b.mode != "call" and not b.called and b.turn == "":
				b.hp = minf(b.hp, 0.4)
			if b.mode == "call" and b.turn == "theirs":
				copied = true
				if job == "knocked out" and song_past(b, 3.0):
					b.hearts = 1
					b._lose_heart()
			if job == "leave" and b.mode == "call" and b.turn == "mine":
				g.press("pause")
				var at = g.song.time
				await frames(20)
				check(g.song.time == at and b.turn == "mine", "pausing stops the call")
				g.set_paused(false)
				g.press("quit")
				await frames(30)
				done = g.screen == "map" and g.battle == null
				break
		match job:
			"dies", "echo": check(copied and b.encore, "%s: a boss at his last bit of health still copies, falls, and the fight is won" % job)
			"knocked out": check(done and copied and g.ui.says.is_empty(), "knocked out by the copy: no verdict afterwards")
			"misses": check(done and not Save.data.called, "a knock-out just before the call keeps its explanation for later")
			"explained": check(done, "leaving during the explanation is clean, and it comes again")
			"leave": check(done, "leaving in the middle of the call leads to the map")
	# whole fights: once per boss, and the music's grid is kept; also with a delay
	for job in [[0, 0.0], [1, 0.0], [2, 0.0], [3, 0.0], [4, 0.0], [5, 0.0], [6, 0.0], [7, 0.25]]:
		Save.data.called = job[0] > 0
		Save.data.told = []
		Save.data.flops = Save.DEFAULTS.flops.duplicate()
		g.song.set_offset(job[1])
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 5}
		g.fight("planet", {"powers": []})
		var b = g.battle
		var brag = -1.0   # seconds his hint is up before the count-in
		var calls = []
		var trips = 0
		var late = 0.0
		var after = -1.0
		var leaked = false
		for f in 60 * 200:
			var before = b.queue.filter(func(e): return e[2])
			await process_frame
			if g.battle != b or b.encore:
				break
			b.hearts = 5
			b.meter = 0.0
			if brag < 0.0 and b.called and g.ui.says.any(func(s): return s.t == b.world.boss.brag):
				brag = (b.next_beat - 16.0 - g.song.beat()) * g.song.spb
			for e in before:
				if not e in b.queue:
					late = maxf(late, (g.song.sound_beat() - e[0]) * g.song.spb)
			if b.turn == "" and b.mode == "" and b.in_boss:
				b.winded = true   # the turn before it was a mess
			if b.mode == "call" and b.turn == "mine" and b.winded:
				leaked = true
			if b.mode == "call" and b.turn == "mine" and not b.mine_start in calls:
				calls.append(b.mine_start)
			if b.mode == "call" and b.turn == "theirs":
				trips = b.stats.trips
			elif not calls.is_empty() and after < 0.0 and b.turn == "theirs":
				after = b.turn_start - (4.0 if b.own_turn else 0.0)   # a nearly beaten boss goes on with the cat's tune, after a bar's pause
				if b.own_turn and after > calls[0] + 12.0:
					after -= 4.0   # or two
		check(calls.size() == 1 and trips >= 2 and Save.data.called, "planet %d: one call, and the boss trips (%d times)" % [job[0] + 1, trips])
		check(not calls.is_empty() and fmod(calls[0], 4.0) == 0.0 and (after < 0.0 or after == calls[0] + 12.0), "the call and the tune after it start on their bars")
		check((brag > 4.0) == (job[0] > 0) and "trip_" + b.world.boss.trip in Save.data.told, "his weak spot is told in time (%.1f s), once" % brag)
		if job[0] in [0, 1, 3]:   # the same boss again: he has tripped, so it goes quickly; if he hadn't, he would show it again
			for tripped in [true, false]:
				if not tripped:
					Save.data.told = []
				Save.data.flops[job[0]] = 0
				g.fight("planet", {"powers": []})
				b = g.battle
				var shown = false
				for f in 60 * 100:
					await process_frame
					b.hearts = 5
					b.meter = 0.0
					shown = shown or b.showing
					if b.turn == "mine" and b.mode == "call":
						break
				check(b.mode == "call" and shown != tripped and not b.showing, "planet %d: his example is shown until he has tripped once (%s)" % [job[0] + 1, tripped])
		check(not leaked, "the cat has its breath back for CALL THE TUNE")
		check(late < 0.04, "with %d ms of delay the copy starts in time (worst %d ms late)" % [int(job[1] * 1000), int(late * 1000)])
	g.bot = {}
	g.song.set_offset(0.0)
	g._end_fight()


# LIGHTS OUT: a boss who has flopped before gives no hints any more, and flopping him then is worth a medal.
func _lights() -> void:
	for w in Worlds.LIST:
		var wide = g.ui.bold.get_string_size(w.boss.get("dark", ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		check(wide > 0.0 and wide <= 760.0, "%s has something to say when he turns the lights out" % w.boss.name)
	Save.data = Save.DEFAULTS.duplicate(true)
	check(Save.data.flops == [0, 0, 0, 0, 0, 0, 0, 0] and Save.medals() == 0, "nobody starts with a medal")
	# planet, side B, flops before, the bot's call (-1: nothing), stats kept from a try that ended in a knock-out, flops after
	for job in [[1, false, 0, 5, 0, 1], [1, false, 1, 5, 0, 2], [2, false, 1, 5, 0, 2], [3, false, 1, 5, 0, 2], [4, false, 1, 5, 0, 2], [5, false, 1, 5, 0, 2], [6, false, 1, 5, 0, 2], [7, false, 1, 5, 0, 2],
			[0, false, 0, 5, 0, 1], [0, false, 1, 5, 0, 2], [0, false, 1, -1, 0, 1], [0, false, 1, 99, 0, 2], [0, true, 1, 5, 0, 2], [1, false, 2, 5, 0, 2], [1, false, 1, -1, 0, 1], [1, false, 2, -1, 0, 2], [1, false, 1, 5, 1, 1], [1, false, 1, 99, 0, 2]]:
		var what = "planet %d%s, %d before, call %d, lit %d" % [job[0] + 1, " B" if job[1] else "", job[2], job[3], job[4]]
		var falls = job[3] == 99   # his second trip is what beats him
		Save.data.called = true
		Save.data.told = ["dark"] if job[0] == 2 else []
		for w in Worlds.TRIPS:
			Save.data.told.append("trip_" + w)
		Save.data.flops = Save.DEFAULTS.flops.duplicate()
		Save.data.flops[job[0]] = job[2]
		g.planet = job[0]
		g.side_b = job[1]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 5 if falls else maxi(job[3], 0)}
		g.fight("planet", {"powers": []})
		var b = g.battle
		b.stats.lit = job[4]
		var dark = job[2] > 0 and job[4] == 0
		var read = -1.0   # seconds the headline is up
		var out = -1.0
		var mine = false
		var bad = ""
		var said = ""
		var shone = -100.0
		for f in 60 * 200:
			await process_frame
			if g.battle != b or b.encore:
				break
			b.hearts = 5
			b.meter = 0.0
			if not b.called or b.own_turn:
				continue
			for h in g.ui.bigs:
				if h.t == "LIGHTS OUT!" and read < 0.0:
					read = h.len * g.song.spb
			if b.unlit and out < 0.0:
				out = g.song.beat()
			if b.showing:
				bad = "he shows his example"
			if b.mode == "call" and b.turn in ["ready", "mine"]:
				if job[3] == -1:
					b.bot_plan.clear()
				mine = true
				if b.unlit != dark or b.dark != dark:
					bad = "the lights are wrong"
			if b.mode == "call" and b.turn == "theirs":
				if falls:
					b.hp = minf(b.hp, 0.4 if b.stats.trips == 1 else b.hp_max)
				if b.unlit:
					bad = "he shoots in the dark"
			shone = maxf(shone, g.ui.medal_at)
			for s in g.ui.says:
				if s.t.contains("LIGHTS OUT!") and s.t.begins_with("My feet"):
					said = s.t
			if mine and b.mode != "call" and b.turn != "":
				break
		check(mine and bad == "", "%s: %s" % [what, bad if bad != "" else "dark only while the cat calls"])
		check((out >= 0.0) == dark and (not dark or absf(out - roundf(out / 4.0) * 4.0) < 0.05), "%s: the lights go out on a bar line (%.2f)" % [what, out])
		check((read > 1.4) == dark and (job[0] == 2 or not dark or read > 3.4), "%s: time to read it, more the first time (%.1f s)" % [what, read])
		check(Save.data.flops[job[0]] == job[5], "%s: %d after" % [what, Save.data.flops[job[0]]])
		check(("trip_" + b.world.boss.trip in Save.data.told) == (job[3] != -1), "%s: forgotten how? Next time the hints are back" % what)
		var won = job[2] == 1 and job[5] == 2
		if falls:
			check(b.stats.tunes == b.stats.turns + 1, "%s: the copy that beats him counts as a tune too (%d of %d)" % [what, b.stats.tunes, b.stats.turns + 1])
		check(b.stats.medal == (1 if won else 0) and (shone > 0.0) == (won and not falls), "%s: a medal is won once, and shown" % what)
		check((said != "") == (not dark), "%s: he says what comes next" % what)
	# knocked out by the copy, then BACK TO THE BOSS: forgotten, or flopped with the lights on: they are on; else out again
	for job in [[1, [0, 4], false], [1, [0, 1, 4], true], [0, [0, 1, 4, 5], false]]:   # flops before, the taps, dark in the retry
		Save.data = Save.DEFAULTS.duplicate(true)
		Save.data.called = true
		Save.data.told = ["trip_follow"]
		Save.data.flops[1] = job[0]
		g.planet = 1
		g.kos = 0
		g.side_b = false
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 5}
		g.fight("planet", {"powers": []})
		for try_ in 2:
			var b = g.battle
			var seen = false
			for f in 60 * 200:
				await process_frame
				if b.over:
					break
				b.hearts = 5
				b.meter = 0.0
				if b.mode != "call":
					continue
				if b.turn == "ready" and not seen:
					seen = true
					check(b.dark == ([job[0] > 0, job[2]][try_]) and b.unlit == b.dark, "call %s, try %d: %s" % [job[1], try_ + 1, "dark" if b.dark else "lit"])
					if try_ == 1:
						break
					b.bot_plan = job[1].map(func(k): return [b.mine_start + k * 0.5, "tap"])
				if b.turn == "theirs" and song_past(b, 3.2):
					b.hearts = 1
					b._lose_heart()
			if try_ == 0:
				g.bot = {}   # a bot's game would quit now
				for f in 200:
					if g.screen == "ko":
						break
					await process_frame
				check(seen and g.screen == "ko" and Save.data.flops[1] == 1, "knocked out by the copy of %s" % [job[1]])
				g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": 5}
				g.press("retry")
	Save.data = Save.DEFAULTS.duplicate(true)
	g.side_b = false
	g.bot = {}
	g._end_fight()


# LAST CHORUS: the boss has learned the tune the cat called.
func _chorus() -> void:
	for w in Worlds.LIST:
		check(w.boss.get("learned", "") != "" and w.boss.learned.length() <= 46, "%s has something to say about it, and it fits" % w.boss.name)
	var b = _turn("0.3.5.7.")
	b.notes = []
	for slot in [6, 0, 1]:
		b.notes.append(Worlds.parse(".".repeat(slot) + str(b.CALL_TUNE[slot]))[0])
	check(b._written() == "03....5.", "the called notes become a tune, whatever their order")
	b.notes.pop_back()
	b.world = Worlds.LIST[1]
	check(b._written() == "", "two notes are no tune (but for Tanky)")
	# its notes hit harder, a perfect turn of it is worth more
	var hits = []
	for own in [false, true]:
		b = _turn("03.5....")
		b.boss = b.singers[0]
		b.in_boss = true
		b.hp_max = 100.0
		b.hp = 100.0
		b.own_turn = own
		for t in [100.0, 100.5, 101.5]:
			b.tap(t)
		var score = b.score
		b._judge_turn()
		hits.append([100.0 - b.hp, b.score - score])
	check(absf(hits[1][0] - hits[0][0] * b.OWN_HIT) < 0.001 and hits[1][1] == hits[0][1] + 300, "the cat's own tune hits harder and pays more (%s)" % [hits])
	b.own = "03.5...."
	b.hp = 40.0
	b.hp_floor = b._lowest()
	b._hurt_boss(60.0)
	check(b.hp == 15.0, "nothing beats him before he has played it")
	b.hp = 4.0
	b.hp_floor = b._lowest()
	b._hurt_boss(1.0)
	check(b.hp == 4.0, "and he never wins health back by it")
	b.learned = true
	b.hp_floor = b._lowest()
	b._hurt_boss(60.0)
	check(b.hp == 0.0, "after it, everything counts")
	# he falls when it is over, by a real hit only
	for hits_ in [0, 1]:
		b = _turn("03.57...")
		b.planet = 4
		b.boss = b.singers[0]
		b.in_boss = true
		b.hp_max = 50.0
		b.hp = 0.6
		b.hp_floor = 0.6
		b.own_turn = true
		b.forgive = 1 - hits_
		b.clean = false
		if hits_:
			b.tap(100.0)
		check(b.hp == 0.6, "he doesn't fall in the middle of the cat's tune")
		for n in b.notes:
			if n.state == "sung":
				b._miss(n)
		b._fall()
		g.ui.clear()
		b._judge_turn()
		check((b.hp == 0.0) == (hits_ == 1), "one hit beats him in the end, a forgiven note doesn't (%d)" % hits_)
		check(b.hearts == (5 if hits_ else 4) and g.ui.pops.any(func(p): return "-1 HEART" in p.t) == (hits_ == 0), "and a won fight costs no heart")
	b = _turn("0.3.5.7.")
	b.own = "03.5...."
	# the first one ever leaves time to read; it is kept in the same list as the planets' stories
	Save.data.told = [0, 3]
	var waits = []
	for k in 2:
		b.next_beat = 0.0
		b.queue.clear()
		b._own_intro(true)
		waits.append(b.next_beat - g.song.beat())
		check(b.queue.size() == 1 + 2 * 3 and b.queue.all(func(e): return e[0] > g.song.beat()), "the cat hums its tune in the bar before, and none of it is late")
	check(waits[0] >= 6.0 and waits[0] <= 10.0 and waits[1] >= 4.0 and waits[1] <= 8.5 and Save.data.told == [0, 3, "chorus"] and 3 in Save.data.told and not 4 in Save.data.told, "the first last chorus is explained slowly, once")
	# whole fights
	for job in [[0, 5, ""], [0, 5, "win"], [1, 4, ""], [4, 1, "solo"], [7, 0, "delay"], [5, 4, "win"], [1, 4, "retry"], [3, 4, "knocked out"], [2, 4, "leave"]]:   # planet, the bot's call
		Save.data.called = true
		g.song.set_offset(0.25 if job[2] == "delay" else 0.0)
		g.planet = job[0]
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 4, "call": job[1]}
		g.fight("planet", {"powers": ["echo", "singers"] if job[2] == "retry" else []})   # with a "kept" it starts at the boss
		b = g.battle
		var wrote = []
		var paid = false
		var ended = 0   # notes hit when he fell
		var lowest = 1.0   # share of his health before he has played it
		var turns = []   # [start, was it the cat's tune, its notes]
		var late = 0.0
		var soloed = false
		var line = ""
		var out = false
		for f in 60 * 240:
			var before = b.queue.filter(func(e): return e[2])
			await process_frame
			if g.battle != b:
				break
			if b.encore:
				break
			paid = paid or g.ui.pops.any(func(x): return x.t.begins_with("THAT'S MY TUNE"))
			if b.own != "" and not b.learned:
				lowest = minf(lowest, b.hp / b.hp_max)
			if b.own_turn and b.hp > 0.0:
				ended = b.notes.filter(func(x): return x.state in ["perfect", "good"]).size()
			for x in g.ui.bigs:
				line = x.sub if x.t == "DUEL WON!" else line
			if b.over:
				if job[2] == "knocked out" and g.result.get("won") == false:
					g.bot = {}   # with a bot the game would quit here
					await frames(90)
					out = g.screen == "ko" and g.battle == null
					break
				continue
			b.hearts = 5
			b.meter = b.METER_FULL if job[2] == "solo" and b.own != "" and b.hp < b.hp_max * 0.3 and turns.all(func(x): return not x[1]) else 0.0
			soloed = soloed or b.soloing
			for e in before:
				if not e in b.queue:
					late = maxf(late, (g.song.sound_beat() - e[0]) * g.song.spb)
			if b.mode == "call":
				wrote = b.notes.filter(func(x): return not x.has("gap")).map(func(x): return [x.b, x.p])
				wrote.sort()
			elif b.in_boss and b.turn == "theirs" and (turns.is_empty() or turns[-1][0] != b.turn_start):
				turns.append([b.turn_start, b.own_turn, b.notes.map(func(x): return [x.b, x.p])])
				if b.own_turn and turns.filter(func(x): return x[1]).size() == 1:
					check(b.hp < b.hp_max * 0.3 and not soloed, "the cat's tune opens the last chorus, a solo has to wait")
				if turns.filter(func(x): return x[1]).size() < 2 and not job[2] in ["win", "retry"]:
					b.hp = maxf(b.hp, b.hp_max * 0.28) if b.own_turn else b.hp   # he lives to play it twice
			if b.own_turn and b.turn == "mine":
				if job[2] in ["win", "retry"]:
					b.hp = minf(b.hp, 1.0)
				elif job[2] == "knocked out":
					b.hearts = 1
					b._lose_heart()
				elif job[2] == "leave":
					g.press("quit")
					await frames(30)
					out = g.screen == "map" and g.battle == null
					break
		var mine = turns.filter(func(x): return x[1])
		check(not mine.is_empty() and mine.all(func(x): return x[2] == wrote and fmod(x[0], 4.0) == 0.0), "planet %d %s: the boss plays exactly what the cat called, on the bar (%s)" % [job[0] + 1, job[2], wrote])
		check(lowest >= 0.05, "he is not worn down before he has played it (%d%%)" % int(lowest * 100))
		check(late < 0.04, "and every sound starts in time (worst %d ms late)" % int(late * 1000))
		if job[2] in ["knocked out", "leave"]:
			check(out, "%s in the middle of it: a clean end" % job[2])
		elif job[2] in ["win", "retry"]:
			check("YOUR tune" in line and paid and ended == wrote.size(), "%s: a boss beaten by the cat's own tune falls after its last note, it pays, and the finale says so" % job[2])
		else:
			check(range(1, turns.size()).all(func(k): return not (turns[k][1] and turns[k - 1][1])), "his tunes and the cat's take turns")
	g.bot = {}
	g.song.set_offset(0.0)
	g._end_fight()


func song_past(b, beats: float) -> bool:
	return g.song.beat() > b.turn_start + beats


# Leaving in the middle of anything must not leave a fight running in the background.
func _stopping() -> void:
	for wait in [10, 200, 700]:
		g.planet = 1
		g.fight("planet")
		await frames(wait)
		g.press("quit")
		await frames(30)
		var fights = g.get_children().filter(func(n): return n is Node2D and n.has_method("run_planet"))
		check(fights.is_empty() and not g.get_tree().paused, "a fight left after %d frames is gone" % wait)


# Bugs the first review found (2026-12-23): they stay fixed.
func _reviewed() -> void:
	Save.data = Save.DEFAULTS.duplicate(true)
	Save.data.taught = true
	# two fingers: only the one that holds can let go
	var b = _turn("0==.3...")
	g.fingers = {}
	b.tap(100.0)
	g.fingers = {0: true}
	g._up(1)
	check(b.held != null, "a second finger lifted doesn't end a held note")
	g._up(0)
	check(b.held == null, "the holding finger does")
	# the last note of a boss
	b = _turn("0.3.5.7.")
	b.boss = b.singers[0]
	b.in_boss = true
	b.hp = 1.0
	b.hp_max = 1.0
	b.tap(100.0)
	check(b.hp == 0.0, "the last hit takes the boss down")
	# a forgiven note beats its mouse
	b = _turn("0...3...")
	b.forgive = 1
	b.tap(100.0)
	b._miss(b.notes[1])
	check(b.notes[1].state == "good" and not b.singers[0].alive, "SECOND CHANCE beats the mouse too")
	# tapping along with the count-in
	b = _turn("0...3...")
	b.turn = "ready"
	b.tap(97.0)
	b.tap(97.1)
	b.tap(98.0)
	b.tap(98.5)
	check(b.meter == 2.0 and not b.wrong and b.notes[0].state == "sung", "tapping 3-2-1 charges the solo once a beat and never hurts")
	# the walls
	b = _turn("0...")
	b.turn = "theirs"
	b.steering = true
	b.arrived = true
	b.cat_pos = Vector2(95, 500)
	b.drag = Vector2(-300, 0)
	await frames(20)
	check(b.cat_pos.x == b.AREA.position.x and b.cat_pos.y == 500.0, "the left wall is just a wall")
	# the encore can't hurt
	b = _turn("0...3...")
	b.encore = true
	b.hearts = 1
	b._miss(b.notes[0])
	b._miss(b.notes[1])
	b._judge_turn()
	check(b.hearts == 1 and not b.over, "nothing can go wrong in the encore")
	# easier never wraps round to expert; the lesson comes before the jams; skip is instant
	Save.data.level = 0
	g.result = {"at_boss": false}
	g.press("easier")
	check(Save.data.level == 0, "EASIER stops at CHILL")
	Save.data.level = 1
	Save.data.taught = false
	g.press("jam")
	check(g.battle.kind == "lesson", "the lesson comes before the first jam")
	g.press("skip")
	check(g.screen == "map" and g.battle == null, "SKIP leaves the lesson at once")
	# the daily jam: the same tunes whatever the frame rate, difficulty or luck
	var jams = []
	for run in 2:
		Save.data.level = run * 2
		g.bot = {"sd": 0.01, "miss": 0.0, "dodge": 1.0, "seed": 9}
		g.daily = false
		g.fight("jam")
		var tunes = []
		var last = null
		for f in 60 * 45:
			await process_frame
			if run == 1 and f % 3 == 0:
				g.battle.shake = 5.0
				g.battle.rng.randf()
			if g.battle == null:
				break
			g.battle.hearts = 5
			if g.battle.turn == "theirs" and (last == null or last != g.battle.turn_start):
				last = g.battle.turn_start
				tunes.append(g.battle.notes.map(func(x): return [x.b, x.p, x.hold, x.fake]))
		jams.append(tunes.slice(0, 5))
	check(jams[0].size() == 5 and str(jams[0]) == str(jams[1]), "one seed, one jam")
	g.bot = {}
	g._end_fight()
	Save.data.level = 1

	# steady late taps move the game to the player; uneven ones don't
	g.song.set_offset(0.0)
	b = _turn("0.3.5.7.")
	for i in 9:
		b.drift.append(0.19 + 0.01 * (i % 3))
	b._tune_in()
	check(g.song.offset_goal > 0.12 and g.song.offset < 0.01, "always 200 ms late (Bluetooth): the game moves over, slowly")
	g.song.set_offset(0.0)
	b.drift = [0.2, -0.2, 0.1, -0.1, 0.15, -0.15, 0.05, -0.05, 0.2]
	b._tune_in()
	check(g.song.offset_goal == 0.0, "uneven taps don't")
	# with a delay, the mice's first note still starts in time
	for delay in [0.0, 0.25]:
		g.song.set_offset(delay)
		g.planet = 5
		g.bot = {"sd": 0.0, "miss": 0.0, "dodge": 1.0, "seed": 3}
		g.fight("planet")
		b = g.battle
		var late = 0.0
		for f in 60 * 40:
			var before = b.queue.filter(func(e): return e[2])
			await process_frame
			if g.battle != b:
				break
			b.hearts = 5
			for e in before:
				if not e in b.queue:
					late = maxf(late, (g.song.sound_beat() - e[0]) * g.song.spb)
		check(late < 0.04, "with %d ms of delay every planned sound starts in time (worst %d ms late)" % [int(delay * 1000), int(late * 1000)])
	g.song.set_offset(0.0)
	g.bot = {}
	g._end_fight()
