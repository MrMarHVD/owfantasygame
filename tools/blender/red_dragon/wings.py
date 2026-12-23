"""Splayed flight digits and scalloped sails, one shared elbow seam per wing."""

from math import pi, sin
from random import Random

from kit import Batch, V, sample


# The last digit shares the forearm down to the elbow and becomes
# a supporting cartilage in the trailing, inner section of the wing.
WRIST = (4.0, -.05, 8.0)
ELBOW = (2.30, 1.00, 5.65)
SHOULDER = (.54, .18, 3.65)
DIGITS = (
    (WRIST, (6.54, .32, 10.17), (9.42, 1.55, 11.77), (12.30, 3.04, 11.57)),
    (WRIST, (6.41, .61, 9.13), (9.32, 2.46, 9.99), (11.55, 4.91, 9.39)),
    (WRIST, (6.82, 1.26, 7.95), (8.72, 3.87, 7.68), (9.77, 6.68, 6.50)),
    (WRIST, (5.18, 2.02, 6.21), (6.32, 5.32, 5.10), (6.76, 7.85, 3.66)),
    (WRIST, (3.15, .46, 6.78), ELBOW, (2.80, 3.83, 4.07), (3.07, 6.75, 2.15)),
)
ROOT = (ELBOW, (1.42, .64, 4.43), SHOULDER, (.53, .9, 3.15), (.51, 1.73, 2.77),
        (.51, 2.85, 2.35), (.40, 4.30, 2.12), (.33, 5.0, 1.90))


# Procedural bind coordinates for each mesh patch, retained for skinning.
SECTIONS = {}


def _sail(batch, rng, index, side, first, last):
    """Two spars constrain each membrane. Bow it back between the long bones."""
    height = (.31, .48, .64, .65, .44)[index]
    width = 76
    length = 32
    phase = rng.uniform(-pi, pi)
    # Irregular notches cut progressively deeper between the fingers.
    torn = [rng.uniform(.004, .034) for _ in range(width + 1)]
    for _ in range(8):
        cut = rng.randrange(5, width - 5)
        depth = rng.uniform(.033, .104)
        for step in range(-2, 3):
            torn[cut + step] += depth * (.13, .48, 1., .26, .15)[step + 2]

    coords = []

    def point(u, v, copies=1):
        # Concentrate tears along the trailing edge, keeping the radial
        # coordinates of veins and colour texture aligned with the digits.
        n = min(int(v * width), width - 1)
        bite = torn[n] + (v * width - n) * (torn[n + 1] - torn[n])
        arch = max(0., sin(pi * v))
        scoop = (.095, .119, .105, .128, .094)[index] * arch ** .78
        u = max(.003, u - scoop * u**3 - min(.129, bite) * arch**.53 * u**4)
        coords.extend([(u, v)] * copies)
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
    for row in rng.sample(range(7, width - 6, 5), rng.randint(3, 6)):
        col = length - rng.choice((2, 3, 4))
        center = point((col+.5)/length, (row+.5)/width, 0)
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
            return point(t + (stop - t)*q, v, 6)  # Five sides plus the UV seam.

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
    return coords


