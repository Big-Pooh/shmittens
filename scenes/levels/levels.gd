extends RefCounted

class_name Levels

# All level content in one place. Each level: title, music tracks, story card text, waves.
# A wave is a list of groups that spawn together; a group is:
#   enemy:     "grunt" | "gunner" | "dasher" | "shield"
#   formation: "grid" (columns x rows) | "column" (count) | "v" (count) | "line" (count, dashers)
#              | "stagger" (columns x rows) | "ring" (count) | "diamond" (size: size*size mice)
#              | "sine" (count) | "arc" (count) | "pincer" (count: top and bottom rows)
#   radius:    ring only, optional (default grows with the count)
#   closest:   pincer only, optional: how near mid-screen the rows may close (default 150)
#   After landing, rings turn, snakes travel and pincers close in (FormationMoves).
#   volleys:   grunts/shield mice outside grids, optional: the group fires in this many turns
#              (default 3; set so a re-shaped wave fires as many shots per bar as its old grid)
#   entry:     optional set-piece entry: "swoop" (+ "from": "bottom") | "spiral" | "split" | "march"
#              (FormationEntries; default: straight in from the right)
#   trained:   every kind but grunts and turrets, optional: "half" (every second mouse) or
#              "all" wear the headband and know their second trick (scripts/mouse_tricks.gd)
#   health:    hit points per enemy (a normal shot does 1, a PERFECT click 2)
#   x:         optional right edge of the formation (default 1180)
# Backlog 0.C: no planet repeats a wave shape (Levels.wave_shape) two waves running, and waves
# 4-10 mix in the set-piece entries.
# A level's "twist" is its signature rule from wave 3 on (scripts/planet_twists.gd), or from the
# optional 0-based "twist_from" wave (planet 1 waits for wave 5: the rhythm on-ramp, backlog 0.G).
# The next wave starts on the bar after the previous one is cleared.

const ENEMY_SCENES = {
	"grunt": preload("res://scenes/enemies/grunt.tscn"),
	"gunner": preload("res://scenes/enemies/gunner.tscn"),
	"dasher": preload("res://scenes/enemies/dasher.tscn"),
	"shield": preload("res://scenes/enemies/shield_mouse.tscn"),
	"weaver": preload("res://scenes/enemies/weaver.tscn"),
	"turret": preload("res://scenes/enemies/turret.tscn"),
	"splitter": preload("res://scenes/enemies/splitter.tscn"),
	"bomber": preload("res://scenes/enemies/bomber.tscn"),
}

