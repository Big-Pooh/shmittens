#!/usr/bin/env python3
"""Makes the eight planets' songs for Musical Duel: python3 duel/tools/gen_music.py [planet ...]

Every song is a loop of 8 bars of 4/4 in seven stems that play together (duel/song.gd):
    drums_a bass_a lead_a   the mice's half of the planet
    drums_b bass_b lead_b   the boss's half (fuller)
    drop                    the power solo and the boss's entrance
The cat's, the mice's and the friends' notes are samples in C minor pentatonic; song.gd plays them
`key` semitones up or down, so chords here are written in C minor and transposed by `key`.
Planet 6 (DJ Squeak) keeps the prototype's song: its stems are mixed down from prototypes/duel/audio.
trip.wav is the boss stumbling over the cat's own tune (CALL THE TUNE).
Everything is synthesised here; no outside sounds.
"""
import os
import sys
import numpy as np
from scipy.io import wavfile
from scipy.signal import butter, lfilter, resample_poly

SR = 24000
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "audio")
PROTO = os.path.join(HERE, "..", "..", "prototypes", "duel", "audio")
rng = np.random.default_rng(7)

# chords in C minor: root (semitones from C), notes
CH = {"Cm": (0, [0, 3, 7]), "Ab": (-4, [0, 4, 7]), "Fm": (5, [0, 3, 7]), "Bb": (-2, [0, 4, 7]),
      "Eb": (3, [0, 4, 7]), "Gm": (7, [0, 3, 7]), "G": (7, [0, 4, 7]), "Db": (1, [0, 4, 7])}

SONGS = {  # planet: bpm, key, one chord a bar, style
    1: dict(bpm=100, key=0, chords="Cm Cm Ab Ab Fm Fm Bb Bb", style="factory"),
    2: dict(bpm=94, key=2, chords="Cm Cm Fm Fm Cm Cm Bb Gm", style="dub"),
    3: dict(bpm=104, key=-3, chords="Cm Gm Ab Eb Fm Cm Bb Gm", style="royal"),
    4: dict(bpm=110, key=-5, chords="Cm Cm Eb Eb Fm Fm Ab Bb", style="gym"),
    5: dict(bpm=102, key=4, chords="Cm Cm Db Cm Cm Cm Bb Db", style="desert"),
    7: dict(bpm=96, key=5, chords="Ab Ab Eb Eb Fm Fm Cm Bb", style="ice"),
    8: dict(bpm=122, key=1, chords="Cm Cm Ab Ab Eb Eb Bb Gm", style="summit"),
}


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def lp(x, f):
    b, a = butter(2, min(f / (SR / 2), 0.98))
    return lfilter(b, a, x)


def hp(x, f):
    b, a = butter(2, f / (SR / 2), "high")
    return lfilter(b, a, x)


def T(sec):
    return np.arange(int(sec * SR)) / SR


# ---- drums
def kick(p=1.0, hard=1.0):
    t = T(0.32)
    f = 46 * p + 130 * hard * np.exp(-t * 38)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11) + 0.25 * hard * np.exp(-t * 300) * rng.normal(size=len(t)) + 0.5 * np.sin(2 * np.pi * 700 * t) * np.exp(-t * 45)   # the click phones can play


def snare(tone=190, len_=0.2, bright=1.0):
    t = T(len_)
    return 0.55 * np.sin(2 * np.pi * tone * t) * np.exp(-t * 28) + 0.5 * bright * hp(rng.normal(size=len(t)), 1500) * np.exp(-t * 22)


def clap():
    t = T(0.22)
    e = sum(np.where(t >= d, np.exp(-(t - d) * 70), 0) for d in (0, .011, .023)) + 0.5 * np.exp(-t * 20)
    return 0.45 * hp(lp(rng.normal(size=len(t)), 6000), 900) * e


def hat(open_=False):
    t = T(0.18 if open_ else 0.05)
    return 0.28 * hp(rng.normal(size=len(t)), 6500) * np.exp(-t * (16 if open_ else 75))


def tom(m, len_=0.3):
    t = T(len_)
    return 0.8 * np.sin(2 * np.pi * np.cumsum(hz(m) * (1 + 0.5 * np.exp(-t * 30))) / SR) * np.exp(-t * 11)


