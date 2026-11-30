# Backlog for the automated loop
The loop takes the **top open item** each run. The owner can reorder, edit, add or delete items at any time (edit on `main`).
Status: `open` · `in PR #n` · `done (PR #n)` · `rejected (reason)` · `owner-only` (the loop skips these).

Driving verdict (owner, v0.12 playtest, 6/10): **"the gameplay doesn't change and the mice never get stronger."**
Phase 18 added elite mice, interludes and pink poofs. The items below push further on variety and escalation first.

## 0. Balance and formations (owner, human playtest 2026-11-29) — do these first
A. `done (PR #3, merged 2026-11-29, not yet released)` **Spells are not a screen-clear.** The tester abused spells to wipe the screen: every cast calls `GestureInput.cancel_bullets(CANCEL_TO_CHEESE)` (`scenes/gestures/gesture_input.gd`), which erases EVERY enemy bullet and turns up to 6 into cheese, which refills charges. Fix: a cast erases only the bullets inside its own area (circle radius, line width, shield bubble, zigzag path) and no longer converts bullets into cheese; only the CATNIP BOMB (X) clears the screen. Check that spells still feel worth casting (damage, weakness x2) and re-tune the charge economy so a cast never pays for itself. Run the `game-balance` agent before and after.
B. `done (PR #3, merged 2026-11-29, not yet released)` **Weapons are too powerful.** Measure time-to-kill per weapon (Spread, Laser, Fish) at gun levels 1/3/5 against every mouse type and planet, including companions, overdrive and the mech (`game-balance` agent). Bring the outliers down so a wave gets to attack before it dies, and no weapon is best everywhere. Bosses only if the numbers say so.
C. `in PR #4` **Formation diversity.** Most waves are grid / column / V / line. Add new formation shapes and entries to `Levels.formation_slots` (for example circle/ring, sine wave, diamond, pincer from top and bottom, staggered rows, swoop-in arc, spiral entry, split-and-converge) and re-mix the wave lists so no planet repeats the same shape two waves running. Absorbs item 3 below.
D. `open` **Beginner bosses after the balance pass.** Without the screen-clear the noob bot stalls at the planet 4 (Sho) and planet 7 bosses (PR #3 Results: 25% finish). Wait for a human beginner playtest if the owner has one; otherwise try, smallest first: a bigger assisted cast puff during bosses, longer card timers when assisted, cheaper spells only when assisted. Average and speedrunner numbers must not move.
E. `owner-only` decisions from PR #3: click-rate limit (input change), whether card ends keep clearing the screen, Fish buff (`FISH_DAMAGE` 0.35 -> 0.5).

## 1. Variety and escalation (owner verdict)
1. `done (PR #2, merged 2026-11-29, not yet released)` **Planet twists:** give each of the 8 planets one signature rule change that appears from wave 3 (for example a current that drifts the cat on Drainia, double-time bars on Neon Nibble, slower icy bullets on Frostwhisker). Introduce each with a one-line banner. No changes to the controls or the beat windows.
2. `open` **Mice that learn:** each enemy type gets a tier-2 attack from world 2 (planets 5–8), for example gunners fire 3-shot bursts on the off-beat, dashers feint once. The difficulty curve must stay within the persona targets in `docs/KPI.md`.
3. `merged into 0.C` **Set-piece waves:** 4 Chicken-Invaders-style formation entries (swoop-in, spiral, marching line, split-and-converge) mixed into waves 4–10.
4. `open` **Mid-planet surprise events:** a rare bonus event per planet (cheese UFO to chase, a mouse heist that steals your combo until you catch it), about once per planet.
5. `open` **3 more interludes** (there are 3), so a full story run rarely repeats one.
6. `open` **Between-planet upgrade choice:** pick 1 of 3 small run perks after each boss (e.g. +1 companion shot, wider PERFECT sparkle radius, cheese magnet). Off in BULLET HELL mode.

## 2. Polish and tech
7. `open` **Localisation prep:** move inline texts to a CSV and use `tr()` (English only for now).
8. `open` **Session-stat review tool:** a script that summarises the owner's playtest session files into a short report the reviewers can read.
9. `open` **Pooled enemy bullets (MultiMesh)** only if a new pattern pushes BULLET HELL past 8 ms average in `tests/perf_test.gd`.

## Owner-only (the loop never does these)
- `owner-only` Steam Direct fee, "Coming Soon" page, Next Fest dates, press@ alias
- `owner-only` cold external playtests; trailer cut; macOS notarization and Windows signing
- `owner-only` every release (`tools/release.sh`)
