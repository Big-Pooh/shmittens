extends RefCounted

class_name Cats

# THE PLAYABLE CATS (backlog 14). A cat is a line of data here plus a sheet with Shmitten's frames
# (tools/gen_cats.py swaps the colours). Every cat has the same three weapons and four spells.
#   tap   damage of every shot she fires herself, taps and held fire (1.0 = as gun.gd has it)
#   echo  above 0: an on-beat tap leaves a shadow (scenes/player/shadow_cat.gd) that fires the shot again on
#         the next beat, from where she stood toward where she aims by then, for this share of the damage
#   cross  what a CROSSFIRE (scripts/crossfire.gd) adds: this share of her own tap's damage, once a beat
#   unlock  Game.unlocked_level that opens her (2 = planet 2 is cleared); news: what the toast says then
# The player's choice is Game.cat (made on the title screen); Game.cat_data() is the one in play. A cat with
# a new trick of her own needs code for the trick, and nothing else.

const DEFAULT = "shmitten"
const ALL = {
	"shmitten": {"name": "SHMITTEN", "called": "Shmitten", "text": "The superhero.\nStrong shots, on the beat or off it.",
		"sheet": "res://Art/Popo-AnimationSheet.png", "tap": 1.0, "echo": 0.0, "cross": 0.0, "unlock": 0},
	# 0.65 + 0.5: 15% ahead of Shmitten when every shot is an on-beat tap, 35% behind with held fire only.
	# A crossfire on every beat would make it 41% (bots manage one in four or five: about 7% more)
	"echo": {"name": "ECHO", "called": "Echo", "text": "Tap ON THE BEAT: one beat later her shadow shoots too. Her own shots are weaker.\nFly between taps for a CROSSFIRE!",
		"sheet": "res://Art/Generated/cat_echo.png", "tap": 0.65, "echo": 0.5, "cross": 0.4,
		"unlock": 2, "news": "Pick her on the title screen"},
}


# Her picture. (Loaded when asked for: a preload here would stop the Game autoload from compiling before the
# very first import.)
static func sheet(id: String) -> Texture2D:
	return load(ALL[id].sheet)


# The id after (or before) this one, round and round.
static func next(id: String, step: int) -> String:
	var ids: Array = ALL.keys()
	return ids[posmod(ids.find(id) + step, ids.size())]
