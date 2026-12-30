#!/usr/bin/env python3
"""Monte Carlo playthroughs: many sped-up automated runs per persona, in parallel.

Usage (from the project root):
    python3 tools/montecarlo.py --runs 40                 # 40 runs per persona
    python3 tools/montecarlo.py --analyze-only            # recompute from saved runs
    python3 tools/montecarlo.py --planet 7 --boss --personas noob --runs 30   # focus run ("boss lab")

Focus runs (backlog 0.D5): --planet N plays only planet N (--boss: from its boss, --gun G: the first
attempt's gun level). A boss attempt takes seconds, so one card can get 30+ runs. They are saved to
montecarlo/focus/runs/ and reported in montecarlo/focus/report.md (the full-game runs are untouched).
0.D5c lab fidelity: a --boss run starts in the state the persona usually reaches that boss with in
full games (FOCUS_ARRIVAL: median gun level, charges and assist, and whether the early guardian is
on, lives); --cold keeps the old cold start (gun FOCUS_GUN, no charges, no assist), the worst case.
Gameplay timers run on the simulated clock, so the same seed replays the same run on the same build:
seeds are 1..runs, so two builds are compared on paired seeds. Focus reports give standard errors.
--model notebar,offaxis switches bot-model variants on (see tests/persona_bot.gd).
--cat echo plays as another cat (backlog 14, scripts/cats.gd); saved under montecarlo/cat_<id>/.

Each run is tests/playthrough.gd (headless, --fixed-fps 60, ~100x real time) with a different
seed. Raw results are saved to montecarlo/runs/<persona>_<seed>.json; the report goes to
montecarlo/report.md and is printed.

MODELS (heuristics - documented so they can be challenged and tuned):

Drop (quit) model - a run's level records are replayed through a quitting rule:
  - after each game over on a level, a player quits with probability
        q = QUIT_BASE[persona] * (1 + 0.5 * (game_overs_so_far_on_this_level - 1))   (max 0.9)
  - a level that is cleared with zero deaths in under 40% of its par time bores a skilled
    player: speedrunner/average quit with probability BOREDOM_QUIT[persona]
  - a run where the bot hit its retry limit counts as a certain quit at that level
  Drop rate(level) = share of players who started the level and quit during it.

Fun score (0-100) per level, averaged over the runs that played it:
  challenge   0.35  deaths per minute close to the persona's sweet spot (bell curve)
  frustration 0.25  1 - min(game_overs, 4) / 4
  rhythm      0.20  on-beat share of judged clicks ((perfect + good) / judged)
  skills      0.10  skill casts per minute, saturating at 2/min, minus fizzle share
  pace        0.10  level time within the persona's comfortable range
"""
import argparse
import concurrent.futures as cf
import glob
import json
import math
import os
import subprocess
import sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), ".."))
GODOT = os.environ.get("GODOT", os.path.expanduser("~/Desktop/Godot_v4.7.2.app/Contents/MacOS/Godot"))
OUT = os.path.join(ROOT, "montecarlo")
PERSONAS = ["noob", "average", "speedrunner"]
LEVELS = 8

