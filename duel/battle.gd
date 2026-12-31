class_name DuelBattle
extends Node2D

# One fight of Musical Duel: a planet (mice, power-up, boss), the endless jam, or the lesson.
# The mice play a tune while the cat dodges their bullets, a count-in follows, then the player plays
# the tune back; every note that lands is an attack. The game (game.gd) makes one of these per fight,
# listens to `ended`, and frees it: that also ends every waiting coroutine.

signal ended(result: Dictionary)

const Actor = preload("res://duel/actor.gd")

const PINK: Color = Color(1.0, 0.42, 0.75)
const MINT: Color = Color(0.45, 1.0, 0.82)
const GOLD: Color = Color(1.0, 0.84, 0.36)
const ICE: Color = Color(0.6, 0.85, 1.0)
const LILAC: Color = Color(0.8, 0.68, 1.0)
const AMBER: Color = Color(1.0, 0.62, 0.2)     # bullets for where the cat is going

const PERFECT: float = 0.07          # seconds either side of a note
const GOOD: Array[float] = [0.21, 0.17, 0.12]      # chill, normal, expert
const HEARTS: Array[int] = [8, 5, 3]
const BULLET_SPEED: Array[float] = [0.8, 1.0, 1.12]
const SPARE: Array[int] = [3, 2, 2]  # taps a bar has beyond its notes: then the cat is out of breath
const BOUNCE: float = 0.08           # two taps this close (s) are one finger that bounced
const LET_GO: float = 0.22           # a hold may end this early (s)
const BUNCH: float = 0.5             # how close together the bullets are that wait where a cat at full speed is going
const CAT_HOME: Vector2 = Vector2(310, 330)
const CAT_SPEED: float = 560.0
const CAT_CORE: float = 12.0
const AREA: Rect2 = Rect2(90, 90, 610, 420)   # where the cat flies
const FAR: float = 1.4               # bullets for a cat that keeps its distance are up to this much faster and closer together
const LEAD_WALL: float = 150.0       # walls and rain expect the cat this near: their way out has to stay within reach
const RAIN_TIME: float = 0.45        # rain takes at least this long (s) to come down on a cat near the top
const METER_FULL: float = 60.0
const MAX_TRIES: int = 3             # times a group of mice repeats its tune before it gives up
const CONSTELLATIONS: Array = [
	[Vector2(330, 190), Vector2(930, 230), Vector2(360, 440), Vector2(950, 480)],
	[Vector2(320, 440), Vector2(520, 180), Vector2(760, 440), Vector2(960, 180)],
	[Vector2(640, 160), Vector2(960, 330), Vector2(640, 500), Vector2(320, 330)],
	[Vector2(330, 180), Vector2(960, 180), Vector2(330, 480), Vector2(960, 480)],
]
const BOSS_AT: Vector2 = Vector2(1010, 300)
const CALL_NOTES: int = 5            # CALL THE TUNE: how many notes the cat may play (Tanky's has fewer: DuelWorlds.TRIPS)
const CALL_GRID: Array[float] = [0.42, 0.38, 0.36]   # how far from a circle a tap may be, in half beats
const CALL_TUNE: Array[int] = [0, 3, 2, 5, 3, 7, 5, 8]   # the pitch of every half beat: any rhythm sounds like a tune
const GAP_DB: float = -9.0          # the trip sound alone, in a silent beat: as loud as his notes
const OWN_NOTES: int = 3             # LAST CHORUS: a called tune this long is worth learning
const OWN_HIT: float = 1.5           # ...and how much harder its notes hit
const TRIP_HIT: float = 0.06         # a trip in CALL THE TUNE, as a share of his health...
const TRIP_HITS: Array[float] = [1.6, 4.0]           # ...but never less or more than this
# FROM MEMORY: after a perfect turn the circles of the next tune are gone this many beats before they are
# played. One more with every perfect turn, up to this, by planet; a mistake brings them back. Never more than
# 3: the count-in is 4 beats, and a first note that isn't there when it starts would look like a rest.
const MELT: Array[float] = [0.0, 2.0, 2.0, 3.0, 3.0, 3.0, 3.0, 3.0]
const MELT_MOST: float = 3.0
const MELT_HIT: float = 1.25         # ...and how much harder those notes hit
const CARD_STAYS: float = 0.9         # the card that was taken, in beats: then its picture flies to the others,
const CARD_GONE: float = 1.4          # and the show goes on
const CARDS_REST: float = 2.0         # the power-ups come up right after a tune: this many beats (about a second) a thumb that is still tapping it takes none
const CARDS_LIT: float = 0.25         # ...then they light up on the beat; a tap right on it still belongs to the tune, so they are taken a moment later
# YOUR BULLETS NOW: when the turn flips, one bullet of every volley the cat got past goes grey and lines up in
# front of the cat; the note that brought it throws it back.
const AMMO_FREEZE: float = 0.25       # it hangs still this long (beats)...
const AMMO_FLY: float = 0.7          # ...and is in its place on the first beat that is at least this far away
const AMMO_REACH: float = 150.0       # how far in front of the cat
const AMMO_THROW: float = 0.1         # seconds to its target; the hit itself counts and sounds at the tap
const AMMO_SIZE: float = 46.0         # all alike, whatever the bullet was: seen on a phone
const AMMO_SCORE: int = 25
# THE GIANT: a tune dodged without a scratch puts a gold ring around the last bullet of the line. Every note that is
# played makes it bigger, and the last one throws it. One mistake, and it is a bullet like the others.
const GIANT_NOTES: int = 3            # no giant for a shorter tune
const GIANT_SIZE: Array[float] = [1.8, 0.15, 2.7]   # how big it gets: this, more for every note of the tune, never more than this
const GIANT_METER: float = 4.0        # from the mice, who have no health to lose: a bit of POWER SOLO
const GIANT_HIT: float = 0.3          # what it adds for every note of the tune (a PERFECT is 1.5)
const GIANT_SCORE: int = 50           # ...and pays
const AMMO_LOOK: String = "shader_type canvas_item;
varying vec4 tone;
void vertex() { tone = COLOR; }
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	COLOR = vec4(tone.rgb * min(0.25 + dot(t.rgb, vec3(0.35, 0.5, 0.15)), 1.0), t.a * tone.a);
}"
const SOLO_TAPS: Array[float] = [8.0, 9.0, 10.0, 10.5, 11.0, 11.5]

var game                       # game.gd: song, ui, touch
var song: DuelSong
var ui
var planet: int = 0
var kind: String = "planet"    # "planet", "jam", "lesson"
var side_b: bool = false
var level: int = 1             # 0 chill, 1 normal, 2 expert
var world: Dictionary
var rng = RandomNumberGenerator.new()      # looks, cards, bots
var maker = RandomNumberGenerator.new()    # the jam's tunes only: the same seed must give everybody the same jam

# bots: {"sd": timing spread (s), "miss": share of notes skipped, "dodge": 0..1, "mash": taps a second
# instead of playing the notes, "ear": share of notes forgotten when circles melt 4 beats early, "blind": never looks
# at the bullets, 1 = flies up and down the left edge, 2 = parks in the top left corner, "tiny": has TINY CAT};
# empty = a player
var bot: Dictionary = {}
var bot_plan: Array = []
var bot_dodges: bool = true

# the turn
var notes: Array = []
var mode: String = ""          # "", "blind", "reverse", "call"
var turn: String = ""          # "", "theirs", "ready", "mine"
var turn_len: float = 4.0
var turn_start: float = -100.0
var mine_start: float = -100.0
var next_beat: float = 0.0
var clean: bool = true         # no bullet hit the cat this turn
var wrong: bool = false        # a tap that hit nothing this turn
var forgive: int = 0
var breath: int = 99           # taps the cat still has this turn
var winded: bool = false       # ...and ran out of them
var last_tap: float = -INF
var last_hit = null            # the note it hit
var strays: int = 0            # taps of this turn that hit nothing
var drift_from: int = 0        # drift.size() when the turn began
var held = null                # the note being held
var queue: Array = []
var showing: bool = false      # the bar is up before CALL THE TUNE: he shows what trips him
var call_left: int = 0         # notes the cat may still play in CALL THE TUNE
var called: bool = false       # once per boss
var dark: bool = false         # LIGHTS OUT: he has flopped before, so nothing glows and flopping him is worth a medal
var hinted: bool = true        # ...one last hint in the count-in, until he has that medal
var unlit: bool = false        # ...the stage is dark now
var gloom: float = 0.0         # ...how dark (0..1)
var own: String = ""           # the tune the cat called: the boss plays it in the last chorus
var own_turn: bool = false     # ...now
var learned: bool = false      # ...and has played it at least once
var melt: float = 0.0          # FROM MEMORY: a circle is gone this many beats before its time; 0: they stay
var melt_rest: bool = false    # ...and they stay for the turn after a mistake

# the player
var cat = Sprite2D.new()
var hat = Sprite2D.new()
var cat_tex: Texture2D
var cat_pos: Vector2 = Vector2(-160, 330)
var cat_vel: Vector2 = Vector2.ZERO
var going: Vector2 = Vector2.ZERO      # how fast it really flies, by finger or keys (a second), over the last moments
var cat_kick: float = 0.0
var cat_safe: float = 0.0
var steering: bool = false     # the cat may fly
var arrived: bool = false      # ...and has reached its half of the screen
var drag: Vector2 = Vector2.ZERO
var mech: bool = false
var hearts: int = 5
var hearts_max: int = 5
var meter: float = 0.0
var powers: Array = []
var friends: Array = []
var streak: int = 0            # perfect turns in a row
var combo: int = 0
var score: int = 0
var kos: int = 0
var stats: Dictionary = {"perfect": 0, "good": 0, "miss": 0, "turns": 0, "perfect_turns": 0, "hurt": 0, "best_combo": 0, "calls": 0, "trips": 0, "winded": 0, "extra": 0, "memory": 0, "medal": 0, "lit": 0, "tunes": 0, "dodged": 0, "giants": 0}

# the enemies
var singers: Array = []
var boss = null
var in_boss: bool = false
var hp: float = 1.0
var hp_max: float = 1.0
var hp_floor: float = 0.0
var bullets: Array = []
var ammo: Array = []           # the bullets that are the cat's now: {"n": its note, "state": "mine", "lost" (it hit the cat: an empty ring), "thrown", "dropped", ...}
var shots: Dictionary = {}     # the last bullet seen of every note of this turn, by the note's "n"
var lost: Array = []           # ...and the notes whose bullet hit the cat
var giant: bool = false        # the last bullet of the line may still become THE GIANT
var flew: int = 0              # ...it did, this turn: what it paid
var spared: bool = false       # he should be down, but THE GIANT is still to come
var jam_wave: int = 0

# choosing, solo
var offer: Array = []          # three power-ups on the table
var choosing: bool = false
var picked: int = -1
var cards_open: float = 0.0    # the beat on which they light up
var tracing: bool = false
var trace: PackedVector2Array = []
var stars: Array = []
var stars_hit: Array = []
var soloing: bool = false
var solo_start: float = 0.0
var solo_done: Array = []
var solos: int = 0
var megabeam: float = 0.0

# the lesson
var lesson: Dictionary = {}
var targets: Array = []
var practice: bool = false
var errors: Array = []
var skip: bool = false

# looks
var stage = Node2D.new()
var floor_node = Node2D.new()
var fx = Node2D.new()
var ammo_node = Node2D.new()
var beams: Array = []
var sparks: Array = []
var rings: Array = []
var zoom: float = 1.0
var zoom_goal: float = 1.0
var focus: Vector2 = Vector2(640, 360)
var focus_goal: Vector2 = Vector2(640, 360)
var shake: float = 0.0
var flash: Color = Color(1, 1, 1, 0)
var heat: float = 0.0
var lights: float = 1.0
var bars_goal: float = 0.0
var over: bool = false
var encore: bool = false       # the tune after the win: nothing can go wrong
var drift: Array = []          # how late the last taps were (s)
var counted: int = -1          # the last beat of a count-in that was tapped along
var fought: float = 0.0        # seconds in songs before this one (the jam changes songs)


func _ready() -> void:
	song = game.song
	ui = game.ui
	world = DuelWorlds.side_b(planet) if side_b else DuelWorlds.LIST[planet]
	hearts_max = HEARTS[level] + mini(kos, 3)   # every knock-out on a planet buys a heart for the next try
	hearts = hearts_max
	add_child(stage)
	floor_node.z_index = -20
	floor_node.draw.connect(_draw_floor)
	stage.add_child(floor_node)
	cat_tex = load("res://Art/Popo-AnimationSheet.png")
	cat.texture = cat_tex
	cat.hframes = 10
	cat.vframes = 5
	cat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cat.z_index = 10
	stage.add_child(cat)
	if DuelSave.data.hat != "":
		hat.texture = pic(DuelSave.data.hat)
	hat.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	hat.position = Vector2(8, -17)
	cat.add_child(hat)
	ammo_node.z_index = 21   # over the beams
	ammo_node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var look = ShaderMaterial.new()   # the code first, the node last: the other way round nothing turns grey
	look.shader = Shader.new()
	look.shader.code = AMMO_LOOK
	ammo_node.material = look
	ammo_node.draw.connect(_draw_ammo)
	stage.add_child(ammo_node)
	fx.z_index = 20
	fx.draw.connect(_draw_fx)
	stage.add_child(fx)


func pic(name_: String) -> Texture2D:
	return DuelUi.art(name_)


func has(power: String) -> bool:
	return power in powers


func good_window() -> float:
	var k = 1.0 - 0.01 * clampi(jam_wave - 12, 0, 40)   # the jam gets sharper
	return (GOOD[level] + (0.04 if has("metronome") else 0.0)) * k


# ------------------------------------------------------------------ time

func until(b: float) -> void:
	while song.beat() < b:
		await get_tree().process_frame


# Does `what` at a beat. sound: started early by the output delay, so it is HEARD on the beat.
func at(b: float, what: Callable, sound: bool = false) -> void:
	queue.append([b, what, sound])


func _even_bar() -> void:   # set pieces start on an even bar
	next_beat = ceilf(next_beat / 8.0) * 8.0


# The next bar line that is still far enough away: at least `rest` beats, and always enough to start
# its first sound early for the speakers' and the player's delay.
func _soon(rest: float = 0.0) -> void:
	var lead = maxf(rest, (song.latency() + maxf(song.offset, 0.0) + 0.1) / song.spb)
	next_beat = maxf(next_beat, ceilf((song.beat() + lead) / 4.0) * 4.0)


