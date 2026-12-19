#!/usr/bin/env python3
"""Boss-themed bullet looks (backlog H1, owner playtest 2026-11-30: "the DJ boss fires musical-note
patterns, the ice boss fires icicles").

Each boss family gets its own look for the three bullet kinds. A themed sprite uses the SAME canvas
size as the plain bullet of its kind (candy 8x8, rice 9x5, orb 12x12), and the same rough shape
(candy and orb round-ish, rice long and pointing right, the way it flies, with its bulk over the middle), so the hitbox
still sits inside the picture exactly as before: only the look changes, never the danger.

Rules for readability (see AUDIT_LOG phase 40):
  - every bullet keeps a dark outline and a bright, saturated fill, so it reads on the dark sky;
  - nothing gold and wedge-shaped (cheese pickups are gold wedges) and no coins (games teach
    "collect coins"): the cheese family is red wax, the royal family rubies, spears and orbs;
  - no note shapes: the boss's melody notes (lilac, with a stem) stay the only notes on screen.

Run after tools/gen_cute_art.py:   python3 tools/gen_boss_shots.py
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from gen_cute_art import Canvas, INK, WHITE, GREY_L, CYAN, SKY, SKY_L, MAGENTA, MAGENTA_D, PINK, PINK_D, GOLD, GOLD_D, CREAM  # noqa: E402

NAVY = (30, 40, 90, 255)
ICE = (150, 225, 255, 255)
ICE_L = (225, 248, 255, 255)
ORANGE = (255, 140, 60, 255)
ORANGE_L = (255, 205, 150, 255)
RUST = (120, 50, 20, 255)
STEEL = (175, 190, 215, 255)
STEEL_L = (225, 235, 250, 255)
WAX = (230, 45, 60, 255)
WAX_L = (255, 140, 150, 255)
WAX_D = (130, 15, 35, 255)
RUBY = (235, 40, 90, 255)
RUBY_L = (255, 160, 190, 255)
ROYAL = (150, 90, 230, 255)
ROYAL_L = (205, 175, 255, 255)
PLUM = (70, 25, 80, 255)
IRON = (90, 80, 110, 255)
NEON = (200, 255, 80, 255)
NEON_D = (60, 110, 20, 255)
VINYL = (70, 50, 110, 255)
VINYL_L = (110, 90, 160, 255)


def ring_gear(c, cx, cy, r_body, r_hole, teeth, fill, hub):
    """A cog: body disc, `teeth` square teeth on the rim, a hole in the middle."""
    import math
    for i in range(teeth):
        a = math.tau * i / teeth
        tx, ty = cx + math.cos(a) * (r_body + 0.6), cy + math.sin(a) * (r_body + 0.6)
        c.ellipse(tx, ty, 1.0, 1.0, fill)
    c.ellipse(cx, cy, r_body, r_body, fill)
    c.ellipse(cx, cy, r_hole + 0.9, r_hole + 0.9, hub)
    c.ellipse(cx, cy, r_hole, r_hole, None)


# ---- gear: TANKY THE MECHA-MOUSE, TANKY JR. ---------------------------------------------------
def gear():
    c = Canvas(8, 8)
    ring_gear(c, 4, 4, 2.6, 0.8, 6, ORANGE, ORANGE_L)
    c.outline(RUST)
    c.save("shot_gear_candy.png")

    c = Canvas(9, 5)   # a bolt: a big hex head in the middle (where the hitbox is), shaft behind
    c.rect(0, 2, 3, 2, STEEL_L)
    c.set(1, 2, STEEL)
    c.rect(4, 1, 7, 3, ORANGE)
    c.rect(5, 1, 6, 1, ORANGE_L)
    c.set(8, 2, ORANGE)
    c.outline(RUST)
    c.save("shot_gear_rice.png")

    c = Canvas(12, 12)
    ring_gear(c, 6, 6, 4.2, 1.4, 8, ORANGE, ORANGE_L)
    c.set(4, 3, WHITE)
    c.outline(RUST)
    c.save("shot_gear_orb.png")


# ---- cheese: THE CHEESE SAUCER, SAUCER SCOUT, THE BIG CHEESE (red wax, not gold) --------------
def cheese():
    c = Canvas(8, 8)   # a wax-coated mini cheese with its pull tab
    c.ellipse(4, 4, 3.5, 3.5, WAX)
    c.rect(1, 3, 6, 3, WAX_L)
    c.set(6, 3, CREAM)
    c.set(3, 2, WHITE)
    c.outline(WAX_D)
    c.save("shot_cheese_candy.png")

    c = Canvas(9, 5)   # a little cheese knife: red handle behind, steel blade pointing ahead
    c.rect(0, 2, 2, 2, WAX)
    c.poly([(3, 1.2), (8.6, 2.0), (8.6, 2.6), (3, 3.8)], STEEL)
    c.set(5, 2, WHITE)
    c.outline(WAX_D)
    c.save("shot_cheese_rice.png")

    c = Canvas(12, 12)  # a big wax wheel with a wedge cut out: the cream cheese shows inside
    c.ellipse(6, 6, 5.5, 5.5, WAX)
    c.poly([(6, 6), (11.6, 2.5), (11.6, 7.0)], CREAM)
    c.set(9, 5, (235, 215, 160, 255))
    c.ellipse(6, 6, 1.0, 1.0, CREAM)
    c.set(3, 3, WHITE)
    c.set(3, 4, WAX_L)
    c.outline(WAX_D)
    c.save("shot_cheese_orb.png")


# ---- royal: KING RATBERT, ROYAL GUARD ----------------------------------------------------------
def royal():
    c = Canvas(8, 8)   # a cut ruby
    c.poly([(1, 3), (2.5, 1), (5.5, 1), (7, 3), (4, 7.4)], RUBY)
    c.rect(2, 2, 5, 2, RUBY_L)
    c.set(3, 2, WHITE)
    c.outline(PLUM)
    c.save("shot_royal_candy.png")

    c = Canvas(9, 5)   # a guard's spear: a broad bright head over the middle, gold shaft behind
    c.rect(0, 2, 3, 2, GOLD)
    c.poly([(2.6, 0.6), (8.8, 2.5), (2.6, 4.4)], STEEL)
    c.rect(4, 2, 6, 2, WHITE)
    c.outline(PLUM)
    c.save("shot_royal_rice.png")

    c = Canvas(12, 12)  # the royal orb: a purple globe with a gold band and a little cross on top
    c.ellipse(6, 7, 4.6, 4.6, ROYAL)
    c.ellipse(6, 7, 2.6, 2.6, ROYAL_L)
    c.rect(1, 6, 10, 6, GOLD)
    c.rect(6, 2, 6, 6, GOLD)
    c.rect(5, 1, 7, 1, GOLD)
    c.set(6, 0, GOLD_D)
    c.set(4, 4, WHITE)
    c.outline(PLUM)
    c.save("shot_royal_orb.png")


# ---- gym: SHOCIREL, SHO MAXIMUM FLEX ----------------------------------------------------------
def gym():
    c = Canvas(8, 8)   # a small weight plate (spins)
    c.ellipse(4, 4, 3.5, 3.5, PINK)
    c.ellipse(4, 4, 2.0, 2.0, PINK_D)
    c.ellipse(4, 4, 0.8, 0.8, IRON)
    c.set(2, 2, WHITE)
    c.outline(PLUM)
    c.save("shot_gym_candy.png")

    c = Canvas(9, 5)   # a short barbell: two plates over the middle, the bar poking out
    c.rect(0, 2, 8, 2, GREY_L)
    c.rect(2, 0, 3, 4, MAGENTA)
    c.rect(5, 0, 6, 4, MAGENTA)
    c.set(6, 1, WHITE)
    c.outline(PLUM)
    c.save("shot_gym_rice.png")

    c = Canvas(12, 12)  # a kettlebell
    c.ellipse(6, 6.8, 4.9, 4.6, MAGENTA)
    c.ellipse(5, 6.0, 1.6, 1.4, (245, 160, 230, 255))
    c.rect(3, 0, 8, 0, MAGENTA_D)
    c.rect(3, 0, 3, 2, MAGENTA_D)
    c.rect(8, 0, 8, 2, MAGENTA_D)
    c.set(4, 5, WHITE)
    c.outline(PLUM)
    c.save("shot_gym_orb.png")


# ---- ice: CAPTAIN FROSTBITE --------------------------------------------------------------------
def ice():
    c = Canvas(8, 8)   # an ice crystal: a cut diamond of ice (spins slowly)
    c.poly([(4, 0.2), (7.8, 4), (4, 7.8), (0.2, 4)], ICE)
    c.poly([(4, 1.8), (6.2, 4), (4, 6.2), (1.8, 4)], ICE_L)
    c.set(3, 3, WHITE)
    c.outline(NAVY)
    c.save("shot_ice_candy.png")

    c = Canvas(9, 5)   # an icicle, point first
    c.poly([(0.3, 0.6), (8.8, 2.5), (0.3, 4.4)], ICE)
    c.poly([(0.3, 1.8), (6.0, 2.5), (0.3, 3.0)], ICE_L)
    c.set(1, 2, WHITE)
    c.outline(NAVY)
    c.save("shot_ice_rice.png")

    c = Canvas(12, 12)  # a hailstone: icy blue, frosted core, not snow-white (P7 has white snow)
    c.ellipse(6, 6, 5.5, 5.5, SKY)
    c.ellipse(6, 6, 3.4, 3.4, ICE_L)
    c.ellipse(6, 6, 1.6, 1.6, ICE)
    c.set(4, 3, WHITE)
    c.set(3, 4, WHITE)
    c.outline(NAVY)
    c.save("shot_ice_orb.png")


# ---- disco: DJ SQUEAK (melody notes keep their own lilac note look) ----------------------------
def disco():
    c = Canvas(8, 8)   # a mini disco ball
    c.ellipse(4, 4, 3.5, 3.5, STEEL)
    for y in range(8):
        for x in range(8):
            if c.px[y][x] is not None and (x + y) % 2 == 0:
                c.px[y][x] = SKY_L
    c.set(2, 2, WHITE)
    c.set(5, 5, CYAN)
    c.outline(NAVY)
    c.save("shot_disco_candy.png")

    c = Canvas(9, 5)   # a glow stick
    c.ellipse(4.5, 2.5, 4.2, 1.5, NEON)
    c.rect(3, 2, 7, 2, WHITE)
    c.outline(NEON_D)
    c.save("shot_disco_rice.png")

    c = Canvas(12, 12)  # a vinyl record with a hot-pink label (spins)
    c.ellipse(6, 6, 5.5, 5.5, VINYL)
    c.ellipse(6, 6, 4.0, 4.0, VINYL_L)
    c.ellipse(6, 6, 3.2, 3.2, VINYL)
    c.ellipse(6, 6, 2.0, 2.0, (255, 90, 170, 255))
    c.ellipse(6, 6, 0.6, 0.6, None)
    c.set(3, 3, WHITE)
    c.outline(CYAN)
    c.save("shot_disco_orb.png")


def main():
    gear()
    cheese()
    royal()
    gym()
    ice()
    disco()
    print("wrote boss-themed bullets to Art/Generated/shot_<theme>_<kind>.png")


if __name__ == "__main__":
    main()