QUIT_BASE = {"noob": 0.22, "average": 0.12, "speedrunner": 0.06}
BOREDOM_QUIT = {"noob": 0.0, "average": 0.02, "speedrunner": 0.05}
# the quitting model's own "how long a planet should take" (not the rank's par_seconds, which was measured again)
BOREDOM_PAR = [55.0, 52.0, 52.0, 60.0, 60.0, 60.0, 60.0, 70.0]
DEATHS_PER_MIN_SWEET = {"noob": 0.8, "average": 0.6, "speedrunner": 0.35}
PACE_RANGE = {"noob": (60, 240), "average": (45, 180), "speedrunner": (25, 90)}
# Focus runs without --gun start at the gun level a persona typically has there (death map "gun level"
# column, main on 2026-12-09, --runs 4: the noob averages 1-2 because game overs reset the gun).
ARRIVAL_EXTRAPOLATED = {("noob", 8)}
FOCUS_GUN = {"planet": {"noob": 1, "average": 4, "speedrunner": 5}, "boss": {"noob": 2, "average": 5, "speedrunner": 5}}
# 0.D5c: the state at a persona's FIRST arrival at each planet boss in full games ("Arrival at the boss"
# table, measured 2026-12-10 on branch auto/2026-12-10-lab-fidelity (main 208543b + this PR), montecarlo
# --runs 10, AUDIT_LOG phase 31): planet -> (gun level, charges, lives, assist, early guardian on).
# Lower medians (a .5 rounds down, the harder side); guardian = on in more than half of the runs.
# Noob P8 is extrapolated (the noob never reached it): a copy of P7. Re-measure after any change to
# waves, assist or the economy (the full report prints the arrival table).
FOCUS_ARRIVAL = {
    "noob": {1: (1, 0, 2, 0, True), 2: (1, 0, 2, 0, True), 3: (1, 1, 2, 1, True), 4: (1, 0, 2, 1, True),
             5: (1, 0, 3, 1, True), 6: (1, 0, 2, 1, True), 7: (1, 0, 2, 2, True), 8: (1, 0, 2, 2, True)},
    "average": {1: (2, 1, 3, 0, True), 2: (5, 1, 3, 0, False), 3: (5, 0, 3, 0, False), 4: (5, 1, 2, 0, True),
                5: (5, 1, 2, 0, False), 6: (5, 0, 3, 0, False), 7: (5, 0, 2, 0, True), 8: (5, 1, 3, 0, True)},
    "speedrunner": {1: (3, 3, 3, 0, False), 2: (5, 0, 3, 0, False), 3: (5, 1, 3, 0, False), 4: (5, 2, 3, 0, False),
                    5: (5, 1, 3, 0, False), 6: (5, 1, 3, 0, False), 7: (5, 1, 3, 0, False), 8: (5, 1, 3, 0, False)},
}


def run_one(persona, seed, extra=(), runs_dir=None):
    cmd = [GODOT, "--headless", "--fixed-fps", "60", "--path", ROOT, "-s", "tests/playthrough.gd", "--", persona, str(seed)]
    cmd += list(extra)
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=900).stdout
    for line in out.splitlines():
        if line.startswith("RESULT "):
            data = json.loads(line[7:])
            with open(os.path.join(runs_dir or os.path.join(OUT, "runs"), "%s_%d.json" % (persona, seed)), "w") as f:
                json.dump(data, f)
            return data
    return None


def level_fun(persona, lv):
    minutes = max(lv["seconds"] / 60.0, 0.05)
    dpm = lv["deaths"] / minutes
    sweet = DEATHS_PER_MIN_SWEET[persona]
    challenge = math.exp(-((dpm - sweet) / max(sweet, 0.1)) ** 2 / 2.0)
    frustration = 1.0 - min(lv["game_overs"], 4) / 4.0
    judged = lv["perfect"] + lv["good"] + lv["miss"]
    rhythm = (lv["perfect"] + lv["good"]) / judged if judged else 0.0
    attempts = lv["casts"] + lv["fizzles"]
    skills = min(lv["casts"] / minutes / 2.0, 1.0) * (1.0 - (lv["fizzles"] / attempts if attempts else 0.0))
    lo, hi = PACE_RANGE[persona]
    pace = 1.0 if lo <= lv["seconds"] <= hi else math.exp(-((lv["seconds"] - (lo if lv["seconds"] < lo else hi)) / hi) ** 2 * 4)
    parts = {"challenge": challenge, "frustration": frustration, "rhythm": rhythm, "skills": skills, "pace": pace}
    score = 100 * (0.35 * challenge + 0.25 * frustration + 0.20 * rhythm + 0.10 * skills + 0.10 * pace)
    return score, parts


