"""Verge herbs with lobed leaves, umbels and nodding seed heads."""

import random
from math import *
from mathutils import Vector as V

R = random.uniform
C = random.choice
z = V((0, 0, 1))
x = V((1, 0, 0))
y = V((0, 1, 0))
O = V((0, 0, 0))
T = 2 * pi


def d(a):
    return V((cos(a), sin(a), 0))


def plane(axis):
    a = axis.normalized()
    b = a.orthogonal().normalized()
    return b, a.cross(b)


def color(s):
    return V(tuple(bytes.fromhex(s))) / 255


def blend(a, b, q):
    return a * (1 - q) + b * q


def pal(a, b):
    return blend(color(a), color(b), R(0, 1))


def start():
    global verts, faces, cols
    verts = []
    faces = []
    cols = []


def vert(v, c):
    verts.append(tuple(v))
    cols.append(tuple(c))


def grid(n, m, wrap=False):
    k = len(verts) - n * m
    for i in range(n - 1):
        j = k + i * m
        for a in range(m if wrap else m - 1):
            u = j + a
            v = j + (a + 1) % m
            faces.append((u, v, v + m, u + m))


def tube(ps, r, c, m=6):
    m = 3
    if not isinstance(r, list):
        r = [r] * len(ps)
    if not isinstance(c, list):
        c = [c] * len(ps)
    for i, p in enumerate(ps):
        axis = (ps[min(i + 1, len(ps) - 1)] - ps[max(i - 1, 0)]).normalized()
        if i == 0:
            b, h = plane(axis)
        else:
            h = axis.cross(b).normalized()
            b = h.cross(axis)
        for j in range(m):
            t = T * j / m
            vert(p + r[i] * (cos(t) * b + sin(t) * h), c[i] * (0.95 + 0.08 * cos(2 * t)))
    grid(len(ps), m, True)


def ball(p, w, h, c, axis=z, m=7, n=5, flat=1):
    m, n = 5, 3
    b, a = plane(axis)
    axis = axis.normalized()
    for i in range(n):
        t = i * pi / (n - 1)
        for j in range(m):
            u = j * T / m
            vert(
                p - axis * h * cos(t) + w * sin(t) * (b * cos(u) + a * flat * sin(u)),
                c * (0.91 - 0.14 * cos(t)),
            )
    grid(n, m, True)


def blade(p, v, l, w, up, bend, c, n=9):
    side = v.cross(z).normalized()
    for i in range(n):
        t = i / (n - 1)
        q = p + l * (v * t + z * (up * t - bend * t * t))
        edge = side * cos(t * 1.35) + z * sin(t * 1.35)
        for j in [-1, 0, 1]:
            vert(
                q + max(0.01, 1 - t**1.8) * w * (edge * j + z * abs(j) * 0.26),
                c * (0.43 + 0.63 * t) * (0.91 if j else 1.12),
            )
    grid(n, 3)


def stalk(a, b, w, c, curve, hairy=False, N=15):
    ps = [a.lerp(b, i / N) + curve * sin(pi * i / N) for i in range(N + 1)]
    tube(ps, [w * (1 - 0.47 * i / N) for i in range(N + 1)], c, 9)
    return ps


def cutleaf(base, u, L, slant, c, carrot):
    n = 7
    fall = R(0.32, 0.9)
    side = u.cross(z).normalized()
    ps = [base + L * (u * t + z * (slant * t - fall * t * t)) for t in [i / n for i in range(n + 1)]]
    tube(ps, [L * (0.012 - 0.011 * i / n) for i in range(n + 1)], c * 1.3)
    for i in range(2, n + 1, 2):
        for j in [-1, 1]:
            if i == n and j == 1:
                continue
            p = ps[i]
            v = (
                u * R(0.35, 0.82)
                + side * j * (1 - i / n) ** 0.4
                + z * (slant - 2 * fall * i / n + R(0.02, 0.6))
            ).normalized()
            l = L * R(0.21, 0.31) * (1.43 - i / n)
            b = (
                (side * j * 0.18 + z * 0.41 + u * 0.95).cross(v).normalized()
                if carrot
                else z.cross(v).normalized()
            )
            if carrot:
                tube([p, p + v * l], [l * 0.013, l * 0.003], c * 1.2, 4)
                for f in range(3, 7, 3):
                    for h in [-1, 1]:
                        if f == 6 and h == 1:
                            continue
                        q = p + v * l * f / 6
                        leaf(
                            q,
                            (v * 0.74 + b * h * (1 - f / 6) ** 0.5).normalized(),
                            l * (0.61 - 0.065 * f),
                            l * 0.065,
                            c * R(0.91, 1.21),
                            False,
                        )
            else:
                leaf(p, v, l, l * R(0.19, 0.31), c * R(0.91, 1.21), True)