const LEVELS = [
	{
		"title": "MOUSETRONICA",
		"theme": "factory",
		"twist": "assembly",   # PlanetTwists: switches on at wave 5 here (on-ramp, backlog 0.G)
		"twist_from": 4,
		"planet": "Mousetronica, the factory planet",
		"planet_color": Color(0.95, 0.6, 0.35),
		"track": "level1",
		"boss_track": "boss1",
		"boss": "tank",
		"par_seconds": 73.0,
		"volley_rate": 0.5,   # onboarding: grunt volleys half as often in level 1
		"story": "Sho's robot mice are built on Mousetronica.\nShmitten and friends fly in to shut the factory down.",
		"waves": [
			# on-ramp (backlog 0.G): waves 1-4 are plain grid / V / column shapes flying straight in,
			# the twist waits for wave 5 and the set-piece entries for wave 6
			[{"enemy": "grunt", "formation": "grid", "columns": 3, "rows": 3, "health": 2}],
			[{"enemy": "grunt", "formation": "v", "count": 9, "health": 3}],
			[{"enemy": "weaver", "formation": "column", "count": 3, "health": 2, "x": 1100}],
			[{"enemy": "gunner", "formation": "v", "count": 3, "health": 4}],
			# the assembly line starts here: a smaller ring than before (was 15) so it isn't a spike
			[{"enemy": "grunt", "formation": "ring", "count": 12, "health": 3},
			 {"enemy": "gunner", "formation": "column", "count": 2, "health": 4, "x": 1027}],
			[{"enemy": "grunt", "formation": "sine", "count": 5, "health": 3, "x": 1100, "entry": "march"},
			 {"enemy": "weaver", "formation": "line", "count": 2, "health": 2, "x": 1190}],
			[{"enemy": "gunner", "formation": "arc", "count": 3, "health": 4},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 2, "x": 1150}],
			[{"enemy": "gunner", "formation": "v", "count": 5, "health": 5, "entry": "swoop", "from": "bottom"}],
			[{"enemy": "grunt", "formation": "ring", "count": 12, "health": 3, "volleys": 4, "entry": "split"},
			 {"enemy": "gunner", "formation": "column", "count": 2, "health": 4, "x": 1027}],
			[{"enemy": "grunt", "formation": "grid", "columns": 3, "rows": 4, "health": 3, "entry": "march"},
			 {"enemy": "splitter", "formation": "column", "count": 2, "health": 3, "x": 880}],
		],
	},
	{
		"title": "DRAINIA",
		"theme": "sewer",
		"twist": "current",   # PlanetTwists: switches on at wave 3
		"planet": "Drainia, the sewer moon",
		"planet_color": Color(0.4, 0.8, 0.6),
		"track": "level2",
		"boss_track": "boss2",
		"boss": "mothership",
		"par_seconds": 66.0,
		"story": "The trail leads to Drainia, the sewer moon,\nwhere Sho's cheese fleet guards the way.",
		"waves": [
			[{"enemy": "dasher", "formation": "line", "count": 3, "health": 2}],
			# backlog 0.D2: was a 16-mouse ring, the noob bot's worst wave in the game (3.6 deaths a run)
			[{"enemy": "grunt", "formation": "ring", "count": 12, "health": 3, "volleys": 4}],
			[{"enemy": "weaver", "formation": "line", "count": 4, "health": 3, "x": 1100},
			 {"enemy": "splitter", "formation": "column", "count": 2, "health": 3, "x": 900}],
			[{"enemy": "gunner", "formation": "arc", "count": 3, "health": 5, "entry": "spiral"},
			 {"enemy": "dasher", "formation": "line", "count": 2, "health": 2}],
			[{"enemy": "midboss", "boss": "tanky_jr"}],
			[{"enemy": "grunt", "formation": "v", "count": 7, "health": 3, "entry": "swoop"},
			 {"enemy": "dasher", "formation": "line", "count": 3, "health": 3}],
			[{"enemy": "bomber", "formation": "column", "count": 2, "health": 4, "x": 1180},
			 {"enemy": "grunt", "formation": "sine", "count": 5, "health": 3, "x": 1060, "entry": "split"}],
			[{"enemy": "gunner", "formation": "stagger", "columns": 2, "rows": 4, "health": 5, "entry": "march"}],
			[{"enemy": "weaver", "formation": "sine", "count": 3, "health": 3, "x": 1000},
			 {"enemy": "dasher", "formation": "line", "count": 3, "health": 3}],
			[{"enemy": "dasher", "formation": "line", "count": 4, "health": 3, "entry": "march"},
			 {"enemy": "splitter", "formation": "column", "count": 2, "health": 3, "x": 980}],
		],
	},
	{
		"title": "RATOPOLIS",
		"theme": "castle",
		"twist": "decree",   # PlanetTwists: switches on at wave 3
		"planet": "Ratopolis, the castle planet",
		"planet_color": Color(0.65, 0.5, 0.9),
		"track": "level3",
		"boss_track": "boss3",
		"boss": "rat_king",
		"par_seconds": 81.0,
		"story": "King Ratbert, Sho's loyal general, rules Ratopolis.\nHe knows the way to Sho's planet...",
		"waves": [
			[{"enemy": "shield", "formation": "diamond", "size": 3, "health": 3}],
			[{"enemy": "turret", "formation": "line", "count": 2, "health": 6, "x": 1190},
			 {"enemy": "grunt", "formation": "grid", "columns": 3, "rows": 3, "health": 4, "x": 1000}],
			[{"enemy": "shield", "formation": "arc", "count": 4, "health": 3, "x": 1060},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 5}],
			[{"enemy": "dasher", "formation": "line", "count": 4, "health": 3},
			 {"enemy": "grunt", "formation": "stagger", "columns": 3, "rows": 4, "health": 4, "entry": "swoop"}],
			[{"enemy": "midboss", "boss": "saucer_scout"}],
			[{"enemy": "shield", "formation": "v", "count": 7, "health": 4, "entry": "spiral"}],
			[{"enemy": "splitter", "formation": "column", "count": 3, "health": 4, "x": 1000, "entry": "march"},
			 {"enemy": "gunner", "formation": "column", "count": 2, "health": 5, "x": 1180}],
			[{"enemy": "shield", "formation": "ring", "count": 8, "health": 4, "x": 1020, "volleys": 2, "entry": "split"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 6},
			 {"enemy": "dasher", "formation": "line", "count": 2, "health": 3}],
			[{"enemy": "weaver", "formation": "line", "count": 5, "health": 4, "x": 1100},
			 {"enemy": "shield", "formation": "column", "count": 3, "health": 4, "x": 950},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 4, "x": 1180}],
			[{"enemy": "shield", "formation": "pincer", "count": 6, "health": 4, "volleys": 2, "entry": "split"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 4, "x": 880}],
		],
	},
	{
		"title": "FLEXOR",
		"princess": true,   # world 1 finale: the Princess's cage
		"theme": "fortress",
		"twist": "gains",   # PlanetTwists: switches on at wave 3
		"planet": "Flexor, Sho's fortress planet",
		"planet_color": Color(0.9, 0.3, 0.45),
		"track": "level4",
		"boss_track": "boss4",
		"boss": "sho",
		"par_seconds": 86.0,
		"story": "Flexor: Sho's own planet. The Princess is held here.\nEverything Sho has is waiting for you!",
		"waves": [
			[{"enemy": "grunt", "formation": "grid", "columns": 4, "rows": 4, "health": 4},
			 {"enemy": "dasher", "formation": "line", "count": 2, "health": 2}],
			[{"enemy": "turret", "formation": "line", "count": 3, "health": 10, "x": 1190},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 4, "x": 1000},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 5, "x": 880}],
			[{"enemy": "shield", "formation": "column", "count": 4, "health": 5, "x": 1000},
			 {"enemy": "gunner", "formation": "v", "count": 5, "health": 5}],
			[{"enemy": "dasher", "formation": "line", "count": 5, "health": 3, "entry": "split"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 6}],
			[{"enemy": "midboss", "boss": "royal_guard"}],
			[{"enemy": "shield", "formation": "stagger", "columns": 3, "rows": 4, "health": 5, "x": 1040, "entry": "swoop"},
			 {"enemy": "grunt", "formation": "pincer", "count": 7, "health": 4, "closest": 190}],
			[{"enemy": "bomber", "formation": "column", "count": 3, "health": 5, "x": 1180, "entry": "march"},
			 {"enemy": "dasher", "formation": "line", "count": 3, "health": 4}],
			[{"enemy": "gunner", "formation": "ring", "count": 8, "health": 6, "entry": "split"},
			 {"enemy": "dasher", "formation": "line", "count": 3, "health": 3},
			 {"enemy": "shield", "formation": "column", "count": 3, "health": 5, "x": 880}],
			[{"enemy": "grunt", "formation": "diamond", "size": 4, "health": 5, "volleys": 4, "entry": "swoop", "from": "bottom"},
			 {"enemy": "turret", "formation": "line", "count": 2, "health": 12, "x": 1190},
			 {"enemy": "splitter", "formation": "column", "count": 3, "health": 4, "x": 760}],
			[{"enemy": "splitter", "formation": "column", "count": 3, "health": 5, "x": 1000},
			 {"enemy": "gunner", "formation": "v", "count": 5, "health": 6, "entry": "spiral"}],
		],
	},
	{
		"title": "CHEDDARIA",
		"theme": "cheese",
		"twist": "bouncy",   # PlanetTwists: switches on at wave 3
		"planet": "Cheddaria, the cheese-dune planet",
		"planet_color": Color(1, 0.85, 0.35),
		"track": "level5",
		"boss_track": "boss5",
		"boss": "big_cheese",
		"par_seconds": 104.0,
		"story": "But Sho escaped - with the STAR OF PISITANIA, the heart of our planet!\nHis trail leads to Cheddaria, where the dunes are made of cheese.",
		"waves": [
			[{"enemy": "grunt", "formation": "ring", "count": 16, "health": 5, "volleys": 4}],
			[{"enemy": "splitter", "formation": "column", "count": 3, "health": 5, "x": 1000},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 4, "x": 1150}],
			[{"enemy": "gunner", "formation": "v", "count": 5, "health": 6},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 5, "x": 1180}],
			[{"enemy": "turret", "formation": "line", "count": 2, "health": 10, "x": 1190},
			 {"enemy": "grunt", "formation": "stagger", "columns": 3, "rows": 4, "health": 5, "x": 1000, "entry": "swoop"}],
			[{"enemy": "midboss", "boss": "tanky_jr", "health": 220}],
			[{"enemy": "dasher", "formation": "line", "count": 4, "health": 4, "entry": "march", "trained": "half"},
			 {"enemy": "splitter", "formation": "column", "count": 3, "health": 5, "x": 950}],
			[{"enemy": "shield", "formation": "pincer", "count": 8, "health": 6, "x": 1060, "volleys": 2, "entry": "split"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 6, "x": 1180, "trained": "all"}],
			[{"enemy": "weaver", "formation": "sine", "count": 5, "health": 5, "x": 1100, "entry": "spiral"},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 5, "x": 1180}],
			[{"enemy": "grunt", "formation": "arc", "count": 7, "health": 6, "entry": "swoop", "from": "bottom"},
			 {"enemy": "turret", "formation": "line", "count": 2, "health": 10, "x": 1190}],
			[{"enemy": "splitter", "formation": "column", "count": 4, "health": 6, "x": 1000},
			 {"enemy": "gunner", "formation": "v", "count": 5, "health": 6, "entry": "split", "trained": "half"}],
		],
	},
	{
		"title": "NEON NIBBLE",
		"theme": "disco",
		"twist": "double_time",   # PlanetTwists: switches on at wave 3
		"planet": "Neon Nibble, the party planet",
		"planet_color": Color(0.95, 0.4, 0.85),
		"track": "level6",
		"boss_track": "boss6",
		"boss": "dj_squeak",
		"par_seconds": 97.0,
		"story": "Sho's goons are partying on Neon Nibble.\nDJ Squeak is spinning - and guarding the way.",
		"waves": [
			[{"enemy": "weaver", "formation": "line", "count": 5, "health": 5, "x": 1100, "trained": "half"}],
			[{"enemy": "grunt", "formation": "diamond", "size": 4, "health": 6, "volleys": 4},
			 {"enemy": "dasher", "formation": "line", "count": 2, "health": 4, "trained": "half"}],
			[{"enemy": "bomber", "formation": "column", "count": 3, "health": 6, "x": 1180},
			 {"enemy": "splitter", "formation": "column", "count": 2, "health": 6, "x": 950}],
			[{"enemy": "gunner", "formation": "ring", "count": 8, "health": 7, "entry": "spiral", "trained": "half"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 5, "x": 900, "trained": "half"}],
			[{"enemy": "midboss", "boss": "saucer_scout", "health": 260}],
			[{"enemy": "dasher", "formation": "line", "count": 5, "health": 5, "entry": "swoop", "trained": "half"},
			 {"enemy": "turret", "formation": "line", "count": 2, "health": 11, "x": 1190}],
			[{"enemy": "shield", "formation": "arc", "count": 7, "health": 6, "entry": "march", "trained": "half"},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 6, "x": 1180}],
			[{"enemy": "splitter", "formation": "pincer", "count": 4, "health": 6, "x": 1050, "entry": "split", "trained": "all"},
			 {"enemy": "weaver", "formation": "line", "count": 4, "health": 5, "x": 880, "trained": "half"}],
			[{"enemy": "grunt", "formation": "stagger", "columns": 4, "rows": 4, "health": 6, "x": 1080, "entry": "swoop", "from": "bottom"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 7, "x": 1180, "trained": "half"}],
			[{"enemy": "turret", "formation": "line", "count": 3, "health": 11, "x": 1190},
			 {"enemy": "dasher", "formation": "line", "count": 3, "health": 5, "trained": "half"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 5, "x": 950, "trained": "half"}],
		],
	},
	{
		"title": "FROSTWHISKER",
		"theme": "ice",
		"twist": "black_ice",   # PlanetTwists: switches on at wave 3
		"planet": "Frostwhisker, the ice planet",
		"planet_color": Color(0.6, 0.85, 1.0),
		"track": "level7",
		"boss_track": "boss7",
		"boss": "frostbite",
		"par_seconds": 116.0,
		"story": "On icy Frostwhisker, Captain Frostbite blocks the road\nto Sho's mountain. Keep your paws warm!",
		"waves": [
			[{"enemy": "shield", "formation": "grid", "columns": 3, "rows": 3, "health": 6, "trained": "half"}],
			[{"enemy": "weaver", "formation": "line", "count": 4, "health": 5, "x": 1100, "trained": "half"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 7, "x": 1180, "trained": "half"}],
			[{"enemy": "turret", "formation": "line", "count": 3, "health": 11, "x": 1190},
			 {"enemy": "grunt", "formation": "ring", "count": 12, "health": 6, "x": 1080}],
			[{"enemy": "dasher", "formation": "line", "count": 5, "health": 5, "entry": "split", "trained": "half"},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 6, "x": 1180, "trained": "half"}],
			[{"enemy": "midboss", "boss": "royal_guard", "health": 320}],
			[{"enemy": "splitter", "formation": "sine", "count": 4, "health": 6, "x": 1100, "entry": "march", "trained": "half"},
			 {"enemy": "shield", "formation": "column", "count": 3, "health": 6, "x": 860, "trained": "half"}],
			[{"enemy": "gunner", "formation": "v", "count": 7, "health": 7, "entry": "spiral", "trained": "half"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 5, "x": 900, "trained": "half"}],
			[{"enemy": "bomber", "formation": "column", "count": 3, "health": 6, "x": 1180, "trained": "all"},
			 {"enemy": "grunt", "formation": "stagger", "columns": 4, "rows": 4, "health": 6, "x": 1080, "entry": "swoop"}],
			[{"enemy": "turret", "formation": "line", "count": 2, "health": 12, "x": 1190},
			 {"enemy": "splitter", "formation": "arc", "count": 3, "health": 6, "x": 1100, "entry": "march", "trained": "half"},
			 {"enemy": "dasher", "formation": "line", "count": 2, "health": 5, "trained": "half"}],
			[{"enemy": "shield", "formation": "ring", "count": 8, "health": 7, "x": 1110, "radius": 85, "volleys": 2, "entry": "split", "trained": "half"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 7, "x": 1180, "trained": "half"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 5, "x": 880, "trained": "half"}],
		],
	},
	{
		"title": "MOUNT FLEXMORE",
		"theme": "summit",
		"twist": "winds",   # PlanetTwists: switches on at wave 3
		"planet": "Mount Flexmore, Sho's summit",
		"planet_color": Color(1.0, 0.6, 0.3),
		"track": "level8",
		"boss_track": "boss8",
		"boss": "sho_max",
		"par_seconds": 118.0,
		"story": "The summit of Mount Flexmore. Sho, at MAXIMUM FLEX,\nholds the Star of Pisitania. This is it!",
		"waves": [
			[{"enemy": "grunt", "formation": "stagger", "columns": 4, "rows": 4, "health": 7},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 5, "x": 840}],   # (no headbands: the hardest opening for beginners as it is)
			[{"enemy": "splitter", "formation": "arc", "count": 3, "health": 7, "x": 1060, "trained": "all"},
			 {"enemy": "turret", "formation": "line", "count": 3, "health": 12, "x": 1190}],
			[{"enemy": "dasher", "formation": "line", "count": 5, "health": 6, "trained": "all"},
			 {"enemy": "bomber", "formation": "column", "count": 3, "health": 7, "x": 1180, "trained": "all"}],
			[{"enemy": "shield", "formation": "v", "count": 7, "health": 7, "entry": "swoop", "trained": "half"},
			 {"enemy": "gunner", "formation": "column", "count": 3, "health": 8, "x": 1180, "trained": "half"}],
			[{"enemy": "midboss", "boss": "royal_guard", "health": 380}],
			[{"enemy": "weaver", "formation": "sine", "count": 6, "health": 6, "x": 1100, "entry": "spiral", "trained": "all"},
			 {"enemy": "splitter", "formation": "column", "count": 3, "health": 7, "x": 1180, "trained": "all"}],
			[{"enemy": "gunner", "formation": "ring", "count": 8, "health": 8, "entry": "swoop", "trained": "half"},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 7, "x": 880, "trained": "all"}],
			[{"enemy": "turret", "formation": "line", "count": 3, "health": 12, "x": 1190},
			 {"enemy": "dasher", "formation": "line", "count": 4, "health": 6, "entry": "split", "trained": "all"},
			 {"enemy": "shield", "formation": "column", "count": 3, "health": 7, "x": 950, "trained": "all"}],
			[{"enemy": "grunt", "formation": "arc", "count": 7, "health": 7, "entry": "swoop", "from": "bottom"},
			 {"enemy": "splitter", "formation": "column", "count": 4, "health": 7, "x": 1180, "trained": "all"},
			 {"enemy": "weaver", "formation": "line", "count": 3, "health": 6, "x": 880, "trained": "half"}],
			[{"enemy": "gunner", "formation": "v", "count": 5, "health": 8, "x": 1100, "entry": "spiral", "trained": "half"},
			 {"enemy": "turret", "formation": "line", "count": 2, "health": 12, "x": 1190},
			 {"enemy": "bomber", "formation": "column", "count": 2, "health": 7, "x": 950, "trained": "all"}],
		],
	},
]

