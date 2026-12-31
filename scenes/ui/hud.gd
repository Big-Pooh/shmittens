extends CanvasLayer

class_name Hud

# Top: lives, score + combo, wave. Bottom: skill charges + cheese meter, beat bar, gun level.
# Built in code to keep the scene file small; positions are in 1280x720 screen units.

const BATTERY = preload("res://Art/Generated/battery.png")
const CHEESE = preload("res://Art/Generated/cheese.png")
const YARN = preload("res://Art/Generated/yarn.png")
const GOLD = Color(1, 0.82, 0.25)

var lives_box: HBoxContainer
var score_label: Label
var wave_label: Label
var charge_icons: Array[TextureRect] = []
var cheese_bar: ProgressBar
var gun_label: Label
var yarn_bar: ProgressBar
var message: VBoxContainer
var message_title: Label
var message_body: Label
var weapon_icons: Array[Label] = []
var weapon_hint: Label
var dance_label: Label
var armor_label: Label
var card_label: Label
const OVERDRIVE_TEXT = "OVERDRIVE READY - press F!"
var overdrive_label: Label
var current_boss: Boss
var mech_label: Label
var challenge_label: Label
var combo_label: Label
var fever_label: Label
var wind_label: Label
var twist_label: Label   # PLANET TWIST chip under the wave counter
var rush_label: Label   # BOSS RUSH: the clock, in the same place
var beat_bar: BeatBar
var boss_box: VBoxContainer
var boss_label: Label
var boss_bar: ProgressBar


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	# nothing in the HUD takes the mouse: right-click drawing and the wheel reach the game through it
	child_entered_tree.connect(Game.let_mouse_through)
	_build()
	Game.lives_changed.connect(_on_lives)
	Game.score_changed.connect(func(s): score_label.text = "SCORE  %06d" % s)
	Game.wave_changed.connect(func(_w): _update_wave_label())
	Game.level_changed.connect(func(_l): _update_wave_label())
	Game.charges_changed.connect(_on_charges)
	Game.gun_level_changed.connect(_on_gun_level)
	Game.yarn_progress_changed.connect(_on_yarn_progress)
	Game.reward.connect(_on_reward)
	Game.combo_changed.connect(_on_combo)
	Game.fever_changed.connect(_on_fever)
	Game.second_wind_changed.connect(func(on): wind_label.visible = on)
	_on_combo(Game.combo, Game.multiplier())
	_on_lives(Game.lives)
	score_label.text = "SCORE  %06d" % Game.score
	_update_wave_label()
	_on_charges(Game.charges, Game.cheese)
	_shown_gun_level = Game.gun_level   # the last scene's level is not a level-up (no yarn tip)
	_on_gun_level(Game.gun_level)
	yarn_bar.value = Game.yarn_hits
	_on_weapon(Game.weapon)
	Game.weapon_changed.connect(_on_weapon)
	# hints are sentences: on screen long enough to read (first-time player, phase 43: 1.1 s was not)
	# (what a trained mouse does can't wait for the banners of the same wave: it attacks within a bar)
	Game.hint.connect(func(t): queue_banner(t, Color(0.6, 1, 0.75), 22, HINT_SHOW, t in MouseTricks.HINTS.values() or t == Boss.DUMBBELL_HINT))
	Game.dance_changed.connect(_on_dance)
	Game.twist_changed.connect(_on_twist)
	boss_box.add_child(card_label)
	boss_box.add_child(armor_label)
	Game.overdrive_changed.connect(func(state):
		overdrive_label.visible = state == 1
		overdrive_label.text = _for_device(OVERDRIVE_TEXT)
		if state == 1:
			ask_tip("overdrive"))
	Game.combo_changed.connect(func(combo, _m):
		if combo >= 10 and Game.level >= 1:
			ask_tip("companions"))
	Game.judged.connect(func(judgement):
		if judgement == Conductor.Judgement.MISS and Game.in_cast_grace() and Game.combo > 0 and not Game.level_spells.is_empty():   # (a new song brings a grace without a spell)
			ask_tip("cast_grace"))
	Game.mech_parts_changed.connect(func(parts):
		if parts > 0:
			ask_tip("mech"))
	Game.charges_changed.connect(func(charges, _cheese):
		if charges >= 2:
			ask_tip("bomb"))
	Game.dance_changed.connect(func(on): _break_started = on)
	# backlog 0.D5 step 3: the first time a boss's melody note hits the cat, say how notes fly. Step
	# 3b: as the cat comes back, blinking and safe for 2 s, not at the hit (eyes are on the hit then).
	Game.player_hit.connect(func(_cause, source):
		# not on the last life (the GAME OVER screen comes next; lives drop after this signal)
		if source.ends_with(".staff_note") and not Game.tutorial_mode and Game.lives > 1 and not Game.tips_seen.has("staff_notes"):
			get_tree().create_timer(Shmitten.RESPAWN_DELAY, false).timeout.connect(_show_staff_note_tip))
	Game.player_hit.connect(_on_player_hit_contact)
	overdrive_label.visible = Game.overdrive == 1
	if Game.overdrive == 1:   # still banked after a retry: its tip may not have had its turn
		ask_tip("overdrive")