def leaf(p, v, l, w, c, detail):
    b = v.cross(z).normalized()
    n = 4 if detail else 3
    m = []
    for i in range(n):
        t = i / (n - 1)
        q = p + l * (t * v + z * (t - t * t) * 0.62)
        m.append(q)
        for j in [-1, 0, 1]:
            big = detail and i % 3 == 0
            vert(
                q
                + (b * j + z * abs(j) * 0.4 + v * (0.47 if big else 0))
                * w
                * sin(pi * t) ** 0.73
                * R(0.67, 1.12)
                * (1.38 if big else 0.91),
                c * (0.78 + 0.26 * t) * (0.92 if j else 1.18),
            )
    grid(n, 3)


def poppy(p, a, s):
    a = a.normalized()
    b, h = plane(a)
    phase = R(0, T)
    for k in range(4):
        rot = phase + pi * k / 2
        size = R(0.95, 1.07) * s
        c = pal("d50a0b", "ff291a")
        n = 6
        m = 12
        for i in range(n):
            t = i / (n - 1)
            for j in range(m):
                u = j / (m - 1) * 2 - 1
                r = rot + u * (1.08 + 0.1 * sin(pi * t)) + 0.12 * t
                radial = cos(r) * b + sin(r) * h
                f = (
                    sin(u * 12 + rot + t * 1.9) * 0.033
                    + 0.017 * sin(u * 29 + rot - t)
                    + 0.008 * sin(u * 77 + t * 3)
                )
                radius = (
                    size
                    * t
                    * (
                        1
                        - 0.22 * u * u
                        + 0.05 * sin(u * 7 + rot)
                        + 0.02 * cos(29 * u + rot)
                        + 0.009 * sin(72 * u)
                    )
                    * (1 if k % 2 else 0.88)
                )
                up = (
                    size
                    * t
                    * (
                        0.36
                        + 0.13 * u * u
                        + 0.28 * sin(pi * t * 0.93)
                        + 0.1 * cos(rot + u * 3.7)
                        + f * 2
                        + (0.18 if not k % 2 else 0)
                    )
                )
                factor = max(0, min(1, (t - 0.30 + 0.23 * u * u + 0.02 * cos(32 * u)) * 43))
                vert(
                    p + radial * radius + a * up,
                    blend(color("251220"), c, factor) * (0.75 + 0.31 * t + f * 1.6 + 0.047 * sin(138 * u)),
                )
        grid(n, m)
    for i in range(12):
        v = b * cos(i * 2.4) + h * sin(i * 2.4)
        q = p + s * (v * R(0.166, 0.32) + a * R(0.19, 0.29))
        tube([p, q], [s * 0.008, s * 0.005], color("251124"), 4)
        ball(q, 0.016 * s, 0.039 * s, pal("201728", "514150"), v.cross(a), 5, 4)
    ball(p + a * s * 0.206, s * 0.133, s * 0.165, color("94a14a"), a, 12, 8)
    cap = p + a * s * 0.36
    for i in range(12):
        v = b * cos(i * T / 12) + h * sin(i * T / 12)
        tube([cap, cap + s * 0.127 * v], [s * 0.025, s * 0.016], color("504126"), 6)


def herbs(carrot):
    heads = []
    green = "789446" if carrot else "759356"
    for i in range(10 if carrot else 19):
        cutleaf(
            d(i * 2.4) * 0.095 - z * 0.015,
            d(i * 2.4),
            R(0.4, 0.8),
            R(0.82, 1.36),
            pal("315525", green),
            carrot,
        )
    for i, (xx, yy, zz, ax, ay, size) in enumerate(
        [
            (-0.18, 0.18, 2.92, -0.22, -0.47, 0.34),
            (0.53, 0.07, 2.49, 0.36, -0.92, 0.36),
            (-0.79, 0.11, 2.26, -0.78, -0.18, 0.31),
            (-0.34, -0.32, 1.84, -0.32, -1.5, 0.31),
            (0.87, 0.13, 1.72, 1, -0.29, 0.26),
            (0.32, -0.25, 1.27, 0.22, -0.87, 0.23),
            (-0.65, 0.07, 3.01, -1, 0, 0),
            (1.06, 0.11, 2.21, 1, 0, 0),
            (0.12, -0.14, 2.11, 0.8, -0.4, 0),
            (-0.96, 0, 1.43, -1, 0.1, 0),
        ]
    ):
        if carrot and i >= 6:
            break
        p = V((xx, yy, zz))
        a = V((ax, ay, 1))
        if carrot:
            p.x *= -1
            a = V((-ax * 0.33, ay * 0.3, 1))
            size *= 1.33
            p -= z * 0.085
        c = pal("52703b", "a3ad55")
        ps = stalk(
            V((xx * 0.26, yy * 0.33, 0)),
            p,
            0.022 if carrot else 0.016,
            c,
            V((R(-0.15, 0.15), R(-0.16, 0.16), 0)),
            not carrot,
        )
        for j in [3, 6, 9]:
            if i > 5 and j == 9:
                continue
            cutleaf(
                ps[j], d(R(0, T)), R(0.48, 0.7) * (1 - j * 0.066), R(0.9, 1.65), pal("395c2c", green), carrot
            )
        if not size:
            v = V((ax, ay, 0)).normalized()
            arc = [p + v * 0.078 * (1 - cos(pi * j / 10)) + z * 0.12 * sin(pi * j / 10) for j in range(11)]
            tube(arc, 0.008, c)
            q = arc[-1] + 0.065 * (0.29 * v - z)
            ball(q, 0.059, 0.094, c * 1.08, z - v * 0.29, 12, 10)
        else:
            heads.append((p, a, size))

    for args in heads:
        (carrot_head if carrot else poppy)(*args)


