#!/usr/bin/env python3
"""Bots play Musical Duel: GODOT=... python3 duel/tools/bots.py [--runs 4] [--planets 1-8] [--jam] [--level 1]

Three players: skilled, average, clumsy (timing spread, share of notes they skip, share of turns they
dodge at all), and "still", who plays well but never moves: it must get hurt on every planet and never win
three stars (dodged: the share of tunes without a hit, half of them for the third star). The two mashers tap 8 and
5 times a second whatever the tune: that must never pay. "sweeper" and "corner" play well too but never look at the
bullets: one flies up and down the left edge, the other parks TINY CAT in the top left corner. Neither may win three
stars as a rule. --who picks some of them. They model hands, not ears or eyes: they always know which notes to play, so blind and
backwards turns are easier for them than for a person. Only FROM MEMORY (the circles melt) has a guess: the last
number of WHO is the share of notes forgotten when they are gone 4 beats early (3 is the most there is)."""
import argparse, concurrent.futures as cf, json, os, statistics as st, subprocess
ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), "..", ".."))
WHO = {"skilled": (0.025, 0.02, 1.0, 0, 0.05), "average": (0.055, 0.10, 0.8, 0, 0.2), "clumsy": (0.085, 0.24, 0.5, 0, 0.35), "still": (0.025, 0.02, 0.0, 0, 0.05),
       "sweeper": (0.025, 0.02, 0.0, 0, 0.05, 1), "corner": (0.025, 0.02, 0.0, 0, 0.05, 2, 1),
       "masher": (0.0, 0.0, 0.8, 8), "slow masher": (0.0, 0.0, 0.8, 5)}
ap = argparse.ArgumentParser()
ap.add_argument("--runs", type=int, default=4); ap.add_argument("--planets", default="1-8")
ap.add_argument("--who", default=",".join(WHO)); ap.add_argument("--jam", action="store_true"); ap.add_argument("--level", type=int, default=1)
a = ap.parse_args()
lo, hi = [int(x) for x in (a.planets.split("-") * 2)[:2]]

def play(job):
    who, planet, seed = job
    sd, miss, dodge, mash, ear, blind, tiny = (WHO[who] + (0,) * 4)[:7]
    cmd = [os.environ["GODOT"], "--headless", "--fixed-fps", "60", "--path", ROOT, "res://duel/game.tscn", "--", "--bot", "--planet=%d" % planet,
           "--bot-sd=%s" % sd, "--bot-miss=%s" % miss, "--bot-dodge=%s" % dodge, "--bot-mash=%s" % mash, "--bot-ear=%s" % ear, "--bot-blind=%s" % blind, "--bot-tiny=%s" % tiny, "--bot-seed=%d" % (seed * 100 + planet), "--level=%d" % a.level] + (["--jam"] if a.jam else [])
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=600)
    text = out.stdout + out.stderr
    if "SCRIPT ERROR" in text:
        print("SCRIPT ERROR", job, [l for l in text.splitlines() if "ERROR" in l or " at:" in l][:4])
    rows = [json.loads(l[7:]) for l in text.splitlines() if l.startswith("[duel] ")]
    return job, rows[0] if rows else None

jobs = [(w, p, s) for w in a.who.split(",") for p in ([1] if a.jam else range(lo, hi + 1)) for s in range(a.runs)]
with cf.ThreadPoolExecutor(os.cpu_count()) as pool:
    res = list(pool.map(play, jobs))
print("player      planet  won  notes  hearts left  hurt  dodged  seconds  stars   score  calls  trips  from memory")
for w in a.who.split(","):
    for p in sorted({j[1] for j, _ in res}):
        r = [x for j, x in res if j[0] == w and j[1] == p]
        bad = r.count(None); r = [x for x in r if x]
        if not r:
            print(w, p, "NO RESULT"); continue
        m = lambda f: st.mean(f(x) for x in r)
        print("%-11s %-6s %3d%%  %3d%%  %6.1f  %9.1f    %3d%%  %6d  %6.1f %7d  %5.1f  %5.1f  %5.1f %s %s" % (w, p, 100 * m(lambda x: x["won"]), 100 * m(lambda x: x["accuracy"]), m(lambda x: x["hearts"]), m(lambda x: x["stats"]["hurt"]), 100 * m(lambda x: x["stats"]["dodged"] / max(x["stats"]["tunes"], 1)),
              m(lambda x: x["seconds"]), m(lambda x: x["stars"] if x["won"] else 0), m(lambda x: x["score"]), m(lambda x: x["stats"]["calls"]), m(lambda x: x["stats"]["trips"]), m(lambda x: x["stats"]["memory"]), ("waves %.1f" % m(lambda x: x["wave"])) if a.jam else "", ("%d LOST RUNS" % bad) if bad else ""))
