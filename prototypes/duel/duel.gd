extends Node2D










const Song = preload("res://prototypes/duel/duel_song.gd")
const Actor = preload("res://prototypes/duel/duel_actor.gd")
const Ui = preload("res://prototypes/duel/duel_ui.gd")

const PERFECT: float = 0.07
const GOOD: float = 0.18   # touch screens answer a little late
const CAT_HOME: = Vector2(310, 330)
const CAT_SPEED: float = 560.0
const CAT_CORE: float = 12.0
const HEARTS: int = 5
const METER_FULL: float = 78.0
const BOSS_HP: float = 106.0
const PINK: = Color(1.0, 0.42, 0.75)
const MINT: = Color(0.45, 1.0, 0.82)
const GOLD: = Color(1.0, 0.84, 0.36)
const POWERS: = [
	{"name": "BACKUP SINGERS", "text": "Your three friends each\nadd a hit to every tap", "icon": "companion_kiwi"},
	{"name": "ECHO", "text": "A perfect tap fires again\nhalf a beat later", "icon": "shot_fish"},
	{"name": "SECOND CHANCE", "text": "One missed tap a turn\nis forgiven", "icon": "yarn"},
]

const STARS: = [Vector2(330, 190), Vector2(930, 230), Vector2(360, 440), Vector2(950, 480)]
const SOLO_TAPS: = [8.0, 9.0, 10.0, 10.5, 11.0, 11.5]

var auto: bool = "--auto" in OS.get_cmdline_user_args()
var menu: bool = true
var lesson: Dictionary = {}
var skip: bool = false
var taught: bool = false
var targets: Array = []
var practice: String = ""
var errors: Array = []
var touch: bool = false
var drag: = Vector2.ZERO
var song = Song.new()
var ui = Ui.new()
var stage: = Node2D.new()
var layer_fx: = Node2D.new()
var cat: = Sprite2D.new()
var cat_tex: Texture2D
var cat_pos: = Vector2(-160, 330)
var cat_vel: = Vector2.ZERO
var cat_kick: float = 0.0
var cat_safe: float = 0.0
var mech: bool = false
var singers: Array = []
var friends: Array = []
var boss = null
var bullets: Array = []
var beams: Array = []
var sparks: Array = []
var rings: Array = []
var queue: Array = []
var next_beat: float = 0.0
var rng: = RandomNumberGenerator.new()


var notes: Array = []
var turn_len: float = 4.0
var turn_start: float = -100.0
var mine_start: float = -100.0   # the beat your answer starts on (after the count-in)
var turn: String = ""
var chance: int = 0
var clean: bool = true
var wrong: bool = false
var hearts: int = HEARTS
var meter: float = 0.0
var hp: float = BOSS_HP
var hp_floor: float = 4.0
var power: int = -1
var streak: int = 0
var stats: = {"taps": 0, "perfect": 0, "good": 0, "miss": 0, "turns": 0, "perfect_turns": 0, "hits_taken": 0}
var in_boss: bool = false


var zoom: float = 1.0
var zoom_goal: float = 1.0
var focus: = Vector2(640, 360)
var focus_goal: = Vector2(640, 360)
var shake: float = 0.0
var bars_goal: float = 0.0
var flash: = Color(1, 1, 1, 0)
var heat: float = 0.0
var choosing: bool = false
var tracing: bool = false
var trace: PackedVector2Array = []
var stars_hit: Array = []
var cursor: = Vector2(640, 360)
var solo_start: float = 0.0
var soloing: bool = false
var solo_done: Array = []
var megabeam: float = 0.0
var art: Dictionary = {}
var auto_taps: Array = []
var lag: float = 0.0
var lag_beat: float = 0.0
var finished: bool = false
var arrived: bool = false
var start_beat: float = 0.0


func _ready() -> void:
	rng.seed = 12
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--lag="):
			lag = float(a.trim_prefix("--lag="))
	Game.tutorial_mode = true
	add_child(song)
	add_child(stage)
	var sky = load("res://scenes/levels/starfield.gd").new()
	sky.z_index = -60
	stage.add_child(sky)
	var backdrop = load("res://scenes/levels/planet_backdrop.gd").new()
	stage.add_child(backdrop)
	backdrop.set_level(5)
	var floor_node: = Node2D.new()
	floor_node.z_index = -20
	floor_node.draw.connect(_draw_floor.bind(floor_node))
	stage.add_child(floor_node)
	set_meta("floor", floor_node)
	cat_tex = load("res://Art/Popo-AnimationSheet.png")
	cat.texture = cat_tex
	cat.hframes = 10
	cat.vframes = 5
	cat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cat.z_index = 10
	stage.add_child(cat)
	layer_fx.z_index = 20
	layer_fx.draw.connect(_draw_fx)
	stage.add_child(layer_fx)
	var canvas: = CanvasLayer.new()
	add_child(canvas)
	ui.duel = self
	canvas.add_child(ui)
	# playtest (phone): far too quiet on a phone speaker (was -3 dB); the limiter keeps the big hits clean
	AudioServer.set_bus_volume_db(0, 2.0)
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	if OS.has_feature("web") and "autopilot" in str(JavaScriptBridge.eval("location.search", true)):
		auto = true
	if auto:
		await get_tree().create_timer(0.3).timeout
		begin("--tutorial" in OS.get_cmdline_user_args())



func begin(learn: bool) -> void:
	if not menu:
		return
	menu = false
	song.start()
	if learn:
		await _tutorial()
	_run()




