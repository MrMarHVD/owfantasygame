"""The dragon's grasping forefeet, suspended hindlegs and overlapping limb armour."""
from math import cos, sin, pi

from kit import Batch, V


# Keep vertex spans at construction time. The hind claws cross the shin in
# projection, so nearest-bone weights would glue the talons to the ankle.
legs = {}


def _shield(b, at, out, along, length, width, depth, mat="plate"):
    """An elongated, vaulted scute, with the basal rim bedded into the hide."""
    z = V(out).normalized()
    x = V(along).cross(z).normalized()
    y = z.cross(x)
    rows = []
    # The little keel running down the middle rises into a swept free tip.
    for t, breadth, height in [
        (-.51, .16, -.25), (-.34, .9, .41), (-.13, 1., .82),
        (.17, .85, 1.), (.42, .49, .92), (.71, .015, .56),
    ]:
        row = [
            V(at) + y * (t * length) + x * (u * breadth * width)
            + z * ((height - (abs(u) ** 1.25) * breadth * 1.3) * depth)
            for u in (-1., -.7, -.17, 0., .17, .7, 1.)
        ]
        # Turn the narrow rim under the plate so tips read in silhouette.
        row.extend([row[-1] - z * (.41 * depth), row[0] - z * (.41 * depth), row[0]])
        rows.append(row)
    b.grid(mat, rows, uv=(width * 3, length * 1.22), caps=True)


def _armour(b, stations, outside, width):
    """Stagger a row of smaller scales either side of the outer scutes."""
    for i, (point, r) in enumerate(stations):
        p, q = stations[max(i - 1, 0)][0], stations[min(i + 1, len(stations) - 1)][0]
        along = (V(q) - V(p)).normalized()
        tangent = along.cross(V(outside)).normalized()
        normal = tangent.cross(along)
        for j in (-1, 0, 1):
            angle = j * .76
            out = normal * cos(angle) + tangent * sin(angle)
            center = V(point) + out * (.94 * r)
            if j:
                center += along * (width * .33)
            _shield(b, center, out, along, width * (1 if j else 1.35),
                    r * (.34 if j else .47), r * (.12 if j else .19),
                    "skin" if j else "plate")


def _digit(b, root, reach, bend, r, length):
    """Two flexed phalanges, then a horny sheath tapering into a hook."""
    first = len(b.points)
    root = V(root)
    d = V(reach).normalized()
    u = d.cross(V(bend)).normalized()
    v = u.cross(d)

    def path(coords):
        return [root + length * (d * a + v * c) for a, c in coords]

    points = path([(-.1, 0), (.08, 0), (.24, -.04), (.38, -.065),
                   (.47, -.05), (.59, .02), (.69, .045), (.76, .09), (.8, .15)])
    b.tube("skin", points, [r * k for k in (.69, 1., .74, .96, .89, .68, .84, .8, .51)],
           sides=12, steps=2, up=u, scale=1.4)
    for idx, amount, size in [(2, .8, .91), (3, .91, 1.15), (5, .66, .75), (6, .82, .9)]:
        direction = (points[idx + 1] - points[idx - 1]).normalized()
        dorsal = direction.cross(u)
        _shield(b, points[idx] + dorsal * r * amount, dorsal, direction,
                length * .155, r * .77 * size, r * .26, "plate")
    # The claws arc out from heavy cuticles and recurve towards the palm.
    tip = path([(.69, .053), (.77, .096), (.87, .151), (1., .295),
                (1.056, .492), (1.018, .684), (.897, .884)])
    nail = len(b.points)
    b.tube("horn", tip, [(r * k * .72, r * k) for k in (.68, .94, .86, .70, .488, .252, .009)],
           sides=12, steps=3, up=u)
    b.digits.append((first, nail, len(b.points), root, tip[0], tip[-1], d, v))


