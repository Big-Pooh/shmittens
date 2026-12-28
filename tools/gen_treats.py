#!/usr/bin/env python3
"""Icons for the ZOOMIES RUN treats (backlog 13), in the chibi pixel style of gen_cute_art.py.

16x16, drawn 5-6x larger by the game. One function per treat; the file is treat_<id>.png, with the
ids of ZoomiesRun.TREATS.   python3 tools/gen_treats.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gen_cute_art import (  # noqa: E402
    Canvas, BLUSH, CREAM, CYAN, EYE, GLASS, GOLD, GOLD_D, GREEN, GREEN_D, GREY, GREY_L, LILAC_L,
    MAGENTA, MAGENTA_D, MINT_L, ORANGE, PEACH, PINK, PINK_D, RED, SKY, SKY_L, WHITE)


def milk(c):
    """A bowl of warm milk with a heart on it."""
    c.ellipse(8, 6.5, 6.4, 2.4, SKY)
    c.ellipse(8, 6.5, 5.2, 1.6, WHITE)
    c.poly([(1.6, 7), (14.4, 7), (12, 13.5), (4, 13.5)], SKY)
    c.poly([(2.4, 7.8), (6, 7.8), (6.4, 13), (4.4, 13)], SKY_L)
    c.ellipse(8, 6.3, 4.6, 1.2, WHITE)
    c.set(7, 9, RED)
    c.set(9, 9, RED)
    c.rect(7, 10, 9, 10, RED)
    c.set(8, 11, RED)
    for x in (5, 9):   # steam
        c.set(x, 3, GREY_L)
        c.set(x + 1, 2, GREY_L)
        c.set(x, 1, GREY_L)


def claws(c):
    """A paw with three long claws."""
    c.ellipse(8, 10.5, 5.2, 4.2, PEACH)
    for x in (4, 8, 12):
        c.ellipse(x, 6.6, 2.0, 2.0, PEACH)
        c.rect(x - 1, 2, x - 1, 5, WHITE)
        c.rect(x, 1, x, 5, LILAC_L)
    c.ellipse(8, 11.2, 2.6, 1.9, PINK)


def nose(c):
    """A cheese wedge pulled in by a pink nose."""
    c.poly([(5, 8.5), (15, 4), (15, 12.5), (5, 12.5)], GOLD)
    c.rect(6, 11, 14, 12, GOLD_D)
    c.ellipse(11.5, 8.5, 1.3, 1.3, ORANGE)
    c.ellipse(8.5, 9.6, 0.9, 0.9, ORANGE)
    c.ellipse(3.6, 6, 2.6, 2.0, PINK)
    c.set(3, 5, WHITE)
    c.set(3, 8, PINK_D)
    c.line(5, 3, 8, 2, CYAN)
    c.line(5, 14, 8, 14, CYAN)


def pip(c):
    """Pip the hamster in his saucer (as in companion_pip.png), with a heart."""
    fur = (240, 190, 140, 255)
    c.ellipse(8, 11.5, 7.0, 2.6, (255, 200, 90, 255))
    c.ellipse(8, 10.8, 5.0, 1.2, CREAM)
    c.ellipse(8, 7.4, 4.2, 3.8, fur)
    c.ellipse(5.2, 4.4, 1.4, 1.4, fur)
    c.ellipse(10.8, 4.4, 1.4, 1.4, fur)
    c.set(5, 4, PINK)
    c.set(11, 4, PINK)
    c.rect(9, 6, 9, 7, EYE)
    c.rect(11, 6, 11, 7, EYE)
    c.set(11, 9, PINK_D)
    c.set(8, 9, BLUSH)
    c.set(1, 1, RED)
    c.set(3, 1, RED)
    c.rect(1, 2, 3, 2, RED)
    c.set(2, 3, RED)


def paws(c):
    """A paw print on a metronome's beat line."""
    c.ellipse(8, 10, 3.8, 3.0, PINK)
    for x, y in ((3.2, 6.6), (6.3, 4.2), (9.8, 4.2), (12.9, 6.6)):
        c.ellipse(x, y, 1.6, 1.9, PINK)
    c.ellipse(7.4, 9.4, 1.6, 1.0, BLUSH)
    c.rect(1, 14, 14, 14, GREEN)
    for x in (1, 5, 10, 14):
        c.set(x, 13, GREEN_D)