def clank(f=720):
    t = T(0.16)
    return 0.22 * sum(np.sin(2 * np.pi * f * k * t) for k in (1, 1.51, 2.34, 3.1)) * np.exp(-t * 32)


def both(*sounds):   # layered hits of different lengths
    out = np.zeros(max(len(x) for x in sounds))
    for x in sounds:
        out[:len(x)] += x
    return out


# ---- notes (m = midi, s = seconds)
def env(t, s, a=0.005, r=0.05):
    return np.clip(t / a, 0, 1) * np.clip((s - t) / r, 0, 1)


def saw(m, s, n=14, det=0.0):
    t = T(s)
    return sum(np.sin(2 * np.pi * hz(m + det) * k * t) / k for k in range(1, n) if hz(m) * k < SR * 0.45)


def bass(m, s, cut=700, grit=0.0):
    t = T(s)
    x = 0.6 * np.sin(2 * np.pi * hz(m) * t) + 0.35 * lp(saw(m, s, 16), cut)
    if grit:
        x = np.tanh(x * (1 + 3 * grit)) * 0.8
    return x * env(t, s, 0.006, 0.04) * np.exp(-t * 1.2)


def pluck(m, s, bright=2600, decay=7.0):
    t = T(s)
    return lp(saw(m, s, 12), bright) * np.exp(-t * decay) * env(t, s)


def bell(m, s):
    t = T(s)
    f = hz(m)
    return (np.sin(2 * np.pi * f * t + 1.6 * np.exp(-t * 6) * np.sin(2 * np.pi * f * 3.5 * t)) + 0.3 * np.sin(4 * np.pi * f * t)) * np.exp(-t * 4.5) * env(t, s)


def harpsi(m, s):
    t = T(s)
    return 0.7 * sum(np.sin(2 * np.pi * hz(m) * k * t) * (0.9 ** k) for k in range(1, 12) if hz(m) * k < SR * 0.45) * np.exp(-t * 8) * env(t, s, 0.002) * 0.4


def organ(m, s):
    t = T(s)
    return sum(a * np.sin(2 * np.pi * hz(m) * k * t) for k, a in ((1, 1), (2, .5), (3, .25), (4, .15))) * env(t, s, 0.01, 0.04) * 0.6


def supersaw(m, s, cut=3500):
    t = T(s)
    return lp(sum(saw(m, s, 12, d) for d in (-0.12, 0.0, 0.11)), cut) * env(t, s, 0.01, 0.08) * 0.4


def power(m, s):
    t = T(s)
    return lp(np.tanh(2.6 * (saw(m, s, 12) + saw(m + 7, s, 12) + 0.6 * saw(m + 12, s, 8))), 3200) * env(t, s, 0.004, 0.05) * 0.5


class Loop:
    def __init__(self, song):
        self.spb = 60.0 / song["bpm"]
        self.n = int(round(32 * self.spb * SR))
        self.x = np.zeros(self.n)

    def put(self, beat, sound, gain=1.0):   # wraps, so the loop has no seam
        at = int(round(beat * self.spb * SR))
        idx = (at + np.arange(len(sound))) % self.n
        np.add.at(self.x, idx, sound * gain)

    def echo(self, beats, gain):
        d = int(beats * self.spb * SR)
        self.x = self.x + gain * np.roll(self.x, d) + gain ** 2 * np.roll(self.x, 2 * d)
        return self

    def duck(self, depth=0.45):   # breathes with the kick on every beat
        b = np.arange(self.n) / (self.spb * SR) % 1.0
        self.x *= 1.0 - depth * np.exp(-b * 7)
        return self