def _foreleg(b, side):
    s = side
    lift = .075 * s
    # Lift one wrist and rotate the other toward the prey.
    spans = [len(b.points)]
    shoulder = V((s * .71, -.26, 3.19))
    elbow = V((s * 1.16, -.19 + lift, 2.01 + lift))
    wrist = V((s * 1.56, -1.52 + lift, 2.53 + lift * 2.2))
    outside = V((s, 0, 0))
    b.tube("skin", [
        shoulder + V((-s * .26, .14, .24)), shoulder, (s * .88, -.337, 3.01),
        (s * 1.01, -.33, 2.77), (s * 1.08, -.26, 2.5),
        elbow + V((-.055 * s, .005, .22)), elbow, elbow + V((0, 0, -.18))
    ], [(.31, .36), (.43, .51), (.47, .53), (.433, .48), (.345, .425),
        (.299, .34), (.262, .257), (.076, .094)], sides=24, up=outside)
    # The anterior head of the biceps bunches above the folded elbow.
    b.tube("skin", [(s * .83, -.54, 3.22), (s * .96, -.65, 2.93),
                    (s * 1.05, -.607, 2.66), elbow + V((0, -.12, .095))],
           [.104, .242, .229, .082], up=outside, sides=16)
    _armour(b, [
        ((s * .78, -.3, 3.24), .431), ((s * .91, -.35, 3.045), .461),
        ((s * 1.001, -.34, 2.835), .44), ((s * 1.07, -.27, 2.63), .39),
        ((s * 1.095, -.245, 2.43 + lift * .41), .32)
    ], (s, -.19, .18), .259)

    # Low fans of additional osteoderms sweep across the round of the shoulder.
    for j in (-1, 1):
        for i, (x, z, r) in enumerate([(.83, 3.13, .48), (.937, 2.94, .485), (1., 2.755, .449)]):
            normal = V((s * .593, j * .78, .17)).normalized()
            center = V((s * x, -.336, z)) + normal * r
            _shield(b, center, normal, (s * .29, .38, -1.), .302, .155, .057,
                    "plate" if i == 0 else "skin")

    # Layered shoulder spines sweep back, with one old, broken point.
    for i, (x, z, length) in enumerate([(1.115, 3.165, .64), (1.212, 2.945, .55),
                                        (1.246, 2.743, .45), (1.267, 2.518, .32)]):
        base = V((s * x, -.31, z))
        axis = V((s * .65, .86, .36 - i * .123)).normalized()
        stations = [base + length * (axis * t + outside * (.174 * sin(t * pi)) + V((0, 0, -.091 * sin(t * pi))))
                    for t in (0., .21, .49, .71, .88, 1.)]
        radii = [.17, .156, .101, .062, .029, .002]
        if i == 1 and s < 0:
            stations = stations[:4]
            radii = radii[:4]
        b.tube("horn", stations, [(r * .89, r) for r in radii], up=outside, sides=13)
        _shield(b, base + outside * .057, outside, axis,
                .39, .20, .117, "ridge")

    spans.append(len(b.points))
    delta = wrist - elbow
    axis = delta.normalized()
    lower = V((0, -axis.z, axis.y)).normalized()
    # The wrist tapers sharply after the extensor muscles.
    stations = [(elbow + delta * t + lower * (.12 * sin(pi * t)), radius)
                for t, radius in [(-.10, .126), (.005, .24), (.14, .286),
                                  (.28, .286), (.43, .251), (.58, .21),
                                  (.72, .173), (.86, .155), (1., .171)]]
    b.tube("skin", [p for p, _ in stations], [(r, r * 1.06) for _, r in stations],
           up=outside, sides=20)
    _armour(b, stations[2:], outside + lower * .43, .212)
    for i, (center, radius) in enumerate(stations[2:6]):
        _shield(b, center + lower * radius, lower, axis, .21, radius * .49,
                .048, "belly" if i == 0 else "plate")
    for i in range(2):
        base = elbow + V((s * .155, .04, (.18 if i == 0 else -.045)))
        direction = V((s * .43, .8, -.41)).normalized() * (.85 if i == 0 else .56)
        b.tube("ridge", [base + direction * k + V((0, 0, -.105 * sin(k * pi)))
                         for k in (0., .3, .61, .84, 1.)],
               [v * (1. if i == 0 else .77) for v in (.142, .119, .071, .04, .003)], sides=12)

    # Grasping hands with a separately opposed inner thumb.
    spans.append(len(b.points))
    b.digits = []
    hand = V((s * .036, -.74, .66)).normalized()
    palm = wrist + hand * .316
    b.tube("skin", [wrist - hand * .075, wrist, wrist + hand * .137, palm,
                    palm + hand * .092], [(.141, .121), (.168, .139), (.227, .171),
                    (.309, .157), (.225, .097)], up=outside, sides=20)
    for j in (-1, 0, 1):
        p = palm + outside * (j * .196)
        direction = V((s * (j * .68 - .057), -.39 + .236 * j, .94 - .17 * abs(j)))
        _digit(b, p, direction, (-s * .18, -1., -.64), .117,
               (.719 if not j else .62) * (1. - .037 * s))
        _shield(b, p - hand * .091 + V((0, .079, .105)), (0, .66, .74),
                hand, .24, .082, .04)
    _digit(b, wrist + hand * .15 - outside * .087, (-s * .755, -.76, -.77),
           (-s * .23, -.31, 1.), .116, .59)
    legs[("Fore", s)] = ([shoulder, elbow, wrist, palm], spans + [len(b.points)], b.digits)


