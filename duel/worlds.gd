class_name DuelWorlds
extends RefCounted

# Everything that makes a planet, in one place.
#
# TUNES are strings, one character per eighth note, 8 a bar (spaces are ignored):
#   0-8  a note (higher number = higher pitch; every pitch fits the song)
#   =    keeps the note before it held for half a beat more
#   x    a FAKE: the record scratch / red cross, don't play it
#   .    a rest
# A phrase of the boss is a tune, or {"t": tune, "mode": ...}:
#   "blind"    your bar shows no notes: play by ear
#   "reverse"  play it back to front
# A 4-character tune is RAPID FIRE (half a bar).
#
# Songs: duel/tools/gen_music.py (bpm and key must match it).

const LIST: Array[Dictionary] = [
	{
		"name": "MOUSETRONICA", "bpm": 100.0, "key": 0, "backdrop": 0,
		"twist": "FIRST NOTES", "about": "Dodge their rhythm, then play it back.",
		"story": "Sho's robot mice have stolen the PRINCESS - and the music!\nEvery planet now dances to their beat. Win it back, one rhythm at a time.",
		"waves": [
			{"mice": ["grunt"], "t": "0...2..."},
			{"mice": ["grunt", "weaver"], "t": "0...2.3."},
			{"mice": ["grunt", "dasher"], "t": "0.2.3..."},
			{"mice": ["weaver", "grunt", "dasher"], "t": "5.3.2.3."},
		],
		"boss": {"name": "TANKY", "sub": "Mecha-Mouse of Mousetronica", "art": "boss_tank", "px": 6.0, "skin": "gear", "big": "fan", "small": "pair",
			"taunt": "BEEP. INTRUDER CAT. PREPARE TO BE OUT-DRUMMED.", "reply": "I only play purr-fect notes.", "last": "BEEP... boop...",
			"learned": "BEEP. YOUR TUNE: DOWNLOADED.",
			"trip": "march", "brag": "BEEP. I STEP WHERE YOU STEP. NO TAP, NO FLOOR.",
			"dark": "BEEP. TRICK KNOWN. SWITCHING OFF THE LIGHTS."},
		"phrases": ["0...1.2.", "3.2...0.", "5.4.3...", "0.1...3.", "5.4.3.0."],
	},
	{
		"name": "DRAINIA", "bpm": 94.0, "key": 2, "backdrop": 1,
		"twist": "OFF-BEATS", "about": "Small circles come BETWEEN the drum hits. Tap those too!",
		"story": "The trail leads to Drainia, the sewer moon.\nDown here the groove hides between the drums.",
		"waves": [
			{"mice": ["grunt", "splitter"], "t": "0..22..."},
			{"mice": ["weaver", "splitter"], "t": "0.2..3.."},
			{"mice": ["grunt", "weaver", "splitter"], "t": "3..2.23."},
			{"mice": ["dasher", "splitter", "weaver"], "t": "3..4..5."},
		],
		"boss": {"name": "THE CHEESE SAUCER", "sub": "Pride of the sewer fleet", "art": "boss_mothership", "px": 6.0, "skin": "cheese", "big": "ring", "small": "wave",
			"taunt": "WE COME IN CHEESE. SURRENDER YOUR GROOVE.", "reply": "Your groove leaks.", "last": "ABANDON CHEESE!",
			"learned": "WE COPIED YOUR TUNE. RESISTANCE IS CHEESY.",
			"trip": "follow", "brag": "WE LAND ON THE BEAT. WHAT IS... BETWEEN?",
			"dark": "OUR SECRET LEAKED. LIGHTS OUT!"},
		"phrases": ["0..1..3.", "3.34..5.", "5..43.1.", "0..13..4", "3.45.43.", "0..1.34."],
	},
	{
		"name": "RATOPOLIS", "bpm": 104.0, "key": -3, "backdrop": 2,
		"twist": "FAKE NOTES", "about": "A SCRATCH with a red cross is a trick. Leave its spot silent!",
		"story": "King Ratbert, Sho's loyal general, rules Ratopolis.\nHe loves two things: his crown, and lying.",
		"waves": [
			{"mice": ["gunner", "grunt"], "t": "0.3.x.5."},
			{"mice": ["splitter", "gunner"], "t": "5.x.3.21"},
			{"mice": ["gunner", "weaver", "grunt"], "t": "0.x.23x."},
			{"mice": ["dasher", "gunner", "splitter"], "t": "3.5.x.76"},
		],
		"boss": {"name": "KING RATBERT", "sub": "His Royal Cheesiness", "art": "boss_rat_king", "px": 6.5, "skin": "royal", "big": "wall", "small": "pair",
			"taunt": "Kneel, kitty! And clap only when I SAY so.", "reply": "Cats don't kneel. We loaf.", "last": "My crown! My beautiful crown!",
			"learned": "Your tune? MY tune now. Royal decree!",
			"trip": "claps", "brag": "A king claps on ONE and THREE. Never two or four!",
			"dark": "You know my secret? Candles OUT! Royal decree!"},
		"phrases": ["0.3.x.2.", "5.4.3.x.", "0.x.3.54", "x.3.4.x.", "7.6.x.35", "0.0x3.5.", "5.x.x.3."],
	},
	{
		"name": "FLEXOR", "bpm": 110.0, "key": -5, "backdrop": 3,
		"twist": "HOLD IT!", "about": "Long notes: press, HOLD until the cat reaches the end, then let go.",
		"story": "Flexor, Sho's own gym planet. The Princess is somewhere behind all those weights.\nEverything here is heavy. Even the notes.",
		"waves": [
			{"mice": ["shield_mouse"], "t": "0===2..."},
			{"mice": ["shield_mouse", "grunt"], "t": "3==.2==."},
			{"mice": ["gunner", "shield_mouse"], "t": "0.0.3==."},
			{"mice": ["shield_mouse", "dasher", "gunner"], "t": "5==.3.0."},
		],
		"boss": {"name": "SHO", "sub": "Strongest Mouse Alive (he says)", "art": "boss_sho", "px": 6.5, "skin": "gym", "big": "split", "small": "pair",
			"taunt": "Bro. Do you even HOLD?", "reply": "I once held a grudge for nine lives.", "last": "The STAR is mine! Catch me on Mount Flexmore!",
			"learned": "Bro. I practised your tune. With WEIGHTS.",
			"trip": "reps", "brag": "Easy, bro. As long as I REST between reps.",
			"dark": "You know my weak spot, bro. But not in the DARK!"},
		"phrases": ["0===3===", "0.0.4==.", "3==.4.3.", "5===3.0.", "0.2.3===", "3==.1==.", "0==.3.44"],
	},
	{
		"name": "CHEDDARIA", "bpm": 102.0, "key": 4, "backdrop": 4,
		"twist": "TWO BARS", "about": "Longer tunes. Hum along while you dodge!",
		"story": "The Princess is free - but Sho ran off with the STAR OF PISITANIA, the heart of all music!\nHis tracks cross the cheese dunes of Cheddaria.",
		"waves": [
			{"mice": ["grunt", "splitter"], "t": "0.2.3..."},
			{"mice": ["weaver", "splitter", "gunner"], "t": "0.2.3.2. 5...3..."},
			{"mice": ["bomber", "weaver", "grunt"], "t": "3.23.... 5.43...."},
			{"mice": ["bomber", "splitter", "gunner"], "t": "0...2... 5.4.2.0."},
		],
		"boss": {"name": "THE BIG CHEESE", "sub": "Aged 400 years. Still not mature.", "art": "boss_big_cheese", "px": 6.0, "skin": "cheese", "big": "roll", "small": "fan",
			"taunt": "I never forget a tune. Can YOU remember two bars?", "reply": "I remember every dinner I ever had.", "last": "I'm... melting... deliciously...",
			"learned": "I never forget a tune. Not even YOURS.",
			"trip": "naps", "brag": "Keep it moving, kitty. When it's quiet, I... zzz...",
			"dark": "You remembered my secret. Good night, kitty..."},
		"phrases": ["0.2.3.2.", "0.0.3... 5.4.3...", "3.23.2.. 0.02....", "5.3.0.1. 3.2.0...", "0..2..3. 7.5.3...", "0==.3==. 5.4.2..."],
	},
	{
		"name": "NEON NIBBLE", "bpm": 112.0, "key": 0, "backdrop": 5,
		"twist": "RAPID FIRE", "about": "Short tunes, quick answers. Watch for the scratch!",
		"story": "Sho's goons are partying on Neon Nibble.\nDJ Squeak is spinning - and guarding the way.",
		"waves": [
			{"mice": ["grunt", "dasher", "splitter"], "t": "0.1..35."},
			{"mice": ["gunner", "splitter", "weaver"], "t": "55.4.3.."},
			{"mice": ["bomber", "dasher"], "t": "0.33"},
			{"mice": ["bomber", "grunt", "dasher", "gunner"], "t": "3.45.67."},
		],
		"boss": {"name": "DJ SQUEAK", "sub": "Party Mouse of Neon Nibble", "art": "boss_dj_squeak", "px": 9.0, "skin": "disco", "big": "wall", "small": "fan",
			"taunt": "My planet. My beat. Copy THIS, kitty!", "reply": "Is this the remix or the mistake?", "last": "Okay... that was a BANGER.",
			"learned": "Your tune, kitty. MY remix!",
			"trip": "loops", "brag": "I loop your first half. Same again, right?",
			"dark": "You know my trick? Then we go full BLACKOUT!"},
		"phrases": ["5.45..3.", "01.3.431", "0.3.x.5.", "0.3.", "34.5", "5.67", "55.x6x7.", "0.34.5.4 34..56.5", "7654", "0.35", "55651.3."],
	},
	{
		"name": "FROSTWHISKER", "bpm": 96.0, "key": 5, "backdrop": 6,
		"twist": "FROZEN TRACK", "about": "The track freezes over in your turn. Close your eyes and play by ear!",
		"story": "On icy Frostwhisker, Captain Frostbite blocks the road to Sho's mountain.\nHis blizzard hides every note. Trust your ears.",
		"waves": [
			{"mice": ["turret", "grunt"], "t": "7.5.4.5."},
			{"mice": ["turret", "weaver"], "t": "5...3...", "mode": "blind"},
			{"mice": ["shield_mouse", "turret"], "t": "3.3.0...", "mode": "blind"},
			{"mice": ["turret", "shield_mouse", "gunner"], "t": "5.3.22..", "mode": "blind"},
		],
		"boss": {"name": "CAPTAIN FROSTBITE", "sub": "Cold hands, colder beats", "art": "boss_frostbite", "px": 6.0, "skin": "ice", "big": "rain", "small": "pair",
			"taunt": "Arrr. Ye can't play what ye can't SEE!", "reply": "Whiskers. Look them up.", "last": "Me heart... it be... thawing?",
			"learned": "Arrr! I stole yer tune, fair and square.",
			"trip": "ice", "brag": "Careful on ice! One early step and down ye go. Arrr!",
			"dark": "Arrr, ye know me trick! Blow out the lanterns!"},
		"phrases": ["7.5.3.5.", {"t": "0...5.5.", "mode": "blind"}, "5.32.0..", {"t": "5.3.0...", "mode": "blind"},
			"0===5.3.", {"t": "0.2.32..", "mode": "blind"}, "3.x.5.35", {"t": "7.5.4.5.", "mode": "blind"}],
	},
	{
		"name": "MOUNT FLEXMORE", "bpm": 122.0, "key": 1, "backdrop": 7,
		"twist": "BACKWARDS", "about": "When the arrows turn, play the tune BACK TO FRONT. The last note comes first!",
		"story": "The summit of Mount Flexmore. Sho, at MAXIMUM FLEX, holds the Star of Pisitania.\nHe has practised one last trick: he plays everything backwards.",
		"waves": [
			{"mice": ["gunner", "shield_mouse"], "t": "0.3.5==."},
			{"mice": ["bomber", "turret"], "t": "0...3.5.", "mode": "reverse"},
			{"mice": ["splitter", "bomber", "dasher"], "t": "5.32.x.0"},
			{"mice": ["shield_mouse", "gunner", "turret"], "t": "5.3...1.", "mode": "reverse"},
		],
		"boss": {"name": "SHO, MAXIMUM FLEX", "sub": "All muscle. All rhythm.", "art": "boss_sho_max", "px": 6.5, "skin": "gym", "big": "mix", "small": "fan",
			"taunt": "I trained for this. Backwards. UPHILL.", "reply": "Then you'll love losing in reverse.", "last": "You... out-flexed me. Take the Star. Respect.",
			"learned": "I learned your tune. ONE-HANDED.",
			"trip": "mirror", "brag": "I play it from both ends! Just don't make them MATCH.",
			"dark": "You know my weak spot? I flex in the DARK now."},
		"phrases": ["0.3.5.7.", {"t": "0...3.4.", "mode": "reverse"}, "0===5.43", "5.x.3.x.", {"t": "5.431...", "mode": "reverse"},
			"0.35", "7.54", {"t": "0.2.3...", "mode": "blind"}, "0.3.5.3. 5.4.7...", {"t": "0..35.6.", "mode": "reverse"}, "0.23.5.7"],
	},
]