def make(planet):
    s = SONGS[planet]
    k = s["key"]
    style = s["style"]
    chords = [CH[c] for c in s["chords"].split()]
    L = {n: Loop(s) for n in ("drums_a", "bass_a", "lead_a", "drums_b", "bass_b", "lead_b", "drop")}
    d = s["spb"] = 60.0 / s["bpm"]

    def beatset(loop, kicks, snares, hats, bars=8, sn=None, opens=(), hatgain=1.0, fill=True, kk=None):
        for b in range(bars):
            for q in kicks:
                loop.put(b * 4 + q, kk if kk is not None else kick(), 0.95)
            for q in snares:
                loop.put(b * 4 + q, sn if sn is not None else snare(), 0.6)
            for q in hats:
                loop.put(b * 4 + q, hat(q in opens), hatgain * (1.0 if q % 1 else 0.7))
        if fill:
            for i, q in enumerate((30.5, 31, 31.25, 31.5, 31.75)):
                loop.put(q, snare(210 + 15 * i), 0.3 + 0.06 * i)

    def bassline(loop, pattern, cut=700, grit=0.0, octave=36, gain=0.6):
        for b, (root, notes) in enumerate(chords):
            for q, off, len_ in pattern:
                tone = {"r": 0, "o": 12, "5": 7, "7": 10, "l": -5}[off]
                loop.put(b * 4 + q, bass(octave + k + root + tone, len_ * d, cut, grit), gain)

    def stab(loop, hits, voice, base=60, gain=0.1, len_=0.4):
        for b, (root, notes) in enumerate(chords):
            for q in hits:
                for nn in notes:
                    m = base + k + root + nn
                    loop.put(b * 4 + q, voice(m if m < base + k + 12 else m - 12, len_ * d), gain)

    def arp(loop, steps, voice, base=72, gain=0.09, len_=0.5, order=(0, 1, 2, 3)):
        for b, (root, notes) in enumerate(chords):
            tones = notes + [12, 12 + notes[1]]
            for i, q in enumerate(steps):
                loop.put(b * 4 + q, voice(base + k + root + tones[order[i % len(order)]], len_ * d), gain)

    e8 = np.arange(0, 4, 0.5)
    e16 = np.arange(0, 4, 0.25)
    off = np.arange(0.5, 4, 1.0)
    if style == "factory":   # clockwork synth-pop
        beatset(L["drums_a"], (0, 2), (1, 3), e8, hatgain=0.8)
        for b in range(8):
            L["drums_a"].put(b * 4 + 3.5, clank(), 0.6)
        bassline(L["bass_a"], [(q, "r" if i % 4 < 2 else "o", 0.42) for i, q in enumerate(e8)], 1100, 0.4)
        stab(L["lead_a"], off, pluck, 60, 0.1)
        arp(L["lead_a"], (0, 0.75, 1.5, 2.5, 3), pluck, 72, 0.13, 0.6, (0, 2, 3, 1, 2))
        beatset(L["drums_b"], (0, 1, 2, 3), (1, 3), e16, sn=both(clap(), snare()), hatgain=0.7)
        for q in np.arange(0.5, 32, 2):
            L["drums_b"].put(q, clank(560), 0.7)
        bassline(L["bass_b"], [(q, "ro5o"[i % 4], 0.22) for i, q in enumerate(e16) if i % 4 != 3], 1100, 0.4)
        stab(L["lead_b"], (0, 1.5, 3), supersaw, 60, 0.12, 0.6)
        arp(L["lead_b"], e8, pluck, 72, 0.13, 0.4)
    elif style == "dub":   # sewer reggae
        beatset(L["drums_a"], (2,), (2,), e8, sn=clank(900) * 1.6, hatgain=0.9, fill=False)
        for b in range(8):
            L["drums_a"].put(b * 4 + 0, kick(1.0, 0.6), 0.6)
        bassline(L["bass_a"], [(0, "r", 0.7), (1.5, "r", 0.4), (2, "5", 0.7), (3, "7", 0.4), (3.5, "5", 0.4)], 420, 0, 36, 0.75)
        stab(L["lead_a"], off, organ, 60, 0.11, 0.22)
        L["lead_a"].echo(0.75, 0.35)
        beatset(L["drums_b"], (0, 1, 2, 3), (1, 3), e8, sn=snare(230, 0.25), opens=(0.5, 2.5))
        for q in (6.5, 7, 7.25, 14.5, 15, 22.5, 23, 23.25, 23.5):
            L["drums_b"].put(q, tom(48 + (q * 4) % 5), 0.5)
        bassline(L["bass_b"], [(0, "r", 0.6), (0.75, "r", 0.3), (1.5, "o", 0.4), (2, "5", 0.6), (2.75, "7", 0.3), (3.5, "o", 0.4)], 700, 0.2, 36, 0.7)
        stab(L["lead_b"], off, organ, 60, 0.12, 0.25)
        arp(L["lead_b"], (0, 1.5, 3), bell, 72, 0.13, 1.0, (2, 0, 1))
        L["lead_b"].echo(0.75, 0.4)
    elif style == "royal":   # court march with a harpsichord
        beatset(L["drums_a"], (0, 2), (1, 3), (), sn=snare(170, 0.24), fill=False)
        for b in range(8):
            for q in (1.5, 1.75, 3.5, 3.75):
                L["drums_a"].put(b * 4 + q, snare(200, 0.1), 0.28)
        bassline(L["bass_a"], [(0, "r", 0.9), (1, "5", 0.45), (2, "o", 0.9), (3, "5", 0.45)], 600)
        arp(L["lead_a"], e8, harpsi, 72, 0.16, 0.5, (0, 1, 2, 1, 3, 2, 1, 2))
        beatset(L["drums_b"], (0, 0.75, 2, 2.75), (1, 3), e8, sn=both(snare(170, 0.24), clap() * 0.7))
        for b in range(8):
            for q in (3.25, 3.5, 3.75):
                L["drums_b"].put(b * 4 + q, snare(200, 0.1), 0.3)
        bassline(L["bass_b"], [(0, "r", 0.7), (0.75, "r", 0.2), (1, "o", 0.45), (2, "r", 0.7), (2.75, "5", 0.2), (3, "7", 0.45), (3.5, "o", 0.4)], 900, 0.3)
        arp(L["lead_b"], e16, harpsi, 72, 0.13, 0.35, (0, 1, 2, 3, 2, 1, 4, 3))
        stab(L["lead_b"], (0, 1.5, 3), supersaw, 60, 0.11, 0.9)
    elif style == "gym":   # weight-room rock
        beatset(L["drums_a"], (0, 1.5, 2), (1, 3), e8, sn=snare(180, 0.26, 1.2))
        bassline(L["bass_a"], [(q, "r", 0.4) for q in e8], 900, 0.6, 36, 0.5)
        stab_hits = (0, 1.5, 3)
        for b, (root, _) in enumerate(chords):
            for q in stab_hits:
                L["lead_a"].put(b * 4 + q, power(48 + k + root, 0.7 * d), 0.13)
        beatset(L["drums_b"], (0, 0.5, 1.5, 2, 2.5, 3.5), (1, 3), e8, sn=snare(180, 0.28, 1.3), opens=(0, 2))
        bassline(L["bass_b"], [(q, "r" if i % 8 != 7 else "7", 0.22) for i, q in enumerate(e16)], 1200, 0.8, 36, 0.45)
        for b, (root, _) in enumerate(chords):
            for q, len_ in ((0, 0.9), (1, 0.3), (1.5, 0.4), (2, 0.9), (3, 0.3), (3.5, 0.4)):
                L["lead_b"].put(b * 4 + q, power(48 + k + root, len_ * d), 0.14)
        arp(L["lead_b"], (0, 0.75, 1.5, 2.25, 3), supersaw, 72, 0.1, 0.6, (0, 2, 3, 2, 1))
    elif style == "desert":   # dunes of cheese
        for b in range(8):
            for q, m, g in ((0, 41, 1), (0.75, 53, .5), (1.5, 53, .6), (2, 41, .8), (2.5, 41, .6), (3, 53, .8), (3.5, 56, .4)):
                L["drums_a"].put(b * 4 + q, tom(m, 0.25), 0.75 * g)
            for q in e16:
                L["drums_a"].put(b * 4 + q, hat(), 0.5 if q % 0.5 else 0.8)
            L["drums_a"].put(b * 4, kick(), 0.8)
            L["drums_a"].put(b * 4 + 2, kick(), 0.6)
        bassline(L["bass_a"], [(0, "r", 0.7), (0.75, "r", 0.4), (1.5, "o", 0.4), (2.5, "7", 0.4), (3, "5", 0.7)], 650)
        arp(L["lead_a"], (0, 0.5, 0.75, 1.5, 2, 2.75, 3.25), pluck, 72, 0.15, 0.5, (0, 1, 0, 2, 3, 2, 1))
        beatset(L["drums_b"], (0, 1, 2, 3), (1, 3), e16, sn=clap() * 1.2, hatgain=0.7)
        for b in range(8):
            for q, m, g in ((0.75, 53, .6), (1.5, 53, .7), (2.5, 48, .7), (3.5, 56, .6), (3.75, 56, .5)):
                L["drums_b"].put(b * 4 + q, tom(m, 0.2), 0.6 * g)
        bassline(L["bass_b"], [(0, "r", 0.4), (0.5, "o", 0.2), (0.75, "r", 0.4), (1.5, "o", 0.4), (2, "r", 0.4), (2.5, "7", 0.4), (3, "5", 0.4), (3.5, "o", 0.4)], 1000, 0.4)
        arp(L["lead_b"], (0, 0.25, 0.5, 1, 1.5, 1.75, 2, 2.5, 3, 3.25, 3.5), pluck, 72, 0.14, 0.35, (0, 1, 2, 3, 2, 1, 0, 3, 4, 3, 2))
        stab(L["lead_b"], (0, 2), supersaw, 60, 0.09, 1.6)
    elif style == "ice":   # music box in the snow
        beatset(L["drums_a"], (0, 2.5), (2,), e8, sn=snare(240, 0.3, 0.7), hatgain=0.6, fill=False, kk=kick(1.0, 0.5))
        bassline(L["bass_a"], [(0, "r", 1.8), (2.5, "5", 1.2)], 380, 0, 36, 0.75)
        arp(L["lead_a"], e8, bell, 84, 0.08, 1.2, (0, 2, 3, 2, 4, 2, 3, 1))
        L["lead_a"].echo(0.75, 0.3)
        beatset(L["drums_b"], (0, 1.5, 2.5), (1, 3), e16, sn=both(snare(240, 0.26), clap() * 0.6), hatgain=0.6)
        bassline(L["bass_b"], [(0, "r", 0.7), (0.75, "o", 0.4), (1.5, "r", 0.7), (2.5, "5", 0.4), (3, "7", 0.4), (3.5, "o", 0.4)], 800, 0.2)
        arp(L["lead_b"], e16, bell, 84, 0.06, 0.8, (0, 2, 3, 4, 3, 2, 1, 2))
        stab(L["lead_b"], (0,), supersaw, 60, 0.1, 3.6)
        L["lead_b"].echo(0.75, 0.25)
    else:   # summit: everything at full flex
        beatset(L["drums_a"], (0, 1, 2, 3), (1, 3), off, sn=clap() * 1.2, opens=tuple(off), hatgain=1.1)
        bassline(L["bass_a"], [(q + o, "r", 0.22) for q in range(4) for o in (0.25, 0.5, 0.75)], 900, 0.3)
        arp(L["lead_a"], (0, 0.75, 1.5, 2.25, 3, 3.5), supersaw, 72, 0.13, 0.5, (0, 2, 3, 2, 1, 2))
        beatset(L["drums_b"], (0, 1, 2, 3, 3.5), (1, 3), e16, sn=both(clap(), snare(200, 0.24)), opens=tuple(off), hatgain=0.8)
        bassline(L["bass_b"], [(q, "rroo5oro"[i % 8], 0.22) for i, q in enumerate(e16) if i % 4], 1300, 0.7, 36, 0.55)
        stab(L["lead_b"], (0, 0.75, 1.5, 2.5, 3.25), supersaw, 60, 0.13, 0.5)
        arp(L["lead_b"], e16, pluck, 84, 0.08, 0.3, (0, 1, 2, 3, 2, 3, 4, 3))
    # the drop: half-time, huge
    p = L["drop"]
    for b, (root, notes) in enumerate(chords):
        p.put(b * 4, kick(0.9, 1.4), 1.0)
        p.put(b * 4 + 1.5, kick(0.9, 1.2), 0.7)
        p.put(b * 4 + 2, both(snare(170, 0.35, 1.3), clap()), 0.7)
        for q in e8:
            p.put(b * 4 + q, hat(q == 3.5), 0.7)
        for q, len_ in ((0, 1.4), (1.5, 0.45), (2.5, 1.4)):
            t = T(len_ * d)
            wob = 0.55 + 0.45 * np.sin(2 * np.pi * t / (d / 2) - np.pi / 2)
            p.put(b * 4 + q, bass(36 + k + root, len_ * d, 1500, 1.0) * wob, 0.5)
        for nn in notes:
            p.put(b * 4, supersaw(60 + k + root + nn, 3.6 * d, 2400), 0.07)
    for n in ("bass_a", "bass_b", "lead_a", "lead_b"):
        L[n].duck(0.35 if n.startswith("lead") else 0.45)
    return {n: l.x for n, l in L.items()}, s


