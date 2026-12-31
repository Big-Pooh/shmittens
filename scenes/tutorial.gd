extends Node

class_name Tutorial

# Guided intro before Level 1. Each step shows one instruction and completes when the player
# does it. Practice mice are harmless (they don't march or shoot). Tab skips.
# On finish or skip: remembers it in user://settings.cfg, asks for a difficulty (once) and starts Level 1.

signal step_changed(index: int)
signal finished

const SETTINGS_PATH = "user://settings.cfg"
const MOVE_DISTANCE = 400.0
const BEAT_CLICKS_NEEDED = 4   # in a row (backlog 0.G: practise the groove, not 3 lucky taps)
const EASY_BEAT_CLICKS = 3      # after EASY_AFTER_BREAKS broken streaks, 3 in a row is enough
const EASY_AFTER_BREAKS = 3
const HELD_BEATS_NEEDED = 4
const GESTURE_ORDER = ["shockwave", "laser", "lightning", "shield"]
const GESTURE_HINTS = {
	"shockwave": "Draw a CIRCLE around the mice  ->  CIRCLE BURST right there",
	"laser": "Draw a LINE through the mice  ->  LINE SLASH along your line",
	"lightning": "Draw a ZIGZAG over the mice  ->  ZIGZAG BOLT strikes along it",
	"shield": "Draw a TRIANGLE anywhere  ->  TRIANGLE SHIELD around you",
}
const SHAPE_FOR_SKILL = {"shockwave": "circle", "laser": "line", "lightning": "zigzag", "shield": "triangle"}
const GRUNT = preload("res://scenes/enemies/grunt.tscn")
const GOLD = Color(1, 0.82, 0.25)

var step = 0
var _pad_texts = false   # the texts name the gamepad's buttons
var moved = 0.0
var aim_wait: float = 0.0   # step 1, gamepad: seconds since she has flown far enough
const AIM_WAIT_MAX = 8.0
var last_cat_position: Vector2
var beat_clicks = 0
var beat_misses = 0   # off-beat taps in step 2 (shows a tip)
var beat_breaks = 0   # streaks broken in step 2 (after a few, the goal gets easier)
var held_beats = 0
var gesture_index = 0
var weapons_tried = {}
var done = false
var guide: GestureGuide
var pick: DifficultyPick   # after the last step, once per player
# steps: 0 move, 1 beat clicks, 2 held fire, 3 weapons, 4 practice mice, 5 gestures,
#        6 spell card (practice boss), 7 ready
const STEP_WEAPONS = 3
const STEP_MICE = 4
const STEP_GESTURES = 5
const STEP_CARD = 6
const STEP_READY = 7
# Spell-card step (playtest 5: "I still didn't figure out the cards"): a practice boss with
# one short card. You must CAPTURE it (clear it without getting hit or bombing) to finish;
# after CARD_ATTEMPTS_BEFORE_PASS failed attempts, simply clearing it is enough.
const CARD_ATTEMPTS_BEFORE_PASS = 3
const PRACTICE_HEALTH = 60.0
const PRACTICE_SECONDS = 30.0
var card_attempts = 0
var practice_boss: Boss
const CARD_TEXT_SECONDS = 6.0   # step 7: its first text stays at least this long
var card_text_time = 0.0
var notes_explained = false   # step 7: the text switched to the boss's music notes
var card_spoiled = false   # step 7: hit or bombed during this attempt, so the card can't be captured any more

var panel_label: Label
var hint_label: Label


static func is_done() -> bool:
	var config = ConfigFile.new()
	config.load(SETTINGS_PATH)
	return config.get_value("tutorial", "done", false)


static func set_done(value: bool):
	var config = ConfigFile.new()
	config.load(SETTINGS_PATH)
	config.set_value("tutorial", "done", value)
	config.save(SETTINGS_PATH)


func _cat() -> Shmitten:
	return get_tree().get_first_node_in_group("player")