def fever(c):
    """Two flames: FEVER, twice as long."""
    for dx, s in ((5.2, 1.0), (11.2, 0.82)):
        base = 14
        c.ellipse(dx, base - 3.6 * s, 3.6 * s, 3.8 * s, RED)
        c.poly([(dx - 3.2 * s, base - 5 * s), (dx + 0.6, base - 12.5 * s), (dx + 3.2 * s, base - 5 * s)], RED)
        c.ellipse(dx, base - 2.9 * s, 2.3 * s, 2.7 * s, ORANGE)
        c.ellipse(dx, base - 2.2 * s, 1.2 * s, 1.6 * s, GOLD)


def bubble(c):
    """A cat face safe inside a soap bubble."""
    c.ellipse(8, 8, 6.8, 6.8, CYAN)
    c.ellipse(8, 8, 5.9, 5.9, GLASS)
    c.poly([(4.6, 7), (5, 3.8), (7.4, 6)], GREY)
    c.poly([(11.4, 7), (11, 3.8), (8.6, 6)], GREY)
    c.ellipse(8, 8.8, 3.9, 3.2, GREY)
    c.rect(6, 8, 6, 9, EYE)
    c.rect(9, 8, 9, 9, EYE)
    c.set(7, 10, PINK_D)
    c.set(8, 10, PINK_D)
    c.rect(3, 4, 3, 5, WHITE)
    c.set(4, 3, WHITE)


def yarn(c):
    """A ball of yarn tied with a bow, so it can't unravel."""
    c.ellipse(8, 9.2, 5.6, 5.2, MAGENTA)
    c.line(4, 7, 11, 13, MAGENTA_D)
    c.line(6, 5, 13, 10, MAGENTA_D)
    c.line(4, 11, 10, 5, PINK)
    c.poly([(7.6, 4), (3.4, 1.2), (3.4, 6)], GOLD)
    c.poly([(8.4, 4), (12.6, 1.2), (12.6, 6)], GOLD)
    c.rect(7, 3, 8, 4, GOLD_D)


def snack(c):
    """A fish cookie with a spell star."""
    c.ellipse(6.8, 8.6, 5.2, 3.8, ORANGE)
    c.poly([(10.6, 8.6), (15, 5), (15, 12.2)], ORANGE)
    c.ellipse(6.4, 9.2, 3.8, 2.2, PEACH)
    c.rect(3, 7, 3, 8, EYE)
    c.set(8, 8, CYAN)
    c.rect(7, 9, 9, 9, CYAN)
    c.set(8, 10, CYAN)
    for x, y in ((12, 2), (3, 3)):
        c.set(x, y, CYAN)
        c.set(x, y - 1, MINT_L)
        c.set(x, y + 1, MINT_L)
        c.set(x - 1, y, MINT_L)
        c.set(x + 1, y, MINT_L)


def stash(c):
    """A jar of catnip leaves."""
    c.rect(3, 5, 12, 14, GLASS)
    c.rect(4, 7, 11, 13, GREEN)
    c.line(5, 12, 10, 8, GREEN_D)
    c.line(5, 9, 8, 12, GREEN_D)
    c.rect(4, 3, 11, 4, GOLD)
    c.rect(4, 4, 11, 4, GOLD_D)
    c.poly([(7.5, 3), (4.5, 0.4), (9, 0.6)], GREEN)
    c.rect(4, 6, 4, 9, WHITE)


TREATS = [milk, claws, nose, pip, paws, fever, bubble, yarn, snack, stash]


def main():
    for draw in TREATS:
        c = Canvas(16, 16)
        draw(c)
        c.outline()
        name = "treat_%s.png" % draw.__name__
        c.save(name)
        blink = os.path.join(os.path.dirname(__file__), "..", "Art", "Generated", name.replace(".png", "_b.png"))
        if os.path.exists(blink):   # Canvas.save also writes the dancing cast's blink frame: not for icons
            os.remove(blink)
    print("wrote %d treat icons" % len(TREATS))


if __name__ == "__main__":
    main()