# CALL THE TUNE: what every boss trips on when he copies the cat ("trip" above). The eighths of the bar
# are 0-7: even ones are WHITE on the bar, odd ones GOLD. trips() has the rule; here is how it is told.
#   tip    under YOUR CALL!            short  on the bar while the cat plays
#   phew   he copied it without a trip
#   demo   what he shows in the bar before the count-in: the last of these trips him
#   call   a call that floors him (for the bots)
# and only where it differs from the others:
#   gaps   he trips over the beats the cat leaves EMPTY: a spot that would trip him is a hole, not a light
#          (his demo is what he plays; he falls into every hole in it)
#   dark   the last hint, when the tip is the whole answer      once   he fell a single time
#   pitch  instead of DuelBattle.CALL_TUNE
#   step   circles this many eighths apart   notes  how many the cat may play
#   tune   how many of them make a tune he can learn   near  how far from a circle a tap may be (half beats)
const TRIPS: Dictionary = {
	"march": {"tip": "Tap, SKIP, tap, SKIP: he falls in!", "short": "TAP, SKIP, TAP, SKIP!",
		"phew": "BEEP. TAP, THEN A GAP, AND I'D HAVE FALLEN IN. BOOP.", "demo": [0, 4], "call": [0, 4],
		"dark": "He falls into GAPS!", "once": "ONE gap? Leave TWO and I'd have flopped!",
		"gaps": true, "step": 2, "notes": 3, "tune": 2, "near": 0.6, "pitch": [0, 0, 3, 0, 1, 0, 5, 0]},
	"follow": {"tip": "WHITE, then the GOLD next to it!", "short": "TAP: WHITE, THEN GOLD!",
		"phew": "Phew! WHITE, then GOLD, and I'd have tripped.", "demo": [0, 1], "call": [0, 1, 4, 5]},
	"claps": {"tip": "Tap 1 first. Then 2 and 4 trip him!", "short": "TAP 1, THEN 2 AND 4!",
		"phew": "Ha! Tap ONE first, then 2 and 4... forget I said that!", "demo": [0, 2], "call": [0, 2, 3, 6]},
	"reps": {"tip": "3 circles SIDE BY SIDE: he trips!", "short": "TAP: 3 SIDE BY SIDE!",
		"phew": "Light work, bro. Three SIDE BY SIDE, THAT's heavy.", "demo": [0, 1, 2], "call": [0, 1, 2, 3, 4]},
	"naps": {"tip": "Tap, skip TWO circles, tap!", "short": "TAP, SKIP TWO, TAP!",
		"phew": "Wide awake! Skip TWO circles and I... yawn.", "demo": [0, 3], "call": [0, 3, 4, 7]},
	"loops": {"tip": "Tap a bit. After the line, NEW spots!", "short": "AFTER THE LINE: NEW SPOTS!",
		"phew": "First a loop, then NEW spots? Glad you didn't!", "demo": [0, 1, 6], "call": [0, 1, 6, 7]},
	"ice": {"tip": "Skip the first. GOLD, then WHITE!", "short": "SKIP ONE, GOLD, WHITE!",
		"phew": "Steady! Skip one, GOLD, WHITE... brrr, no.", "demo": [1, 2], "call": [1, 2, 5, 6]},
	"mirror": {"tip": "Play a MIRROR: left = right!", "short": "SAME LEFT AND RIGHT!",
		"phew": "No mirror, no problem. FLEX!", "demo": [0, 7], "call": [0, 2, 5, 7]},
}

