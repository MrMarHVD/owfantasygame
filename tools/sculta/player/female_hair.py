"""Tied-back groom with an offset part, swept temples and a twisted knot.

The close layers use the skin mesh. Guides follow waves.py's convention of
millimetres lateral, forward and above 1.7 m. All cards share the strand atlas.
"""
from math import cos, pi, sin
import random

import hair_cards as cards
from head_detail import Part
import meshops as mo
import waves


def scalp_hair(surface, fields, seed=37):
    rng = random.Random(seed)
    part = Part("hair")
    # Centre the knot over the occiput. Sweep the nape upwards and the crown
    # backwards to meet it, with the hair just above each ear tucked flat.
    back = surface.closest((0, .05, fields.hc[2] + .012))[0]
    tie = (0, back[1] + .018, back[2])

    def comb(p, n):
        swept = mo.sub(tie, p)
        lift = mo.smoothstep(.085, .145, -p[1])
        return mo.add(swept, (.018 * lift, 0, .19 * lift))

    base = cards.Layer(0, "base", .007, .023, (.001, .002), .64, cards.DENSE,
                       jitter=.09, twist=.08, across=1)
    roots = surface.sample(rng, lambda p: fields.hair(p) > .004, base.spacing, 40000)
    cards.build_cards(part, surface, base, roots, comb, lambda p: .053, rng)
    edge = cards.Layer(4, "fringe", .0038, .009, (.0007, .001), .9, cards.SPARSE,
                       jitter=.26, twist=.2, across=1)
    roots = surface.sample(rng, lambda p: -.002 < fields.hair(p) < .011, edge.spacing, 30000)
    cards.build_cards(part, surface, edge, roots, comb, lambda p: .019, rng, segment_length=.006)

    _sweep(part, surface, tie, rng)
    _knot(part, tie, rng)
    return part


def _sweep(part, surface, tie, rng):
    def fitted(x, y, z, height):
        p, n, _ = surface.closest((x*.001, -y*.001, 1.7+z*.001))
        a, b, c = mo.add(p, mo.mul(n, height*.001))
        return a*1000, -b*1000, (c-1.7)*1000

    def lock(points, width, layers=(0, 1, 2, 3)):
        for layer in layers:
            waves._ribbon(part, points, width, layer, rng)

    y, z = -tie[1]*1000, (tie[2]-1.7)*1000
    # Cover the centre of the crown where the part closes. Keep the tips
    # gathered just under the knot, leaving a narrow uneven line at the front.
    for i in range(-3, 4):
        x = i*8
        lock([fitted(12+x*.36, 134, 66, 1),
              fitted(8+x*.60, 102, 94, 6),
              fitted(3+x, 68, 104, 10),
              fitted(x-3, 30, 100, 11),
              fitted(x-6, -9, 83, 13),
              fitted(x-3, -32, 55, 12),
              fitted(x*.6, -46, 39, 10),
              (x*.4, y-4, z+9)], 22, (0, 1, 2))
    for side in (-1, 1):
        # The part opens out from the forehead. The heavier section rolls up
        # a little higher as it turns away from the face.
        for i in range(8):
            t = i/7
            rise = rng.uniform(0, 3) + (4 if side < 0 else 0) - 3*t
            lock([fitted(11-i, 147-11*i, 47+49*sin(1.5*t), 1),
                  fitted((23-8*t)*side+8, 146-13*i, 69+29*t, rise+8),
                  fitted((51-26*t)*side, 127-14*i, 64+24*t, rise+10),
                  fitted((68-38*t)*side, 91-12*i, 52+37*t, 12),
                  fitted((79-51*t)*side, 40-9*i, 37+40*t, 11),
                  fitted((75-51*t)*side, 4-6*i, 25+31*t, 10),
                  fitted((50-33*t)*side, -31-2*i, 23+19*t, 11),
                  ((15-11*t)*side, y, z+16*t), (0, y-8, z)], 23)

        # A loose wave folds back over the front seam of the part.
        front = 4 if side < 0 else 0
        lock([fitted(1, 124, 68, 1), (4+side*8, 141, 66),
              (side*27, 148, 61+front), (side*47, 139, 55+front),
              (side*63, 124, 46), (side*74, 107, 36),
              (side*81, 89, 35), (side*80, 72, 29)], 17, (1, 1, 2, 3))

        # Locks above the ear flow nearly horizontally into the tie.
        for i in range(5):
            lock([fitted(side*59, 131-10*i, 40-i*5, 1),
                  fitted(side*74, 110-9*i, 45-i*8, 9),
                  fitted(side*81, 72-6*i, 31-i*6, 12),
                  fitted(side*81, 30-4*i, 28-i*6, 11),
                  fitted(side*71, -7-2*i, 21-i*5, 10),
                  fitted(side*46, -32, 15-i*4, 10),
                  (side*13, y, z-4*i), (0, y-8, z)], 19)

        for i in range(8):
            a = (i+.5)*pi/16
            x, u = sin(a)*side, cos(a)
            lock([fitted(56*x, 18-37*u, -80+29*abs(x), 1),
                  fitted(64*x, 18-46*u, -58+26*abs(x), 6),
                  fitted(74*x, 17-57*u, -35+18*abs(x), 10),
                  fitted(65*x, 1-45*u, -15+12*abs(x), 11),
                  fitted(40*x, -29-18*u, 3, 10),
                  (19*x, y, z-9), (2*x, y-6, z)], 22)

        # Unequal curls from the temples and a few shorter strands at the nape.
        drop = 21 if side > 0 else 0
        lock([fitted(57*side, 126, 45, 1), (69*side, 125, 42),
              (74*side, 116, 15), (72*side, 108, -3), (78*side, 99, -25),
              (80*side, 107, -41-drop*.6), (72*side, 113, -53-drop)], 11, (1, 2, 2, 3))
        lock([fitted(58*side, 110, 39, 3), (76*side, 101, 34),
              (81*side, 92, 18), (80*side, 88, 3), (79*side, 82, -9),
              (77*side, 77, -25), (80*side, 71, -37)], 10, (1, 1, 2, 3))
        lock([fitted(59*side, -18, -14, 1), (66*side, -19, -34),
              (61*side, -16, -59), (52*side, -10, -75),
              (54*side, -6, -92)], 12, (1, 2, 3, 3))


