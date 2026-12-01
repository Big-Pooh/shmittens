# Automation log
One line per scheduled run: date · backlog item · outcome · PR · tests · notes.

- 2026-11-27 · setup · loop, backlog, guardrails and reviewer agents added · automation/setup PR · 354 passed · first run due Tue 2026-12-01
- 2026-11-29 · planet twists (item 1) · built, 5-reviewer panel, fixes applied; owner merged · PR #2 · 391 passed · first loop run (followed this branch's docs; #1 unmerged)
- 2026-11-29 · owner request · `game-balance` reviewer agent added; backlog items 0.A–0.C from the owner's human playtest (spell screen-clear exploit, weapon power, formation diversity) · PR #1 · — · —
- 2026-11-29 · balance pass (0.A + 0.B, owner request, owner pre-approved merge) · spells not a screen-clear, economy and weapons toned down, 6-agent panel incl. game-balance · PR #3 merged · 398 passed · noob bot now stalls at bosses 4/7 -> item 0.D
- 2026-11-30 · formation diversity (0.C, absorbs 3) · 6 shapes, 4 set-piece entries, all 8 planets re-mixed (counts, HP and shots/bar unchanged); 6-agent panel, fixes applied (swoop sign bug, volley density, beat-locked landing) · PR #4 (stacked on main; no open loop PR) · 417 passed · noob wave deaths 4.5 -> 6.4/run, still under target; shape behaviours left as a decision
- 2026-12-01 · combo survives spells (new 0.F, owner playtest 2026-11-30) · beat-counted cast grace (4–5 beats or 2 on-beat hits), hit mid-spell halves the combo, KEPT feedback, no tap exploit; owner playtest items added as 0.F/0.G/0.H/0.I (I merged into 0.D); 6-agent panel, fixes applied · PR #5 (stacked on PR #4) · 448 passed · found that bot runs since v0.12 had a near-permanent combo (wall-clock grace at ~100x); honest numbers: average bot 0/4 finish (stalls at P7) → re-baseline in 0.D