const BOSS_SCRIPTS = {
	"sho": preload("res://scenes/enemies/bosses/sho.gd"),
	"tanky_jr": preload("res://scenes/enemies/bosses/tanky_jr.gd"),
	"saucer_scout": preload("res://scenes/enemies/bosses/saucer_scout.gd"),
	"royal_guard": preload("res://scenes/enemies/bosses/royal_guard.gd"),
	"big_cheese": preload("res://scenes/enemies/bosses/big_cheese.gd"),
	"dj_squeak": preload("res://scenes/enemies/bosses/dj_squeak.gd"),
	"frostbite": preload("res://scenes/enemies/bosses/frostbite.gd"),
	"sho_max": preload("res://scenes/enemies/bosses/sho_max.gd"),
	"tank": preload("res://scenes/enemies/bosses/mecha_tank.gd"),
	"mothership": preload("res://scenes/enemies/bosses/mothership.gd"),
	"rat_king": preload("res://scenes/enemies/bosses/rat_king.gd"),
}
const BOSS_SLOT = Vector2(1060, 360)

const SPACING = Vector2(86, 74)   # playtest 2: the cute mice are rounder
# backlog 0.C shapes
const DIAMOND_COLUMN = 0.65   # x SPACING.x between diamond columns (size 4 tip at x 844)
const SINE_STEP = 64.0        # px between sine mice
const SINE_PHASE = 1.2        # radians per mouse, centred on the middle mouse
const SINE_AMPLITUDE = 150.0
const ARC_RADIUS = 240.0
const ARC_SPREAD = 0.9        # radians either side of straight left
const PINCER_Y = 210.0        # rows at mid-screen +/- this
const DEFAULT_RIGHT_X = 1180.0
const SPAWN_X = 1380.0
# The demo (export feature "demo", the Web preset) is world 1. That preset leaves the other planets'
# music out (exclude_filter in export_presets.cfg): change both together, _demo_music_tests compares them.
# The whole game for the browser is the preset "Web full game": don't make it by editing Web.
const DEMO_COUNT = 4


