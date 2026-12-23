"""Framing oaks, a light break behind the arch and a layered birch grove."""
import random
from math import cos, sin, tau

from mathutils import Vector


UP = Vector((0, 0, 1))


def radial(angle, z=0):
    return Vector((cos(angle), sin(angle), z))


class Grove:
    def __init__(self, mesh):
        self.m = mesh
        self.rng = random.Random(7861)
        self.rand = self.rng.uniform

    def stem(self, spine, bark, sides, fluting=0.07):
        """Parallel transport keeps bark grain continuous through a bend."""
        phase, base, v = self.rand(0, tau), self.rand(0, 1), self.rand(0, 1)
        repeats = max(0.28, round(tau * spine[0][1] / 1.75, 1))
        for k, (p, r) in enumerate(spine):
            axis = (spine[min(k + 1, len(spine) - 1)][0] -
                    spine[max(0, k - 1)][0]).normalized()
            if k == 0:
                right = axis.orthogonal().normalized()
            else:
                right = (right - axis * right.dot(axis)).normalized()
            cross = axis.cross(right)
            ring = []
            for j in range(sides):
                a = tau * j / sides
                fold = sin(5 * a + phase + k * .17) + .36 * sin(3 * a - k * .21)
                ring.append(p + (right * cos(a) + cross * sin(a)) * r * (1 + fluting * fold))
            if k:
                prev_v = v
                v += (p - spine[k - 1][0]).length / 1.95
                for j in range(sides):
                    a, b = base + repeats * j / sides, base + repeats * (j + 1) / sides
                    self.m.quad(last[j - 1], last[j], ring[j], ring[j - 1], bark,
                                [(a, prev_v), (b, prev_v), (b, v), (a, v)])
            last = ring

    def roots(self, p, r, bark, count):
        for j in range(count):
            a = j * tau / count + self.rand(-.18, .18)
            limb = radial(a)
            length = r * self.rand(2.3, 4.8)
            wind = self.rand(-.43, .43)
            spine = [(p + limb * (.54 * r) + UP * r * 1.9, r * .265)]
            for t, radius, rise in ((.31, .42, .51), (.48, .33, .25),
                                    (.72, .21, .12), (1, .025, -.24)):
                pt = p + radial(a + wind * t) * (t * length)
                pt.z = self.m.h(pt.x, pt.y) + r * rise
                spine.append((pt, r * radius))
            self.stem(spine, bark, 7, .11)
            if r > .4 and j % 2:
                fork = spine[2][0]
                toe = fork + radial(a + .73) * (r * 1.36)
                toe.z = self.m.h(toe.x, toe.y) - .09
                self.stem([(fork, r * .21), (fork.lerp(toe, .48) + UP * .08, r * .14),
                           (toe, .018)], bark, 6)

    def spray(self, p, axis, length, species, count):
        """A whorl anchored at the woody tip, arcing into translucent leaf sprays."""
        turn = self.rand(0, tau)
        for j in range(count):
            a = turn + j * 2.4
            d = axis + radial(a, self.rand(-1.3, .85)) * .92
            if species == 'birch':
                d.z -= .64
            d.normalize()
            # The camera reads the canopy from beneath as well as edge-on.
            side = d.cross(UP).normalized()
            tilt = self.rand(-1.25, 1.25)
            side = (side * cos(tilt) + d.cross(side) * sin(tilt))
            size = length * self.rand(.7, 1.26)
            end = p + d * size
            half = side * (.5 * size)
            self.m.card(p - half, p + half, end + half, end - half, species)

    def branch(self, base, angle, reach, rise, r, bark, species, quality):
        spread = self.rand(-.56, .56)
        elbow = base + radial(angle) * (.38 * reach) + UP * rise * self.rand(.23, .59)
        fork = base + radial(angle + spread * .67) * (.72 * reach) + UP * rise * .63
        tip = base + radial(angle + spread) * reach + UP * rise
        if quality:
            self.stem([(base, r), (elbow, .76 * r), (fork, .49 * r), (tip, .027 * r)],
                      bark, 7 if quality == 2 else 5)
        else:
            self.m.tube(base, tip, r, .012, bark, 4)
        scale = (2.35, 1.73, 1.31)[quality] * self.rand(.85, 1.1)
        self.spray(tip, (tip - base).normalized(), scale, species, 5)
        if quality == 0:
            self.spray(base.lerp(tip, .67), radial(angle, .47), scale, species, 3)
            return
        for j in range(4 if quality == 2 else 2):
            start = elbow if j < 2 else fork
            direction = angle + spread + self.rand(.43, 1.36) * (-1 if j % 2 else 1)
            twig = radial(direction, self.rand(-.43, 1.45))
            end = start + twig * self.rand(.29, .54) * reach
            knot = start.lerp(end, .61) + UP * (.125 * reach)
            self.stem([(start, .38 * r), (knot, .21 * r), (end, .008)], bark, 4)
            self.spray(end, twig.normalized(), scale, species, 4)
            if quality == 2:
                self.spray(knot, radial(direction + 1), scale * .84, species, 3)

    def clamber(self, root, radius, drift, height):
        """Climbing vines break up the lower bark silhouette."""
        for j in range(3):
            turn = j * 2.1 + .62
            prev = root + radial(turn) * radius
            for i in range(1, 17):
                t = i * .059
                angle = turn + t * 1.9 + sin(t * 8) * .3
                site = root + drift * t + UP * t * height + radial(angle) * radius * (1.5 - t * .6)
                self.m.tube(prev, site, .023, .019, 'bark_dark', 4)
                self.spray(site, radial(angle, .62), self.rand(.24, .53), 'hazel', 2)
                prev = site

    def tree(self, x, y, species, height, r, quality, lean=None):
        base = Vector((x, y, self.m.h(x, y)))
        bark = 'bark_light' if species == 'birch' else self.rng.choice(['bark', 'bark_dark'])
        if quality:
            self.roots(base, r, bark, 10 if quality == 2 else 5)
        if lean is None:
            lean = radial(self.rand(0, tau)) * (height * self.rand(.02, .12))
        phase = self.rand(0, tau)
        shape = [(-.035, 1.73), (.03, 1.36), (.12, 1.04), (.24, .95),
                 (.37, .81), (.48, .68), (.58, .55), (.7, .39), (.8, .24), (.94, .02)]
        line = []
        for t, w in shape:
            wander = radial(phase + t * 9) * (r * min(1, max(0, t * 3)) * .81)
            line.append((base + UP * (t * height) + lean * t + wander, r * w))
        self.stem(line, bark, (6, 9, 18)[quality], .095 if quality == 2 else .055)
        if quality == 2:
            self.clamber(base, r, line[3][0] - base - UP * height * .24, height * .24)
        if x*x + y*y < 23**2:
            self.m.collider(base + UP * 1.6, (1.64 * r, 1.64 * r, 3.8), phase)
        crown = min(4.8, height * (.162 if species == 'birch' else .26))
        for j in range((6, 8, 11)[quality]):
            k = 3 + int(j * 5 / (6, 8, 11)[quality])
            origin, thick = line[k]
            direction = phase + j * 2.4 + self.rand(-.32, .32)
            # Strong primary forks, short upper limbs, and the occasional dead stub.
            extent = crown * self.rand(.62, 1.21) * (1.22 - k * .077)
            climb = height * self.rand(.085, .255)
            if j == 0 and quality == 2:
                climb *= .26
            self.branch(origin, direction, extent, climb, thick * .57, bark, species, quality)
        self.spray(line[-1][0], UP, (2.3, 1.9, 1.6)[quality], species, 7)


