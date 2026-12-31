# Smittens! ✰: progress

Resume a session by reading this file and `docs/PLAN.md` only. The full history is in `docs/AUDIT_LOG.md`.

## Status
| Day | Milestone | State |
|---|---|---|
| 1 | M0 setup + M1 core shooter | ✅ done |
| 2 | M2 rhythm | ✅ done |
| 3 | M3 gestures (playtest check-in after) | ✅ done (playtest still pending) |
| 4 | M4a enemies + levels (+ rhythm revision 1) | ✅ done |
| 5 | M4b bosses + screens | ✅ done |
| 6 | M5 polish (+ beat hints, perf/memory) | ✅ done |
| 7 | Tutorial (your addition) | ✅ done |
| 8 | Persona playthroughs, Monte Carlo, tuning | ✅ done, merged into `main` (2026-11-22) |
| 9 | Playtest 1 + GTM iterations 0-5 | ✅ merged into `main` (2026-11-22) |
| 10 | Playtest 2 (iteration 6) | ✅ on branch `feedback/playtest-2` |
| 11 | Playtest 3 (iteration 7) | ✅ on branch `feedback/playtest-2` |
| 12 | Playtest 4 (iteration 8): story, planets, Sho, modes, companions | ✅ on branch `feedback/playtest-2` |
| 13 | Playtest 5 (iteration 9): music-tied patterns, companion roles, bombs, card tutorial, mech, gags | ✅ on branch `feedback/playtest-2` |
| 14 | Playtest 6 (iteration 10): rarer mech, spell break, spread niche | ✅ on branch `feedback/playtest-2` |
| 15 | GTM programme: deploy pipeline (v0.10, v0.11), reviewer agents, mech redesign, meows, spell roles, 8 waves + mid-bosses + 2 enemies, GTM docs and marketing kit | ✅ public repo https://github.com/Big-Pooh/shmittens, dev branch `feedback/playtest-2`; next steps in `docs/ROADMAP_30D.md` |

## How to run
- Godot: `~/Desktop/Godot_v4.7.2.app` (the project needs 4.7.2).
- Play: open the project and press F5 (main scene: `scenes/main.tscn`).
- Tests: `~/Desktop/Godot_v4.7.2.app/Contents/MacOS/Godot --headless --path . -s tests/run_tests.gd`. It prints only failures plus a summary and exits non-zero on failure.
- Regenerate placeholder assets: `python3 tools/gen_art.py`, `python3 tools/gen_audio.py`. Symbols in texts (spell icons, stars, notes...): `python3 tools/gen_symbols.py` (needs `pip install fonttools`).

## Where things are
- **`scripts/autoload/game.gd`** (`Game`):
  - run state: score, lives, charges, cheese, gun level, wave;
  - physics layer constants;
  - `SCREEN` rect.