func _run() -> void:
	if taught:
		_enter([["grunt", 0], ["dasher", 1], ["splitter", 2]])
	else:
		await _intro()
		await _mice([["grunt", 0], ["weaver", 1]], [n(0, 0, "BOOM", 0), n(2, 3, "BOOM", 1)])
	await _mice([["grunt", 0], ["dasher", 1], ["splitter", 2]], [n(0, 0, "BOOM", 0), n(1, 1, "BOOM", 1), n(2.5, 3, "ba", 2), n(3, 5, "BOOM", 2)])
	await _mice([["gunner", 0], ["splitter", 1], ["weaver", 2]], [n(0, 5, "BOOM", 0), n(0.5, 5, "ba", 0), n(1.5, 4, "BOOM", 1), n(2.5, 3, "BOOM", 2)], 3)
	await _mice([["bomber", 0], ["grunt", 1], ["dasher", 2], ["gunner", 3]], [n(0, 3, "BOOM", 0), n(0.75, 4, "ba", 1), n(1.5, 5, "BOOM", 1), n(2.5, 6, "ba", 2), n(3, 7, "BOOM", 3)])
	await _pick_power()
	await _boss_intro()
	await _phrase([n(0, 5, "BOOM"), n(1, 4, "BOOM"), n(1.5, 5, "ba"), n(2.5, 3, "ba"), n(3, 0, "BOOM")])
	await _phrase([n(0, 0, "BOOM"), n(0.5, 1, "ba"), n(1, 3, "BOOM"), n(2, 4, "BOOM"), n(3, 3, "BOOM"), n(3.5, 1, "ba")])
	ui.say("squeak", "Watch the SCRATCH, kitty. Don't play that one!", next_beat, 6.0)
	await _phrase([n(0, 3, "BOOM"), n(1, 4, "BOOM"), n(2, 0, "SCRATCH", 0, true), n(3, 5, "BOOM")])
	await _phrase([n(0, 5, "BOOM"), n(0.5, 5, "ba"), n(1.5, 0, "SCRATCH", 0, true), n(2, 6, "BOOM"), n(2.5, 0, "SCRATCH", 0, true), n(3, 7, "BOOM")])
	ui.say("squeak", "Cute. Now remember TWO bars!", next_beat, 5.0)
	await _phrase([n(0, 0, "BOOM"), n(1, 3, "BOOM"), n(1.5, 4, "ba"), n(2, 5, "BOOM"), n(3, 4, "BOOM"),
		n(4, 3, "BOOM"), n(4.5, 4, "ba"), n(5.5, 5, "ba"), n(6, 6, "BOOM"), n(7, 5, "BOOM")], 8.0)
	var solo_played: bool = false
	if meter >= METER_FULL:
		solo_played = true
		await _solo()
	hp_floor = 9.0
	await _phrase([n(0, 5, "BOOM"), n(0.5, 5, "ba"), n(1, 6, "BOOM"), n(1.5, 5, "ba"), n(2.5, 4, "ba"), n(3, 3, "BOOM")])
	if not solo_played and meter >= METER_FULL:
		await _solo()
	ui.big("RAPID FIRE!", next_beat, 1.6, PINK)
	for quick in [[n(0, 0, "BOOM"), n(1, 3, "BOOM")], [n(0, 3, "BOOM"), n(0.5, 4, "ba"), n(1, 5, "BOOM")],
			[n(0, 5, "BOOM"), n(0.5, 6, "ba"), n(1, 7, "BOOM")], [n(0, 7, "BOOM"), n(0.5, 6, "ba"), n(1, 5, "ba"), n(1.5, 4, "ba")]]:
		await _phrase(quick, 2.0)
	ui.big("LAST CHORUS!", next_beat, 1.8, GOLD)
	while hp > 0.0:
		hp_floor = 0.0
		if hp > 14.0 and streak == 0:
			hp = 14.0
		await _phrase([n(0, 0, "BOOM"), n(0.5, 1, "BOOM"), n(1, 3, "BOOM"), n(1.5, 4, "BOOM"), n(2, 5, "BOOM"), n(2.5, 6, "BOOM"), n(3, 7, "BOOM")])
	await _finale()


func n(b: float, pitch: int, word: String, singer: int = 0, fake: bool = false) -> Dictionary:
	return {"b": b, "p": pitch, "w": word, "s": singer, "fake": fake, "state": "", "at": -100.0}


func pic(name_: String) -> Texture2D:
	if not art.has(name_):
		art[name_] = load("res://Art/Generated/%s.png" % name_)
	return art[name_]


func until(b: float) -> void:
	while song.beat() < b:
		await get_tree().process_frame



func at(b: float, what: Callable, sound: bool = false) -> void:
	queue.append([b, what, sound])


func _intro() -> void:
	song.mix({"drums_a": 1.0})
	if start_beat > 0.0:
		_enter([["grunt", 0], ["weaver", 1]])
		next_beat = start_beat + 8.0
		return
	ui.title(0.0, 7.6)
	at(7.0, func (): arrived = true)
	at(4.0, func (): song.mix({"drums_a": 1.0, "bass_a": 1.0}))
	at(8.0, func (): ui.big("THEY PLAY A RHYTHM", 8.0, 1.8, PINK))
	at(10.0, func (): ui.big("DODGE IT", 10.0, 1.8, Color.WHITE))
	at(12.0, func (): ui.big("THEN PLAY IT BACK!", 12.0, 2.6, MINT))
	for b in [8.0, 10.0, 12.0]:
		at(b, func (): song.play("mouse_%d" % [0, 3, 5][int(b - 8.0) / 2], -4.0, false), true)
	at(14.6, func (): _enter([["grunt", 0], ["weaver", 1]]))
	next_beat = 16.0
	await until(15.4)




func _teach(step: int, title_: String, text: String, of: int = 0) -> void:
	lesson = {"step": step, "title": title_, "text": text, "done": 0, "of": of}
	print("[duel] lesson ", step)



func _next_line() -> void:
	next_beat = ceilf((song.beat() + 1.0) / 8.0) * 8.0


func _tutorial() -> void:
	song.mix({"drums_a": 0.8, "bass_a": 0.7})
	arrived = true
	await _learn_to_fly()
	if not skip:
		await _learn_to_tap()
	if not skip:
		await _learn_to_dodge()
	if not skip:
		await _learn_to_answer()
	practice = ""
	targets.clear()
	notes = []
	turn = ""
	lesson = {}
	taught = not skip
	skip = false
	for s in singers:
		if is_instance_valid(s):
			s.queue_free()
	singers.clear()
	hearts = HEARTS
	meter = 0.0
	streak = 0
	for k in stats:
		stats[k] = 0
	_music()
	_next_line()
	if taught:
		ui.big("YOU'VE GOT IT!", song.beat(), 2.4, MINT)
		at(song.beat() + 2.6, func (): ui.big("PERFECT TURNS CHARGE YOUR POWER SOLO", song.beat(), 3.4, GOLD))
		if next_beat < song.beat() + 6.5:
			next_beat += 8.0
	else:
		start_beat = next_beat
		next_beat += 16.0


func _learn_to_fly() -> void:
	_teach(1, "FLY", "Drag your finger to fly to the stars" if touch else "Use  W A S D  or the arrow keys to fly to the stars", 3)
	targets = [Vector2(520, 230), Vector2(250, 470), Vector2(640, 440)]
	while not targets.is_empty() and not skip:
		if cat_pos.distance_to(targets[0]) < 62.0:
			_burst(targets[0], GOLD, 26)
			song.play("cat_%d" % [0, 3, 5][lesson.done], -4.0)
			targets.pop_front()
			lesson.done += 1
		await get_tree().process_frame
	await until(song.beat() + 1.0)




