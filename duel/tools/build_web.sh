#!/usr/bin/env bash
# Builds Musical Duel for the web into the folder $1 (made if missing).
#   GODOT=... duel/tools/build_web.sh OUT [ENGINE]
# ENGINE: a folder with index.js, index.wasm, index.html and the audio worklets of a web build made by
# the SAME Godot version (default: the published duel, branch gh-pages, folder duel/), so the 1 GB of
# export templates isn't needed. The shooter's project files are not touched.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT="$(mkdir -p "$1" && cd "$1" && pwd)"
WORK="$(mktemp -d)"
[ -f duel/audio/p8_drop.wav ] && [ -f duel/audio/trip.wav ] && [ -f duel/audio/giant.wav ] || python3 duel/tools/gen_music.py
tar -c --exclude=.git --exclude=montecarlo --exclude=marketing --exclude=docs --exclude=demos --exclude=tests --exclude=Audio/Music . | tar -x -C "$WORK"
python3 - "$WORK" <<'PY'
import re, sys
p = sys.argv[1] + "/project.godot"; s = open(p).read()
s = re.sub(r'run/main_scene=.*', 'run/main_scene="res://duel/game.tscn"', s)
s = re.sub(r'config/name=.*', 'config/name="Shmittens Musical Duel"', s)
s = s.replace('window/stretch/aspect="keep"', 'window/stretch/aspect="expand"')
open(p, "w").write(s)
PY
"$GODOT" --headless --path "$WORK" --import >/dev/null 2>&1 || true
"$GODOT" --headless --path "$WORK" --export-pack Web "$OUT/index.pck" 2>&1 | grep -E "ERROR|savepack: end" || true
[ -s "$OUT/index.pck" ] || { echo "no pack was made"; exit 1; }
if [ $# -gt 1 ]; then cp "$2"/index.* "$WORK/" 2>/dev/null; else mkdir -p "$WORK/e" && git archive origin/gh-pages duel | tar -x -C "$WORK/e" && cp "$WORK"/e/duel/index.* "$WORK/"; fi
for f in index.js index.wasm index.audio.worklet.js index.audio.position.worklet.js index.icon.png index.apple-touch-icon.png index.png index.html; do cp "$WORK/$f" "$OUT/"; done
python3 - "$OUT" duel/tools/web_head.html <<'PY'
import os, re, sys
out = sys.argv[1]; p = out + "/index.html"; s = open(p).read()
s = re.sub(r'"index.pck":\d+', '"index.pck":%d' % os.path.getsize(out + "/index.pck"), s)
s = re.sub(r"<title>.*?</title>", "<title>Shmittens! Musical Duel</title>", s)
s = re.sub(r"<script>\n// Sound on phones\..*?</script>\n?", "", s, flags=re.S)   # an older copy, from the engine folder
s = s.replace("</title>", "</title>\n" + open(sys.argv[2]).read(), 1)
assert s.count("audioSession") >= 1 and s.count("createDynamicsCompressor") == 1
s = s.replace("background-color: #242424;", "background-color: #0b0816;")
open(p, "w").write(s)
PY
ls -la "$OUT"