const STAFF_NOTE_TIP = "MUSIC NOTES!\nThey only fly between the faint lines.\nMove above or below ALL the lines - whichever side has more room."
const STAFF_NOTE_TIP_SECONDS = 4.0   # shorter than the others: this one opens in the middle of a fight


func _show_staff_note_tip() -> void:
	# (if the boss or mid-boss went down within that second, the tip waits for the next note that hits)
	if Game.is_game_over or Game.tutorial_mode or Game.safe_phase or not is_instance_valid(current_boss):
		return
	if Game.first_time("staff_notes"):
		show_tip(STAFF_NOTE_TIP, STAFF_NOTE_TIP_SECONDS)


# Backlog 0.D5 step 3b (first-time player): say what the stave lines are BEFORE the first note hits,
# once ever: the first time a boss plays its tune with no tip box on screen (the first boss opens
# with the spell-card tip; two texts at once teach neither).
const STAVE_HINT = "DODGE THE MUSIC NOTES:  fly above or below ALL the faint lines"


func _update_stave_hint() -> void:
	if Game.tips_seen.has("stave_hint") or Game.tutorial_mode or not Game.player_alive:
		return
	if is_instance_valid(tip_box) or not is_instance_valid(current_boss) or not current_boss.stave_active():
		return
	Game.first_time("stave_hint")
	if not Game.tips_seen.has("staff_notes"):   # a note already hit and the tip said it all
		Game.hint.emit(STAVE_HINT)
		current_boss.stave.highlight(HINT_SHOW + 1.0)   # (+1: another banner may still be up)


# Backlog 29 (first-time player): nothing said that touching a boss hurts. Once ever, the first time
# the cat comes close to one, ahead of any waiting banner. Half a second can be too short to read it, so
# the first cat that does lose a life to a boss's touch is told why when she is back, blinking and safe.
# The tutorial's last step says it in its own text.
const CONTACT_HINT = "DON'T TOUCH THE BOSS!  It hurts: stay on the left side"
const CONTACT_HIT_HINT = "YOU TOUCHED THE BOSS!  It hurts: stay on the left side"
const CONTACT_COLOR = Color(1, 0.65, 0.3)


func _update_contact_hint() -> void:
	if Game.tips_seen.has("boss_contact") or Game.tutorial_mode or not Game.player_alive:
		return
	if is_instance_valid(current_boss) and current_boss.is_close(Game.player_core):
		Game.first_time("boss_contact")
		queue_banner(CONTACT_HINT, CONTACT_COLOR, 26, HINT_SHOW, true)


func _on_player_hit_contact(cause: String, source: String) -> void:
	if cause != "ram" or Game.tutorial_mode or Game.lives <= 1 or Game.tips_seen.has("boss_contact_hit"):
		return
	if is_instance_valid(current_boss) and source == current_boss.source_name() + ".ram":
		get_tree().create_timer(Shmitten.RESPAWN_DELAY, false).timeout.connect(_show_contact_hit)


func _show_contact_hit() -> void:
	# (if the boss went down within that second, it waits for the next touch)
	if Game.is_game_over or Game.safe_phase or not is_instance_valid(current_boss):
		return
	if Game.first_time("boss_contact_hit"):
		banner_queue = banner_queue.filter(func(b): return b[0] != CONTACT_HINT)   # too late for the warning
		queue_banner(CONTACT_HIT_HINT, CONTACT_COLOR, 26, HINT_SHOW, true)


var _shown_gun_level = 1

func _on_gun_level(level: int) -> void:
	gun_label.text = "Lv %d" % level
	# at the top level the next yarn does nothing: the bar dims (it still fills, for after a death)
	yarn_bar.modulate = Color(1, 1, 1, 0.35) if level >= Game.MAX_GUN_LEVEL else Color.WHITE
	# a checkpoint retry starts above level 1 (0.D5 step 2): that is not a yarn level-up, but the
	# label flashes gold so the player sees the gun level they got back
	if Game.resetting and level > 1:
		gun_label.modulate = Color(2.0, 1.7, 0.4)
		create_tween().tween_property(gun_label, "modulate", Color.WHITE, 1.2)
	if level > _shown_gun_level and not Game.resetting:
		ask_tip("yarn")
	_shown_gun_level = level


func _on_yarn_progress(hits: int) -> void:
	# a miss takes off at most YARN_MISS_COST; bigger drops are a yarn paid out or a new game
	if hits < yarn_bar.value and yarn_bar.value - hits <= Game.YARN_MISS_COST:
		_flash_yarn_bar(Color(1, 0.35, 0.35))   # unravelled
	yarn_bar.value = hits


var _yarn_tween: Tween

func _on_reward(kind: String) -> void:
	if kind == "yarn":
		_flash_yarn_bar(Color(2, 2, 2))   # the bar was full: a yarn ball appears by the cat