- **`scripts/menu_focus.gd`** (`MenuFocus`, a child of `Game`): keeps a button of the top menu selected for a gamepad and tracks the device in use. A new menu joins the group `overlay_menus` and has `menu_focus(asked)`.
- **`scripts/autoload/sfx.gd`** (`Sfx`): sound effects.
- **`scripts/autoload/conductor.gd`** (`Conductor`): music layers, beat clock (`scripts/beat_clock.gd`: wall clock steered to the music's position), `beat`/`bar` signals, `judge()`, offset, muffle. Tap-to-calibrate: `scenes/ui/beat_calibration.gd`.
- **`scenes/ui/beat_bar.gd`:** the rhythm guide in the HUD.
- **`scenes/gestures/`:**
  - `gesture_input.gd`: right-click drawing, slow motion, casting;
  - `gesture_recognizer.gd`: $1 for circle/triangle, straightness for lines, a structural check for zigzags;
  - `skills/`: shockwave, laser_beam, chain_lightning, shield.
- **`scenes/player/`:**
  - `shmitten.gd/.tscn`: the cat; movement is unchanged from the prototype;
  - `gun.gd`: aims at the mouse; click or hold to fire; streams = gun level;
  - `player_shot.gd`.
- **`scenes/enemies/`:**
  - `enemy_base.gd`: health, flash, drops, score;
  - `grunt.gd/.tscn`;
  - `enemy_shot.gd`.
- **`scenes/pickups/pickup.gd`:** cheese, battery and yarn.
- **`scenes/levels/`:**
  - `levels.gd`: all level/wave data and formations;
  - `level_runner.gd`: intro → waves on bars → clear → next level;
  - `starfield.gd`.
- **Export presets** (`export_presets.cfg`): `Web` is the demo (`Levels.DEMO_COUNT` planets, no music of the others), `Web full game` is everything in the browser. `_demo_music_tests` compares each with the songs it can play.
- **Bosses:** `scenes/enemies/bosses/` (base + tank, mothership, rat_king) and `enemy_beam.gd`.
- **Effects:** `scenes/levels/beat_fx.gd` (beat sparkles and edge glow); screen shake via `Game.shake()`, applied in `main.gd`.
- **Simulation:** `tests/persona_bot.gd`, `tests/playthrough.gd`, `tools/montecarlo.py`.
- **Tutorial:** `scenes/tutorial.gd` (runs in `main` when `Game.tutorial_mode`).
- **Screens:** `scenes/ui/title`, `pause_menu.gd`, `ending`; `scenes/levels/queen_cage.gd`.
- **Enemies:** `grunt`, `gunner`, `dasher`, `shield_mouse` (all extend `enemy_base.gd`; behaviour in `on_beat(n)` / `_behave(delta)`).
- **Design rules:** see "Revision 1" in `docs/PLAN.md`. Drops and enemy attacks are deterministic and rhythm-driven.
- **Formations and set-piece entries:** shapes in `Levels.formation_slots` (grid, stagger, column, v, line, ring, diamond, sine, arc, pincer); fly-in paths in `scripts/formation_entries.gd` (swoop, spiral, split, march), driven from `EnemyBase._physics_process`. After landing, `scripts/formation_moves.gd` keeps rings turning, snakes travelling and pincers closing (off-beat moves, one beat clock per group). `Levels.wave_shape` + tests keep each planet from repeating a shape two waves running.
- **Planet twists:** `scripts/planet_twists.gd` (one rule per planet from wave 3; constants, texts, helpers). State is in `Game.twist*`; `LevelRunner` switches it on and off; `scenes/levels/twist_fx.gd` draws the current/wind streaks.
- **Playable cats** (backlog 14): `scripts/cats.gd` (data: name, sheet, damage, unlock), `Game.cat` (the choice), `Game.cat_data()` / `cat_sheet()` (the one in play), `scenes/ui/cat_picker.gd` (title). ECHO's shadow: `scenes/player/shadow_cat.gd`, fired by `gun.gd` (`_leave_shadow`, `shadow_volley`); its shots have `PlayerShot.echo_of`. CROSSFIRE: `scripts/crossfire.gd` (the rules; `gun.gd` owns one, `PlayerShot` reports hits), `scenes/player/cross_mark.gd` (the pop on the next 8th), `gun.gd` `crossing()` (when the X shows). Sheets: `tools/gen_cats.py`. Bots: `cat=echo`, `model=cross` (flies up and down between beats), `tools/montecarlo.py --cat echo`.
- **Trained mice** (backlog 2): `scripts/mouse_tricks.gd` (who, headband, hints); the tricks are in `gunner.gd`, `dasher.gd`, `shield_mouse.gd`, `splitter.gd`, `weaver.gd` (`snake_shot.gd`) and `bomber.gd` (`lobbed_bomb.gd`; both extend `EnemyShot`, and `ahead()` tells the bots where they will be) (`trained`); wave groups say `"trained": "half"` or `"all"` in `levels.gd`.
- **Cheese courier** (backlog 4, "CHEESE DELIVERY!"): `scenes/enemies/cheese_courier.gd` (when: `visits()`, rules, hops); `LevelRunner` invites it and sends it off; `PlayerShot.tap` (the beat a shot was fired for) makes one beat one cheese. In group `visitors`, and in `enemies` only while it is there (all visitors' shared rules: `scenes/enemies/visitor.gd`). Bots chase it by persona (`chase` in `tests/persona_bot.gd`).
- **Combo thief** (backlog 4, "THE COMBO THIEF!"): `scenes/enemies/combo_thief.gd` (extends `Visitor`; when: `visits()`, the box, the run); `Game.steal_combo()`, `return_combo()`, `forget_stolen_combo()`, `combo_stolen` (HUD note, `music_layers()`). On trips he takes the courier's place on every second planet (`LevelRunner._next_wave`). Bots chase him but never step out of his ring.
- **Interludes** (story only, between planets; backlog 5): `scenes/levels/interlude.gd` (six scenes, their order in `KINDS`; a trip lasts `BEATS` = 28 beats, not 32), `interlude_target.gd` (how each target moves and pops). `_play_interlude` in the tests plays one through the level runner.
- **ZOOMIES RUN** (run mode): `scripts/zoomies_run.gd` (draw, treats, constants), `Game.run` (null in other modes), `scenes/ui/treat_pick.gd`, `run_summary.gd`, `run_route.gd`; the level runner waits in CLEARED for the pick. Treats marked `play` change a spell (in `scenes/gestures/skills/`, `live_wire.gd` is the new one) or the beat (`gun.gd` throws a `yarn_ball.gd`).
- **DAILY RUN:** `scripts/daily_run.gd` (`DailyRun` extends `ZoomiesRun`; everything comes from the date), `scenes/ui/daily_pick.gd`, `daily_summary.gd`, `day_strip.gd`. Days played in `Game.daily_log`, scores in `Game.best_scores` under `daily_<date>`; `Game.today_override` sets the date in tests. Bots: `tests/playthrough.gd -- average 7 normal daily=2026-12-29 [world1]`.
- **BOSS RUSH:** `scripts/boss_rush.gd` (`BossRush` extends `ZoomiesRun`, so it lives in `Game.run` too: check `Game.run is BossRush` where the two differ), `scenes/ui/rush_pick.gd`, `rush_summary.gd`; `LevelRunner.start_rush()` goes from boss to boss and runs the clock. Best splits in `Game.best_rushes`. Bots: `tests/playthrough.gd -- average 1 rush=4`.
- **`scenes/ui/`:**
  - `hud.gd`: built in code;
  - `crosshair.gd`: the sprite cursor, confined to the window. `aim_position()`: at the mouse, where a gamepad's stick aims (`Shmitten.aim_with_stick`, `Game.aim_on_screen`), or at the pen while the stick draws (`GestureInput.pen_start`).

## Current state
- **`main`:** includes the tooling and the 10 tuning commits, merged from `tuning/personas` (see `docs/KPI.md` and the audit log). Revert any single decision with `git revert <commit>`.
- **Branch `feedback/playtest-1`:** playtest fixes, music bosses, and the GTM-readiness iterations (panel: `python3 tools/panel.py`, about 100 s). All panel KPIs are met on two independent panels (`docs/GTM_READINESS.md`). The Steam uniqueness check is done (`docs/DIFFERENTIATION.md`). **Waiting for your review / merge of `feedback/playtest-1` into `main`.**
- **KPIs:** `python3 tools/montecarlo.py --runs 40` (about 1.5 min); the report is in `montecarlo/report.md`.
- **Open issues:** the beginner at the final boss (L3: 55% clear); the speedrunner L2 fun dip.

## How to check performance
`$GODOT --headless --fixed-fps 60 --path . -s tests/perf_test.gd` times the scripts and physics of a BULLET HELL boss fight (0.5 ms a frame; 1.9 ms with 600 more bullets).

With drawing:
`~/Desktop/Godot_v4.7.2.app/Contents/MacOS/Godot --path . -s tests/perf_benchmark.gd` (needs a window). Last result: 8.3 ms average, 9.7 ms worst frame, 42 MB, no leftover nodes.

## Known issues / notes
- **Playtest pending:** gesture recognition with real mouse strokes, slow-motion feel, rhythm windows and latency, skill balance.
- Placeholder art and sounds are generated. Replace any PNG/WAV under `Art/Generated/` or `Audio/` freely.
- The cat sheet's rows 1–4 are unused (waiting for you to say what those poses are for).
- The stale `movie_writer` path to an old "Game Prototypes" folder was dropped from `project.godot`.
- The test runner loads game classes at runtime on purpose (see the comment in `tests/run_tests.gd`).

## ACTIVE GOAL (2026-11-22): every senior-designer score ≥ 7, then ship
Branch `iterate/designer-7`. **Do not release or deploy Pages until the designer scores every category ≥ 7.** v0.11.0 stays live. Push commits for backup only.
Designer v0.11 scores: core loop 7, feel 7, onboarding 6, content 4, presentation 5, GTM 4.
**Now (2026-11-22, commit after 4fce754):** core 7, feel 7, onboarding 7 (conditional), content 6, presentation 7, GTM 5. The rest is blocked on the owner (Steam page) and real cold testers; see AUDIT_LOG Phase 16.

**Checklist** (✅ done · ⬜ to build · 👤 needs the owner or real players):
- **Onboarding**
  - ✅ tap-to-calibrate ("Tune the beat", 2 + 8 taps → `offset_ms`; offered after the tutorial and in title Settings). Listed as done earlier but not in the code until PR #16 (2026-12-08)
  - ✅ first-unlock tips: companions (planet 2), mech (planet 3), weakness icon
  - ✅ Ratopolis easing (turret health 6, shield mice −1)
  - ◐ beginner who never picks Relaxed: drop 4 / 22 / 18 / 26% (model floor: 22% quit per game over)
  - 👤 5 cold testers (4/5 finish the tutorial in ≤ 6 min, 4/5 cast every spell)
- **Content**
  - ✅ 3 unique mid-bosses (own sprites, 2 cards each, a new pattern)
  - ✅ 2 new enemy behaviours (splitter, beat-bomber)
  - ✅ planet ranks on the map + 3 challenges per planet (no-hit, all cards captured, all spells used)
  - ✅ average-persona story ≥ 10 min (9.8–10.0 after the refit to human data; 10 waves per planet; rank system)
  - 👤 3 cold testers ≥ 15 min
- **Presentation**
  - ✅ parallax backdrop per planet (2 layers + ambient effect)
  - ✅ a distinct lead melody per planet, with the boss sharing its motif
  - ✅ hit-pause 40–60 ms on phase breaks and Spell Break
  - ✅ animated portraits in speech bubbles
  - ◐ HUD overlap check (wave label fixed, at 720p capture); web performance not measured on a 2020 laptop
- **GTM**
  - ✅ capsule set + 6 screenshots + raw trailer footage (AVI)
  - ✅ in-game feedback link + bug-report path
  - ✅ demo-scope freeze flag
  - ✅ gamepad support (or "mouse required")
  - 👤 Steam page live
  - 👤 10+ cold playtests and survey
  - 👤 devlog + GIFs posted
  - 👤 ≥ 100 wishlists

## ACTIVE: GO-LIVE SPRINTS 1–7 (owner, 2026-11-22: "utmost speed, I only check at the end")
Branch `iterate/designer-7`. Commit and push after each sprint. **No release until the owner checks.**
Core loop is FROZEN: polish and content only.
- [x] **S1 Music:** 32-bar arranged tracks (intro, A, B, bridge, A′), boss tracks build; MusicPatterns follows the arrangement; QOA compression for size.
- [x] **S2 Animation:** 2-frame idle/blink on the beat for every mouse and boss (`*_b.png`), cute defeat poof, boss entrance bounce.
- [x] **S3 UI theme:** pastel rounded theme on the root window, menu hover/press sounds, styled panels.
- [x] **S4 Meta:** cat hats (unlocked by stars and cards) + wardrobe, local achievements with toasts (Steam-ready API), album/stats screen.
- [x] **S5 Settings:** key rebinding, colour-blind / high-contrast bullet palette.
- [x] **S6 World 2:** planets 5–8 (Cheddaria, Neon Nibble, Frostwhisker, Mount Flexmore) with 10 waves each, 4 bosses (Big Cheese, DJ Squeak, Captain Frostbite, Sho Maximum Flex), music, themes, story; map per world; the demo stops after world 1.
- [x] **S7 Tech:** Platform/achievement abstraction (Steamworks-ready), BULLET HELL performance stress test, release checklist doc.