# ------------------------------------------------------------------ the planet

# from_boss: a retry after a knock-out goes straight back to the boss, with the same power-ups.
func run_planet(from_boss: bool = false, kept: Dictionary = {}) -> void:
	song.start(planet)
	song.mix({"drums_a": 1.0})
	for k in kept:
		set(k, kept[k])
	if bot.get("tiny", 0.0) > 0.0 and not has("tiny"):
		powers.append("tiny")
	if "singers" in powers:
		_call_friends()
	if has("lives"):
		hearts_max += 3
		hearts = hearts_max
	at(1.0, func(): steering = true)
	if not from_boss:
		var known = game.cleared(planet, side_b) or kos > 0   # been here: straight to the music
		at(2.0, func(): song.mix({"drums_a": 1.0, "bass_a": 1.0}))
		ui.title(world.name, "PLANET %d" % (planet + 1), 0.0, 3.6)
		if not known:
			at(4.0, func(): ui.big(world.twist, 4.0, 7.4, GOLD, world.about))
		next_beat = 4.0 if known else 12.0
		at(next_beat - 2.5, func(): _enter(world.waves[0].mice))
		for i in world.waves.size():
			await _mice(world.waves[i])
			if i == 1 and (planet >= 4 or side_b):
				await _pick_power()
		await _pick_power()
	else:
		next_beat = 4.0
	await _boss_intro(from_boss or game.cleared(planet, side_b))
	await _boss_fight()
	await _finale()


func _mice(wave: Dictionary) -> void:
	if singers.is_empty() or singers.all(func(s): return not s.alive):
		_enter(wave.mice)
		_soon(1.2)   # time to fly in
	for attempt in MAX_TRIES:
		var alive = []
		for i in singers.size():
			if singers[i].alive:
				alive.append(i)
		if attempt > 0:
			ui.big("ONE GOT AWAY - AGAIN!" if alive.size() == 1 else "AGAIN!", next_beat - 0.2, 1.6, PINK)
		if attempt == 0 and wave.t.length() == 4:
			ui.big("RAPID FIRE!", next_beat - 0.5, 4.0, PINK, "Short tune, short count: 2 - 1 - GO!")
		await _phrase(_share(DuelWorlds.parse(wave.t), alive), DuelWorlds.beats(wave.t), wave.get("mode", ""))
		if singers.all(func(s): return not s.alive):
			return
	for s in singers:
		if s.alive:
			_leave(s)
	ui.pop("they got bored and left", Vector2(900, 200), Color(0.85, 0.8, 0.9), 28, 1.4)


# Every mouse sings a run of the tune's notes; a mouse whose notes all land is beaten.
func _share(tune: Array, who: Array) -> Array:
	var real = tune.filter(func(x): return not x.fake).size()
	var k = 0
	for note in tune:
		note.s = who[mini(k * who.size() / maxi(real, 1), who.size() - 1)]
		if not note.fake:
			k += 1
	return tune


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
		a.setup([kinds[i], kinds[i] + "_b"], slots[i], 5.0, slots[i] + Vector2(520, (i % 2) * 160 - 80), 0.5 + 0.08 * i)
		a.sway = 1.0 if i % 2 == 0 else -1.0
		stage.add_child(a)
		singers.append(a)


func _leave(a, beaten: bool = false) -> void:
	a.alive = false
	var t = a.create_tween()
	t.tween_property(a, "home", a.home + (Vector2(420, -420) if beaten else Vector2(620, 0)), 0.55).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	if beaten:
		t.parallel().tween_property(a, "spin", 9.0, 0.55)


# ------------------------------------------------------------------ a phrase: theirs, count-in, mine

func _count_in(length: float) -> float:
	return 2.0 if length < 4.0 else 4.0


# The better you play, the more you have to listen: with the circles always there, nobody needs the tune he
# just dodged. Bosses only: a mouse whose note was forgotten stays and shoots again (clumsy bots won
# 33% and 25% instead of 45% and 41% on planets 6 and 8). Never on CHILL, never on the first planet. Forgetting some of it costs nothing: no heart, no star,
# no combo, and half the streak stays (_judge_turn).
func _melting(length: float, how: String) -> float:
	if streak < 1 or level == 0 or not in_boss or kind != "planet" or how != "" or own_turn or encore or melt_rest:
		return 0.0
	if hearts <= 2:   # in trouble: all the help there is
		return 0.0
	var most = MELT_MOST if side_b else MELT[planet]
	if level == 2 and most > 0.0:
		most = minf(most + 1.0, MELT_MOST)
	return minf(1.0 + streak, most) * minf(length, 4.0) / 4.0


# How much of a circle can still be seen at beat `t` of the cat's turn. One that went by comes back, faintly.
func seen(note: Dictionary, t: float) -> float:
	if melt <= 0.0:
		return 1.0
	if t > note.m + good_window() / song.spb:
		return 0.45
	return clampf((note.m - t - melt) / 0.75, 0.0, 1.0)


func _phrase(tune: Array, length: float = 4.0, how: String = "") -> void:
	var fades = _melting(length, how)
	if fades > 0.0 and not "memory" in DuelSave.data.told:
		if ui.bigs.is_empty():   # the first time: a moment to read it
			_soon(6.0)   # told once such a turn has been played (_judge_turn)
			var b = song.beat()
			ui.big("FROM MEMORY!", b, next_beat - 0.3 - b, LILAC, "Bonus! The circles disappear: remember the tune! Mistakes cost no hearts.")
		else:
			fades = 0.0
	_soon(1.0 if planet <= 1 or not lesson.is_empty() else 0.0)
	var b0 = next_beat
	var mine = b0 + length + _count_in(length)
	next_beat = b0 + ceilf((mine + length - b0) / 4.0) * 4.0
	if how == "reverse":
		DuelWorlds.reverse(tune)
	for note in tune:
		at(b0 + note.b, _sing_sound.bind(note, b0), true)   # queued now: sounds start ahead of what is heard
	at(b0 - 0.2, _music.bind(false), true)
	at(b0 + length - 0.2, _music.bind(true), true)
	await until(b0 - 0.12)
	notes = tune
	for i in tune.size():
		tune[i].n = i
	shots.clear()
	lost.clear()
	flew = 0
	spared = false
	mode = how
	melt = fades
	turn_len = length
	turn_start = b0
	mine_start = mine
	turn = "theirs"
	clean = true
	wrong = false
	held = null
	forgive = 1 if has("chance") else 0
	_breathe()
	for note in tune:
		at(b0 + note.b, _sing.bind(note))
	if not bot.is_empty():
		_bot_learn(tune, mine)
	var count = int(mine - b0 - length)
	for k in count:
		at(b0 + length + k, func(): song.play("perfect", 0.0, false, true), true)
		if k > 0 or count < 4:
			at(b0 + length + k, func(): ui.pop(str(count - k), Vector2(640, 470), MINT, 90, 0.5))
	if how != "":
		ui.says.clear()   # how to play this one matters more than his last remark, and keeps its high place
	if how == "blind":   # said before the tune, while there is still something to listen to
		ui.big("LISTEN!", b0 - 0.5, 3.4, ICE, "You will play this one by ear")
	elif how == "reverse":
		ui.big("BACKWARDS!", b0 - 0.5, 3.4, GOLD, "You will play this one from the last note to the first")
	await until(b0 + length - 0.02)
	if own_turn:
		await _last_bullets(b0 + length)
	turn = "ready"
	_count_dodge()
	if clean:
		meter = minf(meter + 2.0, METER_FULL)
		if lesson.is_empty() and not encore:
			ui.pop("DODGED!", _over_cat(), MINT, 32, 0.8)
	if not over:   # a cat that was just knocked out has no turn
		_take_bullets()
	_bullets_to_sparks()
	await until(mine - 0.4)
	turn = "mine"
	var last = 0.0
	for note in tune:
		if not note.fake:
			last = maxf(last, note.m + note.hold)
	while song.beat() < mine + minf(last + 0.5, length - 0.05):
		if in_boss and hp <= 0.0:   # down in the middle of a turn: the rest of the tune doesn't count
			held = null
			turn = ""
			_drop_ammo()
			return
		await get_tree().process_frame
	if held != null:
		release(mine + held.m + held.hold)
	if giant:   # the last note was not played
		_lose_giant()
	if spared and hp <= 0.0 and flew == 0:   # he was down before the notes that were missed: they don't count
		turn = ""
		_drop_ammo()
		return
	var laugh = melt <= 0.0   # a bonus: nobody laughs
	for note in tune:
		if note.state == "sung" and not note.fake:
			_miss(note, laugh)   # they all end here: one buzz is enough
			if note.state == "miss":   # not one SECOND CHANCE forgave
				laugh = false
	_drop_ammo()
	_fall()
	_judge_turn()
	_tune_in()
	turn = ""


# The last notes of the cat's own tune arrive too: most of a beat, and longer while one is still on its way
# to the cat. The count-in goes on meanwhile.
func _last_bullets(end: float) -> void:
	while song.beat() < end + 1.7 and not over and not (in_boss and hp <= 0.0):
		if song.beat() >= end + 0.9 and not bullets.any(func(s): return s.v.x < 0.0 and s.p.x > cat_pos.x - 30.0):
			return
		await get_tree().process_frame


# The cat's own tune is played to its end before it beats him; a note SECOND CHANCE forgave ("got" is
# only there after a tap) is no hit.
func _fall() -> void:
	if own_turn and hp <= hp_floor and notes.any(func(x): return x.has("got") and x.state in ["perfect", "good"]):
		hp = 0.0


func _breathe() -> void:   # a new turn
	breath = notes.filter(func(x): return not x.fake).size() + SPARE[level] * maxi(1, int(turn_len / 4.0))
	winded = false
	strays = 0
	last_hit = null
	drift_from = drift.size()


func _judge_turn() -> void:
	stats.turns += 1
	var real = notes.filter(func(x): return not x.fake)
	var hits = real.filter(func(x): return x.state in ["perfect", "good"]).size()
	var poor = hits * 2 < real.size() or (winded and hits * 4 < real.size() * 3)
	melt_rest = false
	if melt > 0.0:
		if poor:   # a few forgotten notes are free, not playing at all isn't
			stats.miss += real.size() - hits
		if not "memory" in DuelSave.data.told:
			DuelSave.data.told.append("memory")
			DuelSave.write()
	else:
		stats.extra += maxi(strays - 1, 0)   # taps next to the beat are mistakes too; one a turn is free
	if winded:
		drift.resize(mini(drift_from, drift.size()))   # mashing says nothing about the player's delay
	if clean and not poor and turn_len >= 4.0:   # both halves of the duel: dodge it, then play it
		_heal()
	if hits == real.size() and not wrong:
		streak += 1
		stats.perfect_turns += 1
		meter = minf(meter + 3.0, METER_FULL)
		score += 250 * mini(streak, 8)
		if own_turn:
			score += 100 * hits
			ui.pop("THAT'S MY TUNE!  +%d" % (100 * hits), Vector2(640, 485), GOLD, 46, 1.3)
			song.play("cheer", -10.0)
			boss.hurt = 1.0
			_burst(boss.position, GOLD, 24)
		elif melt > 0.0:
			var known = real.filter(func(x): return x.has("got")).size()   # not the one SECOND CHANCE forgave
			score += 100 * known
			ui.pop("FROM MEMORY!  +%d" % (100 * known), Vector2(640, 485), LILAC, 46, 1.1)
			song.play("cheer", -13.0)
		elif turn_len >= 4.0:
			var back = clean and not encore and not shots.is_empty() and flew == 0   # both halves of the duel: dodged it all, played it all
			if back:
				_burst(boss.position if in_boss else Vector2(940, 300), GOLD, 30)
			ui.pop(("GIANT HIT!  +%d" % flew if flew > 0 else "ALL SENT BACK!" if back else "PERFECT TURN!") + ("  x%d" % streak if streak > 1 else ""), Vector2(640, 485), GOLD, 52 if back else 46, 1.1)
			song.play("cheer", -13.0)
	else:
		melt_rest = melt > 0.0
		streak = streak / 2 if melt_rest and not poor else 0
		if melt_rest:
			ui.unhint()
			ui.pop("NICE TRY!", Vector2(640, 485), LILAC, 42, 1.6)
		elif poor and not (in_boss and hp <= 0.0) and kind == "planet" and planet > 3 and level > 0 and not encore:
			ui.unhint()
			ui.pop("OUT OF BREATH  -1 HEART" if winded else "TOO MANY MISSES  -1 HEART", Vector2(640, 485), PINK, 38, 1.4)
			_lose_heart()


# In the player's turn the band steps back, so the cat's notes are clearly on top.
func _music(mine: bool = false) -> void:
	var k = "b" if in_boss else "a"
	var m = {"drums_" + k: 0.8 if mine else 1.0, "bass_" + k: 1.0}
	if streak >= 1 or in_boss:
		m["lead_" + k] = 0.6 if mine else 0.45
		if mine and melt > 0.0:   # its melody would talk over the tune in your head
			m["lead_" + k] = 0.2
	song.mix(m)


func _singer(note: Dictionary):
	if in_boss or encore:
		return boss
	return singers[note.s] if note.s < singers.size() else null


func _sing_sound(note: Dictionary, b0: float) -> void:
	if note.fake:
		song.play("scratch", -4.0, false)
		return
	song.play("mouse_%d" % note.p, -5.0 if note.w != "ba" else -8.0, false, true)
	if note.hold > 0.0:
		for k in int(note.hold * 2.0):
			at(b0 + note.b + 0.5 * (k + 1), func(): song.play("mouse_%d" % note.p, -13.0, false, true), true)


func _sing(note: Dictionary) -> void:
	note.state = "sung"
	note.at = song.beat()
	var a = _singer(note)
	if not is_instance_valid(a):
		return
	a.hop = 1.0
	a.glow = 0.5
	var mouth = a.position + Vector2(-70 if in_boss else -40, -10)
	ui.pop(note.w, screen(a.position + Vector2(-150 if in_boss else 0, -130 if in_boss else -72)), Color(0.75, 0.7, 0.8) if note.fake else PINK, 32 if note.w == "ba" else 44, 0.55)
	rings.append({"p": mouth, "r": 20.0, "life": 1.0, "color": PINK})
	if not note.fake and not encore:
		_fire(mouth, note)