# The level data being played: in a ZOOMIES RUN each planet has only the waves drawn for it.
static func current(index: int) -> Dictionary:
	return Game.run.level() if Game.run else LEVELS[clampi(index, 0, count() - 1)]


static func count() -> int:
	return LEVELS.size()


# How many planets this build lets you play. A save can have more unlocked than that: clearing the
# demo's last planet unlocks planet 5 for the full game.
static func playable_count() -> int:
	return DEMO_COUNT if Game.is_demo() else count()


# Slot positions for a group, in screen coordinates.
static func formation_slots(group: Dictionary) -> Array:
	var right = group.get("x", DEFAULT_RIGHT_X)
	var mid_y = Game.SCREEN.get_center().y
	var slots = []
	if group.enemy == "midboss":
		return [BOSS_SLOT]
	match group.formation:
		"grid":
			var rows = group.rows
			var top = mid_y - (rows - 1) * SPACING.y / 2.0
			for column in group.columns:
				for row in rows:
					slots.append(Vector2(right - column * SPACING.x, top + row * SPACING.y))
		"column":
			var n = group.count
			var gap = min(SPACING.y * 1.6, 460.0 / max(n - 1, 1))
			for i in n:
				slots.append(Vector2(right, mid_y + (i - (n - 1) / 2.0) * gap))
		"v":
			# arrow pointing left: apex in front, arms trailing up-right and down-right
			var n = group.count
			var apex = Vector2(right - (n / 2) * 60.0, mid_y)
			slots.append(apex)
			for i in range(1, n):
				var arm = (i + 1) / 2
				var side = -1 if i % 2 == 1 else 1
				slots.append(apex + Vector2(arm * 60.0, side * arm * 62.0))
		"line":
			var n = group.count
			for i in n:
				slots.append(Vector2(right, 110 + (i + 0.5) * (500.0 / n)))
		"stagger":
			# a grid whose every other column sits half a row lower (brickwork)
			var rows = group.rows
			var top = mid_y - (rows - 1) * SPACING.y / 2.0
			for column in group.columns:
				var shift = SPACING.y * 0.5 * (column % 2) - SPACING.y * 0.25
				for row in rows:
					slots.append(Vector2(right - column * SPACING.x, top + row * SPACING.y + shift))
		"ring":
			# a hollow ring; the radius grows with the count so the mice never touch
			var n = group.count
			var r = group.get("radius", ring_radius(n))
			var center = Vector2(right - r, mid_y)
			for i in n:
				slots.append(center + Vector2.from_angle(-PI / 2.0 + i * TAU / n) * r)
		"diamond":
			# size k -> k*k mice in columns 1, 2 .. k .. 2, 1, the point aimed at the cat
			var k = group.size
			for column in 2 * k - 1:
				var h = k - absi(column - (k - 1))
				for j in h:
					slots.append(Vector2(right - column * SPACING.x * DIAMOND_COLUMN, mid_y + (j - (h - 1) / 2.0) * SPACING.y))
		"sine":
			# a snake reaching towards the cat
			var n = group.count
			for i in n:
				slots.append(Vector2(right - i * SINE_STEP, mid_y + sin((i - (n - 1) / 2.0) * SINE_PHASE) * SINE_AMPLITUDE))
		"arc":
			# a crescent bulging towards the cat (centre off to the right)
			var n = group.count
			for i in n:
				var a = PI - ARC_SPREAD + (2.0 * ARC_SPREAD) * (i / float(max(n - 1, 1)))
				slots.append(Vector2(right, mid_y) + Vector2.from_angle(a) * ARC_RADIUS)
		"pincer":
			# two rows hugging the top and bottom; the middle lane is open (crossfire)
			var n = group.count
			for i in n:
				var side = -1 if i % 2 == 0 else 1
				slots.append(Vector2(right - (i / 2) * SPACING.x, mid_y + side * PINCER_Y))
	return slots