def carrot_head(p, a, s):
    a = a.normalized()
    b, h = plane(a)
    for i in range(27):
        ang = i * 2.399
        rr = (i / 26) ** 0.5
        v = b * cos(ang) + h * sin(ang)
        q = p + s * (v * rr * 0.85 + a * (0.65 - rr**2 * 0.186 + R(-0.046, 0.046)))
        c = pal("738139", "adb459")
        tube([p, p.lerp(q, 0.47) - a * 0.014, q], [0.005, 0.003, 0.002], c)
        if i > 14:
            leaf(p, (v - a * 0.65).normalized(), s * R(0.24, 0.45), 0.009, c, False)
        # A cupped floret cluster for each secondary umbel.
        for j in range(9):
            axis = b * cos(j * T / 8) + h * sin(j * T / 8)
            radius = s * 0.16 * (1 if j < 8 else 0.14)
            vert(q + axis * radius + a * s * (0.103 if j < 8 else 0), pal("eee1bd", "fffdf3"))
        for j in range(8):
            faces.append((len(verts) - 1, len(verts) - 9 + j, len(verts) - 9 + (j + 1) % 8))


def jewel(p, v, s):
    a = (-z + v * 0.18).normalized()
    w = d(R(-1.4, 1.4))
    c = pal("803449", "b5a55d")
    light = pal("d3ce78", "f4db96")
    for j in range(0, 10, 3):
        t = j / 10
        u = w * (-1 if j % 2 else 1)
        length = (1 - t**1.6) * s
        q = p + a * s * (t * 1.63 + 0.15)
        for k in range(3):
            f = k / 2
            for m in range(3):
                g = (m / 2 - 0.5) * pi * 1.1
                point = q + length * (
                    (0.31 + 0.34 * sin(pi * f) + 0.08 * f) * (u * cos(g) + 0.52 * u.cross(a) * sin(g))
                    + a * (0.63 * f - 0.23 * cos(g))
                )
                vert(point, blend(c, light, max(0.0, min(1, 0.01 + t * 0.3 + f**3 * 0.94 + abs(g) * 0.095))))
        grid(3, 3)


def grass():
    for i in range(123):
        a = R(0, T)
        v = d(a)
        p = v * R(0, 0.44) - z * 0.026
        L = R(0.24, 0.82)
        tilt = R(0.4, 2.7)
        blade(
            p,
            v,
            L,
            R(0.011, 0.026),
            tilt,
            R(0.37, 0.72) * tilt,
            pal("477334", "b2ac4c") if i % 7 else pal("917438", "d1b766"),
            6,
        )
    for i in range(14):
        v = d(i * 2.4)
        xx = R(0.58, 0.98) * v
        H = R(1.69, 2.79) - 0.33 * abs(xx.x)
        if i == 4:
            H = 2.54
        p = v * R(0.04, 0.3)
        top = xx + z * H
        c = pal("92a148", "c4a45a")
        ps = stalk(p, top, 0.011, c, -v * R(0.14, 0.27))
        for k in [4, 8]:
            blade(
                ps[k],
                d(R(0, T)),
                R(0.26, 0.59),
                0.014,
                R(1.1, 1.95),
                R(0.61, 1.13),
                pal("76913b", "bab850"),
                14,
            )
            ball(ps[k], 0.013, 0.016, c * 0.74)
        direction = (z + v * 0.52).normalized()
        end = top + direction * 0.58
        stalk(top, end, 0.005, c, v * -0.046)
        for j in range(6):
            root = top.lerp(end, j / 6) - v * 0.046 * sin(pi * j / 6)
            u = d(i + j * 2.4)
            tip = root + u * R(0.15, 0.32) * (1 - j * 0.067) + v * 0.093 + z * R(0.108, 0.23)
            for k in range(2 if j < 3 else 1):
                orig = root if not k else root.lerp(tip, 0.44) + z * 0.077
                if k:
                    tip += u.cross(z) * R(0.13, 0.18) - z * 0.07
                stalk(orig, tip, 0.0035, c, z * 0.082, N=3)
                jewel(tip, u, R(0.074, 0.094))


def build(species):
    random.seed(13 + species)
    start()
    if species < 3:
        herbs(species == 2)
    else:
        grass()
    return verts, faces, [tuple(max(0, x) ** 2.2 for x in col) for col in cols]