func _flash_yarn_bar(color: Color) -> void:
	if _yarn_tween:
		_yarn_tween.kill()
	var rest = Color(1, 1, 1, 0.35) if Game.gun_level >= Game.MAX_GUN_LEVEL else Color.WHITE
	yarn_bar.modulate = color
	_yarn_tween = create_tween()
	_yarn_tween.tween_property(yarn_bar, "modulate", rest, 0.25)


func _label(text: String, size: int, color := Color.WHITE) -> Label:
	var label = Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	return label


func _icon(texture: Texture2D, size: Vector2) -> TextureRect:
	var rect = TextureRect.new()
	rect.texture = texture
	rect.custom_minimum_size = size
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return rect


func _build():
	lives_box = HBoxContainer.new()
	lives_box.position = Vector2(20, 12)
	lives_box.add_theme_constant_override("separation", 4)
	add_child(lives_box)

	score_label = _label("", 30, GOLD)
	score_label.position = Vector2(490, 10)
	score_label.size = Vector2(300, 40)
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(score_label)

	wave_label = _label("", 24)
	wave_label.position = Vector2(800, 14)
	wave_label.size = Vector2(460, 40)   # fits "BULLET HELL  RATOPOLIS  WAVE 10/10"
	wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(wave_label)

	twist_label = _label("", 17, Color(1, 0.8, 0.45))
	twist_label.position = Vector2(800, 46)
	twist_label.size = Vector2(460, 26)
	twist_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	add_child(twist_label)

	rush_label = _label("", 26, UiTheme.CREAM)
	rush_label.position = Vector2(800, 42)
	rush_label.size = Vector2(460, 34)
	rush_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rush_label.visible = Game.run is BossRush
	add_child(rush_label)

	var bottom = HBoxContainer.new()
	bottom.position = Vector2(20, 664)
	bottom.add_theme_constant_override("separation", 8)
	add_child(bottom)
	bottom.add_child(_label("SKILLS", 22))
	for i in Game.MAX_CHARGES:
		var icon = _icon(BATTERY, Vector2(26, 40))
		charge_icons.append(icon)
		bottom.add_child(icon)
	bottom.add_child(_icon(CHEESE, Vector2(36, 28)))
	cheese_bar = ProgressBar.new()
	cheese_bar.custom_minimum_size = Vector2(140, 18)
	cheese_bar.max_value = Game.CHEESE_PER_CHARGE
	cheese_bar.show_percentage = false
	cheese_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill = StyleBoxFlat.new()
	fill.bg_color = GOLD
	cheese_bar.add_theme_stylebox_override("fill", fill)
	bottom.add_child(cheese_bar)

	# weapons: 1 2 3 slots (equipped one highlighted) + gun level
	var gun_box = HBoxContainer.new()
	gun_box.position = Vector2(905, 664)
	gun_box.add_theme_constant_override("separation", 6)
	add_child(gun_box)
	for i in Game.WEAPON_NAMES.size():
		var slot = _label("%d %s" % [i + 1, ["SPREAD", "LASER", "FISH"][i]], 16)
		slot.custom_minimum_size = Vector2(74, 0)
		gun_box.add_child(slot)
		weapon_icons.append(slot)
	var yarn_icon = _icon(YARN, Vector2(28, 28))
	gun_box.add_child(yarn_icon)
	gun_label = _label("", 20)
	gun_box.add_child(gun_label)
	# yarn count (backlog 0.D), a thin bar under the yarn icon and "Lv N": on-beat hits fill it
	# (the next yarn = +1 gun level), a miss knocks it back a little
	yarn_bar = ProgressBar.new()
	yarn_bar.position = Vector2(0, 30)
	yarn_bar.custom_minimum_size = Vector2(66, 7)
	yarn_bar.size = Vector2(66, 7)
	yarn_bar.max_value = Game.YARN_EVERY
	yarn_bar.show_percentage = false
	var yarn_fill = StyleBoxFlat.new()
	yarn_fill.bg_color = Color(0.95, 0.5, 0.75)
	yarn_bar.add_theme_stylebox_override("fill", yarn_fill)
	yarn_icon.add_child(yarn_bar)   # not a container child: it keeps its own position
	weapon_hint = _label("", 15, Color(0.8, 0.85, 1))
	weapon_hint.position = Vector2(905, 640)
	add_child(weapon_hint)

	combo_label = _label("", 22, Color(0.6, 1, 0.7))
	combo_label.position = Vector2(490, 46)
	combo_label.size = Vector2(300, 30)
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(combo_label)

	fever_label = _label("FEVER!", 40, Color(1, 0.75, 0.2))
	fever_label.position = Vector2(0, 600)
	fever_label.size = Vector2(1280, 50)
	fever_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	fever_label.hide()
	add_child(fever_label)

	wind_label = _label("SECOND WIND - enemy shots slowed", 18, Color(0.6, 0.9, 1))
	wind_label.position = Vector2(20, 630)
	wind_label.hide()
	add_child(wind_label)

	beat_bar = BeatBar.new()
	beat_bar.position = Vector2(640 - 220, 664)
	add_child(beat_bar)

	boss_box = VBoxContainer.new()
	boss_box.position = Vector2(390, 78)
	boss_box.custom_minimum_size = Vector2(500, 0)
	boss_box.hide()
	add_child(boss_box)
	boss_label = _label("", 20, Color(1, 0.5, 0.5))
	boss_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_box.add_child(boss_label)
	boss_bar = ProgressBar.new()
	boss_bar.custom_minimum_size = Vector2(500, 14)
	boss_bar.show_percentage = false
	var boss_fill = StyleBoxFlat.new()
	boss_fill.bg_color = Color(0.9, 0.2, 0.3)
	boss_bar.add_theme_stylebox_override("fill", boss_fill)
	boss_box.add_child(boss_bar)

	# centre message: a big first line + smaller wrapped lines, so long text never leaves
	# the screen (playtest 2: a long message ran off the edges in fullscreen)
	message = VBoxContainer.new()
	message.position = Vector2(80, 250)
	message.size = Vector2(1120, 0)
	message.alignment = BoxContainer.ALIGNMENT_CENTER
	message.add_theme_constant_override("separation", 6)
	message.hide()
	add_child(message)
	message_title = _label("", 46, GOLD)
	message_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_title.custom_minimum_size = Vector2(1120, 0)
	message.add_child(message_title)
	message_body = _label("", 24, Color(0.92, 0.92, 1))
	message_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	message_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message_body.custom_minimum_size = Vector2(1120, 0)
	message.add_child(message_body)

	dance_label = _label("DANCE BREAK!  tap SPACE on the beat", 26, Color(1, 0.6, 0.85))
	dance_label.position = Vector2(0, 560)
	dance_label.size = Vector2(1280, 40)
	dance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dance_label.hide()
	add_child(dance_label)

	armor_label = _label("", 18, Color(1, 0.85, 0.3))
	armor_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_label = _label("", 20, Color(1, 0.75, 0.95))
	card_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	overdrive_label = _label(_for_device(OVERDRIVE_TEXT), 22, Color(1, 0.6, 0.9))
	overdrive_label.position = Vector2(0, 574)   # clear of the timing popups (602-628)
	overdrive_label.size = Vector2(1280, 30)
	overdrive_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overdrive_label.hide()
	add_child(overdrive_label)

	# MECH PARTS meter (rare power-up goal), bottom-left above the skills
	mech_label = _label("", 16, Color(1, 0.85, 0.4))
	mech_label.position = Vector2(20, 606)
	mech_label.size = Vector2(420, 24)
	add_child(mech_label)
	challenge_label = _label("", 15, Color(1, 0.92, 0.6))
	challenge_label.position = Vector2(20, 586)
	add_child(challenge_label)
	_on_mech_parts(Game.mech_parts)
	Game.mech_parts_changed.connect(_on_mech_parts)


