extends Visitor

class_name ComboThief

# SURPRISE VISITOR (backlog 4, second slice): once per planet, from planet 3 on, a cardboard box tiptoes
# towards the cat. Under it sits THE COMBO THIEF. He costs no life (the rules all visitors share: visitor.gd).
#   THE BOX  one step a beat towards the cat. A tap on the beat that hits it makes it play dead for a beat
#            ("JUST A BOX..."), so good taps halve its speed but never pin it. With the cat inside its ring it
#            shows "!", and on the next beat he grabs half her combo, unless she got out: shots don't stop
#            him any more. Keep him off for BOX_BEATS and he gives up: the prize.
#   THE RUN  he leaps away with it in his sack, then zigzags off to the right, every HOP_EVERY beats, always
#            to the spot he has marked. Each on-beat hit shakes a third of it out and makes him jump to that
#            spot on the next beat; the third one catches him: the same prize. After RUN_HOPS hops (jumps
#            don't count) he is gone, with what is left in the sack.
# A cat without a combo has nothing to steal: he is sorry for her and leaves a cheese. A boss scares him:
# he drops the sack. No randomness.

const FIRST_PLANET = 2           # (0-based) one new thing at a time: planet 1 has its first courier, 2 the companions
const BOX_BEATS = 20
const STEP = 120.0
const GRAB_RADIUS = 92.0
const MIN_COMBO = 4
const HITS = 3
const RUN_HOPS = 8
const HOP_EVERY = 2
const LEAP = 300.0               # away from her with the loot...
const LEAP_TO = 900.0            # ...but not past here, so that there is a chase left
const LANES: Array[float] = [170.0, 430.0, 210.0, 550.0]   # his zigzag, off the banner lane
const RIGHT = 1190.0             # the box starts here
const PRIZE = 1500
const PRIZE_CHEESE = 3
const BOX = preload("res://Art/Generated/combo_thief_box.png")
const THIEF = preload("res://Art/Generated/combo_thief.png")
const BANNER = "THE COMBO THIEF!"
const HINT = "THIS BOX WANTS YOUR COMBO!  Keep out of its ring. Hits on the beat slow it down!"
const RUN_HINT = "STOP, THIEF!  Hit him on 3 beats to get your combo back!"
const PINK = Color(1, 0.55, 0.68)

var running: bool = false         # out of the box, with the combo
var box_beats: int = 0
var still: int = 0                # playing dead: beats until its next step
var _excuses: int = 0             # "JUST A BOX..." said so often
var loot: Array[int] = []         # what each hit gives back
var hops: int = 0
var startled: bool = false        # just hit: he jumps on the next beat
var reaching: bool = false        # the cat is in the ring: he grabs on the next beat
var _lane: int = 0
var _hop_width: float = 0.0
var _goal: Vector2                # where he is, or is landing
var _run_beats: int = 0
var _tag: Label


# Once per planet from FIRST_PLANET on, at least two waves away from the courier's.
static func visits(level: Dictionary, wave: int, planet: int) -> bool:
	if planet < FIRST_PLANET:
		return false
	var waves: Array = range(level.waves.size())
	var courier: int = waves.filter(func(w): return CheeseCourier.visits(level, w, planet)).front()
	var is_midboss = func(w): return Levels.wave_shape(level.waves[w]) == "midboss"
	var open: Array = waves.slice(level.get("twist_from", 2) + 1, -1).filter(func(w): return absi(w - courier) >= 2 and not is_midboss.call(w) and not is_midboss.call(w + 1))
	return not open.is_empty() and open[planet % open.size()] == wave


static func create(route: int) -> ComboThief:
	var thief = ComboThief.new()
	thief._lane = route % LANES.size()
	thief.position = Vector2(1380, LANES[thief._lane])
	thief._add_picture(BOX, Vector2(100, 78))
	return thief


func _ready():
	super()
	_tag = Label.new()
	_tag.add_theme_font_size_override("font_size", 22)
	_tag.add_theme_color_override("font_color", GOLD)
	_tag.add_theme_color_override("font_outline_color", Color.BLACK)
	_tag.add_theme_constant_override("outline_size", 6)
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.size = Vector2(80, 30)
	_tag.position = Vector2(-20, -30)   # on the sack
	add_child(_tag)


func _exit_tree():
	if running:
		Game.combo_stolen = 0


func on_beat(_n: int):
	if offbeat_repeat or leaving:
		return
	if beats_alive == ARRIVE_BEAT:
		_come_in()
		_fly_to(Vector2(RIGHT, position.y), 1.0)
		Sfx.play_in_key("sneak_1", -4.0)
		Game.track("thieves_met")
		Game.hint.emit(HINT if Game.first_time("thief") else BANNER)
	elif running:
		_run_on()
	elif here:
		_sneak_on()


# ---------------------------------------------------------------- the box

func _sneak_on() -> void:
	box_beats += 1
	if reaching:
		if _cat_in_reach():
			_grab()
			return
		reaching = false
	if box_beats >= BOX_BEATS:
		_pop("RATS! I GIVE UP!", Vector2(-60, -50))
		_caught("KEPT IT!")
		return
	if still > 0:
		still -= 1
		if still > 0:
			return
		sprite.self_modulate = Color.WHITE
	Sfx.play_in_key("sneak_%d" % (1 + box_beats % 2), -4.0)
	var cat: Node2D = _cat()
	var to: Vector2 = position
	if cat:
		to = position.move_toward(cat.global_position, clampf(position.distance_to(cat.global_position) - 60.0, 0.0, STEP))
	_fly_to(to, 0.5, Tween.TRANS_SINE)
	reaching = cat != null and to.distance_to(cat.global_position) <= GRAB_RADIUS