# Default ring radius: grows with the count so the mice never touch.
static func ring_radius(n: int) -> float:
	return clampf(n * 80.0 / TAU, 90.0, 210.0)


# Number of mice a group spawns (a mid-boss counts as 1).
static func group_size(group: Dictionary) -> int:
	if group.enemy == "midboss":
		return 1
	return formation_slots(group).size()


# The shape a player sees in a wave: the formation of its biggest group (ties: the first listed;
# a stagger counts as a grid). Backlog 0.C rule: no planet repeats a wave shape two waves running.
static func wave_shape(wave: Array) -> String:
	var best = {}
	for group in wave:
		if group.enemy == "midboss":
			return "midboss"
		if best.is_empty() or group_size(group) > group_size(best):
			best = group
	return "grid" if best.formation == "stagger" else best.formation


# Mid-boss group (playtest 7 content): {"enemy": "midboss", "boss": "tank", "name": "...",
# "health": 140, "card": "Card name", "seconds": 25, "weak": "laser"} - a boss script with one
# spell card and less health, flying in mid-level.
static func create_midboss(group: Dictionary) -> Boss:
	var boss = BOSS_SCRIPTS[group.boss].new()
	boss.is_midboss = true
	# dedicated mid-boss scripts bring their own name, health and 2 cards; a group may override
	if group.has("name"):
		boss.boss_name = group.name
	if group.has("health"):
		boss.max_health = group.health
	if group.has("card"):
		boss.cards = [{"name": group.card, "share": 1.0, "seconds": group.get("seconds", 25.0), "armored": false, "weak": group.get("weak", "")}]
	boss.slot_position = BOSS_SLOT
	boss.position = Vector2(SPAWN_X + 80, BOSS_SLOT.y)
	return boss


