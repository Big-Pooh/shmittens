extends Node2D

# Musical Duel: the whole game. Owns the song, the screens (ui.gd) and the fight (battle.gd), turns
# touches, clicks, keys and pads into taps, holds, steering and button presses, and keeps score.
#
# Command line (after --): --bot plays by itself, --planet=N starts there (1-8), --jam, --lesson.
# On the web, "?autopilot" in the address does what --bot does.

const VERSION: String = "0.3"
const Battle = preload("res://duel/battle.gd")

var song = DuelSong.new()
var ui = DuelUi.new()
var battle = null
var sky: Node2D
var backdrop: Node2D

var screen: String = "title"
var screen_at: float = 0.0     # ui.clock when it opened
var came_from: String = "title"
var planet: int = 0            # chosen on the map
var paused: bool = false
var paused_at: float = -1.0    # ui.clock when it was
var side_b: bool = false       # the harder tunes, after the ending
var resuming: float = 0.0      # seconds until the fight goes on
var daily: bool = false
var result: Dictionary = {}
var better: bool = false
var new_hat: String = ""
var kos: int = 0
var touch: bool = false
var cursor: Vector2 = Vector2(640, 360)
var fingers: Dictionary = {}   # finger -> true while it holds a note
var bot: Dictionary = {}


func _ready() -> void:
	Game.persist = false       # the shooter's autoloads share the browser's storage: leave it alone
	Game.tutorial_mode = true
	DuelSave.read()
	planet = DuelSave.data.unlocked
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(song)
	song.set_offset(DuelSave.data.offset)
	sky = load("res://scenes/levels/starfield.gd").new()
	add_child(sky)
	sky.z_index = -60
	backdrop = load("res://scenes/levels/planet_backdrop.gd").new()
	add_child(backdrop)
	dress(planet)
	ui.game = self
	ui.z_index = 100
	add_child(ui)
	_volume()
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	get_window().size_changed.connect(_fit)
	_fit()
	_arguments()


func _arguments() -> void:
	var words = OS.get_cmdline_user_args()
	if OS.has_feature("web") and "autopilot" in str(JavaScriptBridge.eval("location.search", true)):
		words = PackedStringArray(["--bot"])
	for a in words:
		if a == "--bot":
			bot.merge({"sd": 0.022, "miss": 0.04, "dodge": 1.0, "seed": planet + 12})
			DuelSave.keep = false
		elif a.begins_with("--bot-"):   # --bot-sd=0.05 --bot-miss=0.2 --bot-dodge=0.7 --bot-seed=3
			var kv = a.trim_prefix("--bot-").split("=")
			bot[kv[0]] = float(kv[1])
		elif a == "--side-b":
			side_b = true
		elif a.begins_with("--level="):
			DuelSave.data.level = int(a.trim_prefix("--level="))
		elif a.begins_with("--planet="):
			planet = clampi(int(a.trim_prefix("--planet=")) - 1, 0, 7)
			dress(planet)
	if "--lesson" in words:
		fight.call_deferred("lesson")
	elif "--jam" in words:
		fight.call_deferred("jam")
	elif "--bot" in words or "--fight" in words:
		fight.call_deferred("planet")


# The picture is 1280x720 in the middle; wider screens show more at the sides.
func _fit() -> void:
	var size = get_viewport_rect().size
	position = Vector2((size.x - 1280.0) / 2.0, (size.y - 720.0) / 2.0)
	ui.side = position.x
	var k = maxf(size.x / 1280.0, 1.0)
	for n in [sky, backdrop]:
		n.scale = Vector2(k, k)
		n.position = Vector2(-position.x, -360.0 * (k - 1.0))


func cleared(index: int, b: bool) -> bool:
	return (DuelSave.data.b_stars if b else DuelSave.data.stars)[index] > 0


func dress(index: int) -> void:
	backdrop.set_level(DuelWorlds.LIST[index].backdrop)


func _volume() -> void:
	# +2 dB at full: phone speakers are small (owner, first phone test); the limiter keeps it clean
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(DuelSave.data.volume, 0.0001)) + 2.0)


func show_screen(name_: String) -> void:
	screen = name_
	screen_at = ui.clock
	ui.buttons.clear()   # a second finger in the same frame must not press the old screen


# ------------------------------------------------------------------ fights

# kind: "planet", "jam", "lesson". kept: what a retry at the boss carries over.
func fight(kind: String, kept: Dictionary = {}) -> void:
	_end_fight()
	ui.clear()
	battle = Battle.new()
	battle.game = self
	battle.kind = kind
	battle.planet = planet if kind == "planet" else 0
	battle.side_b = side_b and kind == "planet"
	battle.level = DuelSave.data.level if kind != "lesson" else 1
	battle.bot = bot.duplicate()
	battle.rng.seed = Time.get_ticks_usec() if bot.is_empty() else int(bot.seed)
	battle.kos = kos if kind == "planet" else 0
	battle.process_mode = Node.PROCESS_MODE_PAUSABLE
	battle.ended.connect(_on_ended)
	add_child(battle)
	move_child(battle, ui.get_index())
	dress(battle.planet)
	show_screen("battle")
	match kind:
		"planet":
			battle.run_planet(not kept.is_empty(), kept)
		"jam":
			var seed_ = Time.get_ticks_usec()
			if daily:
				seed_ = hash("musical duel " + today())
			elif not bot.is_empty():
				seed_ = int(bot.seed)
			battle.run_jam(seed_)
		"lesson":
			battle.run_lesson()
		"test":
			battle.run_tap_test()