func _learn_to_tap() -> void:
	_teach(2, "TAP TO THE BEAT", ("Tap the screen" if touch else "Press  SPACE  or click") + " with the drum. Use your ears, not your eyes!", 8)
	song.mix({"drums_a": 1.0})
	ui.lights = 0.0
	practice = "tap"
	errors = []
	var tries: int = 0
	while not skip:
		if errors.size() >= 8:
			var sorted = errors.slice(1)
			sorted.sort()
			var middle: float = sorted[sorted.size() / 2]
			var spread: float = 0.0
			for e in sorted:
				spread += absf(e - middle) / sorted.size()
			tries += 1
			if spread < 0.055 or tries >= 3:
				if spread < 0.085:
					song.set_offset(middle)
				print("[duel] delay %d ms, spread %d ms" % [int(middle * 1000.0), int(spread * 1000.0)])
				break
			errors = []
			lesson.done = 0
			lesson.text = "Almost! Listen for the BOOM of the drum, and tap right with it"
		await get_tree().process_frame
	practice = ""
	ui.lights = 1.0
	if not skip:
		ui.big("NICE RHYTHM!", song.beat(), 2.0, MINT)
		song.play("cheer", -12.0)
	song.mix({"drums_a": 1.0, "bass_a": 1.0})
	await until(song.beat() + 1.5)


func _practice_tap() -> void:
	var heard = song.time / Song.SPB
	var e = (heard - roundf(heard)) * Song.SPB
	if e < -0.16:
		e += Song.SPB
	errors.append(e)
	cat_kick = 1.0
	lesson.done = mini(errors.size(), 8)
	song.play("cat_0", -9.0)
	_burst(cat_pos + Vector2(60, 0), MINT, 7)


func _learn_to_dodge() -> void:
	_teach(3, "THEIR TURN: DODGE", "The mice shoot to the beat. Fly out of the way until the bar ends")
	_enter([["grunt", 0]])
	for attempt in 4:
		_next_line()
		var b0 = next_beat
		await until(b0 - 0.12)
		if skip:
			return
		notes = [n(0, 0, "BOOM"), n(2, 3, "BOOM")]
		turn_len = 4.0
		turn_start = b0
		turn = "theirs"
		clean = true
		for note in notes:
			at(b0 + note.b, _sing_sound.bind(note), true)
			at(b0 + note.b, _sing.bind(note))
		await until(b0 + 4.0)
		turn = ""
		notes = []
		_bullets_to_sparks()
		if clean:
			ui.big("DODGED!", song.beat(), 1.8, MINT)
			song.play("cheer", -13.0)
			await until(b0 + 6.0)
			return
		lesson.text = "Move as soon as they shoot, then slip through a gap"


func _learn_to_answer() -> void:
	for round_ in 2:
		if round_ == 0:
			_teach(4, "YOUR TURN: PLAY IT BACK", "Listen to the mouse, then tap the same rhythm. Your taps are your attack!")
		else:
			_teach(4, "NOW THREE NOTES", "Tap when your little cat reaches each circle")
		for attempt in 4:
			if singers.is_empty() or singers.any(func (s): return not is_instance_valid(s) or not s.alive):
				_enter([[["grunt", "weaver"][round_], 0]])
			_next_line()
			await until(next_beat - 0.3)
			if skip:
				return
			await _phrase([n(0, 0, "BOOM"), n(2, 3, "BOOM")] if round_ == 0 else [n(0, 0, "BOOM"), n(1, 3, "BOOM"), n(2, 5, "BOOM")])
			if singers.all(func (s): return not s.alive):
				break
			lesson.text = "Dodge first. Then, on the green bar, tap when your little cat reaches each circle"




func _slots(count: int) -> Array:
	match count:
		1: return [Vector2(940, 330)]
		2: return [Vector2(900, 230), Vector2(1040, 400)]
		3: return [Vector2(880, 190), Vector2(1060, 310), Vector2(900, 430)]
	return [Vector2(860, 180), Vector2(1080, 235), Vector2(900, 330), Vector2(1080, 435)]


func _enter(kinds: Array) -> void:
	for s in singers:
		if is_instance_valid(s):
			s.queue_free()
	singers.clear()
	var slots = _slots(kinds.size())
	for i in kinds.size():
		var a = Actor.new()
		a.setup([kinds[i][0], kinds[i][0] + "_b"], slots[i], 5.0, slots[i] + Vector2(520, (i % 2) * 160 - 80), 0.5 + 0.08 * i)
		a.sway = 1.0 if i % 2 == 0 else -1.0
		stage.add_child(a)
		singers.append(a)


func _mice(kinds: Array, tune: Array, auto_miss: int = -1) -> void:
	if singers.is_empty() or singers.all(func (s): return not s.alive):
		_enter(kinds)
	await _phrase(tune, 4.0, auto_miss)
	while singers.any(func (s): return s.alive):
		var left = []
		for i in singers.size():
			if singers[i].alive:
				left.append(i)
		ui.big("ONE GOT AWAY - AGAIN!" if left.size() == 1 else "AGAIN!", next_beat - 0.2, 1.5, PINK)
		var again = []
		for i in tune.size():
			again.append(n(tune[i].b, tune[i].p, tune[i].w, left[i % left.size()]))
		await _phrase(again)




# Playtest (phone): your bar used to start on the very beat the dodging ended, so the first note was
# gone before a finger could stop steering and tap. Now a count-in sits between the two turns: a
# whole bar, or half a bar in RAPID FIRE. Every phrase still fills whole bars.
func _count_in(length: float) -> float:
	return 2.0 if length < 4.0 else 4.0


func _ready_set_go(b: float, beats: int) -> void:
	for k in beats:
		at(b + k, func (): song.play("perfect", -8.0, false), true)
		if k > 0 or beats < 4:
			at(b + k, func (): ui.pop(str(beats - k), Vector2(640, 470), MINT, 90, 0.5))


# The set pieces (power-up, boss entrance, solo) start on an even bar.
func _even_bar() -> void:
	next_beat = ceilf(next_beat / 8.0) * 8.0