# Instantiates the enemies of one group (not yet added to the tree).
static func create_group(group: Dictionary, volley_rate: float = 1.0) -> Array:
	if group.enemy == "midboss":
		return [create_midboss(group)]
	var enemies = []
	var slots = formation_slots(group)
	var entry = group.get("entry", "")
	var clock = {}   # FormationMoves: one beat clock for the whole group
	for i in slots.size():
		var enemy = ENEMY_SCENES[group.enemy].instantiate()
		enemy.slot_position = slots[i]
		if entry == "":
			enemy.position = Vector2(SPAWN_X + (i % 4) * 40.0, slots[i].y)
		else:
			FormationEntries.setup(enemy, entry, slots[i], i, group.get("from", "top") == "bottom")
		enemy.max_health = group.health
		FormationMoves.setup(enemy, group, slots[i], i, slots.size(), clock)   # live rings, snakes, pincers
		if enemy is Grunt:
			# grid/stagger: one column fires per bar; other formations: "volleys" turns (default thirds)
			var columns = group.get("columns", 3)
			if group.formation == "grid" or group.formation == "stagger":
				enemy.fire_slot = i / group.rows
				enemy.fire_slots = int(round(columns / volley_rate))
			else:
				var volleys = group.get("volleys", 3)
				enemy.fire_slot = i % volleys
				enemy.fire_slots = int(round(volleys / volley_rate))
		enemies.append(enemy)
	MouseTricks.train_group(group, enemies)
	if entry != "":
		FormationEntries.sync_group(enemies)   # the group lands together, on a beat
	return enemies