# ------------------------------------------------------------------ bullets

func _fire(p: Vector2, note: Dictionary) -> void:
	var skin = world.boss.skin
	var before = bullets.size()
	var what = "fan"
	if in_boss:
		what = world.boss.big if fmod(note.b, 4.0) == 0.0 or note.hold > 0.0 else world.boss.small
		if what == "mix":
			what = ["wall", "rain", "roll", "ring", "split"][note.p % 5]
	elif note.w == "ba":
		what = "pair"
	if mode == "blind" and what != "fan":
		what = "pair"   # room to listen
	# One bullet of every aimed volley flies straight at the cat, so standing still is never safe. Only
	# on the last heart of the first four worlds is the cat between two bullets.
	var miss_by = 0.0
	if _gentle() and hearts == 1:
		miss_by = 0.5
		what = "pair" if note.w == "ba" else "fan"
	# Every other note flies to where the cat is going: moving without looking is no safer than standing still.
	# Not in the lesson, and not from the very first mice.
	var to = cat_pos
	if int(note.get("n", 1)) % 2 == 0 and miss_by == 0.0 and lesson.is_empty() and (in_boss or planet > 0 or kind != "planet" or side_b):
		for k in 3:   # it takes longer to get there than to here
			to = _ahead(_flight(p, to, note, what))
		if what in ["wall", "rain"]:
			to = cat_pos + (to - cat_pos).limit_length(LEAD_WALL)
	var speed = _pace(p, to, note, what)
	var close = 1.0 / _far(p, to)   # gaps are no wider at the edge...
	if to != cat_pos:
		close *= lerpf(1.0, BUNCH, going.length() / CAT_SPEED)   # ...and the faster it flies, the denser the bunch in its way
	var fewer = 1 if level == 0 else 0
	if _gentle():
		fewer = 2 if planet <= 1 else 1
	var more = 1 if level == 2 else 0
	var aim = (to - p).normalized()
	var turn_to = 1.0 if note.p % 2 == 0 else -1.0
	match what:
		"pair":
			for k in 2:
				_bullet(p, aim.rotated((k - miss_by) * 0.22 * turn_to * close) * speed * 1.08, skin + "_candy", 3.4, 10.0)
		"fan":
			var count = 5 - fewer + more + (1 if in_boss else 0)
			for k in count:
				_bullet(p, aim.rotated((k - (count - 1) / 2 - miss_by) * 0.27 * turn_to * close) * speed, skin + "_orb", 3.2, 14.0)
		"wall":
			var row = _step_aside(to.y, 75.0, turn_to, AREA.position.y, AREA.end.y)
			for k in range(-8, 9):
				var y = to.y + k * 75.0
				if k != row and k != row * 2 and y > 20.0 and y < 590.0:
					_bullet(Vector2(p.x, y), Vector2.LEFT * speed, skin + "_orb", 3.2, 14.0)
		"ring":
			var count = 16 - 2 * fewer + 2 * more
			for k in count:
				_bullet(p, Vector2.from_angle(aim.angle() + TAU * k / count) * speed * 0.95, skin + "_orb", 3.0, 13.0)
		"wave":
			for k in 3:
				var b = _bullet(p + Vector2(0, (k - 1) * 120.0), Vector2.LEFT * speed * 0.95, skin + "_candy", 3.4, 10.0)
				b.sway = 70.0
		"rain":
			var column = _step_aside(to.x, 82.0, turn_to, _left(), AREA.end.x)
			var fall = Vector2(-30, _falling(to))
			for k in range(-9, 10):
				var x = to.x + k * 82.0
				if k != column and k != column * 2 and x > 40.0 and x < 740.0:
					var top = -20.0 - posmod(k, 2) * 40.0
					_bullet(Vector2(x - fall.x * (to.y - top) / fall.y, top), fall, skin + "_orb", 3.0, 13.0)
		"split":
			var b = _bullet(p, aim * speed * 0.85, skin + "_orb", 5.6, 25.0)
			b.far = _far(p, to)
			b.split = clampf(p.distance_to(to) / speed * 0.5, 0.2, 0.55)
		"roll":
			var b = _bullet(Vector2(p.x, clampf(to.y + (60.0 if note.p % 2 == 0 else -60.0), 110.0, 500.0)), Vector2.LEFT * 620.0 / 580.0 * speed, skin + "_orb", 8.6, 42.0)
			b.sway = 24.0
			for k in 2:
				_bullet(p, aim.rotated((k - 0.5) * 1.1) * speed, skin + "_candy", 3.4, 10.0)
	for s in bullets.slice(before):
		s.n = note.get("n", -1)
		s.ahead = what != "wave" and to.distance_to(cat_pos) > 80.0


# How fast a volley flies: the last notes hurry to get there before the turn flips, and a cat that keeps its
# distance is reached as soon as one in the middle: the edge buys no time.
func _pace(p: Vector2, to: Vector2, note: Dictionary, what: String) -> float:
	var left = maxf((turn_len - note.b) * song.spb - 0.12, 0.1)
	var far = _far(p, to)
	if what in ["wall", "roll"]:
		return (660.0 if what == "wall" else 580.0) * far * _bullet_speed()
	return clampf(p.distance_to(to) / left, 580.0 * far, 860.0 * far) * _bullet_speed()


func _flight(p: Vector2, to: Vector2, note: Dictionary, what: String) -> float:   # seconds until it is there
	if what == "rain":
		return (to.y + 20.0) / _falling(to)
	return p.distance_to(to) / _pace(p, to, note, what) / {"pair": 1.08, "roll": 1.07, "ring": 0.95, "wave": 0.95, "split": 0.85}.get(what, 1.0)


func _falling(to: Vector2) -> float:   # rain
	return minf(560.0 * _bullet_speed(), (to.y + 20.0) / RAIN_TIME)


func _far(p: Vector2, to: Vector2) -> float:
	return clampf(p.distance_to(to) / p.distance_to(CAT_HOME), 1.0, FAR)


# Where the cat will be in `t` seconds if it keeps flying the way it does. At an edge it turns round, as one that
# sweeps up and down does.
func _ahead(t: float) -> Vector2:
	var from = Vector2(_left(), AREA.position.y)
	var to = cat_pos + going * t - from
	return from + Vector2(pingpong(to.x, AREA.end.x - from.x), pingpong(to.y, AREA.size.y))


func _left() -> float:   # the backup singers stand behind the cat
	return 230.0 if has("singers") else AREA.position.x


# Walls and rain have a bullet right where the cat is, and their way out one step beside it (-1 or 1), on the
# side where there is room for it.
func _step_aside(at_: float, step: float, side: float, from: float, end: float) -> int:
	var out = at_ + side * step * 1.5
	return int(side if out >= from and out <= end else -side)


func _bullet_speed() -> float:
	var k = BULLET_SPEED[level] * (0.95 if has("tiny") else 1.0)   # slower than this, and half of them arrive after the turn
	return k * (1.0 + 0.012 * mini(jam_wave, 40))


func _bullet(p: Vector2, v: Vector2, texture: String, px: float, r: float) -> Dictionary:
	var b = {"p": p, "v": v, "t": pic("shot_" + texture), "s": px, "r": r, "age": 0.0, "sway": 0.0, "split": -1.0, "far": 1.0, "ahead": false, "skin": texture, "n": -1}
	bullets.append(b)
	return b


func _bullets_to_sparks() -> void:
	for s in bullets:
		for k in 2:
			sparks.append({"p": s.p, "v": Vector2.from_angle(rng.randf() * TAU) * 160.0, "life": 0.7, "color": MINT, "s": 6.0})
	bullets.clear()


func _step_bullets(delta: float) -> void:
	var born = []
	var core = CAT_CORE * (0.55 if has("tiny") else 1.0)
	for s in bullets:
		var old = sin(s.age * 7.0) * s.sway
		s.age += delta
		s.p += s.v * delta + Vector2(0, sin(s.age * 7.0) * s.sway - old)
		shots[s.n] = s   # where it was last: it comes back from there
		if s.split > 0.0 and s.age >= s.split:
			for k in 6:
				born.append([s.p, s.v.normalized().rotated(TAU * k / 6.0) * 520.0 * s.far * _bullet_speed(), s.skin.replace("_orb", "_candy"), s])
			s.age = 99.0
		elif clean and turn == "theirs" and not (in_boss and hp <= 0.0) and s.p.distance_to(cat_pos) < s.r + core:
			_ouch()
			if s.ahead:
				_why_it_hit()
			s.age = 99.0
			lost.append(s.n)   # this one is not yours to throw
	for b in born:
		var s = _bullet(b[0], b[1], b[2], 3.4, 10.0)
		s.n = b[3].n
		s.ahead = b[3].ahead
	bullets = bullets.filter(func(s): return s.age < 6.0 and s.p.x > -80.0 and s.p.y > -90.0 and s.p.y < 760.0)


# ------------------------------------------------------------------ your bullets now

# The turn flips: one bullet for every note, from where it is now or from where it left the screen. The one
# that hit the cat is missing.
func _take_bullets() -> void:
	ammo = ammo.filter(func(a): return not a.state in ["mine", "lost"])
	giant = false
	var real = notes.filter(func(x): return not x.fake)
	real.sort_custom(func(a, b): return a.m < b.m)
	for i in real.size():
		var n = real[i].get("n", -1)
		if not shots.has(n):
			continue
		var s = shots[n]
		var near = INF
		for b in bullets:   # of the ones still in the air the one next to the cat
			if b.n == n and b.p.distance_to(cat_pos) < near:
				near = b.p.distance_to(cat_pos)
				s = b
		bullets.erase(s)   # no spark: it stays
		ammo.append({"n": n, "state": "lost" if n in lost else "mine", "from": s.p, "p": s.p, "b": song.beat(), "land": ceilf(song.beat() + AMMO_FLY), "t": s.t, "s": minf(AMMO_SIZE, _ammo_step(real.size()) * AMMO_REACH * 0.85) / s.t.get_width(), "turn": s.age * 4.0,
			"i": i, "of": real.size(), "age": 0.0, "v": Vector2.ZERO, "to": Vector2.ZERO, "tone": Color.WHITE, "grow": 0.0, "big": false})
	giant = clean and lesson.is_empty() and not encore and turn_len >= 4.0 and real.size() >= GIANT_NOTES and ammo.filter(func(a): return a.state == "mine").size() == real.size()
	if not ammo.is_empty() and lesson.is_empty() and not "ammo" in DuelSave.data.told:   # once; the lesson says it in its own words
		DuelSave.data.told.append("ammo")
		DuelSave.write()
		ui.pop("Tap to throw their bullets back!", Vector2(640, 140), MINT, 42, 2.4)   # far from the 3-2-1
	elif giant and DuelSave.data.told.count("giant") < 4 and not "boom" in DuelSave.data.told:   # until the first one flies
		DuelSave.data.told.append("giant")
		DuelSave.write()
		ui.pops = ui.pops.filter(func(p): return p.t != "DODGED!")   # this says it too, in the same place
		ui.pop("No hits! Play EVERY note to grow the gold one!", Vector2(640, 140), GOLD, 42, 2.4)
	if giant:
		for p in ui.pops:
			if p.t == "DODGED!":
				p.color = GOLD


# An arc in front of the cat, in the order they are played. It says how many notes there are, not when.
func ammo_at(i: int, of: int) -> Vector2:
	var middle = Vector2(cat_pos.x, clampf(cat_pos.y, 250.0, 395.0))   # clear of the hearts and the bar
	return middle + Vector2.from_angle((i - (of - 1) / 2.0) * _ammo_step(of)) * AMMO_REACH


func _ammo_step(of: int) -> float:
	return minf(0.36, 2.0 / maxf(of - 1, 1.0))


func _ammo_of(note: Dictionary):
	for a in ammo:
		if a.state == "mine" and a.n == note.get("n", -1):
			return a
	return null


func _last_note():
	var last = null
	for note in notes:
		if not note.fake and (last == null or note.m > last.m):
			last = note
	return last


# How far THE GIANT has grown (0..1): the share of the notes before the last one that are played. -1: there is none.
func giant_grown(b: float) -> float:
	if not giant or wrong:
		return -1.0
	var before = notes.filter(func(x): return not x.fake)
	before.sort_custom(func(x, y): return x.m < y.m)
	before.pop_back()
	var hits = 0.0
	var spare = forgive   # SECOND CHANCE: a missed note is forgiven at the end of the turn, and counts here already
	for note in before:
		if note.state in ["perfect", "good"]:
			hits += 1.0
		elif note.state == "miss" or (note.state == "sung" and (b - mine_start - note.m) * song.spb > good_window()):
			spare -= 1
			hits += 1.0
	if spare < 0:
		return -1.0
	return hits / before.size()


# Back to the one who shot it.
func _throw(a: Dictionary, to: Vector2, tone: Color) -> void:
	a.state = "thrown"
	a.from = a.p
	a.to = to
	a.tone = tone
	a.age = 0.0
	score += AMMO_SCORE
	rings.append({"p": to, "r": 24.0, "life": 0.8, "color": tone})


# The last bullet is one like the others again.
func _lose_giant() -> void:
	giant = false
	if spared and in_boss:   # he only stood for it
		hp = 0.0
	for a in ammo:
		if a.i == a.of - 1 and a.state == "mine":
			for k in 14:
				sparks.append({"p": a.p, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(80, 260), "life": 0.7, "color": Color(0.75, 0.72, 0.85), "s": 9.0})
			if DuelSave.data.told.count("shrunk") < 3:
				DuelSave.data.told.append("shrunk")
				DuelSave.write()
				ui.pop("Giant lost!", screen(a.p + Vector2(70, -70)), Color(0.88, 0.83, 0.95), 34, 1.0)


func _giant_size(of: int) -> float:
	return minf(GIANT_SIZE[0] + GIANT_SIZE[1] * of, GIANT_SIZE[2])


func _land_giant(a: Dictionary) -> void:
	_burst(a.to, GOLD, 60)
	_burst(a.to, Color.WHITE, 20)
	for k in 3:
		rings.append({"p": a.to, "r": 20.0 + 55.0 * k, "life": 1.3, "color": [GOLD, Color.WHITE, PINK][k]})
	flash = Color(1.0, 0.92, 0.6, 0.3)
	shake = maxf(shake, 22.0)


func _drop_ammo() -> void:   # the turn is over
	giant = false
	for a in ammo:
		_drop(a)