def _hindleg(b, s):
    advance = .15 * s
    outside = V((s, 0, 0))
    spans = [len(b.points)]
    hip = V((s * .5, 3.78, 2.125))
    knee = V((s * .904, 3.53 - advance, .978 + advance * .4))
    hock = V((s * .898, 4.825 - advance * .8, 1.131 + advance))
    foot = V((s * 1.025, 5.28 - advance, .206 + advance * .8))

    thigh = [(hip.lerp(knee, t) + outside * (.107 * sin(pi * t)), r)
             for t, r in [(-.15, .287), (.02, .425), (.22, .451), (.43, .428),
                          (.61, .386), (.83, .31), (.985, .266), (1.13, .124)]]
    b.tube("skin", [p for p, _ in thigh], [(r, r * 1.29) for _, r in thigh],
           sides=24, up=outside)
    _armour(b, thigh[1:-1], (s, -.26, 0.), .257)
    _shield(b, knee + V((.098 * s, -.198, -.082)), (.32 * s, -.7, -.6),
            (0, .45, -.76), .4, .226, .107, "plate")

    spans.append(len(b.points))
    calf = [(knee.lerp(hock, t) + V((.03 * s, 0, -.08 * sin(pi * t))), r)
            for t, r in [(0., .215), (.17, .24), (.36, .264), (.51, .245),
                         (.68, .202), (.87, .157), (1., .174)]]
    b.tube("skin", [p for p, _ in calf], [(r, r * 1.23) for _, r in calf],
           sides=18, up=outside)
    _armour(b, calf[2:], (s, .08, -.27), .20)
    b.ball("skin", hock, (.181, .196, .188), sides=16, rings=10)
    b.tube("ridge", [hock + V((s * .08 * t, .63 * t, .269 * t * t))
                     for t in (0, .38, .72, 1.)], [.142, .11, .054, .003])
    spans.append(len(b.points))
    shin = [(hock.lerp(foot, t) + V((0, -.072 * sin(pi * t), 0)), r)
            for t, r in [(0., .174), (.14, .16), (.31, .142), (.48, .121),
                         (.64, .149), (.81, .173), (1., .23), (1.08, .16)]]
    b.tube("skin", [p for p, _ in shin], [(r, r * 1.08) for _, r in shin],
           sides=16, up=outside)
    _armour(b, shin[1:-1], (s * .45, -1., .04), .173)
    spans.append(len(b.points))
    b.digits = []
    for j in (-1, 0, 1):
        root = foot + outside * (j * .157)
        direction = (s * (j * .58 + .075), .37 + advance - .10 * j, -.93)
        _digit(b, root, direction, (-s * .12, 1., .26), .105, .745 if not j else .615)
    _digit(b, foot + V((-.065 * s, .027, .064)), (-s * .55, .872, -.19),
           (.33 * s, .29, -.9), .092, .502)
    legs[("Hind", s)] = ([hip, knee, hock, foot, foot + V((0, .1, -.2))],
                          spans + [len(b.points)], b.digits)


def build():
    b = Batch()
    for side in (-1, 1):
        _foreleg(b, side)
        _hindleg(b, side)
    b.finish("Dragon | Limbs")