func _gestures() -> GestureInput:
	return get_tree().current_scene.get_node("GestureInput")


func _ready():
	_build_ui()
	Game.set_level(0, 0)   # not the planet played before: its bullet speed, its used-up bomb
	Conductor.play("level1", 2)
	Conductor.beat.connect(_on_beat)
	Game.judged.connect(_on_judged)
	Game.player_hit.connect(_on_player_hit)
	_gestures().cast.connect(_on_cast)
	_gestures().bombed.connect(_on_bombed)
	Game.weapon_changed.connect(_on_weapon)
	var cat = _cat()
	cat.is_invulnerable = true   # nothing can hurt you in the tutorial
	last_cat_position = cat.global_position
	_show_step()


func _build_ui():
	var layer = CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	panel_label = Label.new()
	panel_label.position = Vector2(0, 100)
	panel_label.size = Vector2(1280, 0)
	panel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel_label.add_theme_font_size_override("font_size", 30)
	panel_label.add_theme_color_override("font_color", GOLD)
	panel_label.add_theme_color_override("font_outline_color", Color.BLACK)
	panel_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(panel_label)
	hint_label = Label.new()
	hint_label.position = Vector2(0, 620)
	hint_label.size = Vector2(1280, 0)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.add_theme_color_override("font_color", Color(0.75, 0.75, 0.85))
	layer.add_child(hint_label)
	guide = GestureGuide.new()
	layer.add_child(guide)


func _write_hint():
	_pad_texts = Game.using_pad
	hint_label.text = "TUTORIAL  -  press %s to skip" % Game.btn("TAB", "BACK")


func _show_step():
	step_changed.emit(step)
	_write_hint()
	guide.show_focus("")
	# the boss step's text goes below the boss's health bar and card line, and smaller: it is long
	panel_label.position.y = 160.0 if step == STEP_CARD else 100.0
	panel_label.add_theme_font_size_override("font_size", 22 if step == STEP_CARD else 30)
	match step:
		0:
			panel_label.text = "STEP 1/7   %s\n(hold %s to FOCUS: slower, and shows your tiny hitbox)" % [Game.btn("Fly around with  W A S D", "Fly around with the left stick, aim with the right stick"), Game.btn("SHIFT", "B")]
		1:
			var needed = _beat_clicks_needed()
			var tip = ""
			if beat_breaks >= EASY_AFTER_BREAKS:
				tip = "\nClose enough - the game is kinder than this! %d in a row will do." % needed
			elif beat_misses > 0 and beat_clicks == 0:
				tip = "\nOff the beat - the streak starts again. Tap along with the drum!"
			panel_label.text = "STEP 2/7   Watch the beat bar: press %s when the markers meet the ring\n%d ON-BEAT TAPS IN A ROW (%d/%d)   (GOOD or PERFECT both count)%s" % [Game.btn("SPACE", "A"), needed, beat_clicks, needed, tip]
		2:
			panel_label.text = "STEP 3/7   HOLD %s: Shmitten keeps firing to the beat by herself (%d/%d)" % [Game.btn("SPACE", "A"), held_beats, HELD_BEATS_NEEDED]
		STEP_WEAPONS:
			weapons_tried[Game.weapon] = true   # the one you're holding counts
			var names = []
			for w in Game.WEAPON_NAMES.size():
				names.append(("[%s]" if weapons_tried.has(w) else "%s") % Game.WEAPON_NAMES[w])
			panel_label.text = "STEP 4/7   Try all three weapons: press %s\nFISH home in, the LASER hits hardest if you aim, SPREAD is a close-range blast\n%s" % [Game.btn("1, 2, 3 (or Q / E, or the mouse wheel)", "LB or RB"), "   ".join(names)]
		STEP_MICE:
			panel_label.text = _mice_text()
			_spawn_practice_mice()
		STEP_GESTURES:
			Game.add_charge(Game.MAX_CHARGES)   # free charges for practice
			panel_label.text = _gesture_text()
			_place_outline()
			if get_tree().get_nodes_in_group("enemies").size() < 3:
				_spawn_practice_mice()
		STEP_CARD:
			var attempt = "" if card_attempts == 0 else "   (attempt %d)" % (card_attempts + 1)
			panel_label.text = "STEP 7/7   BOSS SPELL CARD!%s\nEmpty its health bar before the timer runs out: shoot, and draw spells on it.\nNo hits and no bomb (X) = you CAPTURE the card. %s this one to finish!" % [attempt, "Clear" if card_attempts + 1 >= CARD_ATTEMPTS_BEFORE_PASS else "Capture"]
			notes_explained = false
			card_spoiled = false
			card_text_time = 0.0
			_spawn_practice_boss()
		STEP_READY:
			panel_label.text = "YOU'RE READY!\nRelease a spell ON THE BEAT to empower it.  X = emergency CATNIP BOMB (uses all charges).\n50 on-beat hits in a row = OVERDRIVE (press %s).  Between waves: DANCE on the beat!\nNow go save the Princess!" % Game.btn("F", "Y")