func _update_wave_label():
	if Game.tutorial_mode:
		wave_label.text = "TUTORIAL"
	elif Game.endless_mode:
		wave_label.text = "ENDLESS   WAVE %d" % Game.wave
	elif Game.run is BossRush:
		wave_label.text = "BOSS RUSH   %d/%d" % [maxi(Game.run.stop + 1, 1), Game.run.size()]
	elif Game.wave < 0:
		wave_label.text = "%s   BOSS" % _planet()
	else:
		wave_label.text = "%s   WAVE %d/%d" % [_planet(), Game.wave, Game.wave_total]
	if Game.challenge != Game.Challenge.NORMAL and not Game.tutorial_mode:
		wave_label.text = Game.CHALLENGE_NAMES[Game.challenge] + "   " + wave_label.text


func _on_mech_parts(parts: int):
	var gears = ""
	for i in Game.MECH_PARTS_NEEDED:
		gears += "⚙" if i < parts else "·"
	mech_label.text = "MECH PARTS %s   (capture a card using a spell, 75-combos)" % gears
	if parts > 0:
		mech_label.pivot_offset = Vector2(0, 12)
		mech_label.scale = Vector2.ONE * 1.3
		create_tween().tween_property(mech_label, "scale", Vector2.ONE, 0.2)


# Live planet challenges (replay goal visible during play).
func _update_challenges():
	if challenge_label == null:
		return
	if Game.tutorial_mode or Game.endless_mode:
		challenge_label.text = ""
		return
	if Game.run:   # no stars in a run: the treats are what matters here
		challenge_label.text = "   ".join(Game.run.treats.map(func(t): return ZoomiesRun.TREATS[t].name))
		return
	var star = func(done): return "★" if done else "☆"
	var now: Dictionary = Game.challenge_results()
	var spells: String = "%s spells %d/4" % [star.call(now.all_spells), Game.level_spells.size()]
	if Game.level_from_checkpoint:   # item 10: the other two need the whole planet
		challenge_label.text = spells + "   (no-hit + card stars: replay from wave 1)"
		return
	challenge_label.text = "%s no hits   %s cards %d/%d   %s" % [star.call(now.no_hit), star.call(now.all_cards), Game.level_cards_captured, Game.level_cards_met, spells]