# (not while she draws or blinks after a hit: she couldn't answer)
func _cat_in_reach() -> bool:
	var cat: Node2D = _cat()
	return cat != null and not Game.drawing and not cat.is_dead and position.distance_to(cat.global_position) <= GRAB_RADIUS


func _cat() -> Node2D:
	return Game.player_ref if Game.player_ref and is_instance_valid(Game.player_ref) else null


func _grab() -> void:
	reaching = false
	sprite.self_modulate = Color.WHITE
	sprite.texture = THIEF
	_load_anim_frames()
	if Game.combo < MIN_COMBO:
		_pop("NO COMBO? POOR KITTY!  HAVE A CHEESE.", Vector2(-120, -50), GOLD)
		_leave_cheese(1)
		Game.track("thief_pities")
		leave()
		return
	running = true
	var stolen: int = Game.steal_combo()
	for i in HITS:
		loot.append(stolen * (i + 1) / HITS - stolen * i / HITS)
	_show_loot()
	_run_beats = 0
	_goal = Vector2(maxf(minf(position.x + LEAP, LEAP_TO), position.x), LANES[_lane])
	_hop_width = maxf(RIGHT + 60.0 - _goal.x, 0.0) / RUN_HOPS
	Sfx.play_in_key("yoink", 0.0)
	Game.shake(5.0)
	Game.track("combos_stolen")
	_pop("YOINK!  -%d COMBO" % stolen, Vector2(-60, -50), PINK, 26)
	_fly_to(_goal, 0.7)
	if Game.first_time("thief_run"):
		Game.hint.emit(RUN_HINT)


# ---------------------------------------------------------------- the run

func _show_loot() -> void:
	_tag.text = str(Game.combo_stolen) if running and Game.combo_stolen > 0 else ""


func next_spot() -> Vector2:
	return Vector2(_goal.x + (0.0 if startled else _hop_width), LANES[(_lane + 1) % LANES.size()])


func _run_on() -> void:
	_run_beats += 1
	if not startled:
		if _run_beats % HOP_EVERY != 0:
			return
		hops += 1
		if hops > RUN_HOPS:
			leave()
			return
	else:
		_run_beats = 0   # he stays there for as long as after any hop
		knocked_at = Conductor.beat_position()   # (the beam, still on the old spot, waits until he is gone)
	_goal = next_spot()
	_lane = (_lane + 1) % LANES.size()
	startled = false
	_fly_to(_goal, 0.5)


func _reeling() -> bool:
	return startled if running else still > 0 or reaching


# Shots fly through a box that plays dead, and through one that is about to grab: get out of the ring!
# And through a thief who was just hit, until he has jumped.
func wants(shot: PlayerShot) -> bool:
	return super(shot) and not _reeling()


func _knock(_by_tap: bool = true) -> void:
	knocked_at = Conductor.beat_position()
	_flash()
	if not running:
		still = 2
		sprite.self_modulate = Color(0.7, 0.7, 0.8)
		Sfx.play_in_key("chain_1", -10.0)
		Game.track("box_hits")
		if _excuses < 2:
			_excuses += 1
			_pop("JUST A BOX...", Vector2(-40, -40))
		return
	startled = true
	var part: int = loot.pop_front()
	Game.return_combo(part)
	_show_loot()
	if loot.is_empty():
		_caught("GOTCHA!")
		return
	Sfx.play_in_key("chain_%d" % (HITS - loot.size()), -6.0)
	_pop("+%d COMBO" % part, Vector2(-30, -50), GOLD, 24)


# ---------------------------------------------------------------- how it ends

func _caught(cheer: String) -> void:
	score_value = PRIZE
	explosion_amount = 40
	_tag.text = ""
	Game.track("thieves_caught" if running else "thieves_kept_off")
	Sfx.play_in_key("jingle", -4.0)
	_pop("%s  +%d" % [cheer, PRIZE * Game.multiplier()], Vector2(-70, -80), GOLD, 26)
	_leave_cheese(PRIZE_CHEESE)
	_tumble(THIEF)
	die()


func _leave_cheese(how_many: int) -> void:
	for i in how_many:
		get_tree().current_scene.add_child.call_deferred(Pickup.create(Pickup.Type.CHEESE, global_position + Vector2(i * 22, i * -14)))


# He got away; or a boss scared him, and he dropped the sack.
func _on_leave() -> void:
	if not running:
		return
	if hops > RUN_HOPS:
		Game.track("thieves_escaped")
		_pop("THANKS FOR THE COMBO!", Vector2(-160, -50), PINK)
	elif Game.combo_stolen > 0:
		_pop("DROPPED IT!  +%d COMBO" % Game.combo_stolen, Vector2(-100, -50), GOLD, 24)
		Game.return_combo(Game.combo_stolen)
	Game.combo_stolen = 0
	_show_loot()


func _way_out() -> Vector2:
	return Vector2(1400.0, position.y)


# ---------------------------------------------------------------- drawing: the ring he grabs in, or his next hop

func _process(_delta):
	queue_redraw()


func _draw():
	if not here or is_dead:
		return
	if running:
		if startled or (hops < RUN_HOPS and _run_beats % HOP_EVERY == HOP_EVERY - 1):
			_draw_mark(next_spot())
		return
	_draw_dashes(Vector2.ZERO, GRAB_RADIUS, Color(PINK, 0.95 if reaching else 0.5), 4.0 if reaching else 2.5)
	if reaching:
		draw_string_outline(ThemeDB.fallback_font, Vector2(-7, -56), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color.BLACK)
		draw_string(ThemeDB.fallback_font, Vector2(-7, -56), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, PINK)
