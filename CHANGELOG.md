# Changelog
## Unreleased
- **Behind the scenes: sharper test bots.** The automated players now replay exactly the same game for the same seed, start their boss practice in the state players really reach each boss with (gun level, spells, lives, help after game overs), and show how often each attack actually hits per volley fired. Nothing changes in the game itself. It showed that Captain Frostbite's falling snow is still the one boss attack that stops beginners, and that the melody notes every boss fires mostly hit players who stay level with the boss.
- **Behind the scenes: a "boss lab" for the test bots.** The automated players can now replay one planet or one boss dozens of times in a few minutes, and every death is traced to the attack that caused it (for example Captain Frostbite's falling snow, or the melody notes every boss fires). Nothing changes in the game itself; it shows where beginners get stuck, so the next fixes can aim at those spots.
- **The beat and your shots stay together** (owner web playtest: "I still find a desync between the beat and shooting"):
  - the game's beat clock now follows the music itself: no tiny wobble from tap to tap, and no slow slide away from what you hear, especially in the browser;
  - a hidden browser tab now counts as a pause, and music that only starts on your first click is brought in line, so the beat never freezes and never fires a burst of beats;
  - EARLY/LATE always describes the same tap as the PERFECT/GOOD/MISS next to it;
  - in hectic fights a shot's sound is never dropped;
  - **Tune the beat** (Settings on the title screen, and offered once after the tutorial): listen and tap on the big drum 10 times, and the game sets your Beat offset to match your speakers or headphones.
- **Captain Frostbite's "Snowfall" is fairer** (owner playtest: "the game feels unbalanced"): on NORMAL, the falling snowballs slant less and change direction slowly, so the gaps between them stay put instead of jumping every bar. It was by far the deadliest boss attack in the bot playthroughs. HARD, BULLET HELL and Endless are unchanged.
- **Bosses you can beat** (owner playtest: "the game feels unbalanced"): on NORMAL, the eight planet bosses have 55-80% of their old health, depending on the boss. Before this, most players ran out every spell card's timer and never actually beat a boss. HARD, BULLET HELL, Endless and mid-bosses are unchanged.
  - after a game over, a spell takes at least 8% of a boss's health (was 5%);
  - when a card's timer runs out, the first few times the screen says how to win it: "TIME UP - SURVIVED. Empty the bar in time to beat it!". When the last card runs out it says "BOSS OUTLASTED!".
- **More help after a game over** (owner playtest: "the game feels unbalanced"):
  - each game over on a planet now slows enemy shots by 18% for the retry (was 12%), up to 45% after three; even with Second Wind on top, shots never drop below half speed. RELAXED, which always has one level of help, has shots 18% slower instead of 12%;
  - the retry banner says what the help is: "HELP ON: slower shots, +1 life, spells clear bullets near you".
- **Fewer beginner walls** (owner playtest: "the game feels unbalanced"):
  - Drainia's second wave is a ring of 12 mice instead of 16 (the same size as Mousetronica's rings);
  - after a game over, boss spell cards keep their normal timers instead of running 25% longer: running out a card's timer moves you on (and ends the boss on its last card), so the longer timers only kept you under fire longer;
  - when a card's timer runs out the screen says **"TIME UP - YOU SURVIVED THE CARD!"** instead of "CARD FAILED"; a card emptied after a hit or a bomb now says "NO CAPTURE";
  - after a game over, casting a spell blows away enemy bullets up to 240 px around you (was 190). RELAXED without a game over keeps 190.
- **Gun upgrades without a perfect streak** (owner playtest: "the game feels unbalanced"): yarn (+1 gun level) no longer needs 32 on-beat taps **in a row**.
  - every on-beat tap (one per beat) fills a thin pink bar under your gun level; a full bar (32 taps) is a yarn;
  - an off-beat tap unravels 4 (once per beat) instead of starting over; it flashes red so you see it. Getting hurt costs a gun level but no yarn, and misses while drawing a spell cost nothing;
  - nothing fills between planets or in interludes, and the bar dims at the top gun level;
  - batteries and FEVER still come from your combo, so spells aren't any cheaper. Players who never miss get yarn as before (a double tap counts once).