const ENDING = "The STAR OF PISITANIA shines again, and every planet plays its own song.\nThe Princess asks for an encore. Sho asks for drum lessons.\nYou ask for dinner."

# Power-ups: pick 1 of 3 before the boss. "after" = planets to clear before it can show up. The text is on the
# card and on the pause screen; "have" where the pause screen has to say it another way.
const POWERS: Array[Dictionary] = [
	{"id": "singers", "name": "BACKUP SINGERS", "text": "Three friends hit\nwith every note", "icon": "companion_kiwi", "after": 0},
	{"id": "echo", "name": "ECHO", "text": "Gold star = spot on:\nthat note hits twice", "icon": "shot_fish", "after": 0},
	{"id": "chance", "name": "SECOND CHANCE", "text": "One mistake a turn\nis forgiven", "icon": "yarn", "after": 0},
	{"id": "lives", "name": "NINE LIVES", "text": "3 more hearts,\nall filled right now", "have": "3 more hearts than usual", "icon": "cheese", "after": 0},
	{"id": "metronome", "name": "METRONOME", "text": "More time to hit\nevery note", "icon": "battery", "after": 1},
	{"id": "mic", "name": "HOT MIC", "text": "Your POWER SOLO\nfills much faster", "icon": "mech_core", "after": 2},
	{"id": "tiny", "name": "TINY CAT", "text": "Harder to hit, and\nbullets are slower", "icon": "sock", "after": 3},
	{"id": "crescendo", "name": "CRESCENDO", "text": "Perfect turns in a\nrow hit even harder", "icon": "hat_crown", "after": 4},
]

