# Musical Duel: backlog
The scheduled loop takes the top open item, alternating between the two lists (last kind: `LOG.md`). Reorder at any time. Done items move out of here and into `LOG.md`.

**What makes this game different (check every idea against it):** the mice's tune is the attack you dodge, the thing you have to learn, and then your own weapon. Dodging alone or playing back alone exists elsewhere; both halves have to matter.

## FIXES (ranked)
1. **You read the answer instead of remembering it.** In your turn the notes are already on the track, so nobody has to listen while dodging. Try: notes fade a little more on every planet, or a bonus for playing with them hidden. Keep CHILL as it is. Biggest lever for what makes the game different.
2. **A late tap can pick a power-up.** The cards come up a beat or two after your turn and take the first touch. Ignore touches for the first ~0.6 s.
3. **Three stars without dodging.** A cat that never moves but plays well is hit on every planet, yet still scrapes through planets 1-4 on its last heart, with 3 stars. Tie the third star to dodging, without taking stars from old saves.
4. **TINY CAT parked at the left edge** dodges 7 of 11 turns on planet 8, because slower bullets arrive after the turn. Slow them by 5%, not 15%; the same edge is too safe in RAPID FIRE.
5. **Nothing explains the power-ups you have:** a sock is TINY CAT, cheese is NINE LIVES. List icon, name and effect on the pause screen.
6. **A lost heart just turns grey:** let it flash white and shrink for half a second, so the eye finds the row.
7. **Attacks that ignore where the cat is:** walls and rain (planets 3, 6, 8) often leave their gap right on the cat, because the row maths of the gap (90) and the bullets (75) differ; ring and wave (planet 2) are not aimed. Put the gap one step away from the cat.
8. **EXPERT on Neon Nibble is the hardest planet** (average bot: 3 of 5 first tries, against 80-100% elsewhere), harder than the final boss.
9. **The daily jam is not the same for everybody:** difficulty changes hearts, timing and score. Show the difficulty with the score, or fix it to NORMAL.
10. **iPad (4:3):** the planet and the floor stop in a hard line below the picture, and menus are not dimmed there.
11. **Small text on phones:** version, tips and "beats a minute" and POWER SOLO are 15-23 px of 720. Nothing a player needs should be under 24.
12. **The last notes of a turn never reach the cat** (about the last 0.7 s; 15 of 48 on planet 6's boss). Idea from the rhythm review: let the aimed bullet land exactly 2 beats after its note, so you dodge the tune as an echo. (The boss's copy in CALL THE TUNE already stays open a beat longer for this.)
13. **The pink dot is pink among pink bullets.** Bigger, with a thicker white ring, and always visible in step 3 of the lesson.
14. **Tapping every drum beat, without listening, still gets stars** (NORMAL: 2-3 on six planets, measured before stray taps counted against the stars; CHILL: 3 taps a second gets 2-3 on planet 6). Third star: also a share of PERFECTs, or tunes with fewer notes on the beat (goes well with fix 1).
15. **200 ms late (Bluetooth) on planet 6 is never tuned in:** late taps are matched to the next note (measured, 60 turns). When a turn has as many taps as notes, pair them in order.
16. **A held note is lost when the finger bounces on it** (20 ms up, down again). Ignore a release within 80 ms of the press.
17. **Mashing the POWER SOLO** hits all six rings. Let a tap between rings cost the next one.
18. **A masher needs 4-6 minutes for planets 1-4.** After three turns out of breath in a row, a big, friendly "tap ONCE" tip.
19. **Text that is timed before a tune can come a bar early** (LAST CHORUS!, RAPID FIRE!): `_phrase` may move the start after the text was planned. `_own_intro` shows how: call `_soon()` first.
20. **LISTEN! and BACKWARDS! come 0.4 beat late:** `_phrase` plans them for `b0 - 0.5` but only runs at `b0 - 0.12`, so their pop-in is lost too.
21. **"STANDING OVATION! +1000" covers the cat's and the boss's faces.** Higher or smaller.
22. **The boss's verdict after CALL THE TUNE** can hide the first BOOM of his next tune.
23. **Frostbite's weak spot is the narrowest** (3 of 218 calls make him flop; the others 7-50) and Sho Max's the fastest (an average bot manages it half the time at 122 bpm). Watch for it in playtests; don't drop Frostbite's "skip one", or steady tapping makes 5 of 7 bosses flop.
24. **Steady tapping at about 5 a second makes Sho (planet 4) flop in CALL THE TUNE** (measured: 3 of 4 times; it was the same before). Idea: a tap that missed its circle costs the flop.

## NEW CONTENT (ranked, each one leaves the game complete)
1. **He knows that you know:** once a boss has flopped, his example and the glowing circles go away and only the short label stays; flooring him without help earns a medal on the map. Now the glow does some of the thinking. Small.
2. **Side B swaps the weak spots:** every boss has another boss's weak spot (`trip` in `worlds.gd`) and only his brag gives it away. Goes with gossip: he laughs at the tune that felled the boss before him ("Heard that one!").
3. **Your tune, his twist:** in the last chorus Frostbite freezes your own tune (play it by heart), Sho Max turns it back to front, Ratbert slips a fake into it.
4. **Sho's mixtape:** the tune called on every planet is kept, and the final boss plays them back as a medley; the ENCORE is your tune.
5. **Echo mouse:** plays your last answer back at you as bullets, so your own rhythm is what you dodge. Brings the idea to the waves, planet 1 and the jam.
6. **Duet mouse (Drainia on):** two mice sing one tune in turns, high and low; the bullets come from two sides.
7. **Gig modifiers for cleared planets:** FASTER, ONE HEART, NOTES HIDDEN; each gives a medal on the map.
8. **Planet 9, the Moon of Cheese:** a new song in 3/4, a waltz, and a boss who drops the third beat.
9. **Power-up FREESTYLE:** extra taps on the beat, between the notes, count as small hits instead of mistakes.
10. **Tail swipe:** a bullet that passes very close on the beat charges the POWER SOLO.
11. **Hats that do something small:** headphones make the mice's notes louder, the crown shows the next pitch.
12. **Song book:** listen to the tunes of beaten bosses and tap along, no bullets.
13. **Weekly boss:** one boss with a new set of tunes each week, the same for everybody.
14. **Tune code:** your called tune as a short code; a friend types it in, dodges it and plays it back.
15. **Greed pays:** every copied note you dodge makes the next trip hurt more, so a longer set-up means more bullets and a bigger fall. Now one five-note call gets the heart and the trips without a choice.
