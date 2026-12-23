# Musical Duel (early prototype)
Live: https://big-pooh.github.io/shmittens/duel/ (branch `gh-pages`, folder `duel/`). The main game does not use this folder.

- Run it: `$GODOT --path . res://prototypes/duel/duel.tscn` (add `-- --auto` for the autopilot, `-- --auto --tutorial` with the lessons).
- Phone test: copy `thumb_test.gd` to the project root and run `$GODOT --headless --fixed-fps 60 --path . -s thumb_test.gd`. It plays like a thumb that needs 0.35 s to stop steering and tap; first notes must be hit.
- Web export: main scene `res://prototypes/duel/duel.tscn`, and paste `web_head.html` into the export preset's "Head Include" (sound on iPhones).

**Recovered source (2026-12-23).** The original source was never pushed. These scripts and sounds were taken back out of the published web build: the code is complete but its comments are gone, and the sounds went through one lossy compression (QOA).