func _mice_text() -> String:
	return "STEP 5/7   Aim with %s and shoot the practice mice ON THE BEAT.\nOn-beat kills drop cheese. Cheese fills your SPELL CHARGES (bottom left)!" % Game.btn("the mouse", "the right stick")


func _gesture_text() -> String:
	return "STEP 6/7   %s\n%s   (%d/%d)" % [Game.btn("HOLD RIGHT-CLICK and trace the shape (time slows down), release to cast:", "HOLD LT, trace the shape with the right stick, let go of LT to cast:"), GESTURE_HINTS[GESTURE_ORDER[gesture_index]], gesture_index + 1, GESTURE_ORDER.size()]


# The outline to trace. A mouse can go and get it; a stick's pen starts at the crosshair, so for a gamepad the
# outline's start dot is there, and stays put while the player draws.
const OUTLINE = 110.0
const OUTLINE_PAD = 90.0   # its longest side fits into GestureInput.PEN_ROOM

func _place_outline():
	var shape: String = SHAPE_FOR_SKILL[GESTURE_ORDER[gesture_index]]
	if not Game.using_pad:
		guide.show_focus(shape, Vector2(640, 400), OUTLINE)
	elif not Game.drawing or guide.focus_shape != shape:
		guide.show_focus(shape, _gestures().pen_start() - GestureGuide.points_for(shape)[0] * OUTLINE_PAD, OUTLINE_PAD)


func _spawn_practice_mice():
	for i in 6:
		var mouse = GRUNT.instantiate() as Grunt
		mouse.marching = false
		mouse.fire_slots = 1_000_000   # never fires
		mouse.max_health = 1
		mouse.slot_position = Vector2(1000 + (i % 2) * 90, 170 + i * 75)
		mouse.position = Vector2(1380, mouse.slot_position.y)
		get_tree().current_scene.add_child(mouse)