def _wing(side):
    rng = Random(887 + side)
    b = Batch()
    spans = SECTIONS[side] = []

    def mark(group, coords=None):
        start = spans[-1][1] if spans else 0
        spans.append((start, len(b.points), group, coords))

    def mirror(path):
        return [V((side*x, y, z)) for x, y, z in path]

    def bone(mat, path, radii, **opts):
        b.tube(mat, mirror(path), radii, **opts)

    digits = [mirror(path) for path in DIGITS]
    # The visible seam sits on the rib cage. Sink the actual boundary into
    # the torso, then run a narrow fold over it to bind sail to scale.
    root = mirror(ROOT)
    for p in root[3:]:
        p.x *= .69
        p.z -= .095
    bone("skin", ROOT[2:], [.20, .14, .117, .107, .073, .018], sides=11, steps=4)

    mark("root")
    for i in range(4):
        mark(i, _sail(b, rng, i, side, digits[i], digits[i+1]))
    mark(4, _sail(b, rng, 4, side, digits[-1], root))

    # Humerus, flexor insertion and long forearm. Individual tendons
    # converge beneath the wrist and fan back out as the flight fingers.
    bone("skin", [(.48, .20, 3.54), (.91, .37, 3.98), (1.43, .65, 4.47),
                  (1.92, .92, 5.08), ELBOW],
         [.48, .447, .372, .256, .249], sides=18, steps=5)
    bone("skin", DIGITS[-1][:3], [.22, .164, .241], sides=16, steps=7)
    bone("ridge", [(.59, -.033, 3.83), (.98, .109, 4.17), (1.47, .441, 4.56),
                   (2.32, .825, 5.67), (3.17, .34, 6.79), (3.99, -.166, 7.99)],
         [.055, .124, .101, .058, .043, .018], sides=9, steps=5)
    bone("plate", [(.57, -.054, 3.94), (1.03, .095, 4.27), (1.61, .488, 4.84),
                   (2.15, .777, 5.60), (3.07, .407, 6.82), (3.943, -.119, 8.04)],
         [.04, .072, .061, .041, .025, .032], sides=9, steps=5)
    mark("arm")
    bone("skin", DIGITS[-1][2:], [.188, .118, .037], sides=10, steps=6)
    mark("web")
    b.ball("skin", digits[0][0], (.292, .26, .279))
    b.ball("skin", root[0], (.274, .243, .248))

    # A heavier elbow spur and smaller trailing point curl away from
    # the forearm. Thickened follicles blend the keratin into the hide.
    for x, y, z, k in [(2.27, .925, 5.61, 1.), (2.55, .786, 6.01, .61)]:
        def spur(dx, dy, dz):
            return (x+k*dx, y+k*dy, z+k*dz)
        bone("ridge", [spur(.047, .035, -.115), spur(-.05, -.156, .135), spur(-.082, -.22, .199)],
             [.209*k, .162*k, .115*k], sides=12, steps=3)
        bone("horn", [spur(-.037, -.122, .113), spur(-.154, -.35, .314),
                      spur(-.146, -.453, .541), spur(-.044, -.403, .824)],
             [.145*k, .104*k, .058*k, .001], sides=11, steps=4)

    mark("arm")
    for i in range(4):
        r = (.188, .153, .148, .136)[i]
        b.tube("skin", digits[i], [r, .74*r, .55*r, .058], sides=10, steps=6)
        for knuckle, scale in [(1, .88), (2, .675), (3, .528)]:
            b.ball("skin", digits[i][knuckle], (r*scale,)*3, sides=9, rings=6)
        p = digits[i][-1]
        d = (p - digits[i][-2]).normalized()
        drop = V((0, .27, -.69))
        b.tube("ridge", [p - .225*d, p - .031*d, p + .084*d],
               [.051, .094, .067], sides=10, steps=3)
        b.tube("horn", [p - .055*d, p + .244*d, p + .59*d + .21*drop,
                        p + .813*d + .625*drop, p + .793*d + 1.16*drop],
               [.083, .068, .054, .029, .001], sides=11, steps=4)

        mark(i)

    # The free thumb folds up and curls inward into a long keratin hook.
    bone("skin", [WRIST, (3.94, -.128, 8.272), (3.86, -.164, 8.51)],
         [.161, .117, .088], sides=13, steps=5)
    bone("horn", [(3.86, -.164, 8.45), (3.768, -.246, 8.726),
                  (3.89, -.281, 9.058), (4.148, -.23, 9.204), (4.492, -.16, 9.187)],
         [.137, .115, .083, .048, .001], sides=13, steps=5)
    for i in range(4):
        p = V((3.894 + i*.070, -.225, 8.133 - i*.082))
        p.x *= side
        b.ball("plate", p, (.081, .065, .075), sides=9, rings=6)

    mark("thumb")
    b.finish("Dragon | Wing " + ("R" if side > 0 else "L"))


def build():
    for side in (-1, 1):
        _wing(side)