func _planet() -> String:
	return Levels.LEVELS[clamp(Game.level, 0, Levels.count() - 1)].title


const MAX_LIFE_ICONS = 5

func _on_lives(lives: int):
	for child in lives_box.get_children():
		child.queue_free()
	for i in (1 if lives > MAX_LIFE_ICONS else lives):
		var atlas = AtlasTexture.new()
		atlas.atlas = Game.cat_sheet()
		atlas.region = Rect2(0, 0, 64, 48)
		lives_box.add_child(_icon(atlas, Vector2(48, 36)))
	if lives > MAX_LIFE_ICONS:   # a ZOOMIES RUN starts with 9: the row would reach the score
		lives_box.add_child(_label("x %d" % lives, 26))


func _on_charges(charges: int, cheese: int):
	for i in charge_icons.size():
		charge_icons[i].modulate = Color.WHITE if i < charges else Color(1, 1, 1, 0.2)
	cheese_bar.max_value = Game.cheese_per_charge()
	cheese_bar.value = cheese


var _last_combo = 0

func _on_combo(combo: int, multiplier: int):
	_set_combo_text(combo, multiplier)
	var grew = combo > _last_combo   # no "gain" pulse when a hit halves the combo
	_last_combo = combo
	if combo > 0 and grew:
		combo_label.pivot_offset = combo_label.size / 2
		combo_label.scale = Vector2.ONE * 1.25
		create_tween().tween_property(combo_label, "scale", Vector2.ONE, 0.12)


# Owner playtest 2026-11-30: while drawing and for the cast grace after it, misses can't break
# the combo; the combo readout says so ("KEPT", pale blue) so a protected combo never looks lost.
# ("SAFE" read as "bullets can't hurt me"; the cat can still be hit.)
const COMBO_KEPT_TEXT = "   KEPT"
const COMBO_KEPT_COLOR = Color(0.65, 0.85, 1)
# Between two fights hits don't build it either: a counter that stands still without a word looks broken.
const COMBO_PAUSED_TEXT = "   PAUSED"
# What THE COMBO THIEF has in his sack (combo_thief.gd).
const COMBO_STOLEN_TEXT = "   %d STOLEN!"
const COMBO_STOLEN_COLOR = Color(1, 0.6, 0.7)
var combo_note: String = ""   # the one shown now

func _combo_note() -> String:
	if Game.combo_stolen > 0:
		return COMBO_STOLEN_TEXT % Game.combo_stolen
	if Game.combo == 0:
		return ""
	if Game.combo_paused():
		return COMBO_PAUSED_TEXT
	return COMBO_KEPT_TEXT if Game.combo_protected() else ""


func _set_combo_text(combo: int, multiplier: int):
	combo_note = _combo_note()
	combo_label.visible = combo > 0 or Game.combo_stolen > 0
	combo_label.text = "COMBO %d   x%d" % [combo, multiplier] + ("   FEVER!" if Game.is_fever() else "") + combo_note
	var color = Color(0.6, 1, 0.7)
	if Game.combo_stolen > 0:
		color = COMBO_STOLEN_COLOR
	elif combo_note != "":
		color = COMBO_KEPT_COLOR
	elif Game.is_fever():
		color = Color(1, 0.75, 0.2)
	combo_label.add_theme_color_override("font_color", color)


func _update_combo_note():
	var was: String = combo_note
	if _combo_note() != was:
		_set_combo_text(Game.combo, Game.multiplier())
		if combo_note != "" or was == COMBO_PAUSED_TEXT:   # a small pulse: protected, paused, or it counts again
			combo_label.scale = Vector2.ONE * 1.15
			create_tween().tween_property(combo_label, "scale", Vector2.ONE, 0.12)


func show_boss(boss: Boss):
	boss_label.text = boss.boss_name
	boss_bar.max_value = boss.max_health
	boss_bar.value = boss.max_health
	boss_box.show()
	boss.health_changed.connect(func(health, _max): boss_bar.value = health)
	armor_label.text = ""
	card_label.text = ""
	current_boss = boss
	boss.armor_changed.connect(_on_armor)
	boss.card_started.connect(_on_card_started.bind(boss))
	boss.card_ended.connect(_on_card_ended.bind(boss))
	boss.died.connect(func(_b): boss_box.hide(); current_boss = null)


func _on_card_started(index: int, card_name: String, _seconds: float, boss: Boss):
	if not boss.cards[index].armored:
		armor_label.text = ""
	if card_name != "":
		_flash_text("SPELL CARD  -  " + card_name.to_upper(), Color(1, 0.75, 0.95))
	# v0.12 playtest: weakness changes had no disclaimer
	var weak = boss.weak_spell()
	if weak != "":
		queue_banner("NOW WEAK TO  %s %s  (x2 damage)" % [Game.SPELL_ICONS.get(weak, ""), Game.SPELL_TITLES.get(weak, weak)], Color(0.55, 0.95, 1), 26)
		if weak != _last_weak:
			Sfx.play("power_up", -8.0)
		_last_weak = weak