func today() -> String:
	return Time.get_date_string_from_system(true)   # the same day for everybody


func _end_fight() -> void:
	set_paused(false)
	fingers.clear()
	if battle:
		battle.queue_free()   # frees its waiting coroutines too
		battle = null


func set_paused(on: bool) -> void:
	if paused == on:
		return
	paused = on
	paused_at = ui.clock
	resuming = 0.0
	get_tree().paused = on
	song.pause(on)


func _on_ended(r: Dictionary) -> void:
	var f = battle
	result = r
	better = false
	new_hat = ""
	if not bot.is_empty():
		print("[duel] ", JSON.stringify(r))
	if r.kind == "test":
		_end_fight()
		song.mix({"drums_a": 1.0, "bass_a": 0.7})
		show_screen("settings")
		return
	if r.kind == "lesson":
		DuelSave.data.taught = true
		DuelSave.write()
		_to_map()
		return
	if r.kind == "jam":
		await get_tree().create_timer(1.2).timeout
		if battle != f:
			return
		var k = "daily" if daily else "jam"
		if daily and DuelSave.data.daily_day != today():
			var yesterday = Time.get_date_string_from_unix_time(int(Time.get_unix_time_from_system()) - 86400)
			DuelSave.data.daily_run = DuelSave.data.daily_run + 1 if DuelSave.data.daily_day == yesterday else 1
			DuelSave.data.daily = 0
			DuelSave.data.daily_day = today()
		better = r.score > DuelSave.data[k]
		DuelSave.data[k] = maxi(DuelSave.data[k], r.score)
		DuelSave.write()
		_leave_fight("jam_over")
	elif r.won:
		var before = DuelSave.total_stars()
		better = DuelSave.finish(r.planet, r.stars, r.score, r.side_b)
		for h in DuelWorlds.HATS:
			if h.stars > before and h.stars <= DuelSave.total_stars():
				new_hat = h.name
		_leave_fight("results")
	else:
		kos = r.kos + 1
		await get_tree().create_timer(1.2).timeout
		if battle != f:
			return
		_leave_fight("ko")
	if not bot.is_empty() and not OS.has_feature("web"):
		await get_tree().create_timer(1.0).timeout
		get_tree().quit()


func _leave_fight(to: String) -> void:
	_end_fight()
	song.mix({"drums_a": 0.6, "bass_a": 0.8, "lead_a": 0.6})
	show_screen(to)


func _to_map() -> void:
	_end_fight()
	planet = mini(planet, DuelSave.data.unlocked)
	dress(planet)
	song.start(planet)
	song.mix({"bass_a": 0.7, "lead_a": 0.8})
	show_screen("map")


# ------------------------------------------------------------------ buttons

func press(id: String) -> void:
	song.play("pickup", -8.0)
	var d = DuelSave.data
	if id.begins_with("planet"):
		var i = int(id.trim_prefix("planet"))
		if i == planet and screen == "map":
			return press("go")
		planet = i
		dress(planet)
		song.start(planet)
		song.mix({"bass_a": 0.7, "lead_a": 0.8})
	elif id.begins_with("card"):
		battle.choose(int(id.trim_prefix("card")))
	elif id.begins_with("hat") and id != "hats":
		d.hat = DuelWorlds.HATS[int(id.trim_prefix("hat"))].id
		DuelSave.write()
	elif id.begins_with("level") and id != "level":
		d.level = int(id.trim_prefix("level"))
		DuelSave.write()
	match id:
		"play":
			if d.taught:
				_to_map()
			else:
				fight("lesson")
		"learn": fight("lesson")
		"jam", "daily":
			daily = id == "daily"
			kos = 0
			fight("jam" if d.taught else "lesson")   # the lesson also measures the player's delay
		"jam_again": fight("jam")
		"settings":
			came_from = screen
			show_screen("settings")
			if not song.running:
				song.start(0)
				song.mix({"drums_a": 1.0, "bass_a": 0.7})
		"back": show_screen(came_from)
		"title":
			song.stop()
			show_screen("title")
		"map": _to_map()
		"side": side_b = not side_b
		"hats": show_screen("hats")
		"level":
			d.level = (d.level + 1) % 3
			DuelSave.write()
		"go":
			kos = 0
			if planet in d.told or side_b:
				fight("planet")
			else:
				d.told.append(planet)
				DuelSave.write()
				show_screen("story")
		"fight": fight("planet")
		"vol-", "vol+":
			d.volume = clampf(d.volume + (0.1 if id == "vol+" else -0.1), 0.0, 1.0)
			_volume()
			DuelSave.write()
		"off-", "off+":
			d.offset = clampf(d.offset + (0.01 if id == "off+" else -0.01), -0.15, 0.45)
			song.set_offset(d.offset)
			DuelSave.write()
		"test": fight("test")
		"shake":
			d.shake = not d.shake
			DuelSave.write()
		"pause": set_paused(true)
		"resume": resuming = 1.8   # 3-2-1: time to get the thumb back
		"skip":
			if battle.kind == "test":
				_end_fight()
				show_screen("settings")
			else:
				d.taught = true
				DuelSave.write()
				_to_map()
		"restart":
			kos = 0
			fight(battle.kind)
		"quit":
			if battle.kind == "planet":
				_to_map()
			else:
				_end_fight()
				song.stop()
				show_screen("title")
		"retry", "easier":
			if id == "easier":
				d.level = maxi(d.level - 1, 0)
				DuelSave.write()
			if result.at_boss:
				result.stats.winded = 0   # the tips speak about the last try
				fight("planet", {"powers": result.powers, "score": result.score / 2, "stats": result.stats})
			else:
				fight("planet")
		"retry_all":
			kos = 0
			fight("planet")
		"next":
			if result.planet == 7 and not result.side_b:
				show_screen("ending")
			else:
				planet = mini(result.planet + 1, d.unlocked)
				_to_map()