def from_prototype():
    def rd(n):
        r, x = wavfile.read(os.path.join(PROTO, n + ".wav"))
        return resample_poly(x / 32768.0, 80, 147)
    st = {"drums_a": rd("drums_a"), "bass_a": rd("bass_a"), "lead_a": rd("stabs_a") + rd("arp_a"),
          "drums_b": rd("drums_b"), "bass_b": rd("bass_b"), "lead_b": rd("stabs_b") + rd("arp_b"), "drop": rd("drop")}
    n = int(round(32 * 60 / 112 * SR))
    return {k: np.resize(v, n) for k, v in st.items()}


# every stem sits at the same loudness as the prototype's (which was mixed by ear with the notes on top)
LEVEL = {"drums_a": 0.108, "drums_b": 0.109, "bass_a": 0.135, "bass_b": 0.135, "lead_a": 0.048, "lead_b": 0.055, "drop": 0.115}


def trip():   # a note that slides off its pitch with a wobble, and a bump at the end
    t = T(0.42)
    f = hz(67) * 2 ** (-14 * (t / 0.42) ** 1.3 / 12) * (1 + 0.05 * np.sin(2 * np.pi * 17 * t) * np.clip(t * 8, 0, 1))
    phase = 2 * np.pi * np.cumsum(f) / SR
    x = np.tanh(1.8 * sum(np.sin(k * phase) / k for k in range(1, 8))) * env(t, 0.42, 0.003, 0.12) * np.exp(-t * 2.5)
    x = 0.8 * lp(x, 3000)
    bump = tom(43, 0.2)
    at = int(0.13 * SR)
    x[at:at + len(bump)] += 0.7 * bump[:len(x) - at]
    return x