func _phrase(tune: Array, length: float = 4.0, auto_miss: int = -1) -> void:
	var b0 = next_beat
	var mine = b0 + length + _count_in(length)
	next_beat = b0 + ceilf((mine + length - b0) / 4.0) * 4.0
	await until(b0 - 0.12)
	notes = tune
	turn_len = length
	turn_start = b0
	mine_start = mine
	turn = "theirs"
	clean = true
	wrong = false
	chance = 1 if power == 2 else 0
	_music()
	for note in tune:
		at(b0 + note.b, _sing_sound.bind(note), true)
		at(b0 + note.b, _sing.bind(note))
	if auto:
		for i in tune.size():
			if not tune[i].fake and i != auto_miss:
				auto_taps.append(mine + tune[i].b + clampf(rng.randfn(0.0, 0.022), -0.05, 0.05) / Song.SPB)
	_ready_set_go(b0 + length, int(mine - b0 - length))
	await until(b0 + length - 0.02)
	turn = "ready"
	if clean:
		meter = minf(meter + 3.0, METER_FULL)
	_bullets_to_sparks()
	_music()
	var last = 0.0
	for note in tune:
		last = maxf(last, note.b)
	await until(mine - 0.4)
	turn = "mine"
	await until(mine + minf(last + 0.5, length - 0.05))
	for note in tune:
		if note.state == "sung" and not note.fake:
			_miss(note)
	_judge_turn()
	await until(mine + length - 0.02)
	turn = ""


func _judge_turn() -> void:
	stats.turns += 1
	var all_hit = notes.all(func (x): return x.fake or x.state in ["perfect", "good"])
	if all_hit and not wrong:
		streak += 1
		stats.perfect_turns += 1
		meter = minf(meter + 2.0, METER_FULL)
		if turn_len >= 4.0:
			ui.pop("PERFECT TURN!" + (" x%d" % streak if streak > 1 else ""), Vector2(640, 485), GOLD, 46, 1.1)
			song.play("cheer", -13.0)
	else:
		streak = 0



func _music() -> void:
	var k = "b" if in_boss else "a"
	var mine = turn in ["ready", "mine"]
	var m = {"drums_" + k: 1.0, "bass_" + k: 1.0}
	if streak >= 1 or in_boss:
		m["stabs_" + k] = 1.0 if mine else 0.35
	if streak >= 2 or in_boss:
		m["arp_" + k] = 1.0 if mine else 0.5
	song.mix(m)


func _singer(note: Dictionary):
	return boss if in_boss else singers[note.s]


func _sing_sound(note: Dictionary) -> void:
	if note.fake:
		song.play("scratch", -4.0, false)
	else:
		song.play("mouse_%d" % note.p, -5.0 if note.w == "BOOM" else -8.0, false)


func _sing(note: Dictionary) -> void:
	note.state = "sung"
	note.at = song.beat()
	var a = _singer(note)
	if not is_instance_valid(a):
		return
	a.hop = 1.0
	a.glow = 0.5
	var mouth = a.position + Vector2(-70 if in_boss else -40, -10)
	ui.pop(note.w, _screen(a.position + Vector2(-150 if in_boss else 0, -130 if in_boss else -72)), Color(0.75, 0.7, 0.8) if note.fake else PINK, 44 if note.w == "BOOM" else 32, 0.55)
	rings.append({"p": mouth, "r": 20.0, "life": 1.0, "color": PINK})
	if note.fake:
		return
	_fire(mouth, note)



func _fire(p: Vector2, note: Dictionary) -> void:
	var aim = (cat_pos - p).normalized()
	var left = (turn_len - note.b) * Song.SPB - 0.12
	var speed = clampf(p.distance_to(cat_pos) / maxf(left, 0.1), 580.0, 860.0)
	if note.w == "ba":
		for k in 2:
			_bullet(p, aim.rotated((k - 0.5) * 0.22), speed * 1.08, "shot_disco_candy", 3.4, 10.0)
		return
	if in_boss and fmod(note.b, 4.0) == 0.0:
		var gap = clampi(int(cat_pos.y / 90.0) + (1 if note.p % 2 == 0 else -1), 1, 6)
		for k in 8:
			if k != gap and k != gap + 1:
				_bullet(Vector2(p.x, 45.0 + k * 75.0), Vector2.LEFT, 660.0, "shot_disco_orb", 3.2, 14.0)
		return
	var count = 6 if in_boss else 5
	for k in count:
		_bullet(p, aim.rotated((k - (count - 1) / 2.0) * 0.27), speed, "shot_disco_orb", 3.2, 14.0)


func _bullet(p: Vector2, dir: Vector2, speed: float, texture: String, px: float, r: float) -> void:
	bullets.append({"p": p, "v": dir * speed, "t": pic(texture), "s": px, "r": r, "age": 0.0})




func tap(b: float = -1.0) -> void:
	if b < 0.0:
		b = song.beat()
	if practice == "tap":
		_practice_tap()
		return
	if soloing:
		_solo_tap(b)
		return
	var mine = mine_start
	if not turn in ["ready", "mine"] or b < mine - 0.4:
		return
	stats.taps += 1
	cat_kick = 1.0
	var best = null
	var gap = INF
	for note in notes:
		var d = absf(b - mine - note.b) * Song.SPB
		if note.state == "sung" and d < gap:
			gap = d
			best = note
	if best == null or gap > GOOD or best.fake:
		if chance > 0:
			chance -= 1
			ui.pop("FORGIVEN", _screen(cat_pos + Vector2(0, -90)), MINT, 28, 0.6)
			return
		wrong = true
		song.play("buzz", -8.0)
		if best != null and best.fake and gap <= GOOD:
			best.state = "miss"
			ui.pop("FAKED OUT!", _screen(cat_pos + Vector2(0, -95)), PINK, 34, 0.7)
		else:
			ui.pop("off beat", _screen(cat_pos + Vector2(0, -90)), Color(0.8, 0.75, 0.85), 26, 0.5)
		return
	best.state = "perfect" if gap <= PERFECT else "good"
	best.at = b
	stats[best.state] += 1
	_strike(best)