def drop_profile(persona, run):
    """Probability that this player is still playing at the start of each level, and drops per level."""
    alive = 1.0
    starts, drops = [0.0] * LEVELS, [0.0] * LEVELS
    for lv in run["levels"]:
        i = lv["level"] - 1
        starts[i] += alive
        stay = 1.0
        for k in range(1, lv["game_overs"] + 1):
            q = min(QUIT_BASE[persona] * (1 + 0.5 * (k - 1)), 0.9)
            stay *= 1 - q
        if not lv["cleared"]:
            stay = 0.0   # bot hit its retry limit
        elif lv["deaths"] == 0 and lv["seconds"] < 0.4 * BOREDOM_PAR[i]:
            stay *= 1 - BOREDOM_QUIT[persona]
        drops[i] += alive * (1 - stay)
        alive *= stay
    return starts, drops, alive if run["finished"] else 0.0


def mean_se(values):
    """Mean and its standard error (0 for fewer than 2 values)."""
    n = len(values)
    if not n:
        return 0.0, 0.0
    m = sum(values) / n
    if n < 2:
        return m, 0.0
    var = sum((v - m) ** 2 for v in values) / (n - 1)
    return m, math.sqrt(var / n)


def median(values):
    v = sorted(values)
    if not v:
        return 0
    k = len(v)
    return v[k // 2] if k % 2 else (v[k // 2 - 1] + v[k // 2]) / 2


def arrival_table(rs):
    """Per planet (0.D5c): the state at the first arrival at the planet boss, per run that got there,
    so focus runs can start where players really start (FOCUS_ARRIVAL)."""
    out = ["", "Arrival at the boss (first arrival per run that reached it): medians of gun level, spell charges,",
           "lives and assist; share with the early guardian on and with an OVERDRIVE banked; boss attempts per run.", "",
           "| Level | runs | gun | charges | lives | assist | guardian | overdrive banked | attempts |",
           "|---|---|---|---|---|---|---|---|---|"]
    rows = 0
    for i in range(LEVELS):
        firsts, attempts = [], []
        for r in rs:
            for lv in r["levels"]:
                if lv["level"] == i + 1 and lv.get("arrivals"):
                    firsts.append(lv["arrivals"][0])
                    attempts.append(len(lv["arrivals"]))
        if not firsts:
            continue
        rows += 1
        k = len(firsts)
        out.append("| %d | %d | %s | %s | %s | %s | %d%% | %d%% | %.1f |" % (
            i + 1, k, median([a["gun"] for a in firsts]), median([a["charges"] for a in firsts]),
            median([a["lives"] for a in firsts]), median([a["assist"] for a in firsts]),
            100 * sum(a["guardian"] for a in firsts) / k, 100 * sum(a["overdrive"] == 1 for a in firsts) / k,
            sum(attempts) / k))
    out.append("")
    return out if rows else []


def rank_table(rs):
    """Per planet (backlog 35): the ranks the clear card gave, and the two medians they are made of.
    The medians leave out rank C: a checkpoint retry starts the clock again, so its time is only part of a fight."""
    out = ["", "Ranks (planets cleared). par_seconds in levels.gd is the speedrunner's median fighting time here:", "",
           "| Level | ranks | fighting time (median, no C) | PERFECT taps (median, no C) |", "|---|---|---|---|"]
    found = False
    for i in range(LEVELS):
        lvs = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1 and lv.get("rank")]
        if not lvs:
            continue
        found = True
        ranks = " ".join("%s:%d" % (k, sum(lv["rank"] == k for lv in lvs)) for k in "SABC" if any(lv["rank"] == k for lv in lvs))
        full = [lv for lv in lvs if lv["rank"] != "C"]
        numbers = "%.0f s | %.0f%%" % (median([lv["rank_seconds"] for lv in full]), median([lv["rank_perfect"] for lv in full])) if full else "- | -"
        out.append("| %d | %s | %s |" % (i + 1, ranks, numbers))
    return out + [""] if found else []


