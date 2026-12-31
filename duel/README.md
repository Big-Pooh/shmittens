# Shmittens! Musical Duel
A game of its own, next to the shooter: the mice play a rhythm while you dodge their bullets, a 3-2-1, then you play it back.
YOUR BULLETS NOW: when the turn flips, one bullet of every volley you got past goes grey and lines up in front of the cat; every note you play turns its own to gold and throws it back at whoever shot it. The one that hit you is missing, the ones you don't play fall down.
THE GIANT: a tune of three notes or more dodged without a hit puts a gold ring around the last bullet; every note you play makes it grow, and the last note throws it: KA-BOOM! One miss or stray tap and it shrinks back. A boss who should be down stays up until it comes.
8 planets, each with its own song, boss and twist; power-ups; CALL THE TUNE (once per boss the cat goes first and the boss has to copy, and every boss trips on something else: the first one, Tanky, over the beats you leave empty; in the last chorus he has learned that tune and it comes back); a boss who has flopped turns the LIGHTS OUT the next time you play him: no hints, and flopping him in the dark wins a medal on the map; after a perfect turn the boss's next circles melt and his tune is played FROM MEMORY; a power solo; stars, hats, saves; Side B after the ending; an endless and a daily jam.
Every other note is shot AHEAD of a moving cat (amber glow), the rest right at it; hanging back at the edge buys no time. Not from planet 1's mice.
What your power-ups do is on the pause screen; the texts are in `worlds.gd` (`POWERS`), two lines of at most 270 px at 27 px, and must say what `has("...")` in `battle.gd` does.
Three stars are for both halves: 90% of the notes played, half of the tunes dodged without a hit (RAPID FIRE doesn't count), no knock-out.
Built for phones first (one thumb: drag to fly, tap to play), also mouse + keyboard and gamepad.

| File | What |
|---|---|
| `worlds.gd` | all content: planets, tunes (as strings), bosses, jokes, power-ups, hats; Side B and jam tune maker |
| `battle.gd` | one fight: turns, judging, bullets, boss, solo, lesson, jam, bots |
| `ui.gd` | everything drawn on top, and every menu |
| `game.gd` | screens, input, saves, settings |
| `song.gd` | the music and the clock (everything reads `beat()`) |
| `save.gd` | progress, `user://musical_duel.cfg` |
| `tools/gen_music.py` | makes the songs and the boss's stumble into `duel/audio/` (not in git: run it once) |
| `tools/build_web.sh` | the web build |
| `tools/bots.py` | bots (three players, one who never moves, two mashers, two who never look at the bullets) play every planet: the balance table |
| `tests/run.gd` | tests; `tests/shots.gd` takes real screenshots |

First time: `python3 duel/tools/gen_music.py` (numpy, scipy), then `$GODOT --headless --path . --import`.
Play: `$GODOT --path . res://duel/game.tscn` (add `-- --bot --planet=3` to watch a bot).
Test: `$GODOT --headless --fixed-fps 60 --path . -s duel/tests/run.gd` (must end "N passed, 0 failed").

It borrows the shooter's art, backdrops and sound effects, and the note sounds of `prototypes/duel` (the first prototype, kept as it was). The shooter doesn't use anything in here.