func _strike(note: Dictionary) -> void:
	var a = _singer(note)
	var strong = note.state == "perfect"
	song.play("cat_%d" % note.p, 0.0 if strong else -4.0)
	if power == 0:
		song.play("choir_%d" % note.p, -7.0)
	var to = a.position if is_instance_valid(a) else Vector2(1000, 300)
	_shot(cat_pos + Vector2(60, 0), to, GOLD if strong else MINT, 16.0 if strong else 9.0)
	if power == 0:
		for f in friends:
			f.hop = 1.0
			_shot(f.position, to + Vector2(rng.randf_range(-30, 30), rng.randf_range(-40, 40)), MINT, 6.0)
	if power == 1 and strong:
		at(song.beat() + 0.5, func ():
			song.play("cat_%d" % note.p, -12.0)
			if is_instance_valid(a):
				_shot(cat_pos, a.position, Color(0.7, 0.8, 1.0), 6.0)
				_hurt_boss(0.6))
	if is_instance_valid(a):
		a.hurt = 1.0
		a.glow = 0.7
	_burst(to, GOLD if strong else MINT, 16 if strong else 9)
	shake = maxf(shake, 9.0 if note.w == "BOOM" else 5.0)
	ui.pop(note.w + "!", _screen(to + Vector2(rng.randf_range(-50, 10), -110 if in_boss else -60)), GOLD if strong else MINT, 58 if note.w == "BOOM" else 40, 0.5)
	meter = minf(meter + (2.0 if strong else 1.2), METER_FULL)
	if in_boss:
		_hurt_boss(1.5 if strong else 1.1)
	elif notes.all(func (x): return x.s != note.s or x.state in ["perfect", "good"]):
		_defeat(a)


func _hurt_boss(amount: float) -> void:
	if in_boss:
		hp = maxf(hp - amount, hp_floor)
		ui.hp_shock = 1.0


func _miss(note: Dictionary) -> void:
	if chance > 0:
		chance -= 1
		note.state = "good"
		return
	note.state = "miss"
	note.at = song.beat()
	stats.miss += 1
	var a = _singer(note)
	if is_instance_valid(a):
		a.hop = 1.0
		ui.pop("ha ha!", _screen(a.position + Vector2(0, -70)), PINK, 30, 0.8)
	song.play("buzz", -10.0)


func _defeat(a) -> void:
	if not a.alive:
		return
	a.alive = false
	song.play("explode", -9.0)
	_burst(a.position, Color(1, 0.8, 0.95), 34)
	rings.append({"p": a.position, "r": 30.0, "life": 1.0, "color": GOLD})
	var t = a.create_tween()
	t.tween_property(a, "home", a.home + Vector2(420, -420), 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	t.parallel().tween_property(a, "spin", 9.0, 0.55)




func _pick_power() -> void:
	_even_bar()
	var b0 = next_beat
	next_beat += 16.0
	await until(b0 - 0.1)
	turn = ""
	notes = []
	song.mix({"drums_a": 0.7, "bass_a": 1.0, "arp_a": 1.0})
	song.play("jingle", -8.0)
	choosing = true
	ui.cards_at = song.beat()
	while true:
		if auto and song.beat() > b0 + 9.0 and power < 0:
			_choose(0)
		if power >= 0:
			break
		if song.beat() > next_beat - 6.0:
			next_beat += 8.0
		await get_tree().process_frame
	await until(minf(song.beat() + 2.2, next_beat - 1.0))
	choosing = false


func _choose(i: int) -> void:
	if not choosing or power >= 0:
		return
	power = i
	ui.picked_at = song.beat()
	song.play("power_up", -4.0)
	flash = Color(1, 1, 1, 0.5)
	if i == 0:
		for k in 3:
			var f = Actor.new()
			var name_ = ["companion_kiwi", "companion_nori", "companion_pip"][k]
			f.setup([name_, name_ + "_b"], Vector2(105, 185 + k * 135), 4.0, Vector2(-120, 170 + k * 150), 0.8 + 0.25 * k)
			f.sway = [1.0, -1.0, 1.0][k]
			stage.add_child(f)
			friends.append(f)




func _boss_intro() -> void:
	_even_bar()
	var b0 = next_beat
	next_beat += 16.0
	await until(b0 - 0.05)
	for s in singers:
		if is_instance_valid(s):
			s.queue_free()
	singers.clear()
	song.mix({"drop": 0.8})
	song.play("scratch", -2.0)
	ui.lights = 0.25
	bars_goal = 1.0
	at(b0 + 2.0, func ():
		boss = Actor.new()
		boss.setup(["boss_dj_squeak", "boss_dj_squeak_b"], Vector2(1010, 300), 9.0, Vector2(1500, 300), 1.0)
		stage.add_child(boss)
		focus_goal = Vector2(960, 320)
		zoom_goal = 1.55)
	at(b0 + 4.0, func ():
		song.play("slam", -7.0)
		ui.lights = 1.0
		flash = Color(1, 0.6, 0.9, 0.6)
		shake = 16.0
		ui.banner("DJ SQUEAK", "Party Mouse of Neon Nibble", b0 + 4.0, 5.0))
	at(b0 + 5.5, func (): ui.say("squeak", "My planet. My beat. Copy THIS, kitty!", b0 + 5.5, 4.0))
	at(b0 + 9.5, func ():
		focus_goal = Vector2(340, 340)
		ui.say("cat", "I only play purr-fect notes.", b0 + 9.6, 3.6))
	at(b0 + 12.0, func (): song.play("riser", -8.0, false), true)
	at(b0 + 13.4, func ():
		zoom_goal = 1.0
		focus_goal = Vector2(640, 360)
		bars_goal = 0.0
		in_boss = true
		ui.big("DUEL!", b0 + 13.6, 2.0, GOLD))
	await until(b0 + 15.5)




func _solo() -> void:
	_even_bar()
	var b0 = next_beat
	next_beat += 16.0
	await until(b0 - 0.1)
	turn = ""
	notes = []
	bullets.clear()
	print("[duel] solo")
	solo_start = b0
	solo_done = []
	stars_hit = []
	trace = PackedVector2Array()
	song.mix({"drop": 1.0})
	song.play("shockwave", -4.0)
	bars_goal = 1.0
	flash = Color(1, 1, 1, 0.4)
	focus_goal = cat_pos
	zoom_goal = 2.0
	ui.lights = 0.15
	ui.big("POWER SOLO!", b0, 2.4, GOLD)
	at(b0 + 2.3, func (): tracing = true)
	for i in 4:
		if auto:
			at(b0 + 3.0 + i, _star.bind(i))
	at(b0 + 6.9, func ():
		tracing = false
		mech = true
		song.play("meow_growl", 0.0)
		song.play("power_up", -3.0)
		flash = Color(1, 1, 1, 0.5)
		shake = 12.0
		_burst(cat_pos, GOLD, 50))
	at(b0 + 7.5, func (): soloing = true)
	at(b0 + 8.0, func (): song.play("riser", -6.0, false), true)
	if auto:
		for t in SOLO_TAPS:
			auto_taps.append(b0 + t + rng.randfn(0.0, 0.02) / Song.SPB)
	at(b0 + 11.85, func (): soloing = false)
	at(b0 + 12.0, func (): song.play("slam", 0.0, false), true)
	at(b0 + 12.0, func ():
		_music()
		zoom_goal = 1.0
		focus_goal = Vector2(640, 360)
		ui.lights = 1.0
		megabeam = 1.0
		flash = Color(1, 1, 0.9, 0.45)
		shake = 34.0
		var force = stars_hit.size() + solo_done.size()
		_hurt_boss(8.0 + 2.2 * force)
		boss.hurt = 1.0
		song.play("cheer", -6.0)
		ui.big("MEGA MEOW!", b0 + 12.0, 2.6, GOLD))
	at(b0 + 14.6, func ():
		mech = false
		meter = 0.0
		bars_goal = 0.0
		ui.say("squeak", "MY SPEAKERS!!", b0 + 14.6, 2.6)
		_burst(cat_pos, MINT, 24))
	await until(b0 + 15.6)


func _star(i: int) -> void:
	if i in stars_hit:
		return
	stars_hit.append(i)
	song.play("cat_%d" % [0, 3, 5, 8][i], -1.0)
	song.play("choir_%d" % [0, 3, 5, 8][i], -5.0)
	ui.star_pop(i)
	shake = 7.0


func _solo_tap(b: float) -> void:
	for i in SOLO_TAPS.size():
		if not i in solo_done and absf(b - solo_start - SOLO_TAPS[i]) * Song.SPB <= GOOD:
			solo_done.append(i)
			song.play("cat_%d" % [0, 1, 3, 4, 5, 6][i], 0.0)
			cat_kick = 1.0
			zoom_goal = 2.0 + 0.12 * solo_done.size()
			heat = 1.0
			shake = 6.0 + 2.0 * solo_done.size()
			_burst(cat_pos, [PINK, MINT, GOLD][i % 3], 18)
			rings.append({"p": cat_pos, "r": 30.0, "life": 1.0, "color": GOLD})
			ui.pop(["ME", "OW", "ME", "OW", "ME", "OW!"][i], Vector2(640 + (i % 2) * 300 - 150, 200 + (i % 3) * 40), GOLD, 60, 0.45)
			return


func _finale() -> void:
	_even_bar()
	var b0 = next_beat
	turn = ""
	notes = []
	in_boss = false
	song.play("slam", -2.0)
	song.play("cheer", -2.0)
	flash = Color(1, 1, 1, 0.45)
	shake = 26.0
	boss.alive = false
	for k in 5:
		at(song.beat() + 0.5 * k, func ():
			_burst(boss.position + Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90)), [PINK, GOLD, MINT][k % 3], 30)
			song.play("explode", -10.0))
	song.mix({"drums_a": 1.0, "bass_a": 1.0, "stabs_a": 1.0, "arp_a": 1.0})
	ui.big("DUEL WON!", b0 - 0.3, 3.4, GOLD)
	await until(b0 + 3.5)
	boss.sway = 4.0
	at(b0 + 4.0, func (): boss.hop = 1.0)
	at(b0 + 6.0, func (): boss.hop = 1.0)
	ui.say("squeak", "Okay... that was a BANGER.", b0 + 3.5, 4.0)
	await until(b0 + 7.5)
	ui.end_at = b0 + 7.5
	finished = true
	print("[duel] ", JSON.stringify(stats), " hp ", hp, " hearts ", hearts)
	await until(b0 + 15.0)
	if auto and not OS.has_feature("web"):
		song.mix({})
		await until(b0 + 16.5)
		get_tree().quit()