def lab_summary(rs):
    """Focus runs (0.D5c): the headline numbers with standard errors, so two builds on the same seeds
    can be compared (a difference under ~2 standard errors is noise)."""
    played = [lv for r in rs for lv in r["levels"]]
    if not played:
        return []
    rows = [("deaths a run", [lv["deaths"] for lv in played]),
            ("boss deaths a run", [lv.get("segments", {}).get("boss", {}).get("d", 0) for lv in played]),
            ("game overs a run", [lv["game_overs"] for lv in played]),
            ("cleared", [1.0 if lv["cleared"] else 0.0 for lv in played]),
            ("boss beaten", [1.0 if lv.get("boss_kills", 0) else 0.0 for lv in played]),
            ("minutes", [lv["seconds"] / 60 for lv in played])]
    seeds = sorted(r["seed"] for r in rs)
    seed_text = "seeds %d-%d" % (seeds[0], seeds[-1]) if seeds == list(range(seeds[0], seeds[-1] + 1)) else "seeds " + ", ".join(map(str, seeds))
    out = ["", "Lab summary (mean ± standard error over %d runs, %s):" % (len(played), seed_text), "",
           "| measure | mean ± s.e. |", "|---|---|"]
    for name, values in rows:
        m, se = mean_se(values)
        out.append("| %s | %.2f ± %.2f |" % (name, m, se))
    out.append("")
    return out


def death_map(rs):
    """Per planet: where the deaths and game overs happen (waves vs boss, worst waves), per run that played it."""
    out = ["", "Death map (per run that played the planet). A wave's time runs until the next wave starts; mid-bosses",
           "are waves; the boss counts from its intro. Worst waves: deaths per run (deaths per minute in that wave).", "",
           "| Level | gun level | wave deaths | wave game overs | boss deaths | boss game overs | boss minutes | worst waves |",
           "|---|---|---|---|---|---|---|---|"]
    rows = 0
    for i in range(LEVELS):
        played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1 and "segments" in lv]
        if not played:
            continue
        k = len(played)
        waves, boss = {}, {"s": 0.0, "d": 0, "go": 0}
        for lv in played:
            for key, seg in lv["segments"].items():
                dst = boss if key == "boss" else waves.setdefault(key, {"s": 0.0, "d": 0, "go": 0})
                for f in dst:
                    dst[f] += seg[f]
        wave_deaths = sum(w["d"] for w in waves.values())
        wave_gos = sum(w["go"] for w in waves.values())
        worst = sorted(waves.items(), key=lambda kv: -kv[1]["d"])[:3]
        rows += 1
        out.append("| %d | %.1f | %.1f | %.1f | %.1f | %.1f | %.1f | %s |" % (
            i + 1, sum(lv.get("avg_gun_level", 0) for lv in played) / k, wave_deaths / k, wave_gos / k, boss["d"] / k,
            boss["go"] / k, boss["s"] / k / 60, ", ".join("%s %.1f (%.1f/min)" % (w, v["d"] / k, v["d"] / max(v["s"] / 60, 0.01))
                                                         for w, v in worst if v["d"])))
    out.append("")
    return out if rows else []