func _drop(a: Dictionary) -> void:   # its note was not played: it falls down
	if a.state == "lost":
		a.state = "gone"
	elif a.state == "mine":
		a.state = "dropped"
		a.age = 0.0
		a.v = Vector2(40.0 * (a.i % 3 - 1), -140.0)


func _step_ammo(delta: float, b: float) -> void:
	var grown = giant_grown(b) if turn == "mine" and giant else 0.0
	if grown < 0.0:
		_lose_giant()
	for a in ammo:
		a.age += delta
		if a.state == "mine":
			a.grow = lerpf(a.grow, maxf(grown, 0.0) if giant and a.i == a.of - 1 else 0.0, 1.0 - pow(0.00001, delta))
		if turn == "mine" and a.state in ["mine", "lost"] and a.n >= 0 and a.n < notes.size():   # too late for this note, or played without a bullet
			var note = notes[a.n]
			if (note.state == "sung" and (b - mine_start - note.m) * song.spb > good_window()) or (a.state == "lost" and note.state != "sung"):
				_drop(a)
		match a.state:
			"mine":
				var k = pow(clampf((b - a.b - AMMO_FREEZE) / (a.land - a.b - AMMO_FREEZE), 0.0, 1.0), 2.0)   # it clicks into place on the beat
				var to = ammo_at(a.i, a.of) + _giant_room(a)
				var by = (a.from + to) / 2.0
				if a.from.x < cat_pos.x + 40.0:   # from behind: around the cat, not through it
					by = cat_pos + Vector2(-20 + 45 * (a.i - (a.of - 1) / 2.0), -230 if a.from.y < cat_pos.y else 230)
				a.p = a.from.lerp(by, k).lerp(by.lerp(to, k), k)
				a.turn = lerp_angle(a.turn, 0.0, 1.0 - pow(0.02, delta))
			"thrown":
				a.p = a.from.lerp(a.to, minf(0.1 + 0.9 * a.age / AMMO_THROW, 1.0))
				a.turn += delta * (12.0 if a.big else 30.0)
				if a.age >= AMMO_THROW:
					_burst(a.to, a.tone, 4)
					if a.big:
						_land_giant(a)
					a.state = "gone"
			"dropped":
				a.v.y += 1500.0 * delta
				a.p += a.v * delta
				a.turn += delta * 5.0
	ammo = ammo.filter(func(a): return a.state in ["mine", "lost"] or a.state == "thrown" or (a.state == "dropped" and a.age < 0.6))


# It grows away from the cat and the bar below, not over its neighbours.
func _giant_room(a: Dictionary) -> Vector2:
	var p = ammo_at(a.i, a.of)
	return Vector2(clampf(840.0 - p.x, 0.0, 95.0), minf(0.0, 490.0 - p.y)) * a.grow


func _ouch() -> void:
	clean = false
	cat_safe = maxf((turn_start + turn_len - song.beat()) * song.spb, 1.0)   # blinks: a turn costs one heart at most
	stats.hurt += 1
	song.play("player_hit", -4.0)
	shake = 14.0
	flash = Color(1, 0.2, 0.35, 0.35)
	ui.pop("OW!  -1 HEART" if lesson.is_empty() else "OW!", _over_cat(), Color(1, 0.4, 0.45), 36, 0.9)
	if lesson.is_empty():
		_lose_heart()


# The first two times a bullet was waiting where the cat was going. Gone before the 3-2-1, or not said at all.
func _why_it_hit() -> void:
	var time = (turn_start + turn_len + 0.8 - song.beat()) * song.spb
	if DuelSave.data.told.count("ahead") >= 2 or time < 1.6 or turn_len < 4.0 or over:
		return
	DuelSave.data.told.append("ahead")
	DuelSave.write()
	ui.hint("They aim AHEAD of you! Turn back!", AMBER, 42, minf(time, 2.4), true)


# For the third star: the tunes he shot at the cat, and how many it got through without a scratch. RAPID FIRE
# is over before most of its bullets arrive: no heart for that one, and nothing here.
func _count_dodge() -> void:
	if encore or over or turn_len < 4.0 or not lesson.is_empty():
		return
	stats.tunes += 1
	stats.dodged += 1 if clean else 0


# Half of them is enough. On NORMAL a cat that never moves gets past 0-20%, an average bot 60-90% (bots.py).
static func dodged_enough(s: Dictionary) -> bool:
	return s.get("dodged", 0) * 2 >= s.get("tunes", 0)


func _gentle() -> bool:   # the first worlds: fewer bullets, shorter bosses, a safer last heart
	return kind == "planet" and planet <= 3 and not side_b


func _heal() -> void:
	if hearts < hearts_max and lesson.is_empty() and kind != "jam" and not encore:
		hearts += 1
		ui.pop("+1 HEART", _over_cat(), PINK, 32, 1.0)


func _over_cat() -> Vector2:
	var p = screen(cat_pos + Vector2(0, -80))
	return Vector2(maxf(p.x, 160.0), p.y)


func _lose_heart() -> void:
	if encore or (in_boss and hp <= 0.0):
		return
	hearts -= 1
	if hearts <= 0 and not over:
		_knocked_out()


func _knocked_out() -> void:
	if turn == "theirs":
		_count_dodge()   # the tune that did it
	over = true
	turn = ""
	queue.clear()
	bullets.clear()
	shots.clear()
	ammo.clear()
	song.mix({"bass_a": 0.5})
	song.play("scratch", 0.0)
	song.play("meow_growl", -2.0)
	shake = 20.0
	flash = Color(1, 0.2, 0.35, 0.6)
	_burst(cat_pos, PINK, 40)
	var result = _result()
	result.won = false
	result.at_boss = in_boss
	ended.emit(result)


func _result() -> Dictionary:
	var played = maxi(stats.perfect + stats.good + stats.miss + stats.extra, 1)
	var accuracy = float(stats.perfect + stats.good) / played
	return {"won": true, "planet": planet, "kind": kind, "score": score, "accuracy": accuracy, "stats": stats.duplicate(), "kos": kos, "side_b": side_b,
		"wave": jam_wave, "encore": false, "seconds": int(fought + song.time), "hearts": hearts, "powers": powers, "at_boss": false,
		"stars": 1 + (1 if accuracy >= 0.75 else 0) + (1 if accuracy >= 0.9 and kos == 0 and dodged_enough(stats) else 0)}


# ------------------------------------------------------------------ playing back

func tap(b: float = -INF) -> void:
	if over:
		return
	if b == -INF:
		b = song.beat()
	if practice:
		_practice_tap()
		return
	if soloing:
		_solo_tap(b)
		return
	if (turn == "ready" or (own_turn and turn == "theirs" and b >= turn_start + turn_len + 0.5)) and b < mine_start - 0.4:   # his last bullets may fly into the count-in
		_count_along(b)
	if not turn in ["ready", "mine"] or b < mine_start - 0.4:
		return
	if mode == "call":
		cat_kick = 1.0
		_call_tap(b)
		return
	var best = null
	var gap = INF
	for note in notes:
		var d = absf(b - mine_start - note.m) * song.spb
		if note.state == "sung" and d < gap:
			gap = d
			best = note
	var nothing = best == null or gap > good_window() or best.fake
	if absf(b - last_tap) * song.spb < BOUNCE:   # a finger that bounced; a hasty thumb on two close notes isn't one
		if nothing or (last_hit != null and absf(b - mine_start - last_hit.m) * song.spb <= gap):
			return
	last_tap = b
	last_hit = null if nothing else best
	if breath <= 0:
		_out_of_breath(b)
		return
	breath -= 1
	cat_kick = 1.0
	if best != null and not best.fake and gap < (0.32 if melt <= 0.0 else good_window()) and bot.is_empty():   # a forgotten rhythm is no delay
		drift.append((b - mine_start - best.m) * song.spb)
	if nothing:
		if forgive > 0:
			forgive -= 1
			breath += 1
			ui.pop("FORGIVEN", screen(cat_pos + Vector2(0, -90)), MINT, 28, 0.6)
			return
		wrong = true
		strays += 1
		if melt <= 0.0:
			combo = 0
		song.play("buzz", -8.0)
		if best != null and best.fake and gap <= good_window():
			best.state = "miss"
			ui.hint("FAKED OUT! Skip the red crosses", PINK, 38, 1.1, true)
		else:
			var word = "no note there"
			if best != null and gap < 0.45:
				word = "too early" if b < mine_start + best.m else "too late"
			var ahead = notes.filter(func(x): return x.state == "sung" and not x.fake and mine_start + x.m > b).size()
			if ahead > 0 and breath <= ahead:
				word = "Slow down! One tap for each note"
			ui.hint(word, Color(0.88, 0.83, 0.95), 38, 0.8)
		return
	ui.unhint(false)
	best.got = "perfect" if gap <= PERFECT else "good"
	best.at = b
	if best.hold > 0.0:
		best.state = "holding"
		held = best
		song.play("cat_%d" % best.p, -2.0, true, true)
		for k in int(best.hold * 2.0):
			at(mine_start + best.m + 0.5 * (k + 1), func():
				if held == best:
					song.play("cat_%d" % best.p, -9.0, true, true)
					_burst(cat_pos + Vector2(60, 0), GOLD, 5))
	else:
		best.state = best.got
		_strike(best)


# Tapping as fast as you can used to hit every note (3 stars on every planet, 2026-12-29). Now a turn has
# a tap for each note and a few to spare; when they are gone, the rest of the tune goes by.
func _out_of_breath(b: float) -> void:
	if winded or not notes.any(func(x): return x.state == "sung" and not x.fake and (mine_start + x.m - b) * song.spb > -good_window()):
		return   # said already, or the tune is over
	winded = true
	wrong = true
	combo = 0
	stats.winded += 1
	song.play("meow_growl", -9.0)
	ui.hint("OUT OF BREATH! One tap for each note", PINK, 38, 1.6)
	for k in 6:
		sparks.append({"p": cat_pos + Vector2(20, -40), "v": Vector2(rng.randf_range(-160, 160), rng.randf_range(-260, -120)), "life": 1.0, "color": ICE, "s": 9.0})


# Tapping the 3-2-1 is free practice: on the beat it purrs and charges the solo, off the beat it's nothing.
func _count_along(b: float) -> void:
	var n = int(roundf(b))
	if n == counted or absf(b - n) * song.spb > GOOD[1]:
		return
	counted = n
	cat_kick = 0.6
	meter = minf(meter + 1.0, METER_FULL)
	song.play("cat_%d" % [0, 0, 3, 5][posmod(n - int(mine_start), 4)], -13.0, true, true)
	_burst(cat_pos + Vector2(50, -10), GOLD, 5)


func release(b: float = -INF) -> void:
	if held == null:
		return
	if b == -INF:
		b = song.beat()
	var note = held
	held = null
	var left = (mine_start + note.m + note.hold - b) * song.spb
	if left <= LET_GO:
		note.state = note.got
	elif (b - mine_start - note.m) >= note.hold * 0.5:
		note.state = "good"
		if giant and note == _last_note():   # it would fly off the beat
			_lose_giant()
		ui.hint("hold a bit longer", Color(0.88, 0.83, 0.95), 38, 0.9)
	else:
		note.state = "sung"
		ui.hint("HOLD the long ones!", PINK, 40, 1.0)
		_miss(note, melt <= 0.0)
		if giant and note == _last_note():
			_lose_giant()
		return
	note.at = b
	_strike(note)


# Headphones plugged in, another phone, a lazy thumb: when taps are steady but always late (or always
# early), the game moves to the player instead of the other way round. Uneven taps change nothing.
func _tune_in() -> void:
	if drift.size() < 8:
		return
	drift = drift.slice(-12)
	var sorted = drift.duplicate()
	sorted.sort()
	var middle: float = sorted[sorted.size() / 2]
	var spread = 0.0
	for e in sorted:
		spread += absf(e - middle) / sorted.size()
	if absf(middle) > 0.045 and spread < 0.055:
		song.retune(song.offset_goal + middle * 0.7)
		DuelSave.data.offset = song.offset_goal
		DuelSave.write()
		drift.clear()


func _strike(note: Dictionary) -> void:
	stats[note.state] += 1
	if melt > 0.0:
		stats.memory += 1
	combo += 1
	stats.best_combo = maxi(stats.best_combo, combo)
	score += int((100 if note.state == "perfect" else 60) * (1.0 + minf(combo, 50.0) / 25.0) * (1.0 + note.hold))
	_attack(note, note.state == "perfect")


# A note of the cat lands on the one who sang it. force: its share of the usual damage.
func _attack(note: Dictionary, strong: bool, force: float = 1.0) -> void:
	var a = _singer(note)
	var long = note.hold > 0.0
	song.play("cat_%d" % note.p, 0.0 if strong else -2.0, true, true)
	if has("singers"):
		song.play("choir_%d" % [0, 0, 2, 3, 3, 5, 5, 7, 8][note.p], -7.0, true, true)   # (1, 4 and 6 hold a note outside the key)
	var to = a.position if is_instance_valid(a) else Vector2(1000, 300)
	var tone = GOLD if strong else MINT
	var width = (16.0 if strong else 9.0) * (1.8 if long else 1.0)
	var back = _ammo_of(note)
	var huge = back != null and back.i == back.of - 1 and giant_grown(song.beat()) >= 1.0
	if back != null:   # the note hits the bullet, and that hits him
		_shot(cat_pos + Vector2(60, 0), back.p, tone, width * 0.6)
		_shot(back.p, to, tone, width * 0.35)   # a trail: the bullet is what flies
		_throw(back, to, GOLD if huge else tone)
		if huge:
			giant = false
			back.big = true
			stats.giants += 1
			flew = GIANT_SCORE * back.of
			score += flew
			if not "boom" in DuelSave.data.told:
				DuelSave.data.told.append("boom")
				DuelSave.write()
		else:
			back.grow = 0.0
			if giant and back.i == back.of - 1:   # played before the one before it
				_lose_giant()
	else:
		_shot(cat_pos + Vector2(60, 0), to, tone, width * (0.4 if note.get("n", -2) in lost else 1.0))   # nothing to throw: it looks weaker, and isn't
	if has("singers"):
		for f in friends:
			f.hop = 1.0
			_shot(f.position, to + Vector2(rng.randf_range(-30, 30), rng.randf_range(-40, 40)), MINT, 6.0)
	if has("echo") and strong:
		at(song.beat() + 0.5, func():
			song.play("cat_%d" % note.p, -12.0, true, true)
			if _singer(note) != null:
				_shot(cat_pos, to, Color(0.7, 0.8, 1.0), 6.0))
		_hurt_boss(0.5 * force)   # counted now: he could start one more tune before it lands
	if is_instance_valid(a):
		a.hurt = 1.0
		a.glow = 0.7
	_burst(to, tone, (16 if strong else 9) * (2 if long else 1))
	shake = maxf(shake, 5.0 if note.w == "ba" else 9.0)
	if huge:
		ui.pop("KA-BOOM!", screen(to + Vector2(-20, -145 if in_boss else -105)), GOLD, 72, 0.9)
	else:
		ui.pop(note.w + "!", screen(to + Vector2(rng.randf_range(-50, 10), -110 if in_boss else -60)), tone, int((40 if note.w == "ba" else 58) * (1.3 if own_turn else 1.0)), 0.5)
	meter = minf(meter + (2.0 if strong else 1.2) * (1.6 if has("mic") else 1.0), METER_FULL)
	if in_boss:
		var amount = (1.5 if strong else 1.1) + 0.5 * note.hold
		if has("singers"):
			amount += 0.3
		if has("crescendo"):
			amount *= 1.0 + 0.15 * mini(streak, 4)
		if own_turn:
			amount *= OWN_HIT
		if melt > 0.0:
			amount *= MELT_HIT
		if huge:
			amount += GIANT_HIT * back.of
		_hurt_boss(amount * force)
	else:
		if huge:
			meter = minf(meter + GIANT_METER, METER_FULL)
		_check_beaten(note)
	if huge and not (in_boss and hp <= 0.0):   # his fall has a slam of its own
		song.play("giant", -7.0)


