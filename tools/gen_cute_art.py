#!/usr/bin/env python3
"""Cute placeholder sprites (playtest 2: "design all items, power-ups, enemies, bosses to be cute").

Chibi style: round bodies, big shiny eyes, blush, pastel colours, clockwork wind-up keys
(they're still robot mice), and a dark outline around every silhouette for readability.
Painted procedurally with simple shapes so it's easy to tweak; run after tools/gen_art.py
(it overwrites the same file names):   python3 tools/gen_cute_art.py
Enemies face LEFT (they fly in from the right). Replace any PNG with real art any time.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gen_art import write_png_rgba, OUT  # noqa: E402

INK = (52, 34, 72, 255)          # outline
EYE = (40, 26, 58, 255)
WHITE = (255, 255, 255, 255)
PINK = (255, 150, 185, 255)
PINK_D = (230, 100, 150, 255)
BLUSH = (255, 170, 195, 255)
LILAC = (214, 206, 240, 255)
LILAC_L = (238, 234, 252, 255)
PEACH = (255, 214, 178, 255)
PEACH_L = (255, 236, 214, 255)
MINT = (176, 236, 214, 255)
MINT_L = (218, 250, 236, 255)
SKY = (170, 205, 255, 255)
SKY_L = (214, 232, 255, 255)
STEEL = (150, 160, 190, 255)
GOLD = (255, 214, 90, 255)
GOLD_D = (226, 170, 50, 255)
ORANGE = (255, 160, 80, 255)
RED = (255, 90, 110, 255)
GREEN = (120, 220, 130, 255)
GREEN_D = (70, 170, 95, 255)
CREAM = (255, 244, 200, 255)
MAGENTA = (220, 110, 200, 255)
MAGENTA_D = (170, 70, 160, 255)
GREY = (196, 184, 204, 255)
GREY_L = (226, 218, 232, 255)
CYAN = (140, 235, 255, 255)
GLASS = (190, 240, 255, 255)


def ANIMATED(name):
    """Every mouse, boss and companion gets a blink/bob frame (shots and pickups don't)."""
    return not (name.startswith("shot") or name.startswith("hat_") or name.startswith("headband") or name.startswith("shield_plate") or name in ("enemy_shot.png", "player_shot.png", "cheese.png", "battery.png", "yarn.png", "mech_core.png", "popcorn.png", "corn_kernel.png", "cardboard_box.png"))


class Canvas:
    def __init__(self, w, h):
        self.w, self.h = w, h
        self.px = [[None] * w for _ in range(h)]

    def set(self, x, y, c):
        if 0 <= x < self.w and 0 <= y < self.h:
            self.px[y][x] = c

    def ellipse(self, cx, cy, rx, ry, c):
        for y in range(self.h):
            for x in range(self.w):
                dx, dy = (x + 0.5 - cx) / rx, (y + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0:
                    self.px[y][x] = c

    def rect(self, x0, y0, x1, y1, c):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.set(x, y, c)

    def poly(self, pts, c):
        for y in range(self.h):
            for x in range(self.w):
                px, py = x + 0.5, y + 0.5
                inside = False
                j = len(pts) - 1
                for i in range(len(pts)):
                    xi, yi = pts[i]
                    xj, yj = pts[j]
                    if (yi > py) != (yj > py) and px < (xj - xi) * (py - yi) / (yj - yi) + xi:
                        inside = not inside
                    j = i
                if inside:
                    self.px[y][x] = c

    def line(self, x0, y0, x1, y1, c):
        n = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(n + 1):
            self.set(round(x0 + (x1 - x0) * i / n), round(y0 + (y1 - y0) * i / n), c)

    def outline(self, c=INK):
        add = []
        for y in range(self.h):
            for x in range(self.w):
                if self.px[y][x] is None:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < self.w and 0 <= ny < self.h and self.px[ny][nx] not in (None, c):
                            add.append((x, y))
                            break
        for x, y in add:
            self.px[y][x] = c

    def eye(self, x, y, tall=2):
        """Big shiny eye: dark oval with a white highlight (x, y = top-left)."""
        self.rect(x, y, x + 1, y + tall, EYE)
        self.set(x, y, WHITE)

    def save(self, name):
        rows = [[c if c else (0, 0, 0, 0) for c in row] for row in self.px]
        write_png_rgba(os.path.join(OUT, name), rows)
        if ANIMATED(name):
            write_png_rgba(os.path.join(OUT, name.replace(".png", "_b.png")), self._blink_frame())

    def _blink_frame(self):
        """Sprint 2 animation: frame B = eyes closed (EYE pixels that have EYE below become the
        colour to their left; white highlights next to eyes become EYE) and the sprite bobbed
        down 1 px. The game swaps A/B on every beat, so the whole cast dances to the music."""
        px = [row[:] for row in self.px]
        for y in range(self.h - 1):
            for x in range(self.w):
                if px[y][x] == EYE and self.px[y + 1][x] == EYE:
                    px[y][x] = self.px[y][x - 1] if x > 0 and self.px[y][x - 1] not in (EYE, WHITE, None) else self.px[y][min(x + 1, self.w - 1)]
                elif px[y][x] == WHITE and any(self.px[y + dy][x + dx] == EYE for dx, dy in ((1, 0), (0, 1), (-1, 0)) if 0 <= x + dx < self.w and 0 <= y + dy < self.h):
                    px[y][x] = EYE
        shifted = [[None] * self.w] + px[:-1]
        return [[c if c else (0, 0, 0, 0) for c in row] for row in shifted]


def wind_key(c, x, y):
    """Clockwork wind-up key (they're robot mice)."""
    c.rect(x, y, x, y + 2, GOLD_D)
    c.rect(x + 1, y - 1, x + 2, y, GOLD)
    c.rect(x + 1, y + 2, x + 2, y + 3, GOLD)


def mouse(name, body, belly, w=24, h=19, accessory=None, stretch=1.0):
    c = Canvas(w, h)
    # tail (behind)
    c.line(w - 4, 13, w - 2, 11, PINK_D)
    c.line(w - 2, 11, w - 2, 9, PINK_D)
    c.ellipse(13, 11.5, 7.5 * stretch, 5.5, body)          # body
    c.ellipse(12, 13.5, 4.5 * stretch, 2.6, belly)         # belly
    c.ellipse(10, 3.6, 3.0, 3.0, body)                     # back ear
    c.ellipse(10, 3.6, 1.7, 1.7, PINK)
    c.ellipse(7.5, 8.5, 5.6, 5.0, body)                    # head
    c.ellipse(4.5, 3.4, 2.8, 2.8, body)                    # front ear
    c.ellipse(4.5, 3.4, 1.5, 1.5, PINK)
    c.set(1, 9, PINK_D)                                    # nose
    c.set(2, 9, PINK)
    c.eye(5, 6, 2)
    c.set(7, 10, BLUSH)
    c.set(8, 10, BLUSH)
    c.rect(8, 16, 9, 16, PINK_D)                           # feet
    c.rect(15, 16, 16, 16, PINK_D)
    if accessory:
        accessory(c)
    c.outline()
    c.save(name)


def gunner_bits(c):
    # orange cork popgun held in front + a tiny party hat
    c.rect(0, 12, 4, 13, ORANGE)
    c.set(0, 12, CREAM)
    c.set(0, 13, CREAM)
    c.poly([(6, 2), (9, 2), (7.5, -1)], RED)
    c.set(7, 0, GOLD)
    wind_key(c, 20, 6)


def grunt_bits(c):
    wind_key(c, 20, 6)


def dasher_bits(c):
    # racing goggles and a fluttering scarf
    c.rect(3, 6, 8, 6, GOLD_D)
    c.rect(4, 5, 6, 8, (255, 240, 140, 255))
    c.set(5, 6, EYE)
    c.set(5, 7, EYE)
    c.set(4, 5, WHITE)
    c.rect(10, 12, 14, 13, RED)
    c.line(14, 12, 18, 10, RED)
    c.line(14, 13, 19, 12, RED)


def shield_bits(c):
    # little knight helmet
    c.ellipse(8, 5.5, 5.2, 3.4, STEEL)
    c.rect(4, 5, 12, 5, (190, 200, 225, 255))
    c.set(9, 2, RED)
    c.set(10, 1, RED)
    c.eye(5, 7, 1)
    wind_key(c, 20, 6)


def plate():
    # a round pot-lid shield with a heart
    c = Canvas(7, 11)
    c.ellipse(3.5, 5.5, 3.0, 5.0, SKY)
    c.ellipse(3.5, 5.5, 2.0, 4.0, SKY_L)
    for x, y in ((2, 4), (4, 4), (2, 5), (3, 5), (4, 5), (3, 6)):
        c.set(x, y, PINK_D)
    c.outline()
    c.save("shield_plate.png")
    # MICE THAT LEARN (backlog 2): a trained mouse's plate is steel with a red band, whole and cracked
    for name, cracked in (("shield_plate_steel.png", False), ("shield_plate_cracked.png", True)):
        c = Canvas(7, 11)
        c.ellipse(3.5, 5.5, 3.0, 5.0, STEEL)
        c.ellipse(3.5, 5.5, 2.0, 4.0, (205, 214, 236, 255))
        c.rect(1, 5, 5, 6, RED)
        c.set(2, 3, WHITE)
        if cracked:
            for x, y in ((3, 3), (2, 4), (3, 5), (4, 6), (3, 7), (2, 8)):
                c.set(x, y, INK)
            for y in range(4):   # a corner has broken off
                for x in range(4 - y // 2, 7):
                    c.px[y][x] = None
        c.outline()
        c.save(name)


def tank():
    c = Canvas(32, 20)
    c.rect(0, 10, 7, 12, STEEL)                            # cannon
    c.ellipse(1.0, 11.0, 1.6, 2.2, PINK)                   # cannon ring
    c.ellipse(17, 16.5, 13, 3.2, (120, 110, 150, 255))     # treads
    for x in (8, 13, 18, 23, 27):
        c.ellipse(x, 16.5, 1.8, 1.8, GREY_L)
    c.ellipse(17, 12, 11, 4.2, MINT)                       # hull
    c.ellipse(17, 11, 8, 2.2, MINT_L)
    c.ellipse(23, 3.2, 2.8, 2.8, GREY)                     # back ear
    c.ellipse(23, 3.2, 1.5, 1.5, PINK)
    c.ellipse(18, 6.5, 6.0, 4.8, GREY)                     # mouse head peeking out
    c.ellipse(14, 2.6, 2.6, 2.6, GREY)                     # front ear
    c.ellipse(14, 2.6, 1.4, 1.4, PINK)
    c.set(12, 7, PINK_D)
    c.eye(15, 4, 2)
    c.set(17, 8, BLUSH)
    c.set(18, 8, BLUSH)
    c.rect(20, 9, 29, 9, GOLD)                             # hatch rim
    for x in (11, 17, 23):
        c.set(x, 13, (255, 255, 255, 255))                 # rivets
    c.outline()
    c.save("boss_tank.png")


def mothership():
    c = Canvas(36, 18)
    c.ellipse(18, 6.5, 8, 6, GLASS)                        # glass dome
    c.ellipse(14.5, 4, 2.2, 2.2, GREY)                     # pilot mouse ears
    c.ellipse(14.5, 4, 1.2, 1.2, PINK)
    c.ellipse(20, 4, 2.2, 2.2, GREY)
    c.ellipse(20, 4, 1.2, 1.2, PINK)
    c.ellipse(17, 8, 4.2, 3.5, GREY)                       # pilot head
    c.eye(15, 6, 2)
    c.set(13, 9, PINK_D)
    c.set(17, 9, BLUSH)
    c.set(21, 3, WHITE)                                    # dome shine
    c.set(22, 4, WHITE)
    c.ellipse(18, 12, 17, 4.5, GOLD)                       # cheese saucer
    c.ellipse(18, 11, 14, 2.0, CREAM)
    for x, y in ((6, 12), (12, 14), (24, 14), (29, 12), (18, 13)):
        c.ellipse(x, y, 1.4, 1.0, GOLD_D)                  # cheese holes
    for x in (8, 14, 22, 28):
        c.set(x, 16, PINK)                                 # lights
    c.outline()
    c.save("boss_mothership.png")


def rat_king():
    c = Canvas(28, 24)
    c.line(23, 19, 26, 16, PINK_D)                         # tail
    c.line(26, 16, 26, 13, PINK_D)
    c.ellipse(16, 16, 10, 7, MAGENTA)                      # cape
    c.ellipse(16, 15, 7, 2.5, MAGENTA_D)
    c.ellipse(14, 16, 8, 6.5, GREY)                        # chubby body
    c.ellipse(13, 18, 5, 3.5, GREY_L)                      # belly
    c.ellipse(14, 7.5, 3.2, 3.2, GREY)                     # back ear
    c.ellipse(14, 7.5, 1.8, 1.8, PINK)
    c.ellipse(9, 11, 6.5, 5.5, GREY)                       # head
    c.ellipse(5.5, 6.5, 3.0, 3.0, GREY)                    # front ear
    c.ellipse(5.5, 6.5, 1.6, 1.6, PINK)
    # crown with jewels
    c.rect(6, 3, 12, 5, GOLD)
    for x in (6, 9, 12):
        c.set(x, 1, GOLD)
        c.set(x, 2, GOLD)
    c.set(7, 4, RED)
    c.set(9, 4, CYAN)
    c.set(11, 4, RED)
    c.set(2, 12, PINK_D)                                   # nose
    c.set(3, 12, PINK)
    c.eye(6, 9, 2)
    c.line(3, 14, 6, 13, EYE)                              # royal moustache
    c.set(9, 13, BLUSH)
    c.set(10, 13, BLUSH)
    c.rect(10, 22, 11, 22, PINK_D)                         # feet
    c.rect(17, 22, 18, 22, PINK_D)
    c.outline()
    c.save("boss_rat_king.png")


def cheese():
    # a chunky smiling cheese wedge
    c = Canvas(13, 11)
    c.poly([(0, 10.5), (12.5, 10.5), (12.5, 1.5), (0, 5.5)], GOLD)
    c.poly([(0, 5.5), (12.5, 1.5), (12.5, 3.2), (0, 6.6)], CREAM)   # top face
    c.ellipse(10.5, 8.5, 1.1, 1.1, GOLD_D)
    c.ellipse(2.5, 9.0, 0.9, 0.9, GOLD_D)
    c.set(5, 7, EYE)                                       # happy face
    c.set(8, 7, EYE)
    c.set(6, 9, PINK_D)
    c.set(7, 9, PINK_D)
    c.set(4, 8, BLUSH)
    c.set(9, 8, BLUSH)
    c.outline()
    c.save("cheese.png")


def battery():
    c = Canvas(9, 13)
    c.rect(3, 0, 5, 1, GREY_L)
    c.rect(1, 2, 7, 11, GREEN)
    c.rect(1, 2, 7, 3, GREEN_D)
    c.set(3, 6, EYE)                                       # face
    c.set(5, 6, EYE)
    c.set(4, 8, PINK_D)
    c.set(2, 7, BLUSH)
    c.set(6, 7, BLUSH)
    c.outline()
    c.save("battery.png")


def yarn():
    c = Canvas(12, 12)
    c.ellipse(5.5, 5.5, 5.0, 5.0, PINK)
    c.line(2, 3, 8, 9, PINK_D)
    c.line(3, 2, 9, 8, PINK_D)
    c.line(2, 7, 6, 3, (255, 200, 220, 255))
    c.line(9, 9, 11, 11, PINK_D)                           # loose strand
    c.set(4, 4, WHITE)
    c.outline()
    c.save("yarn.png")


def enemy_shot():
    # a hot-pink candy bubble with a white core: cute but very visible
    c = Canvas(8, 8)
    c.ellipse(4, 4, 3.5, 3.5, (255, 80, 160, 255))
    c.ellipse(4, 4, 2.0, 2.0, (255, 200, 230, 255))
    c.set(3, 3, WHITE)
    c.outline((120, 20, 80, 255))
    c.save("enemy_shot.png")


def player_shot():
    # a little star of yarn-light
    c = Canvas(10, 6)
    c.ellipse(5, 3, 4.5, 2.2, CYAN)
    c.ellipse(5.5, 3, 2.5, 1.2, WHITE)
    c.save("player_shot.png")


def laser_shot():
    c = Canvas(16, 4)
    c.rect(0, 1, 15, 2, RED)
    c.rect(2, 1, 15, 1, (255, 200, 210, 255))
    c.ellipse(14, 2, 2, 2, (255, 60, 90, 255))             # the laser-pointer dot
    c.set(14, 1, WHITE)
    c.save("shot_laser.png")


def fish_shot():
    # swims to the right (the shot rotates to its velocity): tail left, head right
    c = Canvas(11, 7)
    c.poly([(3.2, 3.5), (0.2, 0.5), (0.2, 6.5)], ORANGE)   # tail
    c.ellipse(6.5, 3.5, 4.2, 2.6, ORANGE)
    c.set(8, 2, EYE)
    c.set(5, 4, (255, 210, 150, 255))
    c.outline()
    c.save("shot_fish.png")


def rice_shot():
    # a small grain that points along its flight (drawn pointing right)
    c = Canvas(9, 5)
    c.ellipse(4.5, 2.5, 4.0, 1.6, (120, 255, 200, 255))
    c.ellipse(5.0, 2.5, 2.0, 0.8, WHITE)
    c.outline((30, 110, 90, 255))
    c.save("shot_rice.png")


def orb_shot():
    # a big slow bubble
    c = Canvas(12, 12)
    c.ellipse(6, 6, 5.5, 5.5, (190, 140, 255, 255))
    c.ellipse(6, 6, 3.6, 3.6, (235, 215, 255, 255))
    c.set(4, 3, WHITE)
    c.set(4, 4, WHITE)
    c.set(3, 4, WHITE)
    c.outline((80, 40, 130, 255))
    c.save("shot_orb.png")


def companion_pip():
    # Pip: a hamster pilot in a tiny round saucer (faces right, flies with the cat)
    c = Canvas(16, 14)
    c.ellipse(8, 10.5, 7.5, 2.6, (255, 200, 90, 255))         # saucer
    c.ellipse(8, 9.8, 5.0, 1.2, (255, 235, 160, 255))
    c.ellipse(8, 6, 4.2, 3.8, (240, 190, 140, 255))           # hamster head
    c.ellipse(5.2, 3.0, 1.4, 1.4, (240, 190, 140, 255))
    c.ellipse(10.8, 3.0, 1.4, 1.4, (240, 190, 140, 255))
    c.set(5, 3, PINK)
    c.set(11, 3, PINK)
    c.set(9, 5, EYE)
    c.set(10, 5, EYE)
    c.set(10, 4, WHITE)
    c.set(11, 7, PINK_D)
    c.set(8, 7, BLUSH)
    c.outline()
    c.save("companion_pip.png")


def companion_nori():
    # Nori: a little black-and-white engineer kitten with goggles and a jetpack
    c = Canvas(16, 14)
    c.rect(1, 6, 3, 10, STEEL)                                 # jetpack
    c.set(1, 11, ORANGE)
    c.set(2, 12, GOLD)
    c.ellipse(8.5, 9.5, 5.0, 3.6, (70, 66, 86, 255))           # body
    c.ellipse(9.5, 10.5, 2.6, 1.8, WHITE)
    c.ellipse(9.5, 5.5, 4.2, 3.6, (70, 66, 86, 255))           # head
    c.poly([(6, 3.5), (7, 0.5), (8.5, 3)], (70, 66, 86, 255))  # ears
    c.poly([(10.5, 3), (12, 0.5), (13, 3.5)], (70, 66, 86, 255))
    c.rect(8, 4, 13, 4, GOLD_D)                                # goggles
    c.rect(10, 4, 12, 5, (255, 240, 140, 255))
    c.set(11, 5, EYE)
    c.set(13, 7, PINK)
    c.set(12, 7, BLUSH)
    c.outline()
    c.save("companion_nori.png")


def companion_kiwi():
    # Kiwi: a round little green bird
    c = Canvas(15, 13)
    c.ellipse(7, 7, 5.8, 5.2, (130, 220, 120, 255))
    c.ellipse(7.5, 8.5, 3.6, 3.0, (210, 250, 190, 255))
    c.poly([(2, 6), (5, 8), (2, 10)], (90, 180, 90, 255))     # wing
    c.poly([(12, 6.5), (14.6, 7.5), (12, 8.5)], ORANGE)        # beak
    c.set(10, 5, EYE)
    c.set(10, 4, WHITE)
    c.set(9, 8, BLUSH)
    c.set(6, 1, (90, 180, 90, 255))                            # tuft
    c.set(7, 2, (90, 180, 90, 255))
    c.outline()
    c.save("companion_kiwi.png")


def _draw_sho(c):
    # SHOCIREL "Sho": a chibi buff demon-lord mouse (faces left). Shirtless muscles, horns,
    # a cape, wrestling trunks and a champion belt - cartoon-cute, nothing explicit.
    SKIN = (176, 150, 196, 255)
    SKIN_L = (206, 184, 222, 255)
    CAPE = (150, 30, 60, 255)
    CAPE_D = (110, 20, 45, 255)
    HORN = (255, 236, 180, 255)
    c.poly([(18, 10), (36, 12), (37, 33), (16, 33)], CAPE)          # cape behind
    c.poly([(22, 14), (35, 15), (35, 32), (24, 32)], CAPE_D)
    c.line(33, 26, 37, 22, PINK_D)                                    # tail
    c.ellipse(19, 21, 9, 8, SKIN)                                     # chest
    c.ellipse(15.5, 19, 3.6, 2.6, SKIN_L)                             # pecs
    c.ellipse(22.5, 19, 3.6, 2.6, SKIN_L)
    for y in (23, 25):                                                # abs
        c.rect(17, y, 18, y, SKIN_L)
        c.rect(20, y, 21, y, SKIN_L)
    c.ellipse(8, 20, 4.5, 5.5, SKIN)                                  # big front arm (flexing)
    c.ellipse(6.5, 14, 3.4, 3.4, SKIN)                                # bicep
    c.ellipse(6.5, 13.4, 1.8, 1.4, SKIN_L)
    c.ellipse(29, 21, 4.0, 5.0, SKIN)                                 # back arm
    c.rect(12, 27, 26, 30, (60, 40, 120, 255))                        # trunks
    c.rect(12, 27, 26, 27, GOLD)                                      # champion belt
    c.ellipse(19, 27.5, 2.0, 1.5, GOLD_D)
    c.rect(14, 31, 16, 32, SKIN)                                      # legs
    c.rect(22, 31, 24, 32, SKIN)
    c.ellipse(17, 8.5, 6.5, 5.5, SKIN)                                # head
    c.ellipse(22, 3.5, 2.8, 2.8, SKIN)                                # ears
    c.ellipse(22, 3.5, 1.5, 1.5, PINK)
    c.ellipse(12.5, 3.5, 2.6, 2.6, SKIN)
    c.ellipse(12.5, 3.5, 1.4, 1.4, PINK)
    c.poly([(14, 4), (12, -0.5), (16, 3)], HORN)                      # horns
    c.poly([(19, 3), (21, -0.5), (21.5, 3.5)], HORN)
    c.rect(12, 6, 15, 6, EYE)                                         # angry brow
    c.rect(13, 7, 14, 8, (255, 60, 80, 255))                          # glowing eye
    c.set(13, 7, WHITE)
    c.set(10, 10, PINK_D)                                             # nose
    c.rect(12, 11, 15, 11, EYE)                                       # smirk
    c.set(16, 10, EYE)
    c.outline()


def sho():
    c = Canvas(38, 34)
    _draw_sho(c)
    c.save("boss_sho.png")


def mech():
    # PAWFRAME MK-IX ("MECHA-MEOW"): a slim, armoured real-robot frame in the anime tradition,
    # deliberately NOT Gundam trade dress: cat-ear antennae instead of a V-fin, a single visor
    # instead of a twin-eye face, pastel lilac/mint with gold trim instead of the tricolour.
    # Faces right; beam rifle in the right hand, thruster backpack behind.
    LILAC = (206, 190, 245, 255)
    LILAC_D = (150, 130, 205, 255)
    MINT_ = (170, 240, 215, 255)
    TRIM = (255, 215, 110, 255)
    VISOR = (120, 240, 255, 255)
    FRAME = (90, 84, 120, 255)
    c = Canvas(36, 40)
    # thruster backpack + flames
    c.rect(5, 12, 10, 22, LILAC_D)
    c.rect(3, 14, 5, 20, FRAME)
    c.poly([(3, 21), (0.5, 26), (5, 23)], (255, 170, 90, 255))
    c.poly([(5, 23), (3.5, 29), (8, 24)], (255, 220, 120, 255))
    # legs
    c.rect(12, 28, 15, 36, LILAC)
    c.rect(19, 28, 22, 36, LILAC)
    c.rect(11, 36, 16, 38, FRAME)
    c.rect(18, 36, 24, 38, FRAME)
    c.rect(12, 31, 15, 31, TRIM)
    c.rect(19, 31, 22, 31, TRIM)
    # waist + torso
    c.rect(12, 25, 22, 28, FRAME)
    c.rect(16, 25, 18, 28, TRIM)
    c.poly([(10, 13), (24, 13), (23, 25), (11, 25)], MINT_)
    c.rect(11, 13, 23, 14, TRIM)
    c.ellipse(17, 19, 2.4, 2.2, (255, 130, 160, 255))          # heart core
    c.set(16, 18, WHITE)
    # shoulder armour
    c.ellipse(9.5, 14, 3.6, 3.0, LILAC)
    c.ellipse(25, 14, 3.6, 3.0, LILAC)
    c.rect(7, 16, 12, 16, TRIM)
    # right arm forward with the beam rifle
    c.rect(24, 16, 27, 20, LILAC_D)
    c.rect(26, 19, 35, 21, FRAME)
    c.rect(33, 18, 35, 18, VISOR)
    # head: helmet, single visor, cat-ear antennae
    c.ellipse(17, 8, 5.2, 4.6, LILAC)
    c.rect(13, 7, 21, 9, VISOR)
    c.set(20, 7, WHITE)
    c.poly([(12.5, 5), (13.5, 0.5), (16, 4)], TRIM)             # cat-ear antenna L
    c.poly([(18, 4), (20.5, 0.5), (21.5, 5)], TRIM)             # cat-ear antenna R
    c.rect(16, 11, 18, 12, FRAME)                                 # chin vent
    c.outline()
    c.save("mech.png")


def mech_core():
    # the rare golden power-up that summons the mech
    c = Canvas(13, 13)
    c.ellipse(6.5, 6.5, 6.0, 6.0, GOLD)
    c.ellipse(6.5, 6.5, 3.5, 3.5, (255, 245, 190, 255))
    for x, y in ((6, 0), (6, 12), (0, 6), (12, 6)):
        c.set(x, y, GOLD_D)
    c.ellipse(6.5, 6.5, 1.5, 1.5, (255, 120, 140, 255))
    c.set(4, 4, WHITE)
    c.outline((150, 100, 20, 255))
    c.save("mech_core.png")


def weaver_bits(c):
    # propeller beanie
    c.ellipse(8, 3.0, 4.2, 2.0, (255, 120, 160, 255))
    c.rect(7, 0, 9, 0, GOLD)
    c.rect(4, 0, 6, 0, (140, 200, 255, 255))
    c.rect(10, 0, 12, 0, (140, 200, 255, 255))
    wind_key(c, 20, 6)


def turret():
    # a sturdy dome turret with a mouse peeking out (faces left)
    c = Canvas(24, 20)
    c.rect(2, 15, 21, 19, (120, 110, 150, 255))                # base
    c.ellipse(12, 13, 9.5, 7.5, (190, 200, 230, 255))          # dome
    c.ellipse(12, 11, 6.0, 4.0, GLASS)
    c.rect(0, 11, 5, 13, STEEL)                                 # cannon
    c.ellipse(0.8, 12, 1.3, 1.8, PINK)
    c.ellipse(11, 4.5, 2.2, 2.2, GREY)                          # mouse ears in the dome
    c.ellipse(11, 4.5, 1.1, 1.1, PINK)
    c.ellipse(15, 4.5, 2.2, 2.2, GREY)
    c.ellipse(15, 4.5, 1.1, 1.1, PINK)
    c.ellipse(13, 9.5, 3.2, 2.8, GREY)
    c.set(11, 9, EYE)
    c.set(10, 10, PINK_D)
    c.set(14, 11, BLUSH)
    for x in (5, 12, 19):
        c.set(x, 17, GOLD)
    c.outline()
    c.save("turret.png")


def tanky_jr():
    # a mini toy tank driven by a baby mouse with a pacifier (faces left)
    c = Canvas(24, 16)
    c.rect(0, 9, 5, 10, STEEL)
    c.ellipse(13, 13, 10, 2.6, (120, 110, 150, 255))
    for x in (6, 11, 16, 20):
        c.ellipse(x, 13, 1.4, 1.4, GREY_L)
    c.ellipse(13, 10, 8, 3.2, (255, 200, 170, 255))
    c.ellipse(14, 5.5, 4.5, 3.8, GREY)
    c.ellipse(11.5, 2.2, 2.0, 2.0, GREY)
    c.ellipse(11.5, 2.2, 1.0, 1.0, PINK)
    c.ellipse(17, 2.2, 2.0, 2.0, GREY)
    c.ellipse(17, 2.2, 1.0, 1.0, PINK)
    c.set(12, 5, EYE)
    c.ellipse(10.2, 7.2, 1.3, 1.1, (120, 200, 255, 255))      # pacifier
    c.set(15, 7, BLUSH)
    c.outline()
    c.save("boss_tanky_jr.png")


def saucer_scout():
    # a small scouting dish with a periscope and a searchlight
    c = Canvas(26, 16)
    c.rect(15, 0, 16, 5, STEEL)                                 # periscope
    c.rect(12, 0, 15, 1, STEEL)
    c.set(12, 1, CYAN)
    c.ellipse(13, 7, 5.5, 4, GLASS)
    c.ellipse(13, 8.2, 3.0, 2.5, GREY)
    c.set(12, 8, EYE)
    c.ellipse(13, 11, 12.5, 3.3, (150, 230, 200, 255))
    c.ellipse(13, 10.4, 9, 1.4, (210, 250, 235, 255))
    c.poly([(1, 11), (-2, 9), (-2, 13)], (255, 250, 180, 255))  # searchlight lens
    for x in (5, 13, 21):
        c.set(x, 14, PINK)
    c.outline()
    c.save("boss_saucer_scout.png")


def royal_guard():
    # a knight mouse with a plumed helmet, a round shield and a spear (faces left)
    c = Canvas(24, 26)
    c.line(0, 6, 9, 15, (200, 170, 120, 255))                   # spear shaft
    c.poly([(0, 6), (-1, 2), (3, 5)], STEEL)                     # spear tip
    c.ellipse(14, 17, 7, 7, (190, 200, 230, 255))                # armour body
    c.ellipse(13, 19, 4, 3.5, (220, 228, 245, 255))
    c.ellipse(19, 17, 4, 5.5, (230, 90, 120, 255))               # round shield (back)
    c.set(19, 17, GOLD)
    c.ellipse(12, 8.5, 5.2, 4.6, GREY)                           # head
    c.ellipse(12, 7, 5.4, 3.2, STEEL)                            # helmet
    c.rect(8, 8, 15, 8, (200, 210, 235, 255))
    c.poly([(13, 4), (17, -0.5), (18, 3)], RED)                  # plume
    c.set(9, 9, EYE)
    c.set(7, 10, PINK_D)
    c.set(11, 11, BLUSH)
    c.rect(11, 24, 12, 25, PINK_D)
    c.rect(16, 24, 17, 25, PINK_D)
    c.outline()
    c.save("boss_royal_guard.png")


def splitter_bits(c):
    # a zipper down the middle: it splits in two
    for y in range(7, 16, 2):
        c.set(12, y, GOLD_D)
        c.set(13, y + 1, GOLD_D)
    wind_key(c, 20, 6)


def bomber_bits(c):
    # carries a round cartoon bomb under a little balloon
    c.line(16, 1, 16, 6, INK)
    c.ellipse(16, 0.5, 2.6, 2.6, (255, 120, 160, 255))
    c.ellipse(5, 16, 2.4, 2.4, (70, 60, 90, 255))
    c.set(6, 13, ORANGE)
    c.set(7, 12, GOLD)


def hats():
    # Sprint 4 cosmetics: little hats drawn on Shmitten's head (16x12 each)
    designs = {
        "hat_party": lambda c: (c.poly([(4, 11.5), (12, 11.5), (8, 0.5)], (255, 120, 170, 255)), c.line(6, 8, 10, 8, GOLD), c.line(5, 10, 11, 10, CYAN), c.ellipse(8, 1, 1.4, 1.4, GOLD)),
        "hat_flowers": lambda c: [c.ellipse(x, 8, 2.2, 2.2, col) for x, col in ((3, PINK), (8, GOLD), (13, (190, 140, 255, 255)))] + [c.set(x, 8, WHITE) for x in (3, 8, 13)],
        "hat_headphones": lambda c: (c.line(2, 9, 2, 4, STEEL), c.line(2, 4, 14, 4, STEEL), c.line(14, 4, 14, 9, STEEL), c.ellipse(2, 10, 2.2, 2.4, (255, 120, 170, 255)), c.ellipse(14, 10, 2.2, 2.4, (255, 120, 170, 255))),
        "hat_wizard": lambda c: (c.poly([(2, 11.5), (14, 11.5), (9, 0.5)], (120, 90, 220, 255)), c.rect(1, 10, 15, 11, (90, 60, 190, 255)), c.set(8, 5, GOLD), c.set(10, 8, GOLD)),
        "hat_crown": lambda c: (c.rect(3, 7, 13, 11, GOLD), c.poly([(3, 7.5), (3, 2.5), (6, 6)], GOLD), c.poly([(6.5, 6), (8, 1.5), (9.5, 6)], GOLD), c.poly([(10, 6), (13, 2.5), (13, 7.5)], GOLD), c.set(8, 9, RED), c.set(5, 9, CYAN), c.set(11, 9, CYAN)),
        "hat_halo": lambda c: (c.ellipse(8, 6, 6.5, 2.4, (255, 240, 150, 255)), c.ellipse(8, 6, 4.5, 1.2, (0, 0, 0, 0))),
    }
    for name, draw in designs.items():
        c = Canvas(16, 12)
        draw(c)
        if name == "hat_halo":
            for y in range(c.h):
                for x in range(c.w):
                    if c.px[y][x] == (0, 0, 0, 0):
                        c.px[y][x] = None
        c.outline()
        c.save(name + ".png")


def headband():
    """MICE THAT LEARN (backlog 2): the red headband of a trained mouse, on the 24x19 canvas of mouse() so
    it sits on any of them. The second frame (off beats) is the bobbed one, with the tails flicked down."""
    for name, drop, tails in (("headband.png", 0, (3, 1)), ("headband_b.png", 1, (6, 9))):
        c = Canvas(24, 19)
        c.rect(3, 4 + drop, 12, 5 + drop, RED)
        c.rect(5, 4 + drop, 7, 4 + drop, (255, 170, 175, 255))   # shine
        for i, end in enumerate(tails):   # two tails from the knot at the back of the head
            c.line(13, 4 + drop + i, 19 - i, end, RED)
            c.line(13, 5 + drop + i, 19 - i, end + 1, (205, 45, 75, 255))
        c.rect(12, 3 + drop, 13, 6 + drop, (205, 45, 75, 255))   # knot
        c.outline()
        c.save(name)


def big_cheese():
    # THE BIG CHEESE: a giant cheese-wheel robot with a tiny mouse pilot window (faces left)
    c = Canvas(32, 28)
    c.ellipse(16, 15, 14, 12, GOLD)
    c.ellipse(16, 13, 11, 8, (255, 230, 120, 255))
    for x, y, r in ((8, 18, 2.2), (22, 21, 1.8), (24, 10, 1.6), (11, 9, 1.4), (18, 24, 1.3)):
        c.ellipse(x, y, r, r, GOLD_D)
    c.ellipse(13, 12, 4.5, 3.5, GLASS)
    c.ellipse(12, 12.5, 2.4, 2.0, GREY)
    c.ellipse(10.5, 10, 1.2, 1.2, GREY)
    c.ellipse(13.5, 10, 1.2, 1.2, GREY)
    c.set(11, 12, EYE)
    c.rect(2, 13, 4, 15, STEEL)                      # cheese cannon
    c.ellipse(1.5, 14, 1.3, 1.8, (255, 140, 90, 255))
    c.rect(9, 26, 11, 27, PINK_D)
    c.rect(21, 26, 23, 27, PINK_D)
    c.outline()
    c.save("boss_big_cheese.png")


def dj_squeak():
    # DJ SQUEAK: a party mouse behind a turntable, headphones, shades
    c = Canvas(32, 28)
    c.rect(2, 17, 30, 26, (60, 40, 90, 255))           # deck
    c.ellipse(10, 18, 6, 2.2, (40, 30, 60, 255))       # records
    c.ellipse(24, 18, 6, 2.2, (40, 30, 60, 255))
    c.ellipse(10, 18, 1.5, 0.8, (255, 100, 190, 255))
    c.ellipse(24, 18, 1.5, 0.8, (120, 220, 255, 255))
    for x, col in ((6, (255, 100, 190, 255)), (16, (120, 220, 255, 255)), (26, GOLD)):
        c.rect(x, 22, x + 2, 24, col)                   # neon lights
    c.ellipse(16, 10, 7, 6, GREY)                      # head
    c.ellipse(10.5, 4, 2.8, 2.8, GREY)
    c.ellipse(10.5, 4, 1.4, 1.4, PINK)
    c.ellipse(21.5, 4, 2.8, 2.8, GREY)
    c.ellipse(21.5, 4, 1.4, 1.4, PINK)
    c.line(9, 6, 23, 6, STEEL)                         # headphones
    c.ellipse(9, 9, 1.8, 2.2, (255, 100, 190, 255))
    c.ellipse(23, 9, 1.8, 2.2, (255, 100, 190, 255))
    c.rect(11, 9, 21, 10, EYE)                         # shades
    c.set(13, 9, WHITE)
    c.set(18, 9, WHITE)
    c.rect(14, 13, 18, 13, PINK_D)                     # grin
    c.outline()
    c.save("boss_dj_squeak.png")


def frostbite():
    # CAPTAIN FROSTBITE: an ice-captain mouse on a snowflake sled (faces left)
    ICE = (190, 235, 255, 255)
    c = Canvas(32, 28)
    c.rect(3, 22, 29, 24, ICE)                         # sled
    c.line(2, 21, 4, 24, STEEL)
    c.ellipse(17, 16, 8, 6, (160, 200, 240, 255))      # coat
    c.ellipse(17, 17, 4, 3, WHITE)
    c.ellipse(13, 9, 5.5, 5, GREY)                     # head
    c.ellipse(9, 4.5, 2.4, 2.4, GREY)
    c.ellipse(9, 4.5, 1.2, 1.2, PINK)
    c.rect(8, 3, 18, 5, (90, 140, 220, 255))           # captain hat
    c.rect(10, 1, 16, 3, (90, 140, 220, 255))
    c.set(13, 2, GOLD)
    c.set(10, 9, EYE)
    c.set(8, 11, PINK_D)
    c.line(5, 12, 9, 13, WHITE)                        # frosty moustache
    for x, y in ((25, 6), (28, 12), (5, 18)):
        c.set(x, y, WHITE)
        c.set(x + 1, y, ICE)
        c.set(x, y + 1, ICE)
    c.outline()
    c.save("boss_frostbite.png")


def sho_max():
    # SHO, MAXIMUM FLEX: Sho's rematch form - same buff mouse, golden aura and gold trunks
    sho()   # draw the base first, then recolour into a new file
    import struct, zlib
    src = os.path.join(OUT, "boss_sho.png")
    # re-render with a palette swap: reuse the Canvas by re-running sho() into a fresh canvas
    c = Canvas(42, 38)
    base = Canvas(38, 34)
    _draw_sho(base)
    for y in range(base.h):
        for x in range(base.w):
            px = base.px[y][x]
            if px is None:
                continue
            if px == (60, 40, 120, 255):
                px = GOLD
            elif px == (150, 30, 60, 255):
                px = (255, 170, 60, 255)
            elif px == (110, 20, 45, 255):
                px = (220, 120, 40, 255)
            c.px[y + 2][x + 2] = px
    for y in range(c.h):
        for x in range(c.w):
            if c.px[y][x] is None and any(0 <= x + dx < c.w and 0 <= y + dy < c.h and c.px[y + dy][x + dx] not in (None, (255, 230, 140, 160)) for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2))):
                c.px[y][x] = (255, 230, 140, 160)          # golden aura
    c.save("boss_sho_max.png")


def interlude_props():
    # v0.12 interludes: a big cheese wheel, a stripy sock, a rubber duck
    c = Canvas(16, 16)
    c.ellipse(8, 8, 7, 7, GOLD)
    c.ellipse(8, 8, 5, 5, CREAM)
    for x, y in ((6, 6), (10, 9), (7, 11)):
        c.ellipse(x, y, 1.2, 1.2, GOLD_D)
    c.outline()
    c.save("cheese_wheel.png")
    c = Canvas(12, 16)
    c.rect(3, 1, 8, 10, WHITE)
    c.rect(3, 9, 10, 13, WHITE)
    for y in (2, 5, 8):
        c.rect(3, y, 8, y, PINK)
    c.rect(8, 11, 10, 13, PINK_D)
    c.rect(3, 1, 8, 1, SKY)
    c.outline()
    c.save("sock.png")
    c = Canvas(16, 14)
    c.ellipse(8, 9, 6, 4, GOLD)
    c.ellipse(5, 5, 3.2, 3.2, GOLD)
    c.rect(1, 5, 2, 6, ORANGE)
    c.set(4, 4, EYE)
    c.outline()
    c.save("rubber_duck.png")


def cheese_courier():
    # surprise visitor (backlog 4): a flying cheese wheel with a mouse under a glass dome
    c = Canvas(44, 30)
    c.ellipse(22, 11, 10, 10, GLASS)                             # dome
    c.ellipse(22, 11, 8.6, 8.6, SKY_L)
    c.ellipse(17.5, 7, 2.6, 2.6, LILAC)                          # the pilot: ears, head, nose
    c.ellipse(17.5, 7, 1.4, 1.4, PINK)
    c.ellipse(25.5, 7, 2.6, 2.6, LILAC)
    c.ellipse(25.5, 7, 1.4, 1.4, PINK)
    c.ellipse(21.5, 12, 6, 5, LILAC)
    c.eye(18, 10)
    c.eye(23, 10)
    c.set(21, 13, PINK_D)
    c.set(17, 14, BLUSH)
    c.set(26, 14, BLUSH)
    c.line(27, 4, 29, 6, WHITE)                                  # a glint on the glass
    c.ellipse(22, 20, 21, 6, GOLD)                               # hull: a cheese wheel on its side
    c.ellipse(22, 18, 17, 2.8, CREAM)
    for x, y, r in ((8, 20, 1.6), (15, 23, 1.8), (24, 22, 1.4), (31, 23, 2.0), (38, 20, 1.5)):
        c.ellipse(x, y, r, r, GOLD_D)
    c.rect(18, 26, 25, 27, ORANGE)                               # the engine
    c.outline()
    c.save("cheese_courier.png")


def interlude_props_2():
    # three more interludes (backlog 5): a corn kernel and what it pops into, a soap bubble, a moving box
    c = Canvas(12, 14)
    c.ellipse(6, 8.5, 4.6, 4.6, GOLD)
    c.poly([(2, 7), (6, 0.5), (10, 7)], GOLD)
    c.line(4, 5, 4, 8, CREAM)
    c.poly([(1, 7), (5, 10), (6, 13.5), (2.5, 12)], GREEN)       # the husk: it is no piece of cheese
    c.poly([(11, 7), (7, 10), (6, 13.5), (9.5, 12)], GREEN_D)
    c.outline()
    c.save("corn_kernel.png")
    c = Canvas(20, 18)
    for x, y, r in ((6, 7, 4.6), (13, 6, 4.8), (5.5, 12, 4), (14, 12, 4.4), (10, 10, 5)):
        c.ellipse(x, y, r, r, WHITE)
    for x, y in ((7, 8), (13, 7), (12, 13)):
        c.ellipse(x, y, 1.6, 1.3, CREAM)
    c.ellipse(10, 11, 1.5, 1.2, GOLD)
    c.outline()
    c.save("popcorn.png")
    c = Canvas(24, 24)
    c.ellipse(12, 12, 11, 11, (225, 245, 255, 235))
    c.ellipse(12, 12, 9.8, 9.8, (170, 215, 255, 70))
    c.ellipse(14, 14.5, 7, 6.5, (190, 225, 255, 45))
    c.line(5, 10, 8, 5, WHITE)
    c.line(6, 10, 9, 5, WHITE)
    c.rect(17, 17, 18, 18, (255, 200, 230, 220))
    c.save("bubble.png")
    c = Canvas(30, 20)
    CARD, CARD_L, CARD_D = (222, 176, 122, 255), (240, 204, 154, 255), (180, 132, 88, 255)
    c.poly([(5, 6), (1, 1), (8, 1), (12, 6)], CARD_L)            # the open flaps
    c.poly([(25, 6), (29, 1), (22, 1), (18, 6)], CARD_L)
    c.rect(4, 6, 25, 18, CARD)
    c.rect(4, 6, 25, 7, CARD_D)
    c.rect(13, 8, 16, 18, CARD_L)                                # tape
    c.ellipse(8, 14, 1.8, 1.5, CARD_D)                           # a paw print
    for x in (6, 8, 10):
        c.set(x, 11, CARD_D)
    c.outline()
    c.save("cardboard_box.png")


def combo_thief():
    # surprise visitor (backlog 4): a masked mouse with a loot sack, and the box he sneaks up in
    c = Canvas(32, 24)
    SACK, SACK_L, SACK_D = (196, 158, 110, 255), (224, 192, 146, 255), (150, 112, 72, 255)
    c.ellipse(22, 9.5, 8.5, 8, SACK)                             # the sack over his shoulder
    c.ellipse(20.5, 7.5, 5.5, 5, SACK_L)
    c.poly([(12, 12), (17, 9), (18, 15)], SACK_D)
    c.ellipse(13.5, 17, 6, 4.6, WHITE)                           # striped shirt
    for x in (9, 12, 15, 18):
        c.rect(x, 13, x, 21, INK)
    c.ellipse(11, 7.6, 2.8, 2.8, LILAC)                          # ears, head
    c.ellipse(11, 7.6, 1.5, 1.5, PINK)
    c.ellipse(8, 12, 5.6, 4.8, LILAC)
    c.ellipse(5, 7.2, 2.7, 2.7, LILAC)
    c.ellipse(5, 7.2, 1.4, 1.4, PINK)
    c.rect(3, 10, 13, 12, INK)                                   # the mask
    c.rect(4, 10, 5, 12, WHITE)
    c.rect(8, 10, 9, 12, WHITE)
    c.set(4, 11, EYE)
    c.set(8, 11, EYE)
    c.set(2, 13, PINK_D)
    c.set(3, 13, PINK)
    c.line(5, 15, 8, 15, PINK_D)                                 # a grin
    c.rect(10, 21, 12, 22, PINK_D)
    c.rect(16, 21, 18, 22, PINK_D)
    c.outline()
    c.save("combo_thief.png")
    c = Canvas(32, 24)
    CARD, CARD_L, CARD_D = (222, 176, 122, 255), (240, 204, 154, 255), (180, 132, 88, 255)
    c.rect(3, 3, 28, 19, CARD)
    c.rect(3, 3, 28, 5, CARD_L)
    c.rect(3, 5, 28, 5, CARD_D)
    c.rect(19, 3, 22, 19, CARD_L)                                # tape
    c.rect(5, 8, 16, 13, INK)                                    # a slot with two eyes
    c.rect(6, 9, 9, 12, WHITE)
    c.rect(12, 9, 15, 12, WHITE)
    c.rect(6, 10, 7, 11, EYE)
    c.rect(12, 10, 13, 11, EYE)
    c.rect(8, 20, 11, 21, PINK_D)                                # toes
    c.rect(20, 20, 23, 21, PINK_D)
    c.outline()
    c.save("combo_thief_box.png")


def main():
    mouse("grunt.png", LILAC, LILAC_L, accessory=grunt_bits)
    mouse("gunner.png", PEACH, PEACH_L, accessory=gunner_bits)
    mouse("dasher.png", MINT, MINT_L, w=26, h=19, accessory=dasher_bits, stretch=1.2)
    mouse("shield_mouse.png", SKY, SKY_L, accessory=shield_bits)
    mouse("weaver.png", (255, 236, 160, 255), (255, 248, 210, 255), accessory=weaver_bits)
    turret()
    mouse("splitter.png", (255, 196, 225, 255), (255, 228, 240, 255), accessory=splitter_bits)
    mouse("bomber.png", (200, 225, 255, 255), (230, 242, 255, 255), accessory=bomber_bits)
    tanky_jr()
    saucer_scout()
    royal_guard()
    plate()
    tank()
    mothership()
    rat_king()
    cheese()
    battery()
    yarn()
    enemy_shot()
    player_shot()
    laser_shot()
    fish_shot()
    rice_shot()
    orb_shot()
    companion_pip()
    companion_nori()
    companion_kiwi()
    sho()
    big_cheese()
    dj_squeak()
    frostbite()
    sho_max()
    interlude_props()
    mech()
    mech_core()
    hats()
    headband()
    cheese_courier()
    interlude_props_2()
    combo_thief()
    print("wrote cute sprites to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