def boss_outcomes(rs):
    """Per planet: how boss cards and bosses end (backlog 0.D3). Beginners who outlast every card
    (timeouts) never meet captures or spell-shatters, so a high timeout share is a design signal."""
    out = ["", "Boss endings (per run that played the planet): cards captured / broken (hit or bomb) / timed out,",
           "and how the boss went down (beaten = last card emptied, outlasted = last card timed out). Game-over attempts",
           "count too. Mid-bosses are counted apart (beaten / outlasted).", "",
           "Bar emptied at timeout: on a timed-out card, the average share of its health bar the player had emptied.",
           "Bar emptied, all cards: the same over every card that ended (an emptied bar counts as 100%; a card cut",
           "short by a game over is left out).", "",
           "| Level | cards captured | cards broken | cards timed out | timed-out share | bar emptied at timeout | bar emptied, all cards | boss beaten | boss outlasted | mid-boss beaten / outlasted |",
           "|---|---|---|---|---|---|---|---|---|---|"]
    rows = 0
    for i in range(LEVELS):
        played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1 and "cards" in lv]
        if not played:
            continue
        k = len(played)
        cap, brk, tout = (sum(lv["cards"][key] for lv in played) for key in ("captured", "broken", "timed_out"))
        total = cap + brk + tout
        if not total:
            continue
        progress = [p for lv in played for p in lv.get("timeout_progress", [])]
        every = [p for lv in played for p in lv.get("card_progress", [])]
        rows += 1
        out.append("| %d | %.1f | %.1f | %.1f | %d%% | %s | %s | %.2f | %.2f | %.2f / %.2f |" % (
            i + 1, cap / k, brk / k, tout / k, 100 * tout / total,
            "%d%%" % round(100 * sum(progress) / len(progress)) if progress else "-",
            "%d%%" % round(100 * sum(every) / len(every)) if every else "-",
            sum(lv["boss_kills"] for lv in played) / k, sum(lv["boss_timeouts"] for lv in played) / k,
            sum(lv["mid_kills"] for lv in played) / k, sum(lv["mid_timeouts"] for lv in played) / k))
    out.append("")
    return out if rows else []


def boss_row(rs):
    """0.D5 step 3: while a boss (mid-bosses too) plays its melody notes, the share of time the cat
    spends within 60 px of the boss's row (Boss.ROW_BAND) and between the stave lines (where the notes
    reaching it fly). The same stats are saved in a player's session file (boss_row_share,
    boss_band_share), so a human session can be compared with the bots."""
    out = ["", "Level with the boss, while it plays notes: within 60 px of its row / between the stave lines:", "",
           "| Level | note-playing minutes a run | level with the boss | between the lines |", "|---|---|---|---|"]
    rows = 0
    for i in range(LEVELS):
        played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1]
        card = sum(lv.get("boss_card_seconds", 0.0) for lv in played)
        if not played or card <= 0:
            continue
        rows += 1
        out.append("| %d | %.1f | %d%% | %d%% |" % (i + 1, card / len(played) / 60,
                                                round(100 * sum(lv.get("boss_row_seconds", 0.0) for lv in played) / card),
                                                round(100 * sum(lv.get("boss_band_seconds", 0.0) for lv in played) / card)))
    out.append("")
    return out if rows else []


def boss_cards(rs):
    """Per planet: deaths and game overs on each planet-boss card (backlog 0.D5), to tell a survival
    wall (deaths on one card) from a damage wall (timeouts)."""
    out = ["", "Boss cards (per run that played the planet): deaths per run on each planet-boss card, with deaths per",
           "minute on that card and game overs. \"intro\" is the time before the first card starts.", ""]
    rows = []
    for i in range(LEVELS):
        played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1 and "boss_cards" in lv]
        if not any(lv["boss_cards"] for lv in played):
            continue
        k = len(played)
        total = {}
        for lv in played:
            for key, c in lv["boss_cards"].items():
                dst = total.setdefault(key, {"s": 0.0, "d": 0, "go": 0})
                for f in dst:
                    dst[f] += c[f]
        cells = []
        for key in ["intro"] + sorted((x for x in total if x != "intro"), key=lambda x: int(x[1:])):
            c = total.get(key)
            if c is None or (key == "intro" and not c["d"]):
                continue
            cells.append("%s %.1f d (%.1f/min, %.1f min), %.1f go" % (
                key, c["d"] / k, c["d"] / max(c["s"] / 60, 0.01), c["s"] / k / 60, c["go"] / k))
        rows.append("| %d | %s |" % (i + 1, "; ".join(cells)))
    if not rows:
        return []
    return out + ["| Level | per card: deaths per run (deaths/min, minutes per run), game overs per run |", "|---|---|"] + rows + [""]