def _knot(part, tie, rng):
    """Twist successive locks around the coil. Overlap their roots and tips
    so the knot stays closed even when only the base cards survive at distance.
    """
    centre = mo.add(tie, (.003, .012, .004))
    for layer, rows in enumerate((12, 10, 8, 5)):
        for row in range(rows):
            for section in range(5):
                start = 2*pi * (section + rng.uniform(-.2, .2)) / 5
                phase = 2*pi * (row + rng.uniform(-.14, .14)) / rows
                column = rng.choice(((0, 1), (2, 3), (3, 4), (5,))[layer])
                card_id = layer + rng.random()
                radius = .019 + layer*.002 + rng.uniform(-.001, .001)
                width = (.021, .016, .012, .009)[layer]
                steps = 12
                for i in range(steps+1):
                    t = i/steps
                    angle = start + t*3.28
                    twist = angle + phase
                    radial = (cos(angle), 0, sin(angle))
                    axis = (-sin(angle), 0, cos(angle))
                    normal = (cos(twist)*radial[0], sin(twist), cos(twist)*radial[2])
                    around = mo.cross(normal, axis)
                    size = radius + .002*sin(3*angle+.4)
                    r = .024 + size*cos(twist)
                    p = mo.add(centre, mo.add(mo.mul(radial, .024), mo.mul(normal, size)))
                    tangent = mo.normalize(mo.add(mo.mul(axis, r), mo.mul(around, -size)))
                    side = mo.cross(normal, tangent)
                    shade = (.66+.1*layer) * (.78+.22*cos(twist))
                    for a in range(3):
                        f = a*.5
                        x = width*(f-.5)
                        point = mo.add(mo.add(p, mo.mul(side, x)), mo.mul(normal, -x*x/(2*size)))
                        n = mo.normalize(mo.add(normal, mo.mul(side, x/size)))
                        k = part.vertex(point, n, ((column+.04+.92*f)/8, t), uv2=(card_id, t),
                                        color=(shade, shade, shade, 1), tangent=(*tangent, 1))
                        if i and a:
                            part.indices.extend([k-4, k-1, k, k-4, k, k-3])
