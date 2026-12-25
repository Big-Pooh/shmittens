#!/usr/bin/env python3
"""The game's own symbol font (backlog 24): Art/Generated/symbols.ttf.

Godot's built-in font has no spell icons, stars, notes, gears or arrows. On a computer the system's
fonts fill in; a web export has no system fonts, so they would be boxes there. This draws the few symbols
the game uses from plain shapes, as a real (vector) font: any size, any colour, with outlines.
UiTheme.add_symbols() puts it behind the built-in font, so every text finds it by itself.

To add a symbol: draw it in glyphs() and re-run. A test fails when a text uses a character that
neither font has.

    pip install fonttools && python3 tools/gen_symbols.py
"""
import math
import os

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

OUT = os.path.join(os.path.dirname(__file__), "..", "Art", "Generated", "symbols.ttf")
UPM = 1000
MID = 357       # half the height of a capital letter in Godot's font: symbols are centred on it
SIDE = 60       # space left and right of a symbol
STROKE = 110    # line width: about 1 px at the smallest text size (9)


def circle(cx, cy, r, n=48, ry=None, turn=0.0):
    pts = []
    for i in range(n):
        a = math.tau * i / n
        x, y = r * math.cos(a), (ry or r) * math.sin(a)
        pts.append((cx + x * math.cos(turn) - y * math.sin(turn), cy + x * math.sin(turn) + y * math.cos(turn)))
    return pts


def star(cx, cy, r, points, inner):
    return [(cx + (r if i % 2 == 0 else r * inner) * math.sin(math.pi * i / points),
             cy + (r if i % 2 == 0 else r * inner) * math.cos(math.pi * i / points)) for i in range(points * 2)]


def _shift(a, b, c, d):
    """The corner b of the path a-b-c, moved by d to the right of the path (mitred)."""
    def normal(p, q):
        length = math.hypot(q[0] - p[0], q[1] - p[1])
        return ((q[1] - p[1]) / length, -(q[0] - p[0]) / length)
    n1 = normal(a, b) if a else normal(b, c)
    n2 = normal(b, c) if c else normal(a, b)
    k = d / (1 + n1[0] * n2[0] + n1[1] * n2[1])
    return (b[0] + (n1[0] + n2[0]) * k, b[1] + (n1[1] + n2[1]) * k)


def inset(poly, d):
    """A clockwise closed shape, shrunk by d on every side."""
    n = len(poly)
    return [_shift(poly[i - 1], poly[i], poly[(i + 1) % n], d) for i in range(n)]


def line(pts, width):
    """An open line drawn with a pen of this width."""
    def side(d):
        return [_shift(pts[i - 1] if i > 0 else None, pts[i], pts[i + 1] if i + 1 < len(pts) else None, d) for i in range(len(pts))]
    return side(width / 2) + side(-width / 2)[::-1]


def gear():
    pts = []
    for tooth in range(8):
        for at, r in [(-0.30, 290), (-0.19, 400), (0.19, 400), (0.30, 290)]:
            a = math.tau * (tooth + at) / 8
            pts.append((400 + r * math.sin(a), MID + r * math.cos(a)))
    return pts


def heart():
    pts = []
    for i in range(60):
        t = math.tau * i / 60
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((400 + x * 24, MID + 60 + y * 24))
    return pts


def sparkle():
    """Four long points with hollow sides."""
    pts = []
    for i in range(48):
        a = math.tau * i / 48
        c, s = math.cos(a), math.sin(a)
        pts.append((400 + 430 * math.copysign(abs(c) ** 3.0, c), MID + 430 * math.copysign(abs(s) ** 3.0, s)))
    return pts


def glyphs():
    """character: (filled shapes, holes)"""
    triangle = star(420, MID - 115, 480, 3, 0.5)[::2]
    big_star = star(420, MID - 40, 440, 5, 0.47)
    head = dict(r=165, ry=120, turn=0.35)
    arrow = [(300, 740), (560, 440), (365, 440), (365, -25), (235, -25), (235, 440), (40, 440)]
    return {
        # the spell icons look like the shapes the player draws (GestureGuide.points_for)
        "○": ([circle(400, MID, 380)], [circle(400, MID, 380 - STROKE)]),
        "△": ([triangle], [inset(triangle, STROKE * 0.9)]),
        "ϟ": ([line([(0, 640), (290, 80), (580, 640), (870, 80)], STROKE)], []),
        "★": ([big_star], []),
        "☆": ([big_star], [inset(big_star, 62)]),
        "⚙": ([gear()], [circle(400, MID, 130)]),
        "✦": ([sparkle()], []),
        "✓": ([line([(40, 330), (270, 90), (690, 640)], 140)], []),
        "♥": ([heart()], []),
        "♪": ([circle(180, 100, **head), [(250, 120), (250, 760), (335, 760), (335, 120)],
               [(300, 760), (335, 760), (400, 640), (530, 540), (560, 420), (510, 290), (480, 400), (300, 540)]], []),
        "♫": ([circle(180, 80, **head), circle(630, 130, **head), [(250, 100), (250, 660), (335, 660), (335, 100)],
               [(700, 150), (700, 710), (785, 710), (785, 150)], [(250, 560), (250, 690), (785, 760), (785, 630)]], []),
        "↑": ([arrow], []),
        "↓": ([[(x, 2 * MID - y) for x, y in arrow]], []),
    }


def _area(poly):
    return sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly))) / 2


def _draw(shapes, holes):
    everything = [p for s in shapes for p in s]
    left = min(x for x, _ in everything)
    width = max(x for x, _ in everything) - left
    pen = TTGlyphPen(None)
    for poly, clockwise in [(s, True) for s in shapes] + [(h, False) for h in holes]:
        if (_area(poly) < 0) != clockwise:
            poly = poly[::-1]
        pts = [(round(x - left + SIDE), round(y)) for x, y in poly]
        pen.moveTo(pts[0])
        for p in pts[1:]:
            pen.lineTo(p)
        pen.closePath()
    return pen.glyph(), round(width) + 2 * SIDE


def main():
    drawn = {".notdef": _draw([[(0, 0), (0, 700), (500, 700), (500, 0)]], [[(60, 60), (60, 640), (440, 640), (440, 60)]])}
    names = {}
    for char, (shapes, holes) in glyphs().items():
        name = "uni%04X" % ord(char)
        names[ord(char)] = name
        drawn[name] = _draw(shapes, holes)
    font = FontBuilder(UPM, isTTF=True)
    font.font.recalcTimestamp = False   # the same file every time
    font.setupGlyphOrder(list(drawn))
    font.setupCharacterMap(names)
    font.setupGlyf({n: g for n, (g, _) in drawn.items()})
    font.setupHorizontalMetrics({n: (w, SIDE) for n, (_, w) in drawn.items()})
    # less than Godot's font (1.07 / 0.29), so a symbol never makes a line of text taller
    font.setupHorizontalHeader(ascent=800, descent=-200)
    font.setupOS2(sTypoAscender=800, sTypoDescender=-200, usWinAscent=800, usWinDescent=200)
    font.setupNameTable({"familyName": "Shmittens Symbols", "styleName": "Regular"})
    font.setupPost()
    font.font["head"].created = font.font["head"].modified = 0
    font.save(OUT)
    print("wrote %s (%d symbols, %d bytes)" % (os.path.normpath(OUT), len(names), os.path.getsize(OUT)))


if __name__ == "__main__":
    main()