static func power(id: String) -> Dictionary:
	for p in POWERS:
		if p.id == id:
			return p
	return {}


# Hats, earned with stars (3 a planet, 24 in all).
const HATS: Array[Dictionary] = [
	{"id": "", "name": "No hat", "stars": 0},
	{"id": "hat_party", "name": "Party hat", "stars": 3},
	{"id": "hat_flowers", "name": "Flower crown", "stars": 7},
	{"id": "hat_headphones", "name": "Headphones", "stars": 11},
	{"id": "hat_wizard", "name": "Wizard hat", "stars": 15},
	{"id": "hat_halo", "name": "Halo", "stars": 19},
	{"id": "hat_crown", "name": "Crown", "stars": 24},
]


# "0.3=x..." -> notes: b (beat they are sung on), p (pitch), hold (beats), fake, w (the word)
static func parse(tune: String) -> Array:
	var notes: Array = []
	var slots = tune.replace(" ", "")
	for i in slots.length():
		var c = slots[i]
		if c == "=":
			notes[-1].hold += 0.5
			notes[-1].w = "BWOOO"
		elif c != ".":
			var fake = c == "x"
			notes.append({"b": i * 0.5, "m": i * 0.5, "p": 0 if fake else int(c), "hold": 0.0, "fake": fake, "s": 0,
				"w": "SCRATCH" if fake else ("BOOM" if i % 2 == 0 else "ba"), "state": "", "at": -100.0, "from": 0.0})
	return notes


