# Musical Duel: backlog
The scheduled loop takes the top open item, alternating between the two lists (last kind: `LOG.md`). Reorder at any time. Done items move out of here and into `LOG.md`.

**What makes this game different (check every idea against it):** the mice's tune is the attack you dodge, the thing you have to learn, and then your own weapon. Dodging alone or playing back alone exists elsewhere; both halves have to matter.

## FIXES (ranked)
1. **A lost heart just turns grey:** let it flash white and shrink for half a second, so the eye finds the row.
2. **The Saucer's wave (planet 2) is aimed at nobody:** three bullets from fixed heights. (Walls and rain are aimed since 2026-12-31.)
3. **EXPERT on Neon Nibble is the hardest planet** (average bot: 3 of 5 first tries, against 80-100% elsewhere), harder than the final boss. Walls that lead a moving cat may have made it a little harder still (36 bot runs each: 81% won before, 75% after, within the noise). If players complain: no lead for walls on EXPERT.
4. **The daily jam is not the same for everybody:** difficulty changes hearts, timing and score. Show the difficulty with the score, or fix it to NORMAL.
5. **iPad (4:3):** the planet and the floor stop in a hard line below the picture, and menus are not dimmed there.
6. **Small text on phones:** version, tips and "beats a minute" and POWER SOLO are 15-23 px of 720. Nothing a player needs should be under 24.
7. **The last notes of a turn never reach the cat** (about the last 0.7 s; 15 of 48 on planet 6's boss). Idea from the rhythm review: let the aimed bullet land exactly 2 beats after its note, so you dodge the tune as an echo. (The boss's copy in CALL THE TUNE already stays open a beat longer for this.) More visible now: these bullets line up as yours, although you never had to dodge them. And a tune whose last bullets come too late is easier to dodge for the third star.
8. **The pink dot is pink among pink bullets.** Bigger, with a thicker white ring, and always visible in step 3 of the lesson.
9. **Tapping every drum beat, without listening, still gets stars** (NORMAL: 2-3 on six planets, measured before stray taps counted against the stars; CHILL: 3 taps a second gets 2-3 on planet 6). Third star: also a share of PERFECTs, or tunes with fewer notes on the beat (goes well with FROM MEMORY).
10. **200 ms late (Bluetooth) on planet 6 is never tuned in:** late taps are matched to the next note (measured, 60 turns). When a turn has as many taps as notes, pair them in order.
11. **A held note is lost when the finger bounces on it** (20 ms up, down again). Ignore a release within 80 ms of the press.
12. **Mashing the POWER SOLO** hits all six rings. Let a tap between rings cost the next one.
13. **A masher needs 4-6 minutes for planets 1-4.** After three turns out of breath in a row, a big, friendly "tap ONCE" tip.
14. **Text that is timed before a tune can come a bar early** (LAST CHORUS!, RAPID FIRE!): `_phrase` may move the start after the text was planned. `_own_intro` shows how: call `_soon()` first.
15. **LISTEN! and BACKWARDS! come 0.4 beat late:** `_phrase` plans them for `b0 - 0.5` but only runs at `b0 - 0.12`, so their pop-in is lost too.
16. **"STANDING OVATION! +1000" covers the cat's and the boss's faces.** Higher or smaller.
17. **The boss's verdict after CALL THE TUNE** can hide the first BOOM of his next tune.
18. **Frostbite's weak spot is the narrowest** (3 of 218 calls make him flop; the others 7-50) and Sho Max's the fastest (an average bot manages it half the time at 122 bpm). Watch for it in playtests; don't drop Frostbite's "skip one", or steady tapping makes 5 of 7 bosses flop.
19. **Steady tapping at about 5 a second makes Sho (planet 4) flop in CALL THE TUNE** (measured: 3 of 4 times; it was the same before). Idea: a tap that missed its circle costs the flop.
20. **FROM MEMORY can still be read off the bar:** his pink notes stay up for his whole turn. Let each one fade a beat after it is sung, so the ear does the work. First see how players take the melting circles.
21. **FROM MEMORY is guessed, not measured:** the bots forget a share we made up (`ear` in `bots.py`). Ask real players how much they forget, and whether remembering gets them hit more; then tune `MELT`.
22. **Only bosses ask you to remember:** with the mice and in the jam the circles stay, because a mouse whose note was forgotten shoots again (or costs a heart). There a forgotten note would first have to be free.
23. **A gamepad can only take the first power-up:** A (and the space bar) always takes card 1. Left and right to choose, A to take.
24. **The power-up jingle is in G major in every song** and starts a tenth of a beat early: a sound in the song's key, on the beat (`at(..., true)`), maybe one soft note as each card lands. The picture of the card you took lands under the hearts anywhere in the beat: let it land on one (`ceilf(picked_at + 0.9)`, the same wait on average), with a soft `choir_5`; costs a few percent of the picks a bar.
25. **YOUR BULLETS NOW has no sound of its own:** one soft catch as they click into place, on the first beat of the count-in, in the song's key.
26. **Nothing in the fight says that dodging counts for a star**, only the results do. The first-time player would let the pop count ("DODGED! 5"), the balance review fears restarts. Maybe only at the power-ups: "So far: 4 of 5 tunes dodged".
27. **Lilac holes to leave alone (planet 1), mint circles to tap (planets 2-8):** the first call on planet 2 could say it once: "Glowing circles: TAP them!"
28. **The first boss who is called never brags:** his line only comes when he has not tripped in an earlier call. Under the WEAK SPOT! headline there may be room.
29. **SECOND CHANCE and blind tapping:** a steady 2 to 2.6 taps a second floors Tanky in 8 of 56 simulated calls, because the forgiven stray costs no note.
30. **Sweeping the left edge blindly still gets a third star now and then on planet 4** (balance review: 8 of 20 runs before the last changes; 38% of the tunes dodged after them, half are needed). 60% instead of half would close it: first measure what that costs honest players.
31. **The boss's copy in CALL THE TUNE never shoots ahead of the cat** (its notes have no number), yet it counts for the third star.
32. **"OW! -1 HEART" prints over the POWER SOLO label** when the cat is near the top left corner.
33. **Is the amber glow understood?** Bullets that aim ahead of the cat glow amber, and a line explains it twice. Nobody but bots has met them yet; a sound of their own could help the ear too.
34. **The boss can die in CALL THE TUNE before his last chorus,** so the cat's own tune is never played back (balance review, computed: 8 of 152 planet and power-up pairs on NORMAL, 14 with THE GIANT, mostly with CRESCENDO). Idea: when the call is long enough to learn, his copy leaves him 10% health. That ends "he fell over his own feet and lost" for such calls.
35. **Gold means a lot now:** PERFECT, THE GIANT, the streak, headlines. Before another gold reward, give one of them another colour.
36. **THE GIANT is unseen by people:** is the gold ring understood, is "Giant lost!" enough, how often do real players get one (bots: skilled 80%, average 50% of the turns)?
37. **In CALL THE TUNE every note you tap gets a gold star,** spot on or not, while gold means spot on everywhere else (and on the ECHO card). Mint for the others, but gold is also the colour of what trips him there.
38. **ECHO, BACKUP SINGERS and CRESCENDO do nothing against mice,** only the boss has health, and no card says so. Matters from planet 5 on, where the first card comes between the mice. Say it, or let them charge the POWER SOLO there.
39. **Does anybody look at the pause screen?** It lists what your power-ups do, and the cards say so. If players don't find it: the line again under the boss's name at DUEL!, or a tap on the icon.