# A mouse is beaten when every one of its notes has landed (forgiven ones too).
func _check_beaten(note: Dictionary) -> void:
	var a = _singer(note)
	if not in_boss and not encore and is_instance_valid(a) and a.alive and notes.all(func(x): return x.s != note.s or x.fake or x.state in ["perfect", "good"]):
		song.play("explode", -9.0)
		_burst(a.position, Color(1, 0.8, 0.95), 34)
		rings.append({"p": a.position, "r": 30.0, "life": 1.0, "color": GOLD})
		score += 200
		_leave(a, true)


func _hurt_boss(amount: float) -> void:
	if in_boss:
		spared = spared or (giant and hp - amount <= 0.0 and hp_floor <= 0.0)
		hp = maxf(hp - amount, maxf(hp_floor, minf(hp, 1.0) if giant else 0.0))   # THE GIANT is what beats him
		ui.hp_shock = 1.0


func _miss(note: Dictionary, aloud: bool = true) -> void:
	if forgive > 0:
		forgive -= 1
		note.state = "good"
		stats.good += 1
		_check_beaten(note)
		return
	note.state = "miss"
	note.at = song.beat()
	if melt <= 0.0:   # from memory: see _judge_turn
		stats.miss += 1
		combo = 0
	if not aloud:
		return
	var a = _singer(note)
	if is_instance_valid(a):
		a.hop = 1.0
		ui.pop(["ha ha!", "hee hee!", "nope!"][note.p % 3], screen(a.position + Vector2(0, -70)), PINK, 30, 0.8)
	song.play("buzz", -10.0)


# ------------------------------------------------------------------ power-ups

func _pick_power() -> void:
	_even_bar()
	var b0 = next_beat
	next_beat += 8.0
	await until(b0 - 0.1)
	turn = ""
	notes = []
	var pool = DuelWorlds.POWERS.filter(func(p): return not has(p.id) and p.after <= maxi(DuelSave.data.unlocked, planet) and (kind != "jam" or not p.id in ["mic", "crescendo", "echo", "singers"]))
	offer = []
	while offer.size() < 3 and not pool.is_empty():
		offer.append(pool.pop_at(rng.randi() % pool.size()))
	if offer.is_empty():
		return
	song.mix({"drums_a": 0.7, "bass_a": 1.0, "lead_a": 1.0})
	song.play("jingle", -8.0)
	picked = -1
	choosing = true
	ui.cards_at = song.beat()
	cards_open = roundf(song.beat()) + CARDS_REST   # all three have landed by then
	at(cards_open, func(): song.play("choir_5", -6.0, false, true), true)   # not the tick of the count-in: nothing to play now
	ui.pops.clear()
	while picked < 0:
		if not bot.is_empty() and song.beat() > b0 + 3.0:
			choose(rng.randi() % offer.size())
		await get_tree().process_frame
	await until(song.beat() + CARD_GONE)
	choosing = false
	_soon()


func can_choose() -> bool:
	return choosing and picked < 0 and song.beat() >= cards_open + CARDS_LIT


func choose(i: int) -> void:
	if not can_choose() or i >= offer.size():
		return
	picked = i
	powers.append(offer[i].id)
	ui.picked_at = song.beat()
	song.play("power_up", -4.0)
	flash = Color(1, 1, 1, 0.5)
	match offer[i].id:
		"singers":
			_call_friends()
		"lives":
			hearts_max += 3
			hearts = hearts_max


func _call_friends() -> void:
	if not friends.is_empty():
		return
	for k in 3:
		var f = Actor.new()
		var name_ = ["companion_kiwi", "companion_nori", "companion_pip"][k]
		f.setup([name_, name_ + "_b"], Vector2(105, 185 + k * 135), 4.0, Vector2(-120, 170 + k * 150), 0.8 + 0.25 * k)
		f.sway = [1.0, -1.0, 1.0][k]
		stage.add_child(f)
		friends.append(f)


# ------------------------------------------------------------------ the boss

func _boss_intro(short: bool) -> void:
	_even_bar()
	var b0 = next_beat
	at(b0 - 0.2, func(): song.mix({"drop": 0.8}), true)
	await until(b0 - 0.05)
	for s in singers:
		if is_instance_valid(s):
			s.queue_free()
	singers.clear()
	in_boss = false
	var w = world.boss
	song.play("scratch", -2.0)
	lights = 0.25
	bars_goal = 1.0
	at(b0 + (0.5 if short else 2.0), func():
		boss = Actor.new()
		boss.setup([w.art, w.art + "_b"], BOSS_AT, w.px, Vector2(1500, 300), 1.0)
		stage.add_child(boss)
		focus_goal = Vector2(960, 320)
		zoom_goal = 1.55)
	var hit = b0 + (2.0 if short else 4.0)
	at(hit, func():
		song.play("slam", -7.0, true, true)
		lights = 1.0
		flash = Color(1, 0.6, 0.9, 0.6)
		shake = 16.0
		ui.banner(w.name, w.sub, hit, 3.5 if short else 5.0))
	var go = b0 + 6.5
	if not short:
		at(b0 + 5.5, func(): ui.say("boss", w.taunt, b0 + 5.5, 4.0))
		at(b0 + 9.5, func():
			focus_goal = Vector2(340, 340)
			ui.say("cat", w.reply, b0 + 9.6, 3.6))
		at(b0 + 12.0, func(): song.play("riser", -8.0, false), true)
		go = b0 + 13.4
	at(go, func():
		zoom_goal = 1.0
		focus_goal = Vector2(640, 360)
		bars_goal = 0.0
		in_boss = true
		ui.big("DUEL!", go + 0.2, 2.0, GOLD))
	next_beat = b0 + (8.0 if short else 16.0)
	await until(next_beat - 0.5)


func _boss_fight() -> void:
	var real = 0
	for p in world.phrases:
		real += DuelWorlds.parse(DuelWorlds.phrase(p).t).filter(func(x): return not x.fake).size()
	hp_max = maxf(real * 1.62 * [0.85, 1.0, 1.1][level] * (0.8 if _gentle() else 1.0), 10.0)
	hp = hp_max
	hp_floor = 1.0
	called = false
	own = ""
	learned = false
	var i = 0
	var tunes = 0
	var last_chorus = false
	var before = ""   # the tune that was played last
	while hp > 0.0:
		if not called and hp < hp_max * 0.65 and tunes >= 2:   # before a solo, which could end the fight
			called = true
			await _call_the_tune()
			before = own if hp > hp_max * 0.2 else ""   # nearly down: straight to the cat's tune
		elif meter >= METER_FULL and (learned or own == "" or hp >= hp_max * 0.3 or hearts == 1):   # nor before the cat's own tune
			await _solo()
		while over:   # knocked out: game.gd frees this fight in a moment
			await get_tree().process_frame
		if hp <= 0.0:
			break
		var p = DuelWorlds.phrase(world.phrases[i])
		if i == 1 and planet == 2 and not side_b:
			ui.say("boss", "Watch the SCRATCH, kitty. That one is NOT for you!", next_beat, 5.0)
		var first = hp < hp_max * 0.3 and not last_chorus
		last_chorus = last_chorus or first
		own_turn = last_chorus and own != "" and before != own   # his tunes and the cat's take turns
		if own_turn:
			p = {"t": own}
			_own_intro(not learned)
			learned = true
		elif first and own == "":
			ui.big("LAST CHORUS!", next_beat, 1.8, GOLD)
		elif p.t.length() == 4 and before.length() != 4:
			ui.big("RAPID FIRE!", next_beat, 1.6, PINK)
		# the cat's tune is always played to its end, see _phrase
		hp_floor = minf(hp, maxf(_lowest(), 1.0 if own_turn or stats.turns < 4 else 0.0))
		await _phrase(DuelWorlds.parse(p.t), DuelWorlds.beats(p.t), p.get("mode", ""))
		while over:
			await get_tree().process_frame
		tunes += 1
		before = p.t
		if own_turn:
			own_turn = hp <= 0.0   # the finale wants to know
			continue
		i += 1
		if i >= world.phrases.size():
			i = world.phrases.size() / 2   # the second half again, until one of you drops


# How low his health can go now: he stays up until he has played the cat's tune once.
func _lowest() -> float:
	return minf(hp, hp_max * 0.15) if own != "" and not learned else 0.0


# LAST CHORUS: he has learned the tune the cat called, the notes between the beats too. The cat dodges its
# own rhythm and plays it back, and those notes hit harder.
func _own_intro(first: bool) -> void:
	if not first:
		_soon(1.0 if planet <= 1 else 0.0)
		ui.big("YOUR TUNE AGAIN!", next_beat - 1.0, 1.8, GOLD)
		return
	_soon()
	next_beat += 4.0
	if not "chorus" in DuelSave.data.told:   # time to read it, once
		DuelSave.data.told.append("chorus")
		DuelSave.write()
		_soon(6.0)
	# said before the bullets come, under his bubble
	var b = song.beat()
	ui.say("boss", world.boss.learned, b + 0.1, next_beat - 0.3 - b)
	ui.big("LAST CHORUS: YOUR TUNE!", b + 0.9, next_beat - 0.9 - b, GOLD, "Dodge the tune YOU tapped, then play it!", DuelUi.UNDER_BUBBLE)
	# the band drops out and the cat hums it, so it is known again
	at(next_beat - 4.2, func(): song.mix({"drums_b": 0.6}), true)
	for note in DuelWorlds.parse(own):
		at(next_beat - 4.0 + note.b, func(): song.play("cat_%d" % note.p, -8.0, false, true), true)
		at(next_beat - 4.0 + note.b, func():
			cat_kick = 0.6
			_burst(cat_pos + Vector2(50, -10), GOLD, 5))


# CALL THE TUNE: once per boss the cat goes first. A count-in, one bar in which the player taps a tune
# of their own (at most CALL_NOTES notes), then the boss has to copy it. What he can copy comes back as
# bullets, and every boss trips on something else (DuelWorlds.TRIPS): set him up, dodge, and see him fall.
# The first boss, Tanky, only knows the beats, and trips over the ones the cat leaves empty.
func _call_the_tune() -> void:
	var trip = "trip_" + world.boss.trip
	# He has flopped before. Not when he did so in this visit (a retry after a knock-out is no "next time"),
	# nor when the cat has forgotten how since (below).
	dark = DuelSave.data.flops[planet] > 0 and trip in DuelSave.data.told and stats.lit == 0
	hinted = DuelSave.data.flops[planet] < 2
	_soon(0.9 if dark else 1.0)
	hp_floor = minf(hp, 1.0)   # he has to live to copy it
	stats.calls += 1
	notes = []
	mode = "call"
	melt = 0.0
	var way = DuelWorlds.TRIPS[world.boss.trip]
	var first = not DuelSave.data.called
	var medal = stats.medal
	var explain = not dark and (first or not trip in DuelSave.data.told)
	if explain:   # two bars to read and to watch him do it, until he has tripped once (_copy)
		next_beat += 8.0
	if dark:
		_lights_out()
	elif first:   # the first one ever: what this is, then his weak spot
		DuelSave.data.called = true
		DuelSave.write()
		ui.big("NOW YOU GO FIRST!", song.beat(), next_beat - 4.2 - song.beat(), GOLD, "Tap up to %d notes. The boss has to copy you!" % call_most())
	elif explain:
		showing = true
		ui.say("boss", world.boss.brag, song.beat() + 0.1, next_beat - 0.8 - song.beat())
	var b0 = next_beat
	next_beat += 16.0
	mine_start = b0 + 4.0
	turn_len = 4.0
	if explain:
		at(b0 - 4.2, func(): showing = true)
		var from = b0 - 4.1 if first else song.beat() + 0.1
		ui.big("WEAK SPOT!", from, b0 - 0.7 - from, GOLD, way.tip, 0.0 if first else DuelUi.UNDER_BUBBLE)
		_show_off(b0 - 4.0, way.demo)
	ui.big("YOUR CALL!", b0 - 0.6, 4.4, GOLD, way.tip if not dark else ("Last hint: " + way.get("dark", way.tip) if hinted else "Do you still know his weak spot?"))
	if dark or DuelWorlds.gaps(world.boss.trip):   # the band comes back with the lights: no melody over the tune you make up, nor in the holes you leave
		at(b0 - 0.2, func(): song.mix({"drums_b": 0.8, "bass_b": 1.0}), true)
	else:
		at(b0 - 0.2, _music.bind(true), true)
	for k in 4:
		at(b0 + k, func(): song.play("perfect", 0.0, false, true), true)
		if k > 0:
			at(b0 + k, func(): ui.pop(str(4 - k), Vector2(640, 440), MINT, 90, 0.5))
		at(b0 + 4.0 + k, func(): song.play("perfect", -2.0 if dark else -12.0, false, true), true)   # a quiet click to play against
	await until(b0 - 0.12)
	showing = false
	turn_start = b0 + 8.0
	call_left = call_most()
	winded = false
	forgive = 1 if has("chance") else 0
	held = null
	turn = "ready"
	if not bot.is_empty():
		_bot_call()
	await until(mine_start - 0.4)
	turn = "mine"
	at(turn_start - 0.2, _music.bind(false), true)
	await until(turn_start - 0.12)
	hp_floor = 0.0
	unlit = false   # bullets are dodged with the lights on
	_find_gaps()
	var forgot = dark and not notes.any(_trips)
	if forgot:   # the hints come back next time, also when this copy knocks the cat out
		DuelSave.data.told.erase(trip)
		DuelSave.write()
	clean = true
	turn = "theirs"
	while song.beat() < turn_start + turn_len and hp > 0.0 and not over:
		await get_tree().process_frame
	await _last_bullets(turn_start + turn_len)
	if notes.filter(func(x): return x.state == "sung").size() >= 2:   # also when a trip beats him; one bullet is no tune
		_count_dodge()
	turn = ""
	mode = ""
	if hp > 0.0 and not over:   # he can fall over his own feet: then the fight is won
		_call_verdict()
		if stats.medal > medal:
			ui.medal_at = minf(song.beat(), next_beat - 3.1)   # gone before his next tune
		if forgot:
			ui.pop("NEXT TIME: LIGHTS ON", Vector2(640, 485), MINT, 38, 1.4)
		_bullets_to_sparks()
		own = _written()
	notes = []


