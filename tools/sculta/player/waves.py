"""Mid-length parted groom. Guide points in mm (lateral, forward, height above 1.7 m).
The close scalp cards underneath remain visible through the parting and at the roots.
"""
from math import cos, sin, pi
import random

import meshops as mo


def _spline(points, t):
    """Catmull-Rom with one-sided tangents at the ends."""
    u = t * (len(points) - 1)
    i = min(len(points) - 2, int(u))
    f = u - i
    p, a, b, q = (points[max(0, min(len(points) - 1, k))] for k in range(i - 1, i + 3))
    return mo.add(mo.lerp(a, b, f*f*(3 - 2*f)),
                  mo.mul(mo.sub(mo.mul(mo.sub(b, p), 1-f), mo.mul(mo.sub(q, a), f)), f*(1-f)*.5))


def _ribbon(part, points, width, layer, rng):
    """Ribbons in one lock share a guide but curl and separate toward the tips."""
    col = rng.choice(((0, 1), (2, 3), (3, 4), (5,))[layer])
    card = layer + rng.random()
    phase = rng.uniform(0, 2*pi)
    turns = rng.uniform(1.15, 1.9)
    offset = rng.uniform(-.35, .35) * width
    lift = (layer - 1) * 2.5 + rng.uniform(-2, 2)
    end = rng.uniform(.92, 1)
    curve = []
    steps = (len(points) - 1) * 2
    for i in range(steps + 1):
        t = i / steps
        u = end*t
        p = _spline(points, u)
        tangent = mo.normalize(mo.sub(_spline(points, min(1, u+.01)), _spline(points, max(0, u-.01))))
        # Radial normal about a vertical centre line through the cranium.
        normal = mo.normalize((p[0], p[1]-47, max(0, p[2]-9)))
        side = mo.normalize(mo.cross(normal, tangent))
        angle = t*turns*2*pi + phase
        wave = (1.2 + layer*.6) * (.3 + t)
        p = mo.add(p, mo.mul(side, offset + wave*cos(angle)))
        p = mo.add(p, mo.mul(normal, lift + wave*sin(angle)))
        curve.append((p, normal, angle))
    across = 2 if layer < 2 else 1
    for i, (p, radial, angle) in enumerate(curve):
        t = i / steps
        tangent = mo.normalize(mo.sub(curve[min(i+1, steps)][0], curve[max(i-1, 0)][0]))
        side = mo.normalize(mo.cross(radial, tangent))
        side = mo.rotate(side, tangent, .43*sin(angle*.65))
        normal = mo.normalize(mo.cross(tangent, side))
        shade = (.64 + layer*.11) * (.68 + .32*mo.smoothstep(0, .32, t))
        span = width * (1, .78, .62, .39)[layer] * (1 - .71*t**3)
        for a in range(across+1):
            f = a / across
            point = mo.add(mo.add(p, mo.mul(side, span*(f-.5))), mo.mul(normal, -span*.42*(f-.5)**2))
            n = mo.normalize(mo.add(normal, mo.mul(side, .65*(f-.5))))
            # The guide frame uses +forward. Reverse the transverse axis on export.
            k = part.vertex((point[0]*.001, -point[1]*.001, 1.7+point[2]*.001),
                            (n[0], -n[1], n[2]), ((col+.04+.92*f)/8, t),
                            uv2=(card, t), color=(shade, shade, shade, 1),
                            tangent=(tangent[0], -tangent[1], tangent[2], 1))
            if i and a:
                j = k - across - 1
                part.indices.extend([j-1, k, k-1, j-1, j, k])


def groom(part, seed):
    rng = random.Random(seed)

    def lock(points, width=24, layers=(0, 1, 1, 2, 3)):
        for layer in layers:
            _ribbon(part, points, width, layer, rng)

    # Offset part. High front wave on one side, lower return across the temple.
    for side in [-1, 1]:
        for row in range(8):
            y = 143 - 15*row
            z = 55 + 39*sin(row*.30)
            h = (4 if side < 0 else 0) + rng.uniform(-3, 3)
            x = 11 - row + rng.uniform(-3, 3)
            lock([(x, y, z), (x+17*side, y+7, z+16+h),
                  (side*43, y+5, z+15+h), (side*62, y-5, z+1),
                  (side*76, y-17, z-20), (side*83, y-44, z-32),
                  (side*76, y-60, z-53), (side*63, y-62, z-86)], 25)
        # Curved temple sections swept over and behind the ear.
        for row in range(4):
            y = 133 - 7*row
            z = 53 - 10*row
            lock([(side*54, y, z), (side*72, y, z+5),
                  (side*83, y-15, z-9), (side*88, y-42, z-13),
                  (side*85, 39, z-15), (side*91, 13, z-28),
                  (side*88, -7, z-62), (side*76, 1, z-94)], 19)
        # Long S-shaped curls from the occiput to the nape.
        for row in range(8):
            a = (row+.5)*pi/16
            x, y = side*sin(a), cos(a)
            d = rng.uniform(-9, 12)
            lock([(55*x, 41-65*y, 62), (76*x, 38-93*y, 48),
                  (87*x, 36-97*y, 21), (87*x, 26-90*y, -7),
                  (80*x, 18-70*y, -36), (83*x, 17-65*y, -58+d*.4),
                  (81*x, 16-61*y, -74+d), (70*x, 10-59*y, -88+d),
                  (79*x, 6-63*y, -98+d)], 27)
        # Cover the ridge between the crown and the temple with diagonal locks.
        for row in range(3):
            y = 137 - 18*row
            lock([(side*29, y-8, 64), (side*53, y, 73+row*4),
                  (side*71, y-7, 52), (side*79, y-29, 36), (side*87, y-52, 31),
                  (side*88, y-83, 32), (side*82, y-103, 19), (side*83, y-110, -10)], 21)
        # Narrow locks breaking the front silhouette and softening the sideburn.
        lock([(12, 140, 58), (side*21, 156, 80), (side*48, 153, 73),
              (side*58, 149, 55), (side*61, 147, 33), (side*68, 135, 20),
              (side*67, 134, 5)], 11 if side > 0 else 16, (1, 2, 3, 3))
        lock([(side*69, 91, 30), (side*80, 93, 20), (side*81, 84, 4),
              (side*75, 83, -9), (side*78, 73, -29)], 14, (0, 1, 2, 3))

    # Bridge the part and occipital sections. Staggered overlapping tips keep the
    # transverse edge of the close scalp layer out of the follow camera.
    for row in range(-4, 5):
        x = row * 11
        fall = abs(row) ** 2
        lock([(x*.53, 66, 91), (x*.8, 41, 109-fall*.65),
              (x, 9, 107-fall), (x*1.16+6, -25, 92-fall*1.1),
              (x*1.31+9, -49+fall, 65-fall*1.5), (x*1.43, -62+fall*1.6, 37-fall*2),
              (x*1.33-7, -67+fall*1.4, 11-fall*2), (x*1.4-9, -55+fall, -23-fall*2)],
             22, (0, 1, 2, 3))
