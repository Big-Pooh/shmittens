# Backlog for the automated loop
The loop takes the **top open item** each run. The owner can reorder, edit, add or delete items at any time (edit on `main`).
Status: `open` · `in PR #n` · `done (PR #n)` · `rejected (reason)` · `owner-only` (the loop skips these).

Driving verdict (owner, v0.12 playtest, 6/10): **"the gameplay doesn't change and the mice never get stronger."**
Phase 18 added elite mice, interludes and pink poofs. The items below push further on variety and escalation first.

## 0. Balance and formations (owner, human playtest 2026-11-29) — do these first
S. `done (PR #16, merged 2026-12-08 by the loop, not yet released)` **Beat sync** (owner priority, web playtest 2026-12-07: "I still find a desync between the beat and shooting"). A steady song clock steered to the music's playback position (no mix-buffer jitter, no drift, no freeze or beat burst after a stall or hidden tab), EARLY/LATE from the judged click, no dropped shot sounds, and "Tune the beat" tap-to-calibrate (after the tutorial and in title Settings). Details in AUDIT_LOG phase 29. **Owner: re-test on the web after the next release** (steps in PR #16).
A. `done (PR #3, merged 2026-11-29, not yet released)` **Spells are not a screen-clear.** The tester abused spells to wipe the screen: every cast calls `GestureInput.cancel_bullets(CANCEL_TO_CHEESE)` (`scenes/gestures/gesture_input.gd`), which erases EVERY enemy bullet and turns up to 6 into cheese, which refills charges. Fix: a cast erases only the bullets inside its own area (circle radius, line width, shield bubble, zigzag path) and no longer converts bullets into cheese; only the CATNIP BOMB (X) clears the screen. Check that spells still feel worth casting (damage, weakness x2) and re-tune the charge economy so a cast never pays for itself. Run the `game-balance` agent before and after.
B. `done (PR #3, merged 2026-11-29, not yet released)` **Weapons are too powerful.** Measure time-to-kill per weapon (Spread, Laser, Fish) at gun levels 1/3/5 against every mouse type and planet, including companions, overdrive and the mech (`game-balance` agent). Bring the outliers down so a wave gets to attack before it dies, and no weapon is best everywhere. Bosses only if the numbers say so.
C. `done (PR #4, merged 2026-12-01, not yet released)` **Formation diversity.** Most waves are grid / column / V / line. Add new formation shapes and entries to `Levels.formation_slots` (for example circle/ring, sine wave, diamond, pincer from top and bottom, staggered rows, swoop-in arc, spiral entry, split-and-converge) and re-mix the wave lists so no planet repeats the same shape two waves running. Absorbs item 3 below.
Owner playtest 2026-11-30 (formations build): four new items, F to I. The owner left their priority and design to the agents. The senior-game-designer placed them (reasoning in PR #5):
- F and G come first because they are the first five minutes and repeated complaints.
- "Overall balance" (I) merges into D, to be measured after G changes the beginner curve.
- Themed boss patterns (H) come last: it is presentation work, and it adds bullets before balance is settled.

F. `done (PR #5, merged 2026-12-01, not yet released)` **The combo survives your spell** (owner playtest 2026-11-30: "spell drawing feels punishing because casting a spell makes you lose your combo"). The v0.12 grace was 1.2 real seconds (under 2 beats at 92 BPM), and a hit while drawing zeroed the combo.
   - Count the grace in beats, ending once the player is back on the beat.
   - A hit mid-spell halves the combo instead of zeroing it.
   - Protected misses must not look like a lost combo.
   - Track the causes of combo breaks so the next session shows which one dominates.
G. `done (PR #6, merged 2026-12-04, not yet released)` **Rhythm on-ramp** (owner playtest 2026-11-30: "the rhythm part is too unforgiving and too quick; it does not ease players into it"). This item may touch the GOOD window (the owner named the timing windows). PERFECT stays 0.05 s.
   - GOOD window by planet: P1 0.14 s, P2 0.12 s, P3+ 0.10 s (assist keeps 0.14).
   - A 4-beat "3-2-1-GO" count-in on the beat bar before wave 1 of each planet.
   - P1 waves 1–4 use only grid, column and V. Set-piece entries from wave 6 on P1. Assembly twist from wave 5 on P1.
   - Tutorial step 2 asks for 4 on-beat hits in a row.
   - No BPM change: that is the owner's music call.
   - Effort M.
D1. `done (PR #7, merged 2026-12-04, not yet released)` **Yarn count (first slice of D, the economy re-check).** Yarn no longer needs 32 on-beat hits in a row: on-beat hits (one per beat) fill a count, an off-beat tap takes 4 off (once per beat), nothing counts in safe phases, deaths don't touch it. Batteries and FEVER stay on the combo. Also: bot playthroughs now record average gun level and yarn/battery/FEVER counts per planet.
   - **Finding (PR #7):** the hypothesis "non-experts fight at gun level 1-2" was wrong for the average bot: boss and mid-boss yarn already put it at gun 3.6-3.9 from P2. The count lifts it about +0.3-0.6; level length doesn't move, because mouse HP grows 15% per gun level. The noob bot sits at gun 1.2-1.5 because game overs reset the gun, and its extra time is dying and replaying, not killing speed (game-balance panel: at the same gun level its damage per second matches the average bot's).
   - The count only pays above about 80% on-beat. If a real player at 70-80% never sees the bar grow, try `YARN_MISS_COST` 3 (75%).
D2. `done (PR #8, merged 2026-12-04, not yet released)` **Beginner walls, second slice of D.** Bot runs now record seconds, deaths and game overs per wave and boss (a "death map" in the montecarlo report). Fixed from it: Drainia wave 2 ring 16 → 12 (the noob's worst wave, 3.5 → 2.1 deaths a run); assisted spell cards keep normal timers (was 1.25x); a timed-out card says "TIME UP - YOU SURVIVED THE CARD!" instead of "CARD FAILED"; the assisted cast puff is 240 px after a game over (RELAXED alone keeps 190). Noob P4 boss 3.1 → 1.9 deaths, P4 cleared 87% → 100%. Details in AUDIT_LOG phase 25.
D3. `done (PR #9, merged 2026-12-05, not yet released)` **More help in waves after a game over, third slice of D.** `ASSIST_SHOT_SLOWDOWN` 0.12 → 0.18 per level, capped at 0.45, and assist × Second Wind never below half speed (`SHOT_SPEED_FLOOR`). The retry banner says what the help is. Bot runs now record how boss cards end (captured / broken / timed out) and whether each boss was beaten or outlasted. Details in AUDIT_LOG phase 26.
   - **Finding:** in the bot runs, the noob wave game overs **did not move** (P3 1.5 → 1.5, P4 1.4 → 1.5 at `--runs 8`). The bot's dodging is not limited by reaction time, so it can't tell whether slower shots help a human. The owner's playtest decides; to revert, set the constant back to 0.12.
   - **Finding (new stats, main build):** bosses are mostly **outlasted, not beaten**. The noob timed out 100% of boss cards on P1-P4 and beat 0 bosses. The average bot timed out 93% / 87% / 80% / 48% / 95% / 95% / 87% of cards on P1-P7. Only the speedrunner captures cards. Captures, spell-shatter and mech parts from captures are never seen by most players.
D4. `done (PR #10, merged 2026-12-07, not yet released)` **Bosses you can beat, fourth slice of D.** On NORMAL, planet bosses keep 55-80% of their scripted health (`health_scale` per boss, from the measured bar-emptied share). Assisted spells take at least 8% of a boss's health. The timeout line says how to beat a card, and "BOSS OUTLASTED!" shows on the last card. Bot stats record how much of a timed-out card's bar was emptied. The average bot now beats the P1/P2/P5/P6 bosses in 0.75/0.88/0.62/0.88 of runs (was 0/0.12/0/0.12). Details in AUDIT_LOG phase 27.
   - **Not met:** the noob still times out 100% of cards on P1-P4 (it empties 21-39% of a bar). Reviewers: no health cut can fix that; see D5.
D5a. `done (PR #14, merged 2026-12-07, not yet released)` **The P7 wall, first slice of D5.** Bot runs now record deaths per boss card. Snowfall (Frostbite's first card) was the one outlier on today's main (slower music, PR #12): 2.5 deaths a minute for the average bot and 4.0 for the noob, against at most 1.3 / 1.5 on any other card. On NORMAL story its rows slant less (0.25 → 0.15) and the slant turns slowly, so the lanes between the orbs stop jumping every bar. Average bot: Snowfall 2.0 → 0.6 deaths a run (1.1 a minute), P7 boss beaten 0.50 → 0.75 of runs. The bot runs' time cap is 60 minutes (was 40): the "P7 wall" of PR #10 was partly the cap. Details in AUDIT_LOG phase 28.
   - Tried and dropped in the same PR: Snowfall 11 → 9 columns. The panel measured it as small (17% less of each row covered) and found it often narrows the safe hole, because `curtain()` cuts a fixed 150 px gap.
   - P7 mid-boss health 320 → 270: not done, the deaths are not there.
   - Not measured for the noob: on the branch run it reached the P7 boss for 0.2 min a run (cap), so whether Snowfall got easier for it is unknown.
D5b. `done (PR #17, merged 2026-12-09 by the loop; tooling only, nothing to release)` **The boss lab, tooling slice of D5.** `montecarlo.py --planet N [--boss] [--gun G] --personas noob,average --runs 30` plays one planet or one boss many times (a boss attempt takes about 10 s). Every enemy shot and beam is named by what fired it (`frostbite.curtain`, `gunner`, `grunt.ram`, `dasher.beam`), and a Killers table shows deaths by name and place. Details and the first lab results in AUDIT_LOG phase 30.
   - **Finding (lab, cold start, noob gun 2 / average gun 5, no charges):** the noob times out 100% of cards at all 8 bosses and empties 19-31% of a bar. Snowfall is still the wall for the noob: `frostbite.curtain` 6.7 deaths a run, card 1 at 5.1 a minute (30 runs), against at most 2.9 a minute on any other card. `staff_note` (the melody as bullets, shared by every boss) is the noob's top killer at 6 of 8 bosses (1.3-2.6 a run) and the average's at 5.
   - **Caveat (game-balance, designer):** the lab is a cold start. In full games the noob usually reaches a boss already assisted and with the early guardian, and the average brings charges, so lab noob deaths per minute at bosses are 2-5x the full-game figure. Treat lab noob numbers as an upper bound until D5c. The bot rolls "noticed?" once per volley and parks level with the boss, so staff notes (1-2 bullets per volley, many volleys) may rank high partly because of the model.
D5c. `done (PR #18)` **Lab fidelity, tooling slice of D5.** Bot runs are repeatable per seed (gameplay timers on the simulated clock; before, they ran ~100x too long in bot runs). `--boss` focus runs start from the state each persona really arrives with (`FOCUS_ARRIVAL`, measured: the noob arrives at gun 1 with assist 0-2 and the early guardian on); deaths per 100 volleys and by assist; lab summaries with standard errors; bot-model switches `notebar` / `offaxis`. Results in AUDIT_LOG phase 31.
   - **Finding:** from the arrival state, Snowfall (`frostbite.curtain`) is still the one boss wall: noob 3.57 deaths a run (7.5 per 100 volleys), all with assist on. Staff notes are the top per-run killer in 11 of 16 persona×planet cells but kill only 0.2-1.3 per 100 volleys; they fly in a ±105 px band around the boss's row, and at DJ Squeak a cat 150 px off that row is almost never hit (noob 1.70 → 0.07 deaths a run).
D5. `open` **Next slices of D: the noob at bosses and in waves** (order set by the PR #18 panel):
   1. **Curtains, assist only (S).** In `curtain()`, when `Game.assist > 0`, `columns = max(dense(columns) - Game.assist, 7)` (NORMAL first attempts unchanged). Measure with the arrival lab, same seeds, main vs branch: `--planet 7 --boss --runs 30` and `--planet 4 --boss --runs 30`. Targets: noob P7 curtain deaths at most 2.0 a run (was 3.57), P7 game overs at most 0.6 (was 0.97), noob P4 `sho.curtain` at most 0.8 (was 1.30); average unassisted results unchanged within 2 standard errors. If card 1 stays above 2.5 deaths a minute, hold `gap_x` for a 4-bar phrase when assisted. Optionally fold in `aimed()` relief (`count = max(count - 2, 1)` when assisted; at most ~0.5 deaths a run on one planet, game-balance).
   2. **Back to waves: the noob reaches every boss at gun 1** (designer, PR #18). Game overs reset the gun, so it empties only 19-31% of a card's bar, and no boss tuning fixes that; its time and deaths are in waves (5-6 wave deaths a run on P3/P4/P7, 7-11 minutes a planet). Smallest lever: a game over costs at most 1 gun level, never below 2 from P2. Measure with full runs (`--runs 8`). It is a feel change: say so in the PR under "Decisions for you".
   3. **Staff notes: readability and the safe row (into H).** Teach the habit rather than cut numbers: faint stave lines marking the ±105 px band during a card, a tint and stem on each note, a one-time tip the first time a note hits you ("Music notes fly straight left - step out of the boss's row"); with assist fire only on-beat notes. DJ Squeak's safe row: shift the stave centre per phrase (±60 px every 2 bars) so the band moves with the music (game-balance). Session stat: share of boss time the cat spends within 60 px of the boss's row, so the owner's next session shows whether people park there. The bot's two bounds are the default model and `offaxis`.
   4. **Lab follow-ups (S, tooling):** an `--arrival sample` mode (seed k starts from recorded arrival k mod n; medians from 10 runs hide cliffs such as noob P4 assist 1.5); record Second Wind, bomb used and guardian charge at arrival; a full-report warning when the arrival table drifts by more than 0.5 from `FOCUS_ARRIVAL`; re-measure `FOCUS_ARRIVAL` after any change to waves, assist or the economy.
   - (Now step 1 above.) Assist doesn't thin curtains or pincers (game-balance, PR #14): `arc()` drops `Game.assist` shots, `curtain()` and `pincer()` only widen the gap. Try `columns = max(dense(columns) - Game.assist, 7)` when assisted.
   - Snowfall readability (first-time player, PR #14): the safe hole is not marked and moves every bar; on NORMAL show faint ghost snowflakes where the skipped orbs would be, or hold `gap_x` for a 4-bar phrase (rhythm). A one-time tip at P7 that only the dot on the cat counts (the hitbox is only taught in the tutorial).
   - With the 60-minute cap the noob reaches P7. Its worst cards after Snowfall: P4 Sho card 2 (1.5 deaths a minute), P2 Mothership card 2 (1.2).
   - Rhythm (PR #14): Snowfall's safe-hole position follows `sin(bar * 0.6)` from the song start, not 4-bar phrases; in bridge bars drop the beat-2 curtain.
   - **Owner decision (PR #17, still open):** the noob empties 19-31% of each card and beats no boss; health cuts can't close that. Is "BOSS OUTLASTED" an acceptable win for beginners, or must they beat bosses? If they must, the shatter window below is the lever.
   - Noob at bosses (designer): a 2-beat "shatter window": when an assisted card times out with 35% or more of its bar emptied, a spell cast in the next 2 beats beats the card (no capture). The alternative is to put the noob's next slice into waves, where its time goes (7-12 min a planet, 10 deaths on P4).
   - Mid-bosses were not scaled. On P3/P4 they now need more damage per second than the planet boss (4.3 vs 4.2, 5.0 vs 4.3 hp/s). Check them against the same bar-emptied stat.
   - S rank: `level_seconds` includes boss time and `par_seconds` wasn't retuned, so S rank got a little easier (QA). Re-set par, or leave it as is.
   - `done (PR #14)` Stats: add a bar-emptied average over all cards, not only timed-out ones (designer).
   - Rhythm polish (PR #10 rhythm review):
     - end timed-out cards on the next bar line, and start each card's first attack on a downbeat;
     - the Mothership beam isn't in `enemy_shots`, so it survives a card's end and can fire into the next card's intro;
     - `take_skill_damage` applies the floor after the on-beat bonus, so an on-beat spell gives an assisted player nothing extra at bosses. Fix: scale the floor by 1.5 when empowered;
     - bar-gated signature attacks count bars from the song start, not the card start.
D. `open` **Beginner bosses and overall balance, after the on-ramp (G).** Absorbs I below. Slices so far: D1 (economy), D2 (walls), D3 (assisted shot speed, boss-ending stats). D4 (bosses you can beat), D5a (P7 Snowfall), D5b (the boss lab) and D5c (lab fidelity) are done; D5 step 1 (curtains, assist only) is next. **Older notes (panels of PR #7 and #8):**
   - The noob's game overs happen in **waves**, not at bosses (`--runs 8` death map, PR #8): P3 w8 (2.5 deaths a run), P4 w6/w3/w1 (1.6-2.2), P3 w1/w4. `ASSIST_SHOT_SLOWDOWN` 0.18 was tried in D3 (PR #9) and did not move the bot's wave game overs.
   - Other wave levers from the PR #9 panel: at assist 3, shooters that fire every bar fire every other bar, as turrets and bombers already do (rhythm); assist 3 adds little beyond speed, so give grunts one more volley turn (`fire_slots + 1`) there (game-balance).
   - P5 wave 1 is also a 16-mouse ring (health 5): game-balance suggests `volleys` 4 → 6 rather than a smaller ring (keeps the set piece, fewer shots per bar). Only if P5 w1 stays above 1 death a run. PR #9 at `--runs 8`: 0.4 on main, 1.0 on the branch, so it's noise around the line. Measure again.
   - Retry readability (first-time player, PR #9): the retry banner is hidden by `wave_started` about one bar after a retry (`RETRY_INTRO_BARS` 1, `hud.hide_message`), and on a boss retry "WARNING!" replaces it, so the help text is barely seen. Hold it for a bar, or show a small "ASSIST n" chip that stays up. The game-over screen could say "R - try again from here (with help)".
   - Not done in D2, on purpose: `ASSIST_HEALTH_CUT` 0.20 (the noob times out every card anyway, so health barely matters to it) and a gun-level floor on retries (Fish is the default and `FISH_COUNT[2] == FISH_COUNT[1]`, so floor 2 is a no-op at bosses and +15% mouse HP in waves; it depends on the Fish decision in E).
   - Track timeouts vs kills per boss for assisted players (designer, PR #8): if beginners mostly outlast bosses they never meet capture and spell-shatter.
   - Musical polish (rhythm, PR #8): end a timed-out card on the next bar line, and make card lengths whole numbers of bars.
   - Use `--runs 8`: two runs of the same build differed by a whole planet for the noob at `--runs 4`.
   - The pace ranges in `tools/montecarlo.py` are out of date (even the speedrunner takes 108-150 s a planet against 25-90 s); re-set them rather than chase them.
   - Run the `game-balance` agent to chart deaths per minute by planet against the persona targets in `docs/KPI.md` (aim: a rising sawtooth), and fix the outliers:
     - the P4 (Sho) and P7 boss walls for the noob bot;
     - P1 front-loading;
     - P3 leaning on shield mice and P2 on dashers.
   - For bosses, try smallest first: a bigger assisted cast puff (done in D2), cheaper spells only when assisted. Average and speedrunner numbers must not move. (Longer assisted card timers were reversed in D2: they kept a beginner under fire longer.)
   - Ask the owner in the PR what felt unbalanced to him.
   - **Re-baseline first (found in PR #5).** Since v0.12 the bot playthroughs had an almost unbreakable combo. The 1.2 s cast grace ran on the wall clock, and bot runs are sped up ~100x, so each cast froze the combo for about 2 minutes of game time. The average bot's longest combo was 716.
     - With a game-time clock, on the same seeds (`--runs 4`):
       - the average bot no longer finishes inside the 40-minute cap (4/4 → 0/4; it stalls around P7), with 1.5 → 14 deaths per run and longest combos of about 35;
       - the noob bot goes from 3/4 → 0/4 finished, with 13 → 29 deaths per run;
       - casts per run halve, because batteries (every 24 combo, PR #3) now rarely come.
     - The PR #3 economy (batteries and fever every 24, yarn every 32) was tuned on the inflated combos. Re-check it first, and use the PR #5 numbers as the baseline.
   - **After G (found in PR #6's reviewer panel):**
     - Re-baseline P1/P2 on the G build: the wider GOOD window there also widens the empowered spell release and the on-beat grazes that pay cheese.
     - The game-balance agent estimates batteries/FEVER drop about 4x from P1 (0.14 s) to P3 (0.10 s) for the average persona. If the bots or the owner feel a cliff at P3, try `PLANET_GOOD_WINDOW = [0.13, 0.12, 0.11]` (`scripts/autoload/conductor.gd`).
     - Check P1 wave 5 (the assembly line's first wave, 12-mouse ring + 2 gunners) as the front-loading spike.
     - Double-tap combo farming: two taps about 120 ms apart around one beat both count, so +2 combo per beat. It is much easier with the 0.14 s window. The fix (one combo step per beat) is the owner's click-rate decision in E.
I. `merged into 0.D` **Overall balance** (owner playtest 2026-11-30: "the game feels unbalanced"). The decisions in E probably explain part of it; ask the owner to settle them first.
H. `open` **Boss bullet patterns that fit each boss** (owner playtest 2026-11-30: "the DJ boss fires musical-note patterns, the ice boss fires icicles"). Two PRs, M each. Keep bullets per bar and hitbox radii the same as now, so balance does not move.
   - H1, new bullet kinds made with `tools/gen_*.py`: NOTE (DJ Squeak), ICICLE (Captain Frostbite), CHEESE WEDGE (The Big Cheese, The Cheese Saucer), GEAR (the Tankys), COIN/CROWN (King Ratbert, Royal Guard), DUMBBELL (Sho).
   - H2, one signature pattern per boss, each replacing an existing pattern:
     - DJ Squeak: notes riding a staff, jumping an octave on the snare;
     - Captain Frostbite: icicles fall faster and faster, then shatter into 3 on the downbeat;
     - a rolling cheese wheel that sheds wedges;
     - dumbbells spinning in pairs.
   - Staff-note readability and DJ Squeak's safe row (D5 step 3, PR #18 panel) belong here: DJ Squeak's notes already are the themed pattern.
E. `owner-only` decisions from PR #3: click-rate limit (input change), whether card ends keep clearing the screen, Fish buff (`FISH_DAMAGE` 0.35 -> 0.5).
   - PR #7 (game-balance): Fish at gun levels 2 and 4 is a net nerf (`FISH_COUNT` adds no fish there while mice gain 15% health). Part of the Fish decision.
   - PR #7 (game-balance, designer): held fire is unjudged and free, while a click now costs combo and yarn when off the beat. An unsure beginner's best move may be to stop tapping and hold. Worth a session stat (held-fire seconds vs clicks per minute) before tuning further.
   - PR #6 adds a reason for the click-rate limit: with the wider GOOD window on P1/P2, a double tap around one beat gives +2 combo and extra damage. Suggested smallest fix: only one judged tap per beat grows the combo; extra taps on that beat count as held shots.

## 1. Variety and escalation (owner verdict)
1. `done (PR #2, merged 2026-11-29, not yet released)` **Planet twists:** give each of the 8 planets one signature rule change that appears from wave 3 (for example a current that drifts the cat on Drainia, double-time bars on Neon Nibble, slower icy bullets on Frostwhisker). Introduce each with a one-line banner. No changes to the controls or the beat windows.
2. `open` **Mice that learn:** each enemy type gets a tier-2 attack from world 2 (planets 5–8), for example gunners fire 3-shot bursts on the off-beat, dashers feint once. The difficulty curve must stay within the persona targets in `docs/KPI.md`.
3. `merged into 0.C` **Set-piece waves:** 4 Chicken-Invaders-style formation entries (swoop-in, spiral, marching line, split-and-converge) mixed into waves 4–10.
4. `open` **Mid-planet surprise events:** a rare bonus event per planet (cheese UFO to chase, a mouse heist that steals your combo until you catch it), about once per planet.
5. `open` **3 more interludes** (there are 3), so a full story run rarely repeats one.
6. `merged into 13` **Between-planet upgrade choice:** pick 1 of 3 small run perks after each boss (e.g. +1 companion shot, wider PERFECT sparkle radius, cheese magnet). Off in BULLET HELL mode.

## 2. Polish and tech
7. `open` **Localisation prep:** move inline texts to a CSV and use `tr()` (English only for now).
8. `open` **Session-stat review tool:** a script that summarises the owner's playtest session files into a short report the reviewers can read.
9. `open` **Pooled enemy bullets (MultiMesh)** only if a new pattern pushes BULLET HELL past 8 ms average in `tests/perf_test.gd`.
10. `open` **Check: medal stars after a checkpoint retry** (game-balance, PR #9, existing before it, not confirmed). `Game.set_level` seems to reset the hit and card counters on every retry, and `record_planet` doesn't look at assist. If so, losing at the boss on purpose and retrying from the boss with assisted shots earns "No hits" and "Capture every card" for the boss alone. Fix if confirmed: only record those stars for a run from wave 1 without assist (RELAXED's base level allowed).

11. `open` **Spread cracks beat armour per pellet** (game-balance, PR #10; existing before it). Each Spread pellet calls `take_hit` and cracks armour separately (`player_shot.gd`). At gun level 5, one close PERFECT click can break all 5 pips and stun the boss. Fix: crack armour once per `fire()`.
13. `open` **Beat-sync follow-ups** (reviewer panel, PR #16):
   - Held fire is triggered when the heard beat arrives, so its sound comes one SFX latency late (on the web, Sample mode, about 20-40 ms). Trigger it from `beat_position(song_time() + output_latency())` in `gun._process` for both halves of the beat (rhythm).
   - If the web `[beat sync]` console line shows a large correction in the first seconds, start the clock from the first audio reading instead of the mix-delay estimate (rhythm).
   - Calibration from the pause menu: un-pause only the music while the overlay is open (designer). A "hear your offset" check after calibrating: 4 bars with a soft click on the player's taps (rhythm).
   - Verify voice stealing in web Sample mode (`get_playback_position()` on SFX players may always be 0 there, so voice 0 is always the one reused). Harmless (designer, rhythm).
   - Owner decision: one offset for sound and visuals (now), or two.
12. `open` **Show the card's slice on the boss bar** (first-time player, PR #10): a 2 px tick at `card_floor`, so "empty the bar" means something you can see. The tip says "slice", the timeout line says "bar".

## 3. Long-term depth (owner, 2026-12-07): the streamlined 80/20 path toward a 5–10 h Early Access game
Owner goal: grow replay value through systems, not by making levels longer. Each item is the smallest version that proves the idea; bigger versions wait for sales data. Placed after sections 0–2 and the owner's beat-sync priority; the senior-game-designer may reorder within this section and must say why in the PR.
13. `open` **Run mode (MVP), absorbs item 6:** a ~30-minute run of 4 planets drawn from the existing 8 (seeded), using the existing waves and bosses. Between planets, pick 1 of 3 perks (start with about 8 small perks, e.g. +1 companion shot, cheese magnet, wider PERFECT sparkle). Off in BULLET HELL. No new art or music.
14. `open` **Cats as builds (MVP): one second playable cat.** First make cats data-driven (a cat = spell set + weapon + one passive), then add one cat that plays clearly differently, reusing existing sprites with a palette swap. More cats later become data, not code.
15. `open` **Mastery: daily seeded run + boss rush.** Daily run = run mode with a date seed and a local best score. Boss rush = the existing bosses back to back with a timer. Online leaderboards stay owner-only (they need Steam).
16. `open` **Player-made levels (foundation only):** move wave and boss-pattern definitions to a documented data format (JSON) that the game loads, with a loader that validates custom files from user:// and a test that round-trips the built-in levels. No editor UI and no Workshop yet.
17. `open` **Campaign worlds 3–4: design doc only.** One page per world: theme, planet twists, 1–2 new mice, boss idea, and the music/art it needs (a shopping list for commissions). Building them is owner-only until the budget is approved.

## Owner-only (the loop never does these)
- `owner-only` Steam Direct fee, "Coming Soon" page, Next Fest dates, press@ alias
- `owner-only` cold external playtests; trailer cut; macOS notarization and Windows signing
- `owner-only` every release (`tools/release.sh`)
- `owner-only` building worlds 3–4, commissioning music/art, online leaderboards and Steam Workshop (after Early Access sales data)