def build(m):
    g = Grove(m)
    sites = [
        (2.92, -2.65, 'oak', 14.7, .69, (-1.5, .55, 0)),
        (-4.25, -3.05, 'oak', 17.5, .86, (1.37, -.56, 0)),
        (4.38, 2.81, 'ash', 13.4, .47, (-.54, .47, 0)),
        (-3.91, 4.82, 'birch', 14.3, .32, (-1.12, .36, 0)),
        (2.63, 7.17, 'oak', 13.6, .54, (1.67, .39, 0)),
    ]
    occupied = [(x, y) for x, y, *_ in sites]
    for x, y, species, height, r, direction in sites:
        g.tree(x, y, species, height, r, 2, Vector(direction))
    for _ in range(180):
        angle = g.rand(0, tau)
        d = g.rand(6.5, 31.0)
        x, y = d * cos(angle), d * sin(angle)
        if abs(y) < 1.75 and -9 < x < 7:
            continue
        if abs(x + .8) < 2.25 and -10 < y < 16:
            continue
        if x < -2 and x > -13 and abs(y + .43 * x) < 3.35:
            continue
        if any((x - a)**2 + (y - b)**2 < 2.8**2 for a, b in occupied):
            continue
        quality = int(d < 14.5)
        species = g.rng.choice(['ash', 'birch', 'birch', 'oak', 'hazel'])
        h = g.rand(10.5, 18.8)
        radius = h * g.rand(.011, .019) * (1.45 if species == 'oak' else 1)
        g.tree(x, y, species, h, radius, quality)
        occupied.append((x, y))
        if len(occupied) >= 78:
            break