# He has flopped before, so he turns off the lights: no example, no glowing circles. On a bar line, one bar
# before the count-in (two the first time ever: there is something to read).
func _lights_out() -> void:
	var known = "dark" in DuelSave.data.told
	if not known:
		DuelSave.data.told.append("dark")
		DuelSave.write()
	var out = next_beat
	next_beat += 4.0 if known else 8.0
	var b = song.beat()
	ui.say("boss", world.boss.dark, b + 0.1, next_beat - 0.8 - b)
	ui.big("LIGHTS OUT!", out, next_beat - 0.8 - out, LILAC, "Trip him TWICE: win a medal!" if hinted else "Trip him TWICE again!", DuelUi.UNDER_BUBBLE)
	at(out - 0.2, func(): song.mix({"drums_b": 0.6}), true)
	at(out, func(): song.play("slam", -9.0, false, true), true)
	at(out, func(): unlit = true)


# He sings the example himself, one bar, no bullets, and trips over its last note (or into its holes).
func _show_off(b0: float, demo: Array) -> void:
	var holes = DuelWorlds.stumbles(world.boss.trip, demo) if DuelWorlds.gaps(world.boss.trip) else []
	for k in demo + holes:
		var hole = k in holes
		var falls = hole or (holes.is_empty() and k == demo[-1])
		if not hole:
			at(b0 + k * 0.5, func(): song.play("mouse_%d" % _pitch(k), -5.0, false, true), true)
		if falls:
			at(b0 + k * 0.5, func(): song.play("trip", GAP_DB if hole else -6.0, false, true), true)
		at(b0 + k * 0.5, func():
			if is_instance_valid(boss) and not over:
				boss.hop = 1.0
				boss.glow = 0.5
				if falls:
					_stumble(hole))


func _pitch(k: int) -> int:
	return DuelWorlds.TRIPS[world.boss.trip].get("pitch", CALL_TUNE)[k]


func _stumble(hole: bool = false) -> void:
	var t = boss.create_tween()
	t.tween_property(boss, "spin", 1.1, 0.12).set_ease(Tween.EASE_OUT)
	t.tween_property(boss, "spin", 0.0, 0.3)
	if hole:   # down he goes, and out again
		boss.hop = 0.0
		var y = boss.create_tween()
		y.tween_property(boss, "home:y", BOSS_AT.y + 90.0, 0.12).set_ease(Tween.EASE_OUT)
		y.tween_property(boss, "home:y", BOSS_AT.y, 0.3)


# How many notes the cat may call, and how many of them are a tune worth learning.
func call_most() -> int:
	return DuelWorlds.TRIPS[world.boss.trip].get("notes", CALL_NOTES)


func call_least() -> int:
	return DuelWorlds.TRIPS[world.boss.trip].get("tune", OWN_NOTES)


# The call is over: the beats it left empty that this boss will step into. They stand among the notes as "gap"s.
func _find_gaps() -> void:
	if not DuelWorlds.gaps(world.boss.trip):
		return
	for k in DuelWorlds.stumbles(world.boss.trip, _eighths()):
		var note = DuelWorlds.parse(".".repeat(k) + "0" + ".".repeat(7 - k))[0]
		note.state = "gap"
		note.gap = true
		notes.append(note)
		at(turn_start + note.b, _copy_sound.bind(note), true)
		at(turn_start + note.b, _copy.bind(note))


# What the cat has called so far.
func _eighths() -> Array:
	return notes.filter(func(x): return not x.has("gap")).map(func(x): return int(x.b * 2.0))


func _call_tap(b: float) -> void:
	if call_left == 0:
		return
	b -= (song.offset_goal - song.offset) / song.spb   # the game is still moving over to this player's delay
	var way = DuelWorlds.TRIPS[world.boss.trip]
	var step = way.get("step", 1)
	var near = way.get("near", CALL_GRID[level]) + (0.05 if has("metronome") else 0.0)
	if b < mine_start - near * 0.5:
		return   # still counting in: costs nothing
	var slot = int(roundf((b - mine_start) * 2.0 / step)) * step
	var off = (b - mine_start - slot * 0.5) * song.spb
	if slot < 0 or slot > 7:
		return
	var same = notes.filter(func(x): return x.b == slot * 0.5)
	if not same.is_empty() and (b - same[0].tapped) * song.spb < 0.08:
		return   # a finger that bounced
	if not same.is_empty() or absf(off) / song.spb * 2.0 > near:
		if forgive > 0:
			forgive -= 1
			ui.pop("FORGIVEN", screen(cat_pos + Vector2(0, -90)), MINT, 28, 0.6)
			return
		call_left -= 1
		song.play("buzz", -8.0)
		ui.pop("TAP ON A CIRCLE", Vector2(640, 470), Color(0.88, 0.83, 0.95), 38, 0.8)
		return
	call_left -= 1
	var note = DuelWorlds.parse(".".repeat(slot) + str(_pitch(slot)) + ".".repeat(7 - slot))[0]
	note.state = "called"
	note.tapped = b
	note.at = song.beat()
	notes.append(note)
	at(turn_start + note.b, _copy_sound.bind(note), true)
	at(turn_start + note.b, _copy.bind(note))
	score += int((100 if absf(off) <= PERFECT else 60) * (1.0 + minf(combo, 50.0) / 25.0))
	_attack(note, absf(off) <= PERFECT, 0.6)


# The called notes as a tune of worlds.gd; "" when there are too few to call it one.
func _written() -> String:
	var t = "........"
	for note in notes:
		if not note.has("gap"):
			t[int(note.b * 2.0)] = str(note.p)
	return t if _eighths().size() >= call_least() else ""


func _trips(note: Dictionary) -> bool:
	return note.has("gap") if DuelWorlds.gaps(world.boss.trip) else trap(int(note.b * 2.0))


# Would this boss trip over a note on eighth `k` (or over none there), after what the cat has played before it?
func trap(k: int) -> bool:
	return DuelWorlds.trips(world.boss.trip, _eighths().filter(func(x): return x < k), k)


func _copy_sound(note: Dictionary) -> void:
	if hp <= 0.0:
		return
	if not note.has("gap"):
		_sing_sound(note, turn_start)
	if _trips(note):
		song.play("trip", GAP_DB if note.has("gap") else -6.0, false, true)


func _copy(note: Dictionary) -> void:
	if mode != "call" or over or hp <= 0.0 or not is_instance_valid(boss):   # not by turn: a long frame may skip its start
		return
	if not _trips(note):
		_sing(note)
		return
	var before = notes.filter(func(x): return x.state == "trip").size()
	note.state = "trip"
	stats.trips += 1
	if not "trip_" + world.boss.trip in DuelSave.data.told:
		DuelSave.data.told.append("trip_" + world.boss.trip)
		DuelSave.write()
	note.at = song.beat()
	boss.hurt = 1.0
	boss.glow = 0.7
	shake = maxf(shake, 9.0)
	score += 300
	meter = minf(meter + 1.0, METER_FULL)
	_burst(boss.position, GOLD, 18)
	if before == 1:
		_flopped()
	var k = int(note.b * 2.0)   # two in a row stand next to each other
	ui.pop("NO NOTE! " + ["OOF!", "EEK!"][mini(before, 1)] if note.has("gap") else ["OOPS!", "WHOA!", "OOF!", "EEK!"][(k + before) % 4], screen(boss.position + Vector2(-20 if note.has("gap") else -95 if k % 2 else 95, 125 if k % 2 else 165)), GOLD, 52, 0.7)
	_stumble(note.has("gap"))
	_hurt_boss(clampf(hp_max * TRIP_HIT, TRIP_HITS[0], TRIP_HITS[1]) * (1.0 if before < 2 else 0.5))


# Two trips. Saved at once: they can be what beats him, and then there is no verdict.
func _flopped() -> void:
	var f = DuelSave.data.flops
	if dark and f[planet] < 2:
		stats.medal = 1
	if not dark:
		stats.lit = 1
	f[planet] = maxi(f[planet], 2 if dark else 1)
	DuelSave.write()


