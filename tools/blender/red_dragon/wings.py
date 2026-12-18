"""Splayed flight digits and scalloped sails, one shared elbow seam per wing."""

from math import pi, sin, cos
from random import Random

from kit import Batch, V, sample


# The last digit shares the forearm down to the elbow and becomes
# a supporting cartilage in the trailing, inner section of the wing.
WRIST = (4.0, -.05, 8.0)
ELBOW = (2.30, 1.00, 5.65)
SHOULDER = (.54, .18, 3.65)
DIGITS = (
    (WRIST, (5.82, .30, 9.63), (7.85, 1.39, 10.65), (10.61, 2.90, 10.36)),
    (WRIST, (5.95, .47, 8.79), (8.08, 1.97, 9.16), (9.93, 4.26, 8.40)),
    (WRIST, (6.25, .98, 7.88), (7.74, 2.88, 7.17), (8.39, 5.10, 6.18)),
    (WRIST, (4.94, 1.44, 6.42), (5.64, 3.49, 5.10), (5.89, 5.48, 4.01)),
    (WRIST, (3.15, .46, 6.78), ELBOW, (2.64, 2.90, 4.14), (2.84, 4.84, 2.58)),
)
ROOT = (ELBOW, (1.42, .64, 4.43), SHOULDER, (.42, .97, 2.95), (.29, 2.56, 1.75))


def _sail(batch, rng, index, side, first, last):
    """Two spars constrain each membrane. Bow it back between the long bones."""
    height = (.22, .34, .51, .53, .39)[index]
    width = 68
    length = 32
    phase = rng.uniform(-pi, pi)
    # Irregular notches cut progressively deeper between the fingers.
    torn = [rng.uniform(.003, .028) for _ in range(width + 1)]
    for _ in range(6):
        cut = rng.randrange(5, width - 5)
        depth = rng.uniform(.025, .087)
        for step in range(-2, 3):
            torn[cut + step] += depth * (.13, .48, 1., .26, .15)[step + 2]

    def point(u, v):
        # Concentrate tears along the trailing edge, keeping the radial
        # coordinates of veins and colour texture aligned with the digits.
        n = min(int(v * width), width - 1)
        bite = torn[n] + (v * width - n) * (torn[n + 1] - torn[n])
        arch = max(0., sin(pi * v))
        scoop = (.095, .119, .105, .128, .094)[index] * arch ** .78
        u = max(.003, u - scoop * u**3 - min(.1, bite) * arch**.53 * u**5)
        start = .5 if index == 4 else 0.
        a = sample(first, (start + u * (1 - start)) * (len(first) - 1))
        b = sample(last, u * (len(last) - 1))
        # A consistent wind direction prevents a twist where the sail
        # crosses the elbow. Small folds fan out from each hinge.
        pressure = V((-.32 * side, .76, .55))
        ripple = .025 * sin(10.5 * pi * v + 3.7 * u + phase)
        ripple += .013 * sin(19.5 * pi * v - 7.6 * u + phase)
        flutter = sin(v * 7.0 * pi + phase) * .053 + ripple * 1.28
        camber = height * arch**.73 * sin(pi * .79 * u)
        return a.lerp(b, v) + pressure * (camber + arch**.42 * (ripple*u + flutter*u**6))

    rows = [[point(j / length, i / width) for j in range(length + 1)] for i in range(width + 1)]
    # True pinhole tears. Pinch the corners of each gap towards its centre
    # to give the exposed edge an irregular contour against the sky.
    gaps = []
    for row in rng.sample(range(7, width - 6, 5), 3):
        col = length - rng.choice((2, 3, 4))
        center = point((col+.5)/length, (row+.5)/width)
        for i in (row, row + 1):
            for j in (col, col + 1):
                rows[i][j] = rows[i][j].lerp(center, rng.uniform(-.20, .45))
        gaps.append(len(batch.faces) + row*length + col)
    batch.grid("wing", rows, flip=side > 0)
    for hole in sorted(gaps, reverse=True):
        del batch.faces[hole]
        del batch.materials[hole]

    # The vessels fork close to the spars. Their child branches terminate
    # on the sail, thinning to a point well short of the ragged edge.
    def vessel(t, source, stop, offset, r, count):
        def path(q):
            v = source + q * offset + .009 * sin(9 * q) * sin(pi * q)
            return point(t + (stop - t)*q, v)

        points = [path(j/count) for j in range(count+1)]
        radii = [r * (1.0 - .94 * j/count) for j in range(count + 1)]
        batch.tube("web", points, radii, sides=5, steps=1)

    for i in range(3):
        v, direction = (0., 1.) if (i + index) % 2 else (1., -1.)
        start = .17 + .19*i + rng.uniform(-.04, .04)
        end = min(.827, start + rng.uniform(.30, .43))
        bend = rng.uniform(.24, .47) * direction
        vessel(start, v, end, bend, .018, 13)
        fork = .44
        vessel(start + (end-start)*fork, v + bend*fork - .0067,
               end + .02, bend*.10, .011, 7)