## NEW CONTENT (ranked, each one leaves the game complete)
1. **The holes stay open:** in Tanky's last chorus the beats you left empty trip him again, if you leave them silent again: your silence is part of the weapon. In the bar where the cat hums it he flinches at every hole. Now the best call gives the thinnest last chorus (two notes).
2. **Catch the star:** one note of a tune comes as a harmless star. Fly into it and that note hits double, if you play it back. Must look nothing like the fake notes.
3. **Signature tune:** at the end of the lesson you tap three notes of your own; Tanky opens with them as his first attack, and later bosses quote it.
4. **Keep it:** hold the last note and THE GIANT is not thrown but carried into the next tune: it grows further, and one hit loses it. Skilled players get a giant in 4 of 5 turns; this makes it a decision.
5. **Side B swaps the weak spots:** every boss has another boss's weak spot (`trip` in `worlds.gd`) and only his brag gives it away. Goes with gossip: he laughs at the tune that felled the boss before him ("Heard that one!").
6. **Your tune, his twist:** in the last chorus Frostbite freezes your own tune (play it by heart), Sho Max turns it back to front, Ratbert slips a fake into it.
7. **Shelter in the rests:** a mouse that fires a wall on every beat, with a way through only where the tune rests: you dodge by knowing the silence.
8. **Sho's mixtape:** the tune called on every planet is kept, and the final boss plays them back as a medley; the ENCORE is your tune.
9. **Echo mouse:** plays your last answer back at you as bullets, so your own rhythm is what you dodge. Brings the idea to the waves, planet 1 and the jam.
10. **Duet mouse (Drainia on):** two mice sing one tune in turns, high and low; the bullets come from two sides.
11. **Gig modifiers for cleared planets:** FASTER, ONE HEART, NOTES HIDDEN; each gives a medal on the map.
12. **Planet 9, the Moon of Cheese:** a new song in 3/4, a waltz, and a boss who drops the third beat.
13. **Power-up FREESTYLE:** extra taps on the beat, between the notes, count as small hits instead of mistakes.
14. **Tail swipe:** a bullet that passes very close on the beat charges the POWER SOLO.
15. **Hats that do something small:** headphones make the mice's notes louder, the crown shows the next pitch.
16. **Song book:** listen to the tunes of beaten bosses and tap along, no bullets.
17. **Weekly boss:** one boss with a new set of tunes each week, the same for everybody.
18. **Tune code:** your called tune as a short code; a friend types it in, dodges it and plays it back.
19. **Greed pays:** every copied note you dodge makes the next trip hurt more, so a longer set-up means more bullets and a bigger fall. Now one five-note call gets the heart and the trips without a choice.
20. **Hats for LIGHTS OUT medals:** a nightcap at 3 medals, one more for the full set (`DuelSave.medals()`; hats now only know stars).
21. **Rematch:** straight to a cleared boss from the results or the map, for the medal, no stars. Now the whole planet has to be played again for one call in the dark.
22. **Rally:** in the last chorus the boss bats THE GIANT back on the beat; dodge it, then tap to return it.
23. **Cracked armour (Side B):** a boss's armour halves the damage until a giant breaks it, or falls off after three tunes.
24. **THE GIANT ends a drum fill:** a tom on every note that makes it grow, a step higher each time, in the song's key.