def split_key(key):
    """"source|where|a<n>" -> (source, where, assist); older runs have no assist part (assist None)."""
    parts = key.split("|")
    assist = int(parts[2][1:]) if len(parts) > 2 and parts[2][1:].isdigit() else None
    return parts[0], parts[1] if len(parts) > 1 else "-", assist


def killer_table(rs):
    """Per planet: what dealt the deaths (backlog 0.D5): the boss pattern ("frostbite.curtain") or the mouse
    ("gunner"), with deaths per run and where they mostly happened (wave "w3" or boss card "c1").
    0.D5c: deaths per 100 volleys of that source (exposure), and the deaths split by assist level."""
    out = ["", "Killers (per run that played the planet): what dealt the deaths, and where most of them happened",
           "(w<n> = wave, c<n> = boss card). Boss shots are named boss.pattern; \"other\" = fired outside a pattern helper.",
           "Per 100 v = deaths per 100 volleys that source fired (shots fired together count once). a0 / a1+ = deaths",
           "per run without / with assist. A staff note (the melody as bullets) is one volley per note or chord, while",
           "the notebar bot model reads a bar of them as one pattern. Per 100 v only compares patterns of a similar",
           "volley size (a curtain volley is a whole row, a note 1-2 bullets); rank killers by deaths per run.", "",
           "| Level | top killers: deaths per run [per 100 v; a0 / a1+] (where) |", "|---|---|"]
    rows = 0
    for i in range(LEVELS):
        played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1 and "killers" in lv]
        if not played:
            continue
        k = len(played)
        total, where, assisted, volleys = {}, {}, {}, {}
        has_volleys = any("volleys" in lv for lv in played)
        for lv in played:
            for key, n in lv["killers"].items():
                source, at, assist = split_key(key)
                total[source] = total.get(source, 0) + n
                where.setdefault(source, {})
                where[source][at] = where[source].get(at, 0) + n
                if assist is None:
                    assisted[source] = None   # an older run: the assist level wasn't recorded
                elif assisted.get(source, 0) is not None:
                    assisted[source] = assisted.get(source, 0) + (n if assist > 0 else 0)
            for key, n in lv.get("volleys", {}).items():
                source = split_key(key)[0]
                volleys[source] = volleys.get(source, 0) + n
        if not total:
            continue
        rows += 1
        top = sorted(total.items(), key=lambda kv: -kv[1])[:5]
        cells = []
        for s, n in top:
            v = volleys.get(s, 0)
            exposure = ("%.1f" % (100.0 * n / v) if v else "-") if has_volleys else "-"
            split = "? / ?" if assisted[s] is None else "%.2f / %.2f" % ((n - assisted[s]) / k, assisted[s] / k)
            cells.append("%s %.2f [%s; %s] (%s)" % (
                s, n / k, exposure, split,
                ", ".join(at for at, _ in sorted(where[s].items(), key=lambda kv: -kv[1])[:2])))
        out.append("| %d | %s |" % (i + 1, "; ".join(cells)))
    out.append("")
    return out if rows else []


