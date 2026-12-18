"""A spring understory of hart's-tongue, maidenhair, sorrel and bellflowers."""

from math import cos, sin, tau
from random import Random

from mathutils import Vector


UP = Vector((0, 0, 1))
PHYLLOTAXIS = 2.399963
GREENS = ("leaf_dark", "leaf", "leaf", "leaf_light")


def radial(a):
    return Vector((cos(a), sin(a), 0))


def foot(m, x, y):
    return Vector((x, y, m.h(x, y) - 0.026))


def spray(m, rng, base, species, size):
    """Bend the complete leaf texture along a rolled, drooping rachis."""
    count, width, segments = {
        "fern": (10, .14, 4),
        "plantain": (7, .19, 2),
        "bramble": (5, .41, 2),
    }[species]
    angle = rng.random() * tau
    for i in range(count):
        age = i / count
        angle += PHYLLOTAXIS + rng.uniform(-.24, .24)
        out = radial(angle)
        side = out.cross(UP)
        length = size * (0.72 + 0.36 * age) * rng.uniform(.77, 1.19)
        roll = rng.uniform(-.83, .83)
        span = length * width
        incline = .10 + .73 * age
        turn = (1.25 + age) if species == "fern" else .91
        p = base + out * (.026 * age)
        a, b = p - side * span, p + side * span
        for j in range(segments):
            t = (j + 1) / segments
            tilt = incline + (j + .5) * turn / segments
            p = p + (sin(tilt) * out + cos(tilt) * UP) * (length / segments)
            # A little twist catches shafts of light on opposite sides.
            along = cos(tilt) * out - sin(tilt) * UP
            half = (cos(t * roll) * side + sin(t * roll) * along) * span
            c, d = p + half, p - half
            v = j / segments
            m.quad(a, b, c, d, species, [(0, v), (1, v), (1, t), (0, t)])
            a, b = d, c


def grass(m, rng, p, size):
    offset = rng.random() * tau
    sway = radial(offset) * size * .19
    for i in range(13):
        heading = radial(i * PHYLLOTAXIS + offset + rng.uniform(-.25, .25))
        lean = rng.random()
        length = size * rng.uniform(.68, 1.31)
        root = p + heading * (.05 * lean)
        middle = root + (.21 * lean * heading + .48 * UP) * length + .25 * sway
        tip = root + (lean * heading + (1 - .61 * lean) * UP) * length + sway
        width = heading.cross(UP) * rng.uniform(.004, .012)
        tone = rng.choice(GREENS)
        m.quad(root - width, root + width, middle + width, middle - width, tone)
        m.tri(middle - width, middle + width, tip, tone)


def meadow(m, rng, x, y):
    """A patch of finer grasses with ripe straw-coloured seed heads."""
    radius = rng.uniform(.17, .37)
    for i in range(9):
        q = radial(i * PHYLLOTAXIS) * radius * rng.random()
        root = foot(m, x + q.x, y + q.y)
        grass(m, rng, root, rng.uniform(.11, .27))
        if i < 2:
            tip = root + (UP + q) * rng.uniform(.33, .56)
            m.tube(root, tip, .0023, .0012, "leaf", 3)
            for j in range(7):
                a = radial(j * PHYLLOTAXIS)
                axis = tip + (UP + q) * (.009 * j)
                husk = axis + UP * .024 + a * .013
                m.tube(axis, husk, .0034, .00012, "cream", 3)


def sorrel(m, rng, p, size):
    for i in range(6):
        a = i * PHYLLOTAXIS + rng.uniform(-.2, .2)
        base = p + radial(a) * .08
        bud = base + (UP + radial(a) * .29) * size * rng.uniform(.68, 1.3)
        edge = radial(a + 1.57) * .0022
        m.quad(base - edge, base + edge, bud + edge, bud - edge, "leaf")
        for j in range(3):
            direction = radial(a + j * tau / 3)
            half = direction.cross(UP) * size * .16
            tip = bud + size * (direction * .29 + UP * rng.uniform(-.1, .1))
            m.card(bud - half, bud + half, tip + half, tip - half, "sorrel")


def ivory(m, rng, p, size):
    """Ivory petals form a shallow cup around a raised pollen button."""
    side = radial(rng.random() * tau)
    q = p + (UP + side * .31) * size
    m.tube(p, q, .003, .0016, "leaf", 3)
    n = (UP + radial(rng.uniform(-3., .18)) * rng.uniform(.44, 2.19)).normalized()
    u = n.cross(UP).normalized()
    v = n.cross(u)
    radius = rng.uniform(.026, .049)
    for i in range(7):
        a = tau * i / 7 + rng.uniform(-.1, .1)
        ray = (u * cos(a) + v * sin(a)) * radius
        edge = n.cross(ray) * .37
        tip = q + ray + n * radius * rng.uniform(.13, .46)
        mid = q.lerp(tip, .72) - n * .003
        m.quad(q, mid - edge, tip, mid + edge, "cream")
    m.ball(q + n * .004, (.011, .011, .008), "gold", 5, 3)