# The level's boss, flying in from the right to BOSS_SLOT (not yet added to the tree).
static func create_boss(level_index: int) -> Boss:
	var boss = BOSS_SCRIPTS[LEVELS[level_index].boss].new()
	boss.slot_position = BOSS_SLOT
	boss.position = Vector2(SPAWN_X + 80, BOSS_SLOT.y)
	return boss


# Level-clear rank (mastery goal for skilled players). par_seconds is the median fighting time of the
# speedrunner bot (backlog 35); measure it again when the waves, the bosses or the music's speed change:
# tools/montecarlo.py prints a "Ranks" table with it. Accuracy decides the rank, the time only rules out dawdling.
#   S: within 2x par, 70% PERFECT taps, no game over on this level
#   A: within 3.5x par, 50% PERFECT, no game over. Not looser: held fire isn't judged, and one PERFECT tap
#      with the rest held (100%!) took 3.8-5.5x par
#   B: no game over;  C: cleared after a game over, or with help (RELAXED) on at any point
const RANK_TIME = {"S": 2.0, "A": 3.5}
const RANK_PERFECT = {"S": 70, "A": 50}   # percent


static func rank(seconds: float, par: float, perfect_percent: int, had_game_over: bool) -> String:
	if had_game_over:
		return "C"
	for r in ["S", "A"]:
		if _rank_time_ok(r, seconds, par) and perfect_percent >= RANK_PERFECT[r]:
			return r
	return "B"


# What the next rank up still asks for, one thing at a time: the time only once the taps are good enough,
# or it would say "rush". "" at S, and at C (main.gd: it depends on why).
static func rank_tip(current: String, seconds: float, par: float, perfect_percent: int) -> String:
	if not current in ["A", "B"]:
		return ""
	var next: String = "S" if current == "A" else "A"
	if perfect_percent < RANK_PERFECT[next]:
		return "FOR RANK %s: %d%% PERFECT taps (right on the beat)" % [next, RANK_PERFECT[next]]
	var limit: int = rank_seconds(next, par)
	return "FOR RANK %s: %d:%02d or faster" % [next, limit / 60, limit % 60]


# The slowest time for a rank, in whole seconds.
static func rank_seconds(r: String, par: float) -> int:
	return int(par * RANK_TIME[r])


# Compares the whole seconds the clear card shows, so "4:33" is never too slow for "4:33".
static func _rank_time_ok(r: String, seconds: float, par: float) -> bool:
	return int(seconds) <= rank_seconds(r, par)