# ------------------------------------------------------------------ input

func _process(delta: float) -> void:
	song.tick(delta)
	ui.step(delta)
	if resuming > 0.0:
		resuming -= delta
		if resuming <= 0.0:
			set_paused(false)
	var in_play = screen == "battle" and not paused and battle and not battle.choosing and not battle.tracing and battle.lesson.is_empty()
	var pointer = Input.MOUSE_MODE_HIDDEN if in_play else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != pointer:
		Input.mouse_mode = pointer


func _notification(what: int) -> void:
	# a call, another app, another tab: wait for the player
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		if screen == "battle" and battle and bot.is_empty() and not battle.over and not song.simulated:
			set_paused(true)


func _down(p: Vector2, finger: int) -> void:
	cursor = p
	var id = ui.hit(p)
	if id != "":
		# not with the second tap of a double tap, nor with one meant for a note when the game stopped by itself
		if ui.clock - (paused_at if paused else screen_at) > 0.3 or (screen == "battle" and not paused):
			press(id)
	elif screen == "battle" and battle and not paused and bot.is_empty():
		_tap(finger)


# Remembers which finger started a held note: only that one can let it go.
func _tap(finger: int) -> void:
	var before = battle.held
	battle.tap()
	if battle.held != null and not is_same(battle.held, before):
		fingers = {finger: true}


func _up(finger: int) -> void:
	if fingers.erase(finger) and battle and not paused:
		battle.release()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch = true
		if event.pressed:
			_down(to_local(event.position), event.index)
		else:
			_up(event.index)
	elif event is InputEventScreenDrag:
		cursor = to_local(event.position)
		if battle and not paused:
			battle.drag += event.relative * 1.5
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_down(to_local(event.position), -1)
		else:
			_up(-1)
	elif event is InputEventMouseMotion:
		cursor = to_local(event.position)
	elif event is InputEventKey and not event.echo:
		_key(event)
	elif event is InputEventJoypadButton:
		if event.button_index == JOY_BUTTON_A:
			_beat_button(event.pressed, -3)
		elif event.pressed and event.button_index == JOY_BUTTON_START and screen == "battle" and battle and not battle.over:
			set_paused(not paused)


# The beat button also presses the screen's main button.
func _beat_button(pressed: bool, finger: int) -> void:
	if screen == "battle" and battle and not paused and not battle.choosing:
		if pressed and bot.is_empty():
			_tap(finger)
		elif not pressed:
			_up(finger)
	elif screen == "battle" and battle and not paused and not battle.can_choose():
		return   # the power-ups are up, but not for a thumb that is still tapping the tune
	elif pressed and ui.clock - screen_at > 0.3:
		var main = {"title": "play", "map": "go", "story": "fight", "results": "next", "ko": "retry", "jam_over": "jam_again",
			"ending": "map", "settings": "back", "hats": "map", "battle": "resume" if paused else "card0"}
		press(main[screen])


func _key(event: InputEventKey) -> void:
	if event.keycode in [KEY_SPACE, KEY_J, KEY_K, KEY_ENTER]:
		_beat_button(event.pressed, -2)
	elif not event.pressed:
		return
	elif event.keycode in [KEY_ESCAPE, KEY_P]:
		if screen == "battle" and battle and not battle.over:
			set_paused(not paused)
		elif screen in ["map", "settings", "hats"]:
			press({"map": "title", "settings": "back", "hats": "map"}[screen])
	elif event.keycode in [KEY_1, KEY_2, KEY_3] and battle and battle.choosing and not paused:
		battle.choose(event.keycode - KEY_1)
	elif event.keycode == KEY_TAB and battle and not battle.lesson.is_empty():
		press("skip")
	elif screen == "map" and event.keycode in [KEY_LEFT, KEY_A, KEY_RIGHT, KEY_D]:
		var to = planet + (1 if event.keycode in [KEY_RIGHT, KEY_D] else -1)
		if to >= 0 and to <= DuelSave.data.unlocked:
			press("planet%d" % to)