def spire(m, rng, p, size):
    """Drooping open bells grade to narrow buds at the top of a flower stalk."""
    a = rng.uniform(-2.3, -.6)
    previous = p
    lean = radial(tau * rng.random()) * .18
    for j in range(16):
        t = j / 15
        joint = p + size * ((.5 + .5 * t) * UP + lean * (.5 + .5 * t)**2)
        m.tube(previous, joint, .006 - .004 * t, .0058 - .004 * t, "leaf", 4)
        previous = joint
        out = radial(a + j * PHYLLOTAXIS + rng.uniform(-.17, .17))
        axis = (out + UP * (t**3 * 1.33 - .67)).normalized()
        u = axis.cross(UP).normalized()
        v = axis.cross(u)
        length = (.058 - .032 * t**2) * size
        k = (.023 - .014 * t**2) * size
        # Short green sepals feed into a flared, scalloped corolla.
        start = joint + out * length * .26
        m.tube(joint, start, k * .22, k * .52, "leaf", 3)
        rim = start + axis * length
        for i in range(9):
            b = i * tau / 8
            d = u * cos(b) + v * sin(b)
            q = start + d * k * .57
            r = rim + d * k * (1.1 - .77 * t**4) + axis * k * (.23 if i % 2 else -.15)
            if i:
                m.quad(q0, q, r, r0, "lilac")
                m.tri(start, q, q0, "cream")
            q0, r0 = q, r
        if j < 10:
            m.tube(start, rim + axis * k * .08, .0019, .0027, "cream", 3)


def litter(m, rng, x, y):
    oak = rng.random() < .62
    heading = radial(rng.random() * tau)
    length = rng.uniform(.081, .177) * (1.0 if oak else .63)
    edge = heading.cross(UP) * length * (.31 if oak else .44)
    root = Vector((x, y, 0))
    tip = root + heading * length
    corners = [root - edge, root + edge, tip + edge, tip - edge]
    for q in corners:
        q.z = m.h(q.x, q.y) + rng.uniform(.006, .015)
    m.card(*corners, "fallen" if oak else "fallen2")


def path(y):
    return -.8 * max(0., 1 - abs(y) / 5.8)


def build(m):
    rng = Random(671137)
    for species, count, lo, hi in [
        ("bramble", 310, .34, .72),
        ("fern", 214, .41, .99),
        ("plantain", 215, .23, .55),
        ("sorrel", 120, .11, .21),
        ("grass", 945, .10, .34),
    ]:
        for i in range(count):
            if i < count * .48:
                y = rng.uniform(-8.6, 7.2)
                x = path(y) + rng.choice((-1, 1)) * (1.02 + rng.random()**1.7 * 3.1)
            else:
                x, y, _ = radial(rng.random() * tau) * rng.uniform(3.2, 17.8)
            if abs(y) < .56 or abs(x - path(y)) < .9:
                continue
            base = foot(m, x, y)
            size = rng.uniform(lo, hi)
            if species == "grass":
                grass(m, rng, base, size)
            elif species == "sorrel":
                sorrel(m, rng, base, size)
            else:
                spray(m, rng, base, species, size)

    # Flower colonies follow the bright edge of the clearing.
    for cx, cy in [(-2, -4.9), (2.31, -3.35), (-2.38, -1.55),
                   (1.07, -1.42), (2.67, 2.1), (-2.39, 4.3), (.93, 6.3)]:
        for i in range(7):
            x = cx + rng.gauss(0, .38)
            y = cy + rng.gauss(0, .36)
            if abs(y) < .71 or abs(x - path(y)) < 1.07:
                continue
            p = foot(m, x, y)
            spray(m, rng, p, "plantain", .29)
            spire(m, rng, p, rng.uniform(.59, 1.15))
    for i in range(25):
        cy = rng.uniform(-6.3, 8.6)
        cx = path(cy) + rng.choice((-1, 1)) * rng.uniform(1.21, 4.8)
        for j in range(12):
            x = cx + rng.gauss(0, .42)
            y = cy + rng.gauss(0, .42)
            if abs(y) > .71 and abs(x - path(y)) > .94:
                ivory(m, rng, foot(m, x, y), rng.uniform(.22, .52))
    for i in range(128):
        y = rng.uniform(-9, 10)
        x = path(y) + rng.choice((-1, 1)) * rng.uniform(.42, 2.28)
        for j in range(rng.randint(1, 7)):
            litter(m, rng, x + rng.gauss(0, .24), y + rng.gauss(0, .26))

    for i in range(62):
        y = rng.uniform(-7.4, 5.3)
        x = path(y) + rng.choice((-1, 1)) * rng.uniform(1.0, 2.4)
        if abs(y) > .74:
            meadow(m, rng, x, y)