def _wing(side):
    rng = Random(887 + side)
    b = Batch()

    def mirror(path):
        return [V((side*x, y, z)) for x, y, z in path]

    def bone(mat, path, radii, **opts):
        b.tube(mat, mirror(path), radii, **opts)

    digits = [mirror(path) for path in DIGITS]
    root = mirror(ROOT)
    for i in range(4):
        _sail(b, rng, i, side, digits[i], digits[i+1])
    _sail(b, rng, 4, side, digits[-1], root)

    # Humerus, flexor insertion and long forearm. Individual tendons
    # converge beneath the wrist and fan back out as the flight fingers.
    bone("skin", [(.48, .20, 3.54), (.91, .37, 3.98), (1.43, .65, 4.47),
                  (1.92, .92, 5.08), ELBOW],
         [.40, .39, .32, .206, .203], sides=18, steps=5)
    bone("skin", DIGITS[-1][:3], [.182, .135, .213], sides=16, steps=7)
    bone("ridge", [(.59, -.033, 3.83), (.98, .109, 4.17), (1.47, .441, 4.56),
                   (2.32, .825, 5.67), (3.17, .34, 6.79), (3.99, -.166, 7.99)],
         [.055, .124, .101, .058, .043, .018], sides=9, steps=5)
    bone("plate", [(.57, -.054, 3.94), (1.03, .095, 4.27), (1.61, .488, 4.84),
                   (2.15, .777, 5.60), (3.07, .407, 6.82), (3.943, -.119, 8.04)],
         [.04, .072, .061, .041, .025, .032], sides=9, steps=5)
    bone("skin", DIGITS[-1][2:], [.176, .092, .028], sides=10, steps=6)
    b.ball("skin", digits[0][0], (.23, .214, .235))
    b.ball("skin", root[0], (.215, .208, .221))

    for i in range(4):
        r = (.151, .125, .121, .113)[i]
        b.tube("skin", digits[i], [r, .70*r, .51*r, .038], sides=10, steps=6)
        for knuckle, scale in [(1, .81), (2, .586), (3, .391)]:
            b.ball("skin", digits[i][knuckle], (r*scale,)*3, sides=9, rings=6)
        p = digits[i][-1]
        d = (p - digits[i][-2]).normalized()
        drop = V((0, .13, -.45))
        b.tube("horn", [p - .056*d, p + .183*d, p + .432*d + .28*drop,
                        p + .58*d + .79*drop],
               [.058, .045, .022, .0008], sides=9, steps=4)

    # The free thumb folds up and curls inward into a long keratin hook.
    bone("skin", [WRIST, (3.94, -.128, 8.272), (3.86, -.164, 8.51)],
         [.161, .117, .088], sides=13, steps=5)
    bone("horn", [(3.86, -.164, 8.47), (3.858, -.205, 8.671),
                  (4.004, -.26, 8.838), (4.225, -.299, 8.861)],
         [.115, .082, .041, .001], sides=13, steps=5)
    for i in range(4):
        p = V((3.894 + i*.070, -.225, 8.133 - i*.082))
        p.x *= side
        b.ball("plate", p, (.081, .065, .075), sides=9, rings=6)

    # Sweep the left wing forward at the shoulder, banking slightly.
    # Blend to zero along the membrane where it joins the rib cage.
    if side < 0:
        for p in b.points:
            x, y = p.x + .54, p.y - .18
            k = min(1., max(0., (-p.x-.61) / 2.45))
            angle = .37 * k * k * (3 - 2 * k)
            p.x = -.54 + x*cos(angle) - y*sin(angle)
            p.y = .18 + x*sin(angle) + y*cos(angle)
            p.z += .083 * min(0., x)
    b.finish("Dragon | Wing " + ("R" if side > 0 else "L"))


def build():
    for side in (-1, 1):
        _wing(side)