static func beats(tune: String) -> float:
	return tune.replace(" ", "").length() * 0.5


static func phrase(p) -> Dictionary:
	return p if p is Dictionary else {"t": p, "mode": ""}


# Does this boss trip over the note on eighth `k` of the bar, when the cat has played `before` it (eighths
# too)? It never depends on what comes later, so the circles that light up while the cat plays keep their
# word. Nobody trips over the first note.
# With "gaps" it is the other way round: does he step into nothing when the cat leaves `k` empty?
static func trips(rule: String, before: Array, k: int) -> bool:
	if before.is_empty():
		return false
	match rule:
		"march": return k % 2 == 0 and k - 2 in before
		"follow": return k % 2 == 1 and k - 1 in before
		"claps": return k == 2 or k == 6
		"reps": return k - 1 in before and k - 2 in before
		"naps": return k - before.max() >= 3
		"loops": return k >= 4 and before.min() < 4 and not k - 4 in before
		"ice": return k % 2 == 0 and k - 1 in before and not k - 2 in before
		"mirror": return 7 - k in before
	return false


static func gaps(rule: String) -> bool:
	return TRIPS[rule].get("gaps", false)


# Every eighth he trips on when the cat has called `tune` (eighths too).
static func stumbles(rule: String, tune: Array) -> Array:
	return range(8).filter(func(k): return (k in tune) != gaps(rule) and trips(rule, tune.filter(func(x): return x < k), k))