var _last_weak = ""


# Backlog 0.D2: outlasting a card's timer is a way through (the tip says so), so it reads as
# "survived", not "failed"; "NO CAPTURE" is for a card emptied after a hit or a bomb.
# 0.D4: the timeout line also says how to beat the card (see _timeout_text).
func _on_card_ended(_index: int, captured: bool, boss: Boss):
	if captured:
		_flash_text("SPELL CARD CAPTURED!  +BONUS", GOLD)
	elif is_instance_valid(boss) and boss.card_timed_out:
		var text = _timeout_text(boss)
		var hold = 2.0 * Conductor.seconds_per_beat if text.ends_with("beat it!") else 0.0   # the hint needs time to read
		queue_banner(text, Color(0.55, 0.8, 1.0), 32, hold)
	else:
		_flash_text("NO CAPTURE", Color(0.7, 0.7, 0.8))


# Backlog 0.D4 (first-time player): "survived" alone read as a win, so nobody learned that emptying
# the bar in time is how you beat a card. The hint shows on the first TIMEOUT_HINTS timeouts of a
# session (so it doesn't nag a player who outlasts every card) and stays up for two beats; the
# last card says the boss is outlasted, since the boss goes down as the line appears.
const TIMEOUT_HINTS = 3
static var timeout_hints_shown = 0


func _timeout_text(boss: Boss) -> String:
	if boss.is_last_card():
		return "TIME UP - BOSS OUTLASTED!"
	if timeout_hints_shown < TIMEOUT_HINTS:
		timeout_hints_shown += 1
		return "TIME UP - SURVIVED. Empty the bar in time to beat it!"
	return "TIME UP - SURVIVED!"


# Backlog 0.G: the 3-2-1-GO count-in before a planet's first wave (LevelRunner.count_in).
# No tick sound: the existing ones already mean something (armour ping, PERFECT), and the intro's
# kick drum already marks the beats.
func count_in(n: int):
	beat_bar.show_count(n)


func flash_text(text: String, color: Color):
	_flash_text(text, color)


# BANNER QUEUE (presentation pass: banners were printing on top of each other): every big
# centre line - spell card names, captures, spell names, MECH CORE - waits its turn and shows
# for at least BANNER_MIN s. Duplicate texts already waiting are dropped.
const BANNER_MIN = 0.6
const BANNER_SHOW = 1.1
const HINT_SHOW = 3.0
var banner_queue: Array = []
var banner_busy = 0.0


func _flash_text(text: String, color: Color):
	queue_banner(text, color)


# seconds > 0: a longer minimum time on screen. urgent: goes ahead of the banners already waiting.
func queue_banner(text: String, color: Color, size: int = 32, seconds: float = 0.0, urgent: bool = false):
	for b in banner_queue:
		if b[0] == text:
			return
	var banner = [text, color, size, seconds]
	if urgent:
		banner_queue.push_front(banner)
	else:
		banner_queue.append(banner)


func _pump_banners(delta: float):
	banner_busy -= delta
	if banner_busy > 0.0 or banner_queue.is_empty() or message.visible:
		return   # (banners also wait while a centre message is up)
	var b = banner_queue.pop_front()
	var label = _label(b[0], b[2], b[1])
	label.position = Vector2(0, 292)   # the banner lane, just below the HUD band (score, boss bar, card)
	label.size = Vector2(1280, 50)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.name = "Banner"
	add_child(label)
	# the next banner may start once this one has had its minimum time on screen
	var show = BANNER_MIN if not banner_queue.is_empty() else BANNER_SHOW
	show = max(show, b[3])
	banner_busy = show + 0.25   # the next banner waits for this one's fade-out too
	var tween = label.create_tween()
	tween.tween_interval(show)
	tween.tween_property(label, "modulate:a", 0.0, 0.25)
	tween.tween_callback(label.queue_free)


# Playtest 6: spells got forgotten -> while your charges sit full, a reminder pulses.
const FULL_CHARGE_NAG = 6.0
var full_time = 0.0
var spell_nag: Label


func _nag(delta: float):
	if spell_nag == null:
		spell_nag = _label(_for_device("CHARGES FULL!  HOLD RIGHT-CLICK and draw a spell over the mice  (spells SHATTER boss armour)"), 18, Color(0.6, 0.95, 1))
		spell_nag.position = Vector2(0, 548)
		spell_nag.size = Vector2(1280, 24)
		spell_nag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		spell_nag.hide()
		add_child(spell_nag)
	if Game.charges >= Game.MAX_CHARGES and not Game.drawing and not Game.tutorial_mode:
		full_time += delta
	else:
		full_time = 0.0
	spell_nag.visible = full_time > FULL_CHARGE_NAG
	if spell_nag.visible:
		spell_nag.modulate.a = 0.6 + 0.4 * sin(full_time * 5.0)