def analyze(runs_dir=None, report_path=None):
    runs_dir = runs_dir or os.path.join(OUT, "runs")
    report_path = report_path or os.path.join(OUT, "report.md")
    runs = {p: [] for p in PERSONAS}
    for f in glob.glob(os.path.join(runs_dir, "*.json")):
        r = json.load(open(f))
        runs[r["persona"]].append(r)
    first = next((r for rs in runs.values() for r in rs), {})
    focus = first.get("focus") if first.get("focus", {}).get("planet") else None
    lines = ["# Smittens Monte Carlo report", "", "Mode: %s." % first.get("focus", {}).get("mode", "normal"), ""]
    if focus:
        def start(f):
            return "gun %s, charges %s, %sassist %s%s" % (
                f["gun"] or 1, f.get("charges", 0), "lives %d, " % f["lives"] if f.get("lives") else "",
                max(f.get("assist", 0), 0), ", guardian" if f.get("guardian") else "")
        starts = "; ".join("%s: %s" % (p, start(rs[0]["focus"])) for p, rs in runs.items() if rs)
        model = first["focus"].get("model") or []
        lines += ["Focus run: planet %d%s. First attempt (per persona): %s. Retries start from the" % (
            focus["planet"], " from its boss" if focus["boss"] else "", starts),
            "checkpoint with gun level 1 (and one more assist level on NORMAL), as in play. Drop rate and fun treat the",
            "planet as if it were reached normally. Bot model: %s." % (", ".join(model) if model else "default"), ""]
        if focus["boss"] and any((p, focus["planet"]) in ARRIVAL_EXTRAPOLATED for p, rs in runs.items() if rs):
            lines += ["Note: the noob's arrival state at this boss is extrapolated (it never got there in full runs).", ""]
    for persona in PERSONAS:
        rs = runs[persona]
        if not rs:
            continue
        n = len(rs)
        lines.append("## %s (%d runs)" % (persona, n))
        lines.append("")
        lines.append("| Level | reached | cleared | drop rate | fun | deaths | game overs | minutes | on-beat | fizzles | top killers |")
        lines.append("|---|---|---|---|---|---|---|---|---|---|---|")
        starts_sum, drops_sum, finish_sum = [0.0] * LEVELS, [0.0] * LEVELS, 0.0
        for r in rs:
            s, d, fin = drop_profile(persona, r)
            starts_sum = [a + b for a, b in zip(starts_sum, s)]
            drops_sum = [a + b for a, b in zip(drops_sum, d)]
            finish_sum += fin
        for i in range(LEVELS):
            played = [lv for r in rs for lv in r["levels"] if lv["level"] == i + 1]
            if not played:
                if not focus:
                    lines.append("| %d | 0%% | - | - | - | - | - | - | - | - | - |" % (i + 1))
                continue
            k = len(played)
            fun = [level_fun(persona, lv)[0] for lv in played]
            killers = {}
            for lv in played:
                for cause, c in lv["causes"].items():
                    killers[cause] = killers.get(cause, 0) + c
            top = ", ".join("%s %.1f" % (c, v / k) for c, v in sorted(killers.items(), key=lambda kv: -kv[1])[:2])
            judged = sum(lv["perfect"] + lv["good"] + lv["miss"] for lv in played)
            onbeat = sum(lv["perfect"] + lv["good"] for lv in played) / judged if judged else 0
            attempts = sum(lv["casts"] + lv["fizzles"] for lv in played)
            fizz = sum(lv["fizzles"] for lv in played) / attempts if attempts else 0
            drop_rate = drops_sum[i] / starts_sum[i] if starts_sum[i] else 0
            lines.append("| %d | %d%% | %d%% | %d%% | %.0f | %.1f | %.1f | %.1f | %d%% | %d%% | %s |" % (
                i + 1, 100 * k / n, 100 * sum(lv["cleared"] for lv in played) / k, 100 * drop_rate,
                sum(fun) / k, sum(lv["deaths"] for lv in played) / k, sum(lv["game_overs"] for lv in played) / k,
                sum(lv["seconds"] for lv in played) / k / 60, 100 * onbeat, 100 * fizz, top))
        lines.append("")
        if focus:
            lines.extend(lab_summary(rs))
        lines.extend(death_map(rs))
        lines.extend(boss_outcomes(rs))
        lines.extend(boss_row(rs))
        lines.extend(boss_cards(rs))
        lines.extend(killer_table(rs))
        if not focus:
            lines.extend(arrival_table(rs))
            lines.extend(rank_table(rs))
            lines.append("Finished the game (bot, with retries): %d%%. Modelled players still playing at the end: %d%%." % (
                100 * sum(r["finished"] for r in rs) / n, 100 * finish_sum / n))
            lines.append("")
    report = "\n".join(lines)
    with open(report_path, "w") as f:
        f.write(report + "\n")
    print(report)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs", type=int, default=30, help="runs per persona")
    ap.add_argument("--jobs", type=int, default=os.cpu_count() or 4)
    ap.add_argument("--analyze-only", action="store_true")
    ap.add_argument("--personas", default=",".join(PERSONAS), help="comma-separated, e.g. noob,average")
    ap.add_argument("--mode", default="normal", choices=["normal", "relaxed", "hard"])
    ap.add_argument("--planet", type=int, default=0, help="focus run: play only this planet (1-%d)" % LEVELS)
    ap.add_argument("--boss", action="store_true", help="focus run: start the planet at its boss")
    ap.add_argument("--gun", type=int, default=0,
                    help="focus run: gun level of the first attempt (1-5); default per persona, see FOCUS_GUN")
    ap.add_argument("--cold", action="store_true",
                    help="focus run from a boss: the old cold start (FOCUS_GUN, no charges, no assist)")
    ap.add_argument("--model", default="", help="bot-model switches, comma-separated: notebar, offaxis")
    ap.add_argument("--cat", default="", help="play as this cat (an id of scripts/cats.gd); default: Shmitten")
    args = ap.parse_args()
    if (args.boss or args.gun) and not args.planet:
        ap.error("--boss and --gun need --planet")
    if args.cat and '"%s": {"name"' % args.cat not in open(os.path.join(ROOT, "scripts", "cats.gd")).read():
        ap.error("--cat must be an id of scripts/cats.gd")
    if args.cold and not args.boss:
        ap.error("--cold needs --planet N --boss")
    models = [m for m in args.model.split(",") if m]
    if any(m not in ("notebar", "offaxis") for m in models):
        ap.error("--model must be from notebar,offaxis")
    if args.planet and not 1 <= args.planet <= LEVELS:
        ap.error("--planet must be 1-%d" % LEVELS)
    personas = [p for p in args.personas.split(",") if p]
    if any(p not in PERSONAS for p in personas):
        ap.error("--personas must be from %s" % ",".join(PERSONAS))
    focus = args.planet > 0
    base = os.path.join(OUT, "cat_" + args.cat) if args.cat else OUT
    if focus:
        base = os.path.join(base, "focus")
    runs_dir = os.path.join(base, "runs")
    os.makedirs(runs_dir, exist_ok=True)
    def extra(persona):
        model = (["model=" + ",".join(models)] if models else []) + (["cat=" + args.cat] if args.cat else [])
        if not focus:
            return [args.mode] + model
        out = [args.mode, "planet=%d" % args.planet] + model
        if args.boss and not args.cold:
            gun, charges, lives, assist, guardian = FOCUS_ARRIVAL[persona][args.planet]
            out += ["boss", "gun=%d" % (args.gun or gun), "charges=%d" % charges, "lives=%d" % lives, "assist=%d" % assist]
            return out + (["guardian"] if guardian else [])
        gun = args.gun or FOCUS_GUN["boss" if args.boss else "planet"][persona]
        return out + ["gun=%d" % gun] + (["boss"] if args.boss else [])
    if not args.analyze_only:
        for f in glob.glob(os.path.join(runs_dir, "*.json")):
            os.remove(f)
        jobs = [(p, s) for p in personas for s in range(1, args.runs + 1)]
        done = 0
        with cf.ThreadPoolExecutor(max_workers=args.jobs) as pool:
            for _ in cf.as_completed([pool.submit(run_one, p, s, extra(p), runs_dir) for p, s in jobs]):
                done += 1
                if done % 20 == 0 or done == len(jobs):
                    print("  %d/%d runs" % (done, len(jobs)), file=sys.stderr)
    analyze(runs_dir, os.path.join(base, "report.md"))


if __name__ == "__main__":
    main()