func _process(delta):
	if done:
		if is_instance_valid(pick) and not pick.done and Game.difficulty_chosen:
			pick.done = true   # answered in Settings, under the pause menu: the cards must not undo it
			_start_story()
		return
	if Game.using_pad != _pad_texts:   # the game opens here, before any button is pressed
		_write_hint()
		if step <= STEP_WEAPONS:   # (the later steps also bring mice, charges and a boss)
			_show_step()
		elif step == STEP_MICE:
			panel_label.text = _mice_text()
		elif step == STEP_GESTURES:
			panel_label.text = _gesture_text()
	if step == STEP_GESTURES:
		_place_outline()
	var cat = _cat()
	if step == 0 and cat:
		moved += cat.global_position.distance_to(last_cat_position)
		last_cat_position = cat.global_position
		# a gamepad's right stick is as new as the left one: wait until it was tried (not forever: there may be none)
		aim_wait += delta if moved >= MOVE_DISTANCE else 0.0
		if moved >= MOVE_DISTANCE and (not Game.using_pad or cat.stick_aimed or Game.mouse_aimed or aim_wait >= AIM_WAIT_MAX):
			advance()
	elif step == STEP_MICE and (Game.charges >= 1 or get_tree().get_nodes_in_group("enemies").is_empty()):
		# balance pass: 6 practice mice can't fill a 20-cheese charge, so clearing them earns one
		if Game.charges < 1:
			Game.add_charge(1)
		advance()
	elif step == STEP_CARD and not notes_explained:
		card_text_time += delta
		if card_text_time >= CARD_TEXT_SECONDS and is_instance_valid(practice_boss) and practice_boss.stave and practice_boss.stave.playing():
			# the notes and their lines are on screen now: say what they are, in fewer lines
			notes_explained = true
			panel_label.text = "Purple music notes stay between the faint lines: fly above or below ALL the lines.\n%s" % _card_goal()
			practice_boss.stave.highlight(PRACTICE_SECONDS)


# Step 7: what this attempt can still give. The texts promised a capture even after a hit (backlog 29).
func _card_goal() -> String:
	if not card_spoiled:
		return "No hits and no bomb (X) = you CAPTURE the card and finish!"
	if card_attempts + 1 >= CARD_ATTEMPTS_BEFORE_PASS:
		return "Empty its health bar to finish!"
	return "No CAPTURE this time. Finish this round, then try again!"


func _on_player_hit(cause: String, source: String):
	if source.ends_with(".staff_note"):
		_spoil_card("Ouch! A purple music note: fly above or below ALL the faint lines.")
	elif cause == "ram":
		_spoil_card("Ouch! You touched the boss, and that hurts too: stay on the left side.")
	else:
		_spoil_card("Ouch! You got hit: dodge the bullets.")


func _on_bombed():
	if step == STEP_GESTURES:
		Game.add_charge(Game.MAX_CHARGES)   # it took them all
	_spoil_card("BOOM! A bomb saves you, but it costs the CAPTURE.")


# The reason stays up for CARD_TEXT_SECONDS before the text about the music notes comes (back).
func _spoil_card(reason: String):
	if step != STEP_CARD:
		return
	card_spoiled = true
	card_text_time = 0.0
	notes_explained = false
	panel_label.text = "%s\n%s" % [reason, _card_goal()]


func _on_judged(judgement: int):
	if step != 1:
		return
	if judgement == Conductor.Judgement.MISS:
		beat_misses += 1
		if beat_clicks > 0:
			beat_breaks += 1
		beat_clicks = 0   # the streak restarts
		_show_step()
		return
	beat_clicks += 1
	if beat_clicks >= _beat_clicks_needed():
		advance()
	else:
		_show_step()


func _beat_clicks_needed() -> int:
	return EASY_BEAT_CLICKS if beat_breaks >= EASY_AFTER_BREAKS else BEAT_CLICKS_NEEDED


func _on_beat(_n: int):
	if not is_inside_tree():
		return
	if step == 2 and Input.is_action_pressed("shoot"):
		held_beats += 1
		if held_beats >= HELD_BEATS_NEEDED:
			advance()
		else:
			_show_step()


func _on_cast(skill: String, _empowered: bool):
	if step != STEP_GESTURES:
		return
	if skill != GESTURE_ORDER[gesture_index]:
		if Game.charges == 0:
			Game.add_charge(Game.MAX_CHARGES)   # three wrong shapes, and nothing could be cast any more
		return
	gesture_index += 1
	if gesture_index >= GESTURE_ORDER.size():
		advance()
	else:
		_show_step()