func _process(delta):
	_nag(delta)
	_pump_banners(delta)
	_update_twist_chip()
	if Game.run is BossRush:
		rush_label.text = BossRush.time_text(Game.run.clock)
	_update_challenges()
	_update_combo_note()
	_update_stave_hint()
	_update_contact_hint()
	_open_break_tip()
	if current_boss and is_instance_valid(current_boss) and current_boss.card >= 0:
		var c = current_boss.cards[current_boss.card]
		var name_part = ("~ " + c.name + " ~   ") if c.name != "" else ""
		var weak = current_boss.weak_spell()
		var weak_part = ("   weak to: " + Boss.SPELL_NAMES.get(weak, "")) if weak != "" else ""
		card_label.text = "%s%ds   card %d/%d%s" % [name_part, int(ceil(max(current_boss.card_time, 0.0))), current_boss.card + 1, current_boss.cards.size(), weak_part]


func _on_armor(pips: float, stunned: bool):
	if stunned:
		armor_label.text = "ARMOUR BROKEN - HIT IT WITH EVERYTHING!"
		armor_label.add_theme_color_override("font_color", Color(0.5, 1, 1))
	else:
		armor_label.text = "ARMOUR %d - only PERFECT shots get through" % int(ceil(pips))
		armor_label.add_theme_color_override("font_color", Color(1, 0.85, 0.3))


func _on_weapon(w: int):
	for i in weapon_icons.size():
		weapon_icons[i].add_theme_color_override("font_color", GOLD if i == w else Color(0.6, 0.6, 0.7))
		weapon_icons[i].add_theme_font_size_override("font_size", 18 if i == w else 15)
	weapon_hint.text = "%s - %s" % [Game.WEAPON_NAMES[w], Game.WEAPON_HINTS[w]]


func _on_dance(active: bool):
	dance_label.visible = active
	dance_label.text = "DANCE BREAK!  tap %s on the beat" % Game.btn("SPACE", "A")


func _on_fever(active: bool):
	# FEVER is shown in the combo line (a big centre label collided with the timing popups)
	fever_label.visible = false
	_on_combo(Game.combo, Game.multiplier())
	if active:
		Sfx.play("jingle")


# ONE-TIME TIPS (0.D5 step 3b, first-time player: a tip used to pop up in the middle of a fight, an
# opaque 1000 px box over the cat's half of the arena for 7 s). Now they come when nothing shoots:
# - TIPS open at the start of a break between waves, one per break, and the next wave waits for the
#   reader (break_tip_opened -> LevelRunner.hold_break);
# - the two about bosses open in the break before a mid-boss or with a planet boss's WARNING.
# A tip counts as seen once it was on screen. The tutorial has its own texts, so none opens there.
signal break_tip_opened
const TIPS = {
	"overdrive": "CATNIP OVERDRIVE READY!\nPress F for 5 seconds of a giant rainbow beam. Save it for a boss!",
	"companions": "FRIENDS JOIN YOUR COMBO!\nEvery 10 on-beat hits in a row, a friend flies in to help you.\nThey leave if your combo breaks. Drawing a spell won't break it.",
	"cast_grace": "SPELLS KEEP YOUR COMBO!\nFor a few beats after a spell, misses don't break your combo.\nGetting hit while drawing only halves it.",
	"mech": "MECH PART!\nCollect 4 to pilot a giant mech (once per planet).\nGet one with a 75 combo, or by capturing a boss card using a spell.",
	"bomb": "YOU HAVE SPELL CHARGES!\nHold RIGHT-CLICK and draw a spell over the next mice.\nX is a CATNIP BOMB for emergencies: it uses all your charges.",
	"yarn": "GUN LEVEL UP!\nYarn powers up your gun (FISH adds a fish at Lv 3 and Lv 5).\nTap on the beat to fill the pink bar under Lv: a full bar earns more yarn.",
}
const SPELL_CARDS_TIP = "BOSS SPELL CARDS\nEach named attack has a timer and a slice of the health bar.\nEmpty the slice, or survive the timer.\nEmpty it with no hits and no bomb = CAPTURED, big bonus!"
const WEAKNESS_TIP = "BOSSES HAVE A WEAK SPELL\nDraw the spell named under the health bar: DOUBLE damage!"
const CARD_TIPS = {"spell_cards": SPELL_CARDS_TIP, "weakness": WEAKNESS_TIP}   # in this order
var tips_asked: Array[String] = []   # ids of TIPS waiting for a break
var _break_started = false
var _rest_break = false   # the last break had a tip: the next one is a plain dance break again


# F and the right mouse button are Y and LT on a gamepad (X is the bomb on both).
func _for_device(text: String) -> String:
	return text.replace("ress F ", "ress Y ").replace("ress F!", "ress Y!").replace("RIGHT-CLICK", "LT") if Game.using_pad else text


func ask_tip(id: String) -> void:
	if not Game.tutorial_mode and not Game.tips_seen.has(id) and not tips_asked.has(id):
		tips_asked.append(id)


# Is the tip still true? A break can come long after it was asked for.
func _tip_holds(id: String) -> bool:
	match id:
		"overdrive": return Game.overdrive == 1
		"bomb": return Game.charges >= 2
	return true