func _process(delta: float) -> void:
	song.tick(delta)
	var pointer = Input.MOUSE_MODE_VISIBLE if menu or choosing or finished or not lesson.is_empty() else Input.MOUSE_MODE_HIDDEN
	if Input.mouse_mode != pointer:
		Input.mouse_mode = pointer
	var heard = song.beat()
	var sound = song.sound_beat()
	var due = queue.filter(func (e): return (sound if e[2] else heard) >= e[0])
	if not due.is_empty():
		queue = queue.filter(func (e): return not e in due)
		due.sort_custom(func (a, b): return a[0] < b[0])
		for e in due:
			e[1].call()
	for t in auto_taps.duplicate():
		if heard >= t:
			auto_taps.erase(t)
			tap(heard)
	if auto and practice == "tap":
		var b = (song.time - lag) / Song.SPB
		if floorf(b) > lag_beat:
			lag_beat = floorf(b)
			tap()
	if tracing:
		_trace(heard)
	_move_cat(delta, heard)
	for a in singers + friends + ([boss] if is_instance_valid(boss) else []):
		if is_instance_valid(a):
			a.step(delta, heard)
	_step_fx(delta)
	_camera(delta)
	ui.step(delta, heard)
	layer_fx.queue_redraw()
	get_meta("floor").queue_redraw()



func _unhandled_input(event: InputEvent) -> void:
	if auto:
		return
	if event is InputEventScreenTouch:
		touch = true
		cursor = event.position
		if event.pressed:
			_press(event.position)
	elif event is InputEventScreenDrag:
		cursor = event.position
		drag += event.relative * 1.5
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseButton and event.pressed:
		_press(event.position)
	elif event is InputEventMouseMotion:
		cursor = event.position
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_A:
		if menu:
			begin(true)
		elif choosing:
			_choose(0)
		elif finished:
			get_tree().reload_current_scene()
		else:
			tap()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE and not OS.has_feature("web"):
			get_tree().quit()
		elif menu:
			if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_1]:
				begin(true)
			elif event.keycode == KEY_2:
				begin(false)
		elif choosing:
			if event.keycode in [KEY_1, KEY_2, KEY_3]:
				_choose(event.keycode - KEY_1)
		elif finished:
			if event.keycode in [KEY_R, KEY_SPACE, KEY_ENTER]:
				get_tree().reload_current_scene()
		elif event.keycode == KEY_TAB and not lesson.is_empty():
			skip = true
		elif event.keycode in [KEY_SPACE, KEY_J, KEY_K]:
			tap()


func _press(p: Vector2) -> void:
	if menu:
		for i in 2:
			if ui.menu_rect(i).has_point(p):
				begin(i == 0)
	elif choosing:
		for i in 3:
			if ui.card_rect(i).has_point(p):
				_choose(i)
	elif finished:
		if ui.again_rect().has_point(p):
			get_tree().reload_current_scene()
	elif not lesson.is_empty() and ui.skip_rect().has_point(p):
		skip = true
	else:
		tap()


