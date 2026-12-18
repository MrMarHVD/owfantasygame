"""Woody climbers growing into the open joints of the old gate."""
from math import cos, pi, sin, sqrt
from random import Random

from mathutils import Vector
from mathutils.bvhtree import BVHTree

UP = Vector((0, 0, 1))
RIGHT = Vector((1, 0, 0))
OUT = Vector((0, -1, 0))


def _masonry(m):
    # Project vines onto the broken courses which vary in width, lean and height.
    vertices, triangles = [], []
    for key in ('rock', 'stone', 'slate', 'moss'):
        if key in m.batches:
            points, _, faces = m.batches[key]
            start = len(vertices)
            vertices.extend(points)
            triangles.extend((a+start, b+start, c+start) for a, b, c in faces)
    return BVHTree.FromPolygons(vertices, triangles, all_triangles=True)


def build(m, section=None):
    surface = _masonry(m) if section != "gate" else None
    rng = Random(11411)
    u = rng.uniform

    def sprig(p, axis, size, mat):
        # Let the twig attachment stay on the stem while rolling the leaf plane.
        z = axis.normalized()
        width = z.cross(OUT + RIGHT * u(-.6, .6) + UP * u(-.35, .35)).normalized()
        width *= size * u(.36, .60)
        end = p + z * size
        m.card(p - width, p + width, end + width, end - width, mat)

    def stars(base):
        # White flowering clematis winds sporadically through the darker ivy.
        for _ in range(rng.randint(2, 4)):
            p = base + Vector((u(-.096, .096), u(-.19, -.084), u(-.09, .11)))
            m.tube(base, p, .003, .002, 'leaf_dark', 3)
            normal = Vector((u(-.6, .6), -1, u(-.3, .8))).normalized()
            x = UP.cross(normal).normalized()
            y = normal.cross(x)
            offset, r = u(0, pi), u(.028, .052)
            for j in range(6):
                a = offset + j * pi / 3
                radial = (x * cos(a) + y * sin(a)) * r
                edge = normal.cross(radial) * .36
                fold = normal * (r * u(.12, .33))
                neck = p + radial * .63 + fold
                m.quad(p, neck - edge, p + radial, neck + edge, 'cream')
            m.ball(p + normal * r * .17, (r*.23, r*.23, r*.16), 'gold', 5, 2)

    def trail(anchor, length, drift, density=1., flowers=False):
        count = max(3, round(length / .078))
        phase = u(0, 6.28)
        amp = u(.022, .070)
        p = anchor
        for i in range(1, count + 1):
            t = i / count
            a = phase + length * t * 6.7
            q = anchor + Vector((drift * t + amp * (sin(a) - sin(phase)),
                                 .03 * cos(a * .63), -length * t))
            m.tube(p - (q - p) * .055, q, .011 - t * .007, .010 - t * .007,
                   'bark_dark', 4)
            # Alternate nodes, with sparse tips and a skirt of small lower leaves.
            size = density * (1 - .57 * t * t)
            if rng.random() < .83:
                sign = 1 if i % 2 else -1
                axis = Vector((sign * u(.5, 1.1), u(-.88, .18), u(-1, .52)))
                sprig(q, axis, size * u(.17, .36), rng.choice(('bramble', 'bramble', 'shrub')))
                if rng.random() < .72:
                    sprig(q, Vector((-sign * .7, -.52, u(-1, .2))),
                          size * u(.14, .30), 'bramble')
                if i % 5 == 1:
                    sprig(q, axis - UP, size * .40, 'ash')
                if flowers and rng.random() < .19 and t < .82:
                    stars(q)
            p = q

    def knot(p, size):
        m.ball(p, (.093 * size, .12 * size, .066 * size), 'moss', 6, 3)
        for _ in range(4):
            axis = Vector((u(-1, 1), u(-1, .06), u(-.4, 1.1)))
            sprig(p, axis, size * u(.24, .43), rng.choice(('bramble', 'hazel', 'shrub')))
        if rng.random() < .28:
            for i in range(3):
                sprig(p, Vector((i-1, -.57, u(.21, 1.2))), u(.25, .62), 'fern')

    # Roots grip the damaged side walls, forking and braiding around the foot.
    def root(path, radius):
        p = Vector(path[0])
        phase = u(0, 6.28)
        for i, point in enumerate(path[1:]):
            q = Vector(point)
            steps = max(2, int((p - q).length / .16))
            a = p
            for j in range(1, steps + 1):
                t = j / steps
                f = (i + t) / (len(path) - 1)
                r = radius * (1 - .86 * f)
                b = p.lerp(q, t) + Vector((.033 * sin(phase), .018 * cos(phase), 0))
                phase += u(.51, 1.42)
                m.tube(a + (a-b) * .14, b, r*1.11, r, 'bark_dark', 7)
                if f > .22 and rng.random() < .54:
                    sprig(b, Vector((u(-1, 1), -.62, u(.09, 1.15))),
                          u(.21, .49), 'bramble')
                a = b
            p = a

    for x, direction, height in [(-4.23, -1, 2.48), (2.65, 1, 3.17)]:
        if section == "gate" or (section == "wall" and direction < 0):
            continue
        for j in range(4):
            toe = x + direction * u(.09, 1.27)
            y = u(-1.13, -.77) if section else u(-2.19, -1)
            root([(toe, y, m.h(toe, y)-.1), ((toe+x)*.5, (y-.63)*.5, .18),
                  (x + u(-.14, .14), -.67, .48), (x, -.58, 1.12),
                  (x + direction*u(.04, .54), -.57, height*.77),
                  (x + direction*u(.11, 1.15), -.55, height-.12)], .102-j*.016)

    # Follow the pointed coping. Leave the carved seal and the keystone exposed.
    for side, extent in [(-1, 18), (1, 6)]:
        if section == "wall":
            break
        for j in range(extent):
            d = 2.37 - .092 * j + u(-.035, .035)
            x = -.8 + d * side
            top = 2.33 + sqrt(3.18**2 - (d + .6)**2)
            anchor = Vector((x, -.48, top - .052))
            knot(anchor, u(.76, 1.48))
            if j % 2 == 0:
                strand = anchor + Vector((.0, -.36, -.08))
                m.tube(anchor, strand, .019, .012, 'bark', 5)
                knot((strand + anchor) * .5, .9)
                length = u(.52, 1.32) + (1.3 if j == 2 else 0)
                trail(strand, length, u(-.22, .22), 1.03, side < 0)
            if j % 3 == 0:
                back = Vector((x, .64, top - .09))
                m.tube(back - Vector((0, .27, .08)), back, .016, .01, 'bark', 5)
                trail(back, u(.34, 1.01), u(-.14, .14))

    for lo, hi, n in [(-7.78, -4.13, 17), (2.54, 6.10, 28)]:
        if section == "gate" or (section == "wall" and lo < 0):
            continue
        for i in range(n):
            x = lo + (hi-lo) * (i + u(.1, .89)) / n
            height = (3.3 if x < 0 else 3.8) - .61*(abs(x+.8)-2.58)
            point = surface.ray_cast((x, -.42, height + .40), -UP, .94)[0]
            if point is None:
                continue
            top = point.z
            origin = point - UP * .035
            knot(origin, u(.91, 1.51))
            strand = origin + Vector((0, -.21, -.045))
            m.tube(origin, strand, .017, .011, 'bark', 5)
            trail(strand, min(top-.10, u(.48, 2.32)), u(-.21, .21),
                  u(.86, 1.24), x > 0 and i % 2 == 0)
            if i % 3 == 0:
                knot(Vector((x, .32, top-.04)), u(.65, 1.16))