# Only at the start of a break: one asked for halfway waits for the next. (The planet's intro is a
# break too, but its story is on screen until the first wave starts.)
func _open_break_tip() -> void:
	if not _break_started or message.visible:
		return
	_break_started = false
	if not Game.dancing or not Game.player_alive or is_instance_valid(tip_box) or _power_running():
		return
	var opened = false
	match _next_up():
		"boss": opened = not _card_tip_left() and _show_asked_tip()   # else the WARNING brings a tip
		"midboss": opened = show_card_tip() or _show_asked_tip()
		_: opened = not _rest_break and _show_asked_tip()
	_rest_break = opened
	if opened:
		break_tip_opened.emit()


# A timed power-up is on: a longer break would eat it, so the tip waits.
func _power_running() -> bool:
	return Game.is_fever() or Game.overdrive == 2 or Game.player_ref.is_mech()


# What comes after this break: "boss", "midboss" or "" (mice).
func _next_up() -> String:
	if Game.endless_mode:
		return ""
	var waves: Array = Levels.current(Game.level).waves
	if Game.wave < 0 or Game.wave >= waves.size():   # Game.wave counts from 1, so it is the next one's index
		return "boss"
	return "midboss" if waves[Game.wave].any(func(group): return group.enemy == "midboss") else ""


func _show_asked_tip() -> bool:
	for id in tips_asked:
		if _tip_holds(id):
			tips_asked.erase(id)
			Game.first_time(id)
			show_tip(_for_device(TIPS[id]))
			return true
	return false


func _card_tip_left() -> bool:
	return not Game.tips_seen.has_all(CARD_TIPS.keys())


# The next tip about bosses, if any is left (one per boss). Returns true if one opened.
func show_card_tip() -> bool:
	for id in CARD_TIPS:
		if Game.first_time(id):
			show_tip(CARD_TIPS[id])
			return true
	return false


# The box itself: see-through, and clear of the cat's side of the screen, the banner lane above and the
# "DANCE BREAK" and OVERDRIVE lines below. One at a time: a tip that comes while another one is up waits for it.
var tip_box: Control = null
var tips_waiting: Array[Array] = []   # [text, seconds]
const TIP_SECONDS = 6.0
const TIP_ALPHA = 0.55
const TIP_WIDTH = 760.0
const TIP_BOTTOM = 546.0
var tips_shown = 0

func show_tip(text: String, seconds: float = TIP_SECONDS):
	if is_instance_valid(tip_box):
		tips_waiting.append([text, seconds])
		return
	tips_shown += 1
	if text == STAFF_NOTE_TIP and is_instance_valid(current_boss):
		current_boss.stave.highlight(seconds)   # (here, not at the hit: the tip may have waited for another one)
	var box = PanelContainer.new()
	box.process_mode = Node.PROCESS_MODE_PAUSABLE   # (the HUD runs on in a pause; a tip must not run out there)
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.05, 0.2, TIP_ALPHA)
	style.border_color = Color(1, 0.75, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", style)
	var label = _label(text, 18, Color(1, 0.95, 1))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(TIP_WIDTH - 24.0, 0)
	box.add_child(label)
	add_child(box)
	box.position = Vector2((1280.0 - TIP_WIDTH) / 2.0, TIP_BOTTOM - box.get_combined_minimum_size().y)
	var tween = box.create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(box, "modulate:a", 0.0, 0.6)
	tween.tween_callback(func():
		box.queue_free()
		tip_box = null
		if not tips_waiting.is_empty():
			show_tip.callv(tips_waiting.pop_front()))
	tip_box = box


# First line = big title, the rest = smaller body text (both wrap). A centre message clears any
# banner on screen (they would overlap).
func show_message(text: String):
	for c in get_children():
		if c.name.begins_with("Banner"):
			c.queue_free()
	var lines = text.split("\n", true, 1)
	message_title.text = lines[0]
	message_body.text = lines[1] if lines.size() > 1 else ""
	message_body.visible = lines.size() > 1
	message.reset_size()
	message.show()


func hide_message():
	message.hide()


# PLANET TWISTS: a banner + chime when the planet's rule switches on, then a small chip under the
# wave counter (with the current/wind direction, or the DOUBLE TIME countdown).
const TWIST_BANNER_SECONDS = 2.4   # a new rule needs a moment to read

func _on_twist(id: String):
	if id == "":
		return
	queue_banner(PlanetTwists.info(id).get("banner", ""), Color(1, 0.8, 0.45), 26, TWIST_BANNER_SECONDS)
	Sfx.play("power_up", -8.0)


func _update_twist_chip():
	var text = "" if Game.is_game_over else PlanetTwists.chip_text()
	if twist_label.text != text:
		twist_label.text = text
	if Game.twist == "double_time" and Game.twist_double:
		# flashes on every 8th (beat and off-beat), fading in between
		twist_label.modulate = Color(1.0, 0.5 + 0.5 * fmod(Conductor.frame_phase * 2.0, 1.0), 1.0)
	elif twist_label.modulate != Color.WHITE:
		twist_label.modulate = Color.WHITE