func _trace(heard: float) -> void:
	var b = heard - solo_start - 3.0
	if auto:
		var i = clampi(int(ceil(b)), 0, 3)
		var a = STARS[i - 1] if i > 0 else Vector2(640, 300)
		var k = clampf(b - (i - 1), 0.0, 1.0)
		cursor = a.lerp(STARS[i], k * k * (3.0 - 2.0 * k)) + Vector2(0, sin(k * PI) * -26.0)
	trace.append(cursor)
	if trace.size() > 150:
		trace.remove_at(0)
	if not auto:
		for i in 4:
			if absf(b - i) * Song.SPB < 0.22 and cursor.distance_to(STARS[i]) < 80.0:
				_star(i)


func _move_cat(delta: float, beat: float) -> void:
	var want = Vector2.ZERO
	if auto:
		want = _auto_dir() if targets.is_empty() else (targets[0] - cat_pos).limit_length(60.0) / 60.0
	else:
		want = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if soloing or tracing or mech:
		want = Vector2.ZERO
	cat_vel = cat_vel.move_toward(want * CAT_SPEED, delta * 5200.0)
	cat_pos += cat_vel * delta
	if not (soloing or tracing or mech or turn == "mine"):
		var pull = drag.limit_length(1500.0 * delta)
		cat_pos += pull
		drag -= pull
	else:
		drag = Vector2.ZERO
	if not arrived:
		cat.position = cat_pos
		return
	if song.beat() < 15.0 and lesson.is_empty() and not taught and start_beat == 0.0:
		cat_pos = cat_pos.lerp(CAT_HOME, 1.0 - pow(0.02, delta))
		cat_vel = Vector2.ZERO
	else:
		cat_pos = cat_pos.clamp(Vector2(230 if power == 0 else 90, 90), Vector2(700, 510))
	cat_kick = move_toward(cat_kick, 0.0, delta * 5.0)
	cat_safe = maxf(cat_safe - delta, 0.0)
	var pulse = pow(1.0 - (beat - floorf(beat)), 2.5)
	cat.texture = pic("mech_b" if posmod(int(beat), 2) else "mech") if mech else cat_tex
	cat.hframes = 1 if mech else 10
	cat.vframes = 1 if mech else 5
	if not mech:
		cat.frame = posmod(int(beat * 6.0), 10)
	var size = 4.5 if mech else 2.6
	cat.scale = Vector2(size * (1.0 + 0.05 * pulse + 0.22 * cat_kick), size * (1.0 + 0.05 * pulse - 0.12 * cat_kick))
	cat.position = cat_pos + Vector2(cat_kick * 26.0, sin(beat * PI) * 5.0)
	cat.rotation = clampf(cat_vel.y / 2600.0, -0.25, 0.25)
	cat.modulate.a = 0.45 if cat_safe > 0.0 and int(cat_safe * 14.0) % 2 == 0 else 1.0



func _auto_dir() -> Vector2:
	if turn != "theirs" or bullets.is_empty():
		var back = CAT_HOME - cat_pos
		return back.limit_length(120.0) / 120.0 if back.length() > 8.0 else Vector2.ZERO
	var best = Vector2.ZERO
	var best_score = -INF
	for k in 9:
		var dir = Vector2.ZERO if k == 8 else Vector2.from_angle(TAU * k / 8.0)
		var clear = 95.0
		for step in 17:
			var t = 0.05 + step * 0.055
			var p = (cat_pos + dir * CAT_SPEED * minf(t, 0.32)).clamp(Vector2(230 if power == 0 else 90, 90), Vector2(700, 510))
			for s in bullets:
				clear = minf(clear, p.distance_to(s.p + s.v * t) - s.r)
		var score = clear - (cat_pos + dir * 90.0).distance_to(CAT_HOME) * 0.09 - (0.0 if k == 8 else 4.0)
		if score > best_score:
			best_score = score
			best = dir
	return best


func _step_fx(delta: float) -> void:
	for s in bullets:
		s.p += s.v * delta
		s.age += delta
		if cat_safe <= 0.0 and turn == "theirs" and s.p.distance_to(cat_pos) < s.r + CAT_CORE:
			_ouch()
			s.age = 99.0
	bullets = bullets.filter(func (s): return s.age < 5.0 and s.p.x > -40 and s.p.y > -60 and s.p.y < 700)
	for b in beams:
		b.life -= delta * 5.5
	beams = beams.filter(func (b): return b.life > 0.0)
	for s in sparks:
		s.p += s.v * delta
		s.v *= pow(0.12, delta)
		s.v.y += 260.0 * delta
		s.life -= delta * 1.5
	sparks = sparks.filter(func (s): return s.life > 0.0)
	for r in rings:
		r.r += delta * 420.0
		r.life -= delta * 2.8
	rings = rings.filter(func (r): return r.life > 0.0)
	megabeam = move_toward(megabeam, 0.0, delta * 0.72)
	if megabeam > 0.15 and is_instance_valid(boss):
		boss.hurt = maxf(boss.hurt, 0.6)
		boss.glow = 0.7
		_burst(boss.position + Vector2(rng.randf_range(-70, 70), rng.randf_range(-90, 90)), [PINK, GOLD, MINT][rng.randi() % 3], 2)
	flash.a = move_toward(flash.a, 0.0, delta * 2.6)
	heat = move_toward(heat, 0.0, delta * 2.2)


func _ouch() -> void:
	clean = false
	cat_safe = 1.0
	hearts -= 1 if lesson.is_empty() else 0
	stats.hits_taken += 1
	song.play("player_hit", -4.0)
	shake = 14.0
	flash = Color(1, 0.2, 0.35, 0.35)
	ui.pop("OW!", _screen(cat_pos + Vector2(0, -80)), Color(1, 0.4, 0.45), 40, 0.6)
	if hearts <= 0:
		hearts = HEARTS
		streak = 0
		ui.big("SHAKE IT OFF!", song.beat(), 2.0, PINK)


func _bullets_to_sparks() -> void:
	for s in bullets:
		for k in 2:
			sparks.append({"p": s.p, "v": Vector2.from_angle(rng.randf() * TAU) * 160.0, "life": 0.7, "color": MINT, "s": 6.0})
	bullets.clear()