# Turns a tune back to front. The last note comes first and lands on the first beat, so a tune that
# sits on the beat still does.
static func reverse(notes: Array) -> void:
	var end = 0.0
	for note in notes:
		end = maxf(end, note.b + note.hold)
	for note in notes:
		note.m = end - note.b - note.hold


# True when the taps are the same back to front: no challenge in playing that one backwards.
static func same_backwards(tune: String) -> bool:
	var a = parse(tune).filter(func(x): return not x.fake)
	var there = a.map(func(x): return [x.b - a[0].b, x.hold])
	reverse(a)
	var back = a.map(func(x): return [x.m - a[-1].m, x.hold])
	back.reverse()
	return there == back


# SIDE B (after the ending): the same planet and boss with new, harder tunes. Always the same ones.
static func side_b(planet: int) -> Dictionary:
	var rng = RandomNumberGenerator.new()
	rng.seed = 77 + planet
	var w = LIST[planet].duplicate(true)
	var kinds = ["grunt", "weaver", "dasher", "splitter", "gunner", "shield_mouse", "bomber", "turret"]
	w.name += " B"
	w.twist = "SIDE B"
	w.about = "New tunes, all the tricks. No mercy!"
	w.waves = []
	for i in 5:
		var made = invent(5 + planet / 2 + i / 2, rng)
		var lineup = []
		for k in mini(2 + i / 2, parse(made.t).filter(func(x): return not x.fake).size()):
			lineup.append(kinds[rng.randi() % kinds.size()])
		w.waves.append({"mice": lineup, "t": made.t, "mode": made.mode})
	w.phrases = []
	for i in 10:
		w.phrases.append(invent(6 + planet / 2 + i / 3, rng))
	return w


# Endless mode: a new tune, harder with `level` (0, 1, 2, ...).
static func invent(level: int, rng: RandomNumberGenerator) -> Dictionary:
	var bars = 2 if level >= 7 and rng.randf() < 0.3 else 1
	var quick = level >= 5 and bars == 1 and rng.randf() < 0.18
	var slots = 4 if quick else 8 * bars
	var most = mini(3 + level / 2, 6) * bars
	var tune = ""
	var pitch = rng.randi_range(0, 5)
	var count = 0
	var i = 0
	while i < slots:
		var on_beat = i % 2 == 0
		var chance = (0.92 if i == 0 else 0.68) if on_beat else minf(0.06 + 0.04 * level, 0.4)
		if count < most and rng.randf() < chance:
			count += 1
			if level >= 3 and count > 1 and rng.randf() < 0.13:
				tune += "x"
			else:
				pitch = clampi(pitch + rng.randi_range(-3, 3), 0, 8)
				tune += str(pitch)
				if level >= 4 and on_beat and not quick and i % 8 <= 4 and rng.randf() < 0.16:
					tune += "=="
					i += 2
					if i + 1 < slots:
						tune += "."
						i += 1
		else:
			tune += "."
		i += 1
	if parse(tune).filter(func(x): return not x.fake).size() < 2:
		tune = "0.3." if quick else ("0...3..." + "5.3.....").substr(0, slots)
	var mode = ""
	if level >= 6 and not quick and not "=" in tune and rng.randf() < 0.22:
		mode = "blind" if rng.randf() < 0.5 or level < 9 or same_backwards(tune) else "reverse"
	return {"t": tune, "mode": mode}