func _call_verdict() -> void:
	var trips = notes.filter(func(x): return x.state == "trip").size()
	var line = "Cat got your tongue?"
	if trips >= 2:
		line = "HOW?! I couldn't see my OWN feet!" if dark else "My feet! Next time I turn the LIGHTS OUT!"
		score += 1000 if dark else 500
		ui.pop("FLOPPED IN THE DARK!  +1000" if dark else "BOSS FLOPPED!  +500", Vector2(640, 485), GOLD, 46, 1.3)
		song.play("cheer", -10.0)
		var t = boss.create_tween()
		t.tween_property(boss, "spin", TAU, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_callback(func(): boss.spin = 0.0)
	elif trips > 0:
		line = DuelWorlds.TRIPS[world.boss.trip].get("once", "I MEANT to do that. Twice, and I'd have flopped!")
	elif not notes.is_empty() and notes.size() < call_least():
		line = "That's all? Too short to steal!"
	elif not notes.is_empty():
		line = DuelWorlds.TRIPS[world.boss.trip].phew
	var booms = notes.filter(func(x): return x.state == "sung").size()
	if clean and booms > 0:
		ui.pop("DODGED!", _over_cat(), MINT, 32, 0.8)
		if booms >= 2:
			_heal()
	ui.say("boss", line, song.beat() + 0.1, 3.4)


func _finale() -> void:
	over = true   # nothing can hurt the cat any more
	queue.clear()
	_even_bar()
	turn = ""
	notes = []
	bullets.clear()
	_drop_ammo()   # the one that beat him still lands
	in_boss = false
	var b0 = song.beat()
	song.play("slam", -2.0, true, true)
	song.play("cheer", -2.0)
	flash = Color(1, 1, 1, 0.45)
	shake = 26.0
	boss.alive = false
	for k in 5:
		at(b0 + 0.5 * k, func():
			_burst(boss.position + Vector2(rng.randf_range(-90, 90), rng.randf_range(-90, 90)), [PINK, GOLD, MINT][k % 3], 30)
			song.play("explode", -10.0))
	song.mix({"drums_a": 1.0, "bass_a": 1.0, "lead_a": 1.0})
	ui.big("DUEL WON!", b0 + 0.3, 3.1, GOLD, "Beaten by YOUR tune!" if own_turn else "")
	own_turn = false
	await until(b0 + 3.5)
	boss.sway = 4.0
	ui.say("boss", world.boss.last, b0 + 3.5, 4.0)
	var done = _result()   # the planet is won: the encore can only add to the score
	await until(b0 + 5.5)
	ui.big("ENCORE!", b0 + 5.5, 3.0, GOLD, "One last tune together. No bullets!")
	next_beat = ceilf((b0 + 7.0) / 4.0) * 4.0
	encore = true
	over = false
	var tunes = world.phrases.map(func(x): return DuelWorlds.phrase(x).t).filter(func(t): return t.length() == 8 and not "x" in t)
	var before = stats.perfect_turns
	await _phrase(DuelWorlds.parse(tunes[-1] if not tunes.is_empty() else "0.3.5.3."))
	over = true
	done.encore = stats.perfect_turns > before
	if done.encore:
		score += 1000
		ui.pop("STANDING OVATION!  +1000", Vector2(640, 300), GOLD, 52, 1.6)
		song.play("cheer", -4.0)
		_burst(Vector2(640, 300), PINK, 40)
	done.score = score
	await until(song.beat() + 2.5)
	ended.emit(done)


# ------------------------------------------------------------------ the power solo

func _solo() -> void:
	_even_bar()
	if not DuelSave.data.soloed:   # the first one ever is explained first
		DuelSave.data.soloed = true
		DuelSave.write()
		turn = ""
		_soon(1.0)
		_even_bar()
		ui.big("SOLO TIME!", song.beat(), next_beat + 7.5 - song.beat(), GOLD, "Slide from star to star. Then tap when the ring closes. Nothing can hurt you!")
		next_beat += 8.0
	var b0 = next_beat
	next_beat += 16.0
	at(b0 - 0.2, func(): song.mix({"drop": 1.0}), true)
	await until(b0 - 0.1)
	turn = ""
	notes = []
	bullets.clear()
	ammo.clear()
	solo_start = b0
	solo_done = []
	stars_hit = []
	stars = CONSTELLATIONS[(planet + solos) % CONSTELLATIONS.size()]
	solos += 1
	trace = PackedVector2Array()
	song.play("shockwave", -4.0)
	bars_goal = 1.0
	flash = Color(1, 1, 1, 0.4)
	focus_goal = cat_pos
	zoom_goal = 2.0
	lights = 0.15
	ui.big("POWER SOLO!", b0, 2.4, GOLD)
	at(b0 + 2.3, func(): tracing = true)
	if not bot.is_empty():
		for i in 4:
			if rng.randf() > bot.miss:
				at(b0 + 3.0 + i, _star.bind(i))
		for t in SOLO_TAPS:
			if rng.randf() > bot.miss:
				bot_plan.append([b0 + t + rng.randfn(0.0, bot.sd) / song.spb, "tap"])
	at(b0 + 6.9, func():
		tracing = false
		mech = true
		song.play("meow_growl", 0.0)
		song.play("power_up", -3.0)
		flash = Color(1, 1, 1, 0.5)
		shake = 12.0
		_burst(cat_pos, GOLD, 50))
	at(b0 + 7.5, func(): soloing = true)
	at(b0 + 8.0, func(): song.play("riser", -6.0, false), true)
	at(b0 + 11.85, func(): soloing = false)
	at(b0 + 12.0, func(): song.play("slam", 0.0, false, true), true)
	at(b0 + 11.8, _music, true)
	at(b0 + 12.0, func():
		zoom_goal = 1.0
		focus_goal = Vector2(640, 360)
		lights = 1.0
		megabeam = 1.0
		flash = Color(1, 1, 0.9, 0.45)
		shake = 34.0
		var force = stars_hit.size() + solo_done.size()
		hp_floor = _lowest()
		_hurt_boss(hp_max * (0.08 + 0.016 * force))
		score += 300 * force
		boss.hurt = 1.0
		song.play("cheer", -6.0)
		ui.big("MEGA MEOW!", b0 + 12.0, 2.6, GOLD))
	at(b0 + 14.6, func():
		mech = false
		meter = 0.0
		bars_goal = 0.0
		if hp > 0.0:
			ui.say("boss", ["MY EARS!!", "That's NOT on the setlist!", "Who gave the cat a robot?!"][solos % 3], b0 + 14.6, 2.6)
		_burst(cat_pos, MINT, 24))
	await until(b0 + 15.6)


func _star(i: int) -> void:
	if i in stars_hit:
		return
	stars_hit.append(i)
	song.play("cat_%d" % [0, 3, 5, 8][i], -1.0, true, true)
	song.play("choir_%d" % [0, 3, 5, 8][i], -5.0, true, true)
	ui.star_pop(i)
	shake = 7.0


func _solo_tap(b: float) -> void:
	for i in SOLO_TAPS.size():
		if not i in solo_done and absf(b - solo_start - SOLO_TAPS[i]) * song.spb <= good_window():
			solo_done.append(i)
			song.play("cat_%d" % [0, 1, 3, 4, 5, 6][i], 0.0, true, true)
			cat_kick = 1.0
			zoom_goal = 2.0 + 0.12 * solo_done.size()
			heat = 1.0
			shake = 6.0 + 2.0 * solo_done.size()
			_burst(cat_pos, [PINK, MINT, GOLD][i % 3], 18)
			rings.append({"p": cat_pos, "r": 30.0, "life": 1.0, "color": GOLD})
			ui.pop(["ME", "OW", "ME", "OW", "ME", "OW!"][i], Vector2(640 + (i % 2) * 300 - 150, 200 + (i % 3) * 40), GOLD, 60, 0.45)
			return


func _trace(b: float) -> void:
	b -= solo_start + 3.0
	trace.append(game.cursor)
	if trace.size() > 150:
		trace.remove_at(0)
	for i in 4:
		if absf(b - i) * song.spb < 0.24 and game.cursor.distance_to(stars[i]) < 85.0:
			_star(i)


# ------------------------------------------------------------------ the endless jam

func run_jam(seed_: int) -> void:
	maker.seed = seed_
	planet = maker.randi() % 8
	world = DuelWorlds.LIST[planet]
	game.dress(planet)
	_jam_song()
	ui.title("DAILY JAM" if game.daily else "ENDLESS JAM", "HOW LONG CAN YOU KEEP UP?", 0.0, 7.0)
	at(1.0, func(): steering = true)
	next_beat = 8.0
	var kinds = ["grunt", "weaver", "dasher", "splitter", "gunner", "shield_mouse", "bomber", "turret"]
	while true:
		jam_wave += 1
		if jam_wave > 1 and jam_wave % 6 == 1:   # a new song every six groups, a power-up every other time
			if jam_wave % 12 == 7 and powers.size() < DuelWorlds.POWERS.size():
				await _pick_power()
			planet = (planet + 1 + maker.randi() % 7) % 8
			world = DuelWorlds.LIST[planet]
			game.dress(planet)
			_jam_song()
			ui.big("NEXT SONG!", 0.5, 2.6, GOLD, world.name)
			if jam_wave % 12 == 1 and hearts < hearts_max:
				hearts += 1
			next_beat = 4.0
		var made = DuelWorlds.invent(jam_wave - 1, maker)
		var real = DuelWorlds.parse(made.t).filter(func(x): return not x.fake).size()
		var lineup = []
		for k in clampi(1 + jam_wave / 3, 1, mini(4, real)):
			lineup.append(kinds[maker.randi() % kinds.size()])
		_enter(lineup)
		_soon(1.2)
		await _phrase(_share(DuelWorlds.parse(made.t), range(lineup.size())), DuelWorlds.beats(made.t), made.mode)
		if singers.any(func(s): return s.alive):   # endless, but not for ever: every group must fall
			ui.pop("ONE GOT AWAY  -1", Vector2(640, 485), PINK, 34, 1.1)
			_lose_heart()
			if over:
				return
		for s in singers:
			if s.alive:
				_leave(s)


func _jam_song() -> void:
	bot.erase("next")
	ui.title_ = []
	queue.clear()
	turn = ""
	notes = []
	fought += song.time if jam_wave > 1 else 0.0
	song.start(planet)
	_music()


# ------------------------------------------------------------------ the lesson

func run_lesson() -> void:
	song.start(0)
	song.mix({"drums_a": 0.8, "bass_a": 0.7})
	steering = true
	cat_pos = Vector2(60, 330)
	for step in [_learn_to_fly, _learn_to_tap, _learn_to_dodge, _learn_to_answer]:
		if not skip:
			await step.call()
	practice = false
	targets.clear()
	var done = _result()
	done.skipped = skip
	ended.emit(done)


# Settings > TAP TEST: only the tapping, for a new pair of headphones.
func run_tap_test() -> void:
	song.start(0)
	steering = true
	cat_pos = CAT_HOME
	await _learn_to_tap()
	ended.emit(_result())


func _teach(step: int, title_: String, text: String, of: int = 0) -> void:
	lesson = {"step": step, "title": title_, "text": text, "done": 0, "of": of}


func _learn_to_fly() -> void:
	_teach(1, "FLY", "Drag your finger anywhere to fly to the stars" if game.touch else "Use  W A S D  or the arrow keys to fly to the stars", 3)
	targets = [Vector2(520, 230), Vector2(250, 470), Vector2(640, 440)]
	while not targets.is_empty() and not skip:
		if cat_pos.distance_to(targets[0]) < 62.0:
			_burst(targets[0], GOLD, 26)
			song.play("cat_%d" % [0, 3, 5][lesson.done], -4.0, true, true)
			targets.pop_front()
			lesson.done += 1
		await get_tree().process_frame
	await until(song.beat() + 1.0)


# Eight taps with the drum: teaches the beat and measures the player's own delay (headphones,
# screen, finger), which the whole game then uses. Not saved when the taps are all over the place.
func _learn_to_tap() -> void:
	_teach(2, "TAP TO THE BEAT", ("Tap" if game.touch else "Press  SPACE  or click") + " with the drum. No drum? Volume up, silent mode off.", 8)
	song.mix({"drums_a": 1.0})
	lights = 0.0
	practice = true
	errors = []
	var tries = 0
	var close = false
	while not skip:
		if errors.size() >= 8:
			var sorted = errors.slice(1)
			sorted.sort()
			var middle: float = sorted[sorted.size() / 2]
			var spread = 0.0
			for e in sorted:
				spread += absf(e - middle) / sorted.size()
			tries += 1
			# steady but very late may be the off-beat instead of the drum: ask once more
			if (spread < 0.055 and (absf(middle) < 0.2 or tries > 1)) or tries >= 3:
				if spread < 0.075:
					song.set_offset(middle)
					DuelSave.data.offset = song.offset
					DuelSave.write()
				close = spread < 0.075
				break
			errors = []
			lesson.done = 0
			lesson.text = "Almost! Listen for the BOOM of the drum, and tap right with it"
		await get_tree().process_frame
	practice = false
	lights = 1.0
	if not skip:
		ui.big("NICE RHYTHM!" if close else "CLOSE ENOUGH - LET'S PLAY!", song.beat(), 2.0, MINT)
		if close:
			song.play("cheer", -12.0)
	song.mix({"drums_a": 1.0, "bass_a": 1.0})
	await until(song.beat() + 1.5)


func _practice_tap() -> void:
	var heard = song.time / song.spb
	var e = (heard - roundf(heard)) * song.spb
	if e < -0.16:
		e += song.spb
	errors.append(e)
	cat_kick = 1.0
	lesson.done = mini(errors.size(), 8)
	song.play("cat_0", -9.0, true, true)
	_burst(cat_pos + Vector2(60, 0), MINT, 7)


func _learn_to_dodge() -> void:
	_teach(3, "THEIR TURN: DODGE", "Only the pink dot on your cat can be hit. Slip it through the gaps!")
	_enter(["grunt"])
	for attempt in 4:
		next_beat = 0.0
		_even_bar()
		_soon(1.0)
		var b0 = next_beat
		var tune = DuelWorlds.parse("0...3...")
		for note in tune:
			at(b0 + note.b, _sing_sound.bind(note, b0), true)
		await until(b0 - 0.12)
		if skip:
			return
		notes = tune
		turn_len = 4.0
		turn_start = b0
		mine_start = b0 + 8.0
		mode = ""
		turn = "theirs"
		clean = true
		for note in notes:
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
			_teach(4, "YOUR TURN: PLAY IT BACK", "Tap ONCE when the little cat reaches a circle: it throws a bullet back!")
		else:
			_teach(4, "NOW THREE NOTES", "Three circles, three taps. Every hit throws a bullet back!")
		for attempt in 4:
			if singers.is_empty() or singers.any(func(s): return not is_instance_valid(s) or not s.alive):
				_enter([["grunt", "weaver"][round_]])
			_soon(1.5)
			await until(next_beat - 1.4)
			if skip:
				return
			await _phrase(DuelWorlds.parse(["0...3...", "0.3.5..."][round_]))
			if singers.all(func(s): return not s.alive):
				break
			lesson.text = "Tap ONCE for each circle, right when the little cat reaches it" if winded else "Dodge first. Then tap when the little cat on the green bar reaches a circle"


# ------------------------------------------------------------------ every frame

func _process(delta: float) -> void:
	if not song.running:
		return
	var heard = song.beat()
	var sound = song.sound_beat()
	var due = queue.filter(func(e): return (sound if e[2] else heard) >= e[0])
	if not due.is_empty():
		queue = queue.filter(func(e): return not e in due)
		due.sort_custom(func(a, b): return a[0] < b[0])
		for e in due:
			e[1].call()
	if held != null and heard >= mine_start + held.m + held.hold:
		release(heard)
	if not bot.is_empty():
		_bot_step(heard)
	if tracing and bot.is_empty():
		_trace(heard)
	var was = cat_pos
	_move_cat(delta, heard)
	going = going.lerp(((cat_pos - was) / maxf(delta, 0.001)).limit_length(CAT_SPEED), 1.0 - pow(0.0001, delta))   # about a tenth of a second
	gloom = move_toward(gloom, 1.0 if unlit else 0.0, delta * 6.0)
	if is_instance_valid(boss):
		boss.tint = Color.WHITE.lerp(Color(0.3, 0.24, 0.45), gloom)   # a hit still lights him up
	for a in singers + friends + ([boss] if is_instance_valid(boss) else []):
		if is_instance_valid(a):
			a.step(delta, heard)
	_step_bullets(delta)
	_step_ammo(delta, heard)
	_step_fx(delta)
	_camera(delta)
	fx.queue_redraw()
	ammo_node.queue_redraw()
	floor_node.queue_redraw()


func _move_cat(delta: float, b: float) -> void:
	var want = Vector2.ZERO
	if bot.is_empty():
		want = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	else:
		want = _bot_dir() if targets.is_empty() else (targets[0] - cat_pos).limit_length(60.0) / 60.0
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
	if steering:
		arrived = arrived or cat_pos.x >= AREA.position.x
		if not arrived:
			cat_pos = cat_pos.lerp(CAT_HOME, 1.0 - pow(0.05, delta))
		else:
			cat_pos = cat_pos.clamp(Vector2(_left(), AREA.position.y), AREA.end)
	cat_kick = move_toward(cat_kick, 0.6 if held != null else 0.0, delta * 5.0)
	cat_safe = maxf(cat_safe - delta, 0.0)
	var pulse = pow(1.0 - (b - floorf(b)), 2.5)
	cat.texture = pic("mech_b" if posmod(int(b), 2) else "mech") if mech else cat_tex
	cat.hframes = 1 if mech else 10
	cat.vframes = 1 if mech else 5
	hat.visible = not mech
	if not mech:
		cat.frame = posmod(int(b * 6.0), 10)
	var size = 4.5 if mech else (1.9 if has("tiny") else 2.6)
	cat.scale = Vector2(size * (1.0 + 0.05 * pulse + 0.22 * cat_kick), size * (1.0 + 0.05 * pulse - 0.12 * cat_kick))
	cat.position = cat_pos + Vector2(cat_kick * 26.0, sin(b * PI) * 5.0)
	cat.rotation = clampf(cat_vel.y / 2600.0, -0.25, 0.25)
	var tired = winded and turn == "mine"   # out of breath: he sags and goes pale till the turn is over
	if tired:
		cat.scale *= Vector2(1.12, 0.78 + 0.05 * sin(b * TAU))
		cat.position.y += 14.0
	cat.modulate = Color(0.62, 0.72, 1.0) if tired else Color.WHITE
	cat.modulate.a = 0.45 if cat_safe > 0.0 and int(cat_safe * 14.0) % 2 == 0 else 1.0


# ------------------------------------------------------------------ bots (tests, autopilot)

func _bot_learn(tune: Array, mine: float) -> void:
	bot_dodges = rng.randf() < bot.get("dodge", 1.0)
	if bot.get("mash", 0.0) > 0.0:
		return
	for note in tune:
		if note.fake or rng.randf() < bot.miss * (2.0 if mode == "" and note.hold > 0.0 else 1.0):
			continue
		if melt > 0.0 and rng.randf() < bot.get("ear", 0.0) * melt / 4.0:   # forgot this one
			continue
		var b = mine + note.m + rng.randfn(0.0, bot.sd) / song.spb
		bot_plan.append([b, "tap"])
		if note.hold > 0.0:
			bot_plan.append([b + note.hold + rng.randfn(0.0, bot.sd) / song.spb, "up"])


func _bot_call() -> void:
	bot_dodges = rng.randf() < bot.get("dodge", 1.0)
	if bot.get("mash", 0.0) > 0.0:
		return
	var tunes = [[0, 1, 4, 5], [0, 2, 3, 6, 7], [0, 3, 4, 7], [1, 3, 5, 7], [0, 1, 2, 3, 5]]
	var pick = int(bot.get("call", [5, 5, 5, 3, 4][rng.randi() % 5]))   # 5: they read the tip
	for slot in tunes[pick] if pick < 5 else DuelWorlds.TRIPS[world.boss.trip].call:
		if rng.randf() > bot.miss:
			bot_plan.append([mine_start + slot * 0.5 + rng.randfn(0.0, bot.sd) / song.spb, "tap"])


func _bot_step(heard: float) -> void:
	for t in bot_plan.duplicate():
		if heard >= t[0]:
			bot_plan.erase(t)
			if t[1] == "tap":
				tap(heard)
			else:
				release(heard)
	if bot.get("mash", 0.0) > 0.0 and (soloing or (turn in ["ready", "mine"] and heard >= mine_start - 0.4)) and song.time >= bot.get("next", 0.0):
		bot.next = song.time + 1.0 / bot.mash   # taps as fast as this, whatever the tune
		tap(heard)
		release(heard)
	if practice and floorf(heard) > floorf(bot.get("last", -1.0)):
		bot.last = heard
		tap()


func _bot_dir() -> Vector2:
	if bot.get("blind", 0.0) > 0.0:
		if bot.blind == 2.0:
			return Vector2(-1, -1)
		var side = bot.get("side", 1.0)
		if (AREA.end.y - cat_pos.y if side > 0.0 else cat_pos.y - AREA.position.y) < bot.get("turn", 8.0):   # no two trips the same
			side = -side
			bot.turn = rng.randf_range(8.0, 70.0)
			bot.pace = rng.randf_range(0.75, 1.0)
		bot.side = side
		return Vector2(-1, side * bot.get("pace", 1.0))
	if turn != "theirs" or bullets.is_empty() or not bot_dodges:
		var back = CAT_HOME - cat_pos
		return back.limit_length(120.0) / 120.0 if back.length() > 8.0 else Vector2.ZERO
	var best = Vector2.ZERO
	var best_score = -INF
	for k in 9:
		var dir = Vector2.ZERO if k == 8 else Vector2.from_angle(TAU * k / 8.0)
		var clear = 95.0
		for step in 17:
			var t = 0.05 + step * 0.055
			var p = (cat_pos + dir * CAT_SPEED * minf(t, 0.32)).clamp(Vector2(230.0 if has("singers") else 90.0, 90), AREA.end)
			for s in bullets:
				clear = minf(clear, p.distance_to(s.p + s.v * t) - s.r)
		var worth = clear - (cat_pos + dir * 90.0).distance_to(CAT_HOME) * 0.09 - (0.0 if k == 8 else 4.0)
		if worth > best_score:
			best_score = worth
			best = dir
	return best


# ------------------------------------------------------------------ looks

func _shot(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	beams.append({"a": a, "b": b, "life": 1.0, "color": color, "w": width})


func _burst(p: Vector2, color: Color, count: int) -> void:
	for k in count:
		sparks.append({"p": p, "v": Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(120, 720), "life": rng.randf_range(0.5, 1.0), "color": color.lerp(Color.WHITE, rng.randf() * 0.4), "s": rng.randf_range(5, 13)})


func _step_fx(delta: float) -> void:
	for b in beams:
		b.life -= delta * 5.5
	beams = beams.filter(func(b): return b.life > 0.0)
	for s in sparks:
		s.p += s.v * delta
		s.v *= pow(0.12, delta)
		s.v.y += 260.0 * delta
		s.life -= delta * 1.5
	sparks = sparks.filter(func(s): return s.life > 0.0)
	for r in rings:
		r.r += delta * 420.0
		r.life -= delta * 2.8
	rings = rings.filter(func(r): return r.life > 0.0)
	megabeam = move_toward(megabeam, 0.0, delta * 0.72)
	if megabeam > 0.15 and is_instance_valid(boss):
		boss.hurt = maxf(boss.hurt, 0.6)
		boss.glow = 0.7
		_burst(boss.position + Vector2(rng.randf_range(-70, 70), rng.randf_range(-90, 90)), [PINK, GOLD, MINT][rng.randi() % 3], 2)
	flash.a = move_toward(flash.a, 0.0, delta * 2.6)
	heat = move_toward(heat, 0.0, delta * 2.2)


func _camera(delta: float) -> void:
	zoom = lerpf(zoom, zoom_goal, 1.0 - pow(0.0015, delta))
	focus = focus.lerp(focus_goal, 1.0 - pow(0.0015, delta))
	shake = move_toward(shake, 0.0, delta * 42.0)
	var jitter = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * (shake if DuelSave.data.shake else 0.0)
	stage.scale = Vector2.ONE * zoom
	stage.position = Vector2(640, 350) - focus * zoom + jitter
	if zoom < 1.02:
		stage.position = stage.position.lerp(jitter, clampf((1.02 - zoom) / 0.02, 0.0, 1.0))


func screen(p: Vector2) -> Vector2:
	return stage.position + p * zoom


func _draw_floor() -> void:
	var c = floor_node
	var b = song.beat()
	var pulse = pow(1.0 - (b - floorf(b)), 2.0)
	var side = Color(0.7, 0.55, 1.0)
	if turn != "":
		side = PINK if turn == "theirs" else (ICE if mode == "blind" else MINT)
	c.draw_rect(Rect2(-500, 540, 2280, 500), Color(0.06, 0.03, 0.12, 0.86))
	for row in 3:
		var y0 = 545.0 + [0.0, 34.0, 84.0][row]
		var y1 = 545.0 + [31.0, 80.0, 180.0][row]
		for col in range(-9, 9):
			var w0 = 100.0 * (1.0 + (y0 - 545.0) / 190.0)
			var w1 = 100.0 * (1.0 + (y1 - 545.0) / 190.0)
			var lit = posmod(col * 3 + row * 5 + int(b), 4) == 0
			c.draw_colored_polygon(PackedVector2Array([Vector2(640 + col * w0 + 2, y0), Vector2(640 + (col + 1) * w0 - 2, y0), Vector2(640 + (col + 1) * w1 - 3, y1), Vector2(640 + col * w1 + 3, y1)]),
				Color(side if lit else Color(0.35, 0.25, 0.55), (0.22 + 0.34 * pulse if lit else 0.1) * lights))
	for k in 5:
		var top = Vector2(160 + k * 240, -20)
		var end = top + Vector2.from_angle(PI / 2.0 + sin(b * PI / 4.0 + k * 1.4) * 0.42) * 900.0
		var tone = [PINK, MINT, GOLD, Color(0.6, 0.6, 1.0), PINK][k]
		c.draw_colored_polygon(PackedVector2Array([top + Vector2(-8, 0), top + Vector2(8, 0), end + Vector2(95, 0), end + Vector2(-95, 0)]), Color(tone, (0.045 + 0.05 * pulse) * lights))
	if gloom > 0.0:
		c.draw_rect(Rect2(-600, -400, 2600, 1700), Color(0.02, 0.0, 0.07, 0.8 * gloom))
	if turn != "" or gloom > 0.0:
		var x = 980.0 if turn == "theirs" else cat_pos.x
		c.draw_colored_polygon(PackedVector2Array([Vector2(x - 30, -20), Vector2(x + 30, -20), Vector2(x + 210, 545), Vector2(x - 210, 545)]), Color(side, 0.13 + (0.06 + 0.1 * pulse) * gloom))
	if heat > 0.0:
		c.draw_rect(Rect2(-600, -400, 2600, 1700), Color([PINK, MINT, GOLD][solo_done.size() % 3], 0.35 * heat))


func _giant_gold() -> Color:   # brighter than GOLD: AMMO_LOOK darkens it
	return Color(1.5, 1.22, 0.55)


# Grey and still: they can't hurt. The one being held glows already.
func _draw_ammo() -> void:
	var c = ammo_node
	var b = song.beat()
	var pulse = pow(1.0 - (b - floorf(b)), 3.0)
	var line = ammo.duplicate()
	line.reverse()   # THE GIANT behind the others
	for a in line:
		c.draw_set_transform(Vector2.ZERO)   # the last one's is still on
		var tone = Color(0.86, 0.88, 1.0, 0.9)
		var full = a.s * lerpf(1.0, _giant_size(a.of) * AMMO_SIZE / (a.s * a.t.get_width()), a.grow)
		var size = full * (1.0 + 0.16 * lerpf(1.0, 0.35, a.grow) * pulse)   # big and pulsing hard it would say "tap now"
		var chosen = giant and a.i == a.of - 1
		match a.state:
			"thrown":
				tone = a.tone.lerp(Color.WHITE, 0.25)
				size = full * (1.15 if a.big else 1.6)
				if a.big:
					tone = _giant_gold()
			"lost":
				if b >= a.land:   # the one that hit you
					c.draw_arc(ammo_at(a.i, a.of), a.s * a.t.get_width() * 0.4, 0, TAU, 24, Color(PINK, 0.55), 3.0)
				continue
			"dropped":
				tone.a = 0.7 * (1.0 - a.age / 0.6)
			"mine":
				if held != null and a.n == held.get("n", -1):
					tone = GOLD
					size = full * (1.35 - 0.25 * a.grow + lerpf(0.12, 0.05, a.grow) * sin(b * TAU * 4.0))
				elif chosen:
					tone = tone.lerp(_giant_gold(), 0.3 + 0.7 * a.grow)
				var rim = GOLD if chosen or tone == GOLD else MINT   # the colour of your turn
				var r = full * a.t.get_width() * 0.62
				c.draw_circle(a.p, r, Color(rim, 0.22))
				if a.grow > 0.95:   # ready
					c.draw_circle(a.p, r * 1.14, Color(GOLD, 0.25))
				c.draw_arc(a.p, r, 0, TAU, 28, Color(rim, 0.8), 2.5 + (2.0 + 2.0 * a.grow if chosen else 0.0))
		var sz = a.t.get_size() * size
		c.draw_set_transform(a.p, a.turn)
		c.draw_texture_rect(a.t, Rect2(-sz / 2.0, sz), false, tone)
	c.draw_set_transform(Vector2.ZERO)


func _draw_fx() -> void:
	var c = fx
	var b = song.beat()
	var ghost = 1.0 if clean else 0.35   # these can't hurt any more this turn
	for s in bullets:
		var sz = s.t.get_size() * s.s * (1.0 + 0.18 * pow(1.0 - (b - floorf(b)), 3.0))
		c.draw_circle(s.p, s.r * 1.9, Color(AMBER, 0.45 * ghost) if s.ahead else Color(PINK, 0.2 * ghost))
		c.draw_set_transform(s.p, s.age * 4.0)
		c.draw_texture_rect(s.t, Rect2(-sz / 2.0, sz), false, Color(1, 1, 1, ghost))
		c.draw_set_transform(Vector2.ZERO)
	for m in beams:
		var w = m.w * m.life
		var head = m.a.lerp(m.b, clampf((1.0 - m.life) * 4.0 + 0.45, 0.0, 1.0))
		c.draw_line(m.a, head, Color(m.color, 0.35 * m.life), w * 2.6)
		c.draw_line(m.a, head, Color(m.color, m.life), w)
		c.draw_line(m.a, head, Color(1, 1, 1, m.life), w * 0.45)
	if held != null:   # the long note streams out while it is held
		var a = _singer(held)
		if is_instance_valid(a):
			var w = 10.0 + 5.0 * sin(b * 30.0)
			var own_ = _ammo_of(held)   # through its bullet
			var path = PackedVector2Array([cat_pos + Vector2(60, 0), a.position] if own_ == null else [cat_pos + Vector2(60, 0), own_.p, a.position])
			c.draw_polyline(path, Color(GOLD, 0.35), w * 2.4)
			c.draw_polyline(path, Color(1, 1, 0.9, 0.9), w * 0.6)
	if megabeam > 0.0 and is_instance_valid(boss):
		var w = 120.0 * minf(megabeam * 1.6, 1.0) * (1.0 + 0.12 * sin(b * 40.0))
		var a = cat_pos + Vector2(90, -8)
		for k in 4:
			c.draw_line(a, Vector2(1700, boss.position.y), Color([PINK, GOLD, MINT, Color.WHITE][k], [0.4, 0.7, 0.8, 1.0][k]), w * [1.7, 1.2, 0.8, 0.42][k])
		c.draw_circle(a, w * 0.75, Color(1, 1, 1, 0.9))
	for r in rings:
		c.draw_arc(r.p, r.r, 0, TAU, 40, Color(r.color, r.life), 6.0 * r.life + 1.0)
	for s in sparks:
		var z = s.s * minf(s.life * 1.6, 1.0)
		c.draw_rect(Rect2(s.p - Vector2(z, z) / 2.0, Vector2(z, z)), Color(s.color, minf(s.life * 2.0, 1.0)))
	for i in targets.size():
		if i == 0:
			c.draw_arc(targets[i], 50.0 + 6.0 * sin(b * TAU), 0, TAU, 40, Color(MINT, 0.9), 5.0)
		ui.star_on(c, targets[i], 32.0 if i == 0 else 22.0, Color(GOLD, 1.0 if i == 0 else 0.35))
	if turn == "theirs":
		c.draw_circle(cat_pos, 9.0, Color(1, 1, 1, 0.9))
		c.draw_circle(cat_pos, 6.0, Color(1, 0.35, 0.5))
	if soloing:
		var now = b - solo_start
		for i in SOLO_TAPS.size():
			var d = SOLO_TAPS[i] - now
			if not i in solo_done and d > 0.0 and d < 1.0:
				c.draw_arc(cat_pos, 95.0 + 130.0 * d, 0, TAU, 48, Color(1, 1, 1, 1.0 - d), 5.0)
		c.draw_arc(cat_pos, 95.0, 0, TAU, 48, Color(GOLD, 0.9), 4.0)