- **Rhythm on-ramp** (owner playtest: "the rhythm part is too unforgiving and too quick; it does not ease you in"):
  - on NORMAL, the GOOD timing window is wider on the first planets: ±140 ms on planet 1, ±120 ms on planet 2, then ±100 ms as before (PERFECT unchanged; HARD, BULLET HELL and Endless unchanged; RELAXED keeps ±140 ms);
  - every planet opens with a **3-2-1-GO count-in** in the beat bar's ring, and wave 1 arrives on the GO;
  - Mousetronica starts gentler: waves 1-4 are plain grids, Vs and columns flying straight in, the assembly line starts at wave 5 (with a smaller ring of mice) and the set-piece entries at wave 6;
  - tutorial step 2 asks for 4 on-beat taps **in a row**, says GOOD or PERFECT both count, gives a tip when you're off the beat, and settles for 3 in a row if you keep missing.
- **Planet twists:** from wave 3, every planet plays by its own rule, announced with a banner and shown under the wave counter.
  - Mousetronica: spare mice roll off the assembly line.
  - Drainia: a sewer current pushes you up and down.
  - Ratopolis: crowned mice twice as often.
  - Flexor: mice left alive too long FLEX and get tougher.
  - Cheddaria: bouncy bullets.
  - Neon Nibble: DOUBLE TIME bars where the mice shoot twice as fast.
  - Frostwhisker: bullets start slow, then skate fast.
  - Mount Flexmore: summit winds blow the bullets up and down.
- Bosses are unchanged. Twists switch off after two game overs on a planet.
- **New formations** (from the owner's playtest notes: most waves were grids, columns, Vs or lines):
  - six new shapes: rings, diamonds, snakes, crescents, brickwork rows and pincers that hug the top and bottom of the screen;
  - from wave 4, some waves fly in as set pieces: a swoop from above or below, a spiral, a split from top and bottom, or a single-file march;
  - no planet repeats a shape two waves running;
  - same number of mice, health and shots per bar as before, and mice always flash a warning before their first shot after a set-piece entry.
  - **live formations:** once in place, rings slowly turn, snakes slither and pincers bite closer to the middle lane on every 4-bar phrase.
- **Spells keep your combo** (owner playtest: "casting a spell makes you lose your combo"):
  - after drawing a spell, misses can't break your combo for about 4 beats, or until you're back on the beat (2 on-beat hits), instead of 1.2 seconds;
  - getting hit while drawing (or right after) halves your combo instead of resetting it; only the friends the smaller combo no longer earns fly off;
  - while your combo is protected it shows **KEPT**, and a miss shows as a grey "miss (kept)" instead of a red MISS;
  - a quick right-click tap doesn't count: only a real drawing attempt protects the combo.
- **Balance pass** (from a human playtest):
  - Spells no longer clear the whole screen. They only erase the bullets they touch, and only the bomb (X) clears everything.
  - The circle burst is smaller.
  - Spell charges cost 15 cheese (was 10).
  - Batteries come every 24 on-beat hits in a row (was 5), yarn every 32 (was 15) and FEVER every 24 (was 16).
  - The laser grows less with gun level, and off-beat clicks do a bit less damage.
  - In Relaxed mode, or after a game over, a spell also puffs away the bullets right around you.
  - Bosses no longer get tougher as your gun levels up.
  - The tutorial gives you a spell charge for popping the practice mice.

## 0.11.0 (in progress)
- Mech redesigned: PAWFRAME MK-IX (beam rifle + beam saber). Sparse, key-tuned meows (toggle in Settings).
- Spell roles: line slash 600 px; circle magnets cheese; zigzag breaks armour (x3 vs shield mice); boss cards show their weakness.
- Draw with the left button too (trackpads, browsers). Companions from planet 2, the mech from planet 3.
- BULLET HELL mode (renamed).

Full design history and the reasons behind each change: [`docs/AUDIT_LOG.md`](docs/AUDIT_LOG.md).

## 0.10.0 (first public build)
- Story of Pisitania and Sho; 4 planets (Mousetronica, Drainia, Ratopolis, Flexor) on a planet map.
- 4 bosses with bullet-hell spell cards (named attacks, timers, captures), beat armour and SPELL BREAK.
- Bullets pulse to the music; patterns follow the drums, the hi-hats and the melody.
- Drawn spells land where you draw them; snap assist; one bomb per planet.
- Weapons: Fish (homing), Laser (PERFECT = crit), Spread (point-blank, eats bullets).
- Companions Pip, Nori and Kiwi; Catnip Overdrive; the rare PAWFRAME MK-IX mech.
- Relaxed / Normal / Hard / Bullet Hell modes, Endless mode, tutorial with a spell-card practice boss.
- Gags, puns and a pet-able cat.