def giant():   # everything they shot, back in one piece: a boom without a pitch, so it fits every song
    t = T(0.8)
    x = 1.1 * np.sin(2 * np.pi * np.cumsum(38 + 150 * np.exp(-t * 16)) / SR) * np.exp(-t * 4.5)
    noise = np.random.default_rng(7).standard_normal(len(t))
    x += 0.45 * np.sin(2 * np.pi * np.cumsum(170 + 420 * np.exp(-t * 22)) / SR) * np.exp(-t * 14)   # the part a phone can play
    x += 0.5 * lp(noise, 1600) * np.exp(-t * 9) + 0.16 * (noise - lp(noise, 5000)) * np.exp(-t * 30)
    return np.tanh(1.7 * x) * env(t, 0.8, 0.002, 0.2)


def main():
    os.makedirs(OUT, exist_ok=True)
    x = giant()
    wavfile.write(os.path.join(OUT, "giant.wav"), SR, (x * 0.8 / np.abs(x).max() * 32767).astype(np.int16))
    x = trip()
    wavfile.write(os.path.join(OUT, "trip.wav"), SR, (x * 0.7 / np.abs(x).max() * 32767).astype(np.int16))
    for planet in [int(a) for a in sys.argv[1:]] or range(1, 9):
        stems = from_prototype() if planet == 6 else make(planet)[0]
        for name, x in stems.items():
            x = x * LEVEL[name] / max(np.sqrt((x ** 2).mean()), 1e-9)
            peak = np.abs(x).max()
            if peak > 0.8:   # soft knee, keeps the punch
                x = np.where(np.abs(x) > 0.6, np.sign(x) * (0.6 + 0.25 * np.tanh((np.abs(x) - 0.6) / 0.25)), x)
            wavfile.write(os.path.join(OUT, "p%d_%s.wav" % (planet, name)), SR, (x * 32767).astype(np.int16))
        print("planet", planet, "%.2f s" % (len(x) / SR), {n: round(float(np.abs(v).max()), 2) for n, v in stems.items()})


if __name__ == "__main__":
    main()