func _shot(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	beams.append({"a": a, "b": b, "life": 1.0, "color": color, "w": width})


func _burst(p: Vector2, color: Color, count: int) -> void:
	for k in count:
		sparks.append({"p": p, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(120, 720), "life": rng.randf_range(0.5, 1.0), "color": color.lerp(Color.WHITE, rng.randf() * 0.4), "s": rng.randf_range(5, 13)})


func _camera(delta: float) -> void:
	zoom = lerpf(zoom, zoom_goal, 1.0 - pow(0.0015, delta))
	focus = focus.lerp(focus_goal, 1.0 - pow(0.0015, delta))
	shake = move_toward(shake, 0.0, delta * 42.0)
	var jitter = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake
	stage.scale = Vector2.ONE * zoom
	stage.position = Vector2(640, 350) - focus * zoom + jitter
	if zoom < 1.02:
		stage.position = stage.position.lerp(jitter, clampf((1.02 - zoom) / 0.02, 0.0, 1.0))


func _screen(p: Vector2) -> Vector2:
	return stage.position + p * zoom




func _draw_floor(c: Node2D) -> void:
	var beat = song.beat()
	var pulse = pow(1.0 - (beat - floorf(beat)), 2.0)
	var side = PINK if turn == "theirs" else MINT
	if turn == "":
		side = Color(0.7, 0.55, 1.0)
	c.draw_rect(Rect2(-400, 540, 2080, 500), Color(0.06, 0.03, 0.12, 0.86))
	for row in 3:
		var y0 = 545.0 + [0.0, 34.0, 84.0][row]
		var y1 = 545.0 + [31.0, 80.0, 180.0][row]
		for col in range(-9, 9):
			var w0 = 100.0 * (1.0 + (y0 - 545.0) / 190.0)
			var w1 = 100.0 * (1.0 + (y1 - 545.0) / 190.0)
			var lit = posmod(col * 3 + row * 5 + int(beat), 4) == 0
			var col_ = side if lit else Color(0.35, 0.25, 0.55)
			c.draw_colored_polygon(PackedVector2Array([Vector2(640 + col * w0 + 2, y0), Vector2(640 + (col + 1) * w0 - 2, y0), Vector2(640 + (col + 1) * w1 - 3, y1), Vector2(640 + col * w1 + 3, y1)]), Color(col_, (0.22 + 0.34 * pulse if lit else 0.1) * ui.lights))

	for k in 5:
		var top = Vector2(160 + k * 240, -20)
		var a = PI / 2.0 + sin(beat * PI / 4.0 + k * 1.4) * 0.42
		var end = top + Vector2.from_angle(a) * 900.0
		var tone = [PINK, MINT, GOLD, Color(0.6, 0.6, 1.0), PINK][k]
		c.draw_colored_polygon(PackedVector2Array([top + Vector2(-8, 0), top + Vector2(8, 0), end + Vector2(95, 0), end + Vector2(-95, 0)]), Color(tone, (0.045 + 0.05 * pulse) * ui.lights))
	if turn != "":
		var x = 980.0 if turn == "theirs" else cat_pos.x
		var ground = 545.0
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 30, -20), Vector2(x + 30, -20), Vector2(x + 210, ground), Vector2(x - 210, ground)]), Color(side, 0.13))
	if heat > 0.0 or soloing:
		c.draw_rect(Rect2(-600, -400, 2600, 1700), Color([PINK, MINT, GOLD][solo_done.size() % 3], 0.35 * heat))


func _draw_fx() -> void:
	var beat = song.beat()
	var c = layer_fx
	for s in bullets:
		var sz = s.t.get_size() * s.s * (1.0 + 0.18 * pow(1.0 - (beat - floorf(beat)), 3.0))
		c.draw_circle(s.p, s.r * 1.9, Color(PINK, 0.2))
		c.draw_set_transform(s.p, s.age * 4.0)
		c.draw_texture_rect(s.t, Rect2( -sz / 2.0, sz), false)
		c.draw_set_transform(Vector2.ZERO)
	for b in beams:
		var w = b.w * b.life
		var head = b.a.lerp(b.b, clampf((1.0 - b.life) * 4.0 + 0.45, 0.0, 1.0))
		c.draw_line(b.a, head, Color(b.color, 0.35 * b.life), w * 2.6)
		c.draw_line(b.a, head, Color(b.color, b.life), w)
		c.draw_line(b.a, head, Color(1, 1, 1, b.life), w * 0.45)
	if megabeam > 0.0 and is_instance_valid(boss):
		var w = 120.0 * minf(megabeam * 1.6, 1.0) * (1.0 + 0.12 * sin(beat * 40.0))
		var a = cat_pos + Vector2(90, -8)
		for k in 4:
			c.draw_line(a, Vector2(1500, boss.position.y), Color([PINK, GOLD, MINT, Color.WHITE][k], [0.4, 0.7, 0.8, 1.0][k]), w * [1.7, 1.2, 0.8, 0.42][k])
		c.draw_circle(a, w * 0.75, Color(1, 1, 1, 0.9))
	for r in rings:
		c.draw_arc(r.p, r.r, 0, TAU, 40, Color(r.color, r.life), 6.0 * r.life + 1.0)
	for s in sparks:
		var z = s.s * minf(s.life * 1.6, 1.0)
		c.draw_rect(Rect2(s.p - Vector2(z, z) / 2.0, Vector2(z, z)), Color(s.color, minf(s.life * 2.0, 1.0)))
	for i in targets.size():
		var p = targets[i]
		if i == 0:
			c.draw_arc(p, 50.0 + 6.0 * sin(beat * TAU), 0, TAU, 40, Color(MINT, 0.9), 5.0)
		ui.star_on(c, p, 32.0 if i == 0 else 22.0, Color(GOLD, 1.0 if i == 0 else 0.35))
	if turn == "theirs":
		c.draw_circle(cat_pos, 9.0, Color(1, 1, 1, 0.9))
		c.draw_circle(cat_pos, 6.0, Color(1, 0.35, 0.5))
	if soloing:
		var b = beat - solo_start
		for i in SOLO_TAPS.size():
			var d = SOLO_TAPS[i] - b
			if not i in solo_done and d > 0.0 and d < 1.0:
				c.draw_arc(cat_pos, 95.0 + 130.0 * d, 0, TAU, 48, Color(1, 1, 1, 1.0 - d), 5.0)
		c.draw_arc(cat_pos, 95.0, 0, TAU, 48, Color(GOLD, 0.9), 4.0)