func _spawn_practice_boss():
	Game.first_time("spell_cards")   # this step explains them: no tip box about it at the first boss
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	var cat = _cat()
	cat.is_invulnerable = false      # hits count for the capture...
	Game.lives = 9                   # ...but you can't run out of lives here
	Game.lives_changed.emit(Game.lives)
	Game.add_charge(Game.MAX_CHARGES)
	practice_boss = load("res://scenes/enemies/bosses/mecha_tank.gd").new()
	practice_boss.cards = [{"name": "Practice Card: Gentle Parade", "share": 1.0, "seconds": PRACTICE_SECONDS, "armored": false}]
	practice_boss.max_health = PRACTICE_HEALTH
	practice_boss.boss_name = "TRAINING TANKY"
	practice_boss.drops = false
	practice_boss.slot_position = Vector2(1060, 360)
	practice_boss.position = Vector2(1400, 360)
	practice_boss.card_ended.connect(_on_practice_card)
	get_tree().current_scene.add_child(practice_boss)
	var hud = get_tree().current_scene.get_node_or_null("HUD")
	if hud:
		hud.show_boss(practice_boss)


func _on_practice_card(_index: int, captured: bool):
	if step != STEP_CARD:
		return
	card_attempts += 1
	if captured or card_attempts >= CARD_ATTEMPTS_BEFORE_PASS:
		Game.track("tutorial_card_captured" if captured else "tutorial_card_cleared")
		if is_instance_valid(practice_boss) and not practice_boss.is_dead:
			practice_boss.die()
		_cat().is_invulnerable = true
		advance()
	else:
		# not captured: try again with a fresh practice boss
		if is_instance_valid(practice_boss):
			practice_boss.queue_free()
		_show_step.call_deferred()


func _on_weapon(w: int):
	if step != STEP_WEAPONS:
		return
	weapons_tried[w] = true
	if weapons_tried.size() >= Game.WEAPON_NAMES.size():
		advance()
	else:
		_show_step()


func advance():
	if done:
		return
	step += 1
	_show_step()
	if step == STEP_READY:
		_finish_later()


func _finish_later():
	await get_tree().create_timer(4.0, false).timeout
	if done:
		return
	# owner web playtest 2026-12-07 (beat vs shooting desync): offer tap-to-calibrate once, right
	# after the player has learned to tap on the beat. Skippable; also in Settings.
	if BeatCalibration.should_offer():
		await get_tree().create_timer(2.0, false).timeout   # time to read "YOU'RE READY!"
		if done:
			return
		BeatCalibration.mark_offered()
		var calibration = BeatCalibration.open(get_tree(), true)
		await calibration.closed
	finish()


func _unhandled_input(event):
	if (event is InputEventKey and event.pressed and event.physical_keycode == KEY_TAB) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK):
		finish()


# Marks the tutorial as done, asks a first-time player how they want to play, and starts Level 1.
func finish():
	if done:
		return
	done = true
	set_done(true)
	finished.emit()
	if Game.difficulty_chosen:
		_start_story()
	else:
		_ask_difficulty()


# Backlog 31: whoever comes straight from the first launch has never seen the title's question, so
# RELAXED was a secret until the first game overs.
func _ask_difficulty():
	_gestures().cancel()   # TAB in the middle of a stroke
	Game.reset_combo()     # calm music under the cards
	_cat().is_invulnerable = true
	for group in ["enemies", "enemy_shots"]:   # TAB in the middle of the practice fight
		for node in get_tree().get_nodes_in_group(group):
			node.queue_free()
	for text in [panel_label, hint_label, guide]:
		text.hide()
	pick = DifficultyPick.create(["relaxed", "normal"] as Array[String])
	pick.picked.connect(func(difficulty):
		Game.pick_difficulty(difficulty)
		_start_story())
	add_child(pick)


func _start_story():
	Game.tutorial_mode = false
	Game.start_level = 0
	Game.start_wave = 0
	Game.clear_assist()
	Game.planet_game_overs = 0
	Game.forget_banked()
	get_tree().reload_current_scene()
