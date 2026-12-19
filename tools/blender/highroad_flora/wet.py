"""Hollow plants. Vertex colours follow the palette of each whorl."""

import random as r
from mathutils import Vector as V
from math import *

U = r.uniform
R = r.random
Z = V((0, 0, 1))
X = V((1, 0, 0))
Y = V((0, 1, 0))
O = V()


def D(a):
    return X * cos(a) + Y * sin(a)


def unit(v):
    return v.normalized()


def axes(d):
    n = unit(d)
    f = unit((Z if abs(n.z) < 0.92 else X).cross(n))
    return f, n.cross(f)


def rgb(c):
    return tuple((int(c[i : i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)) + (1,)


verts = []
faces = []
colors = []


def palette(cs):
    return [rgb(c) for c in cs.split()]


leaf = palette("477025 366328 648431 507729 6e9239 345a23 799f40")
stem = palette("6d8836 809840 63813b 595e29 9fa749 93603d 476735")
vein = palette("819b47 8ca64e 6e983b")
gold = palette("f8a202 ffbd00 ffd800 ffe135 f59b02")
white = palette("fff5d8 fffbe7 fce5ba e9c585 ffeccb")


def grid(rows, c, wrap=True, sm=True):
    start = len(verts)
    w = len(rows[0])
    for j, row in enumerate(rows):
        for i, v in enumerate(row):
            verts.append(v)
            colors.append(c(j, i) if callable(c) else c)
    for j in range(len(rows) - 1):
        for i in range(w - int(not wrap)):
            a = start + j * w + i
            h = start + j * w + (i + 1) % w
            faces.append((a, h, h + w, a + w))


def tube(pts, rad, c, k=6):
    k = 3
    e, f = axes(pts[1] - pts[0])
    rows = []
    for i, v in enumerate(pts):
        d = unit(pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)])
        f = unit(d.cross(e))
        e = f.cross(d)
        rows.append([v + rad[i] * (e * cos(t * tau / k) + f * sin(t * tau / k)) for t in range(k)])
    grid(rows, c)


def arc(p, q, bow, w, v, c, n=6, k=6):
    pts = [p.lerp(q, a / n) + bow * sin(pi * a / n) for a in range(n + 1)]
    tube(pts, [w + (v - w) * i / n for i in range(n + 1)], c, k)
    return pts


def knob(p, d, x, c, k=6, h=4, noise=0):
    e, f = axes(d)
    grid(
        [
            [
                p
                + d * sin(a)
                + x
                * cos(a)
                * (e * cos(j * tau / k) + f * sin(j * tau / k))
                * (U(1 - noise, 1 + noise) if noise else 1)
                for j in range(k)
            ]
            for a in [(i / h - 0.5) * pi for i in range(h + 1)]
        ],
        c,
    )


def scatter(p, x):
    return p + D(U(0, tau)) * x * sqrt(R())


def kidney(p, a, w, slope):
    d = D(a)
    u = Z.cross(d)
    twist = U(-0.34, 0.34)
    c = r.choice(leaf)

    def at(t, k):
        v = k * (0.79 + 0.28 * cos(t) + 0.17 * abs(sin(t)) + 0.021 * sin(30 * t) + 0.013 * cos(47 * t))
        return p + w * (
            d * (v * cos(t))
            + u * (v * sin(t))
            + Z
            * (
                v * (0.32 + slope * cos(t) + twist * sin(t) + 0.043 * sin(7 * t))
                - 0.39 * v * v
                - 0.019 * k * cos(9 * t)
                + k**3 * 0.035 * sin(15 * t)
            )
        )

    grid([[at((i / 160 - 0.5) * 5.78, j / 12) for i in range(0, 161, 8)] for j in range(0, 15, 4)], c, False)


def flower(p, normal, w):
    e, f = axes(normal)
    n = unit(normal)
    k = r.choice([5, 5, 5, 6])
    for i in range(k):
        a = tau * i / k + U(-0.12, 0.12)
        d = e * cos(a) + f * sin(a)
        u = n.cross(d)
        length = U(0.88, 1.08)
        lift = U(0.12, 0.46)

        def point(t, x):
            return p + w * (
                d * (length * t - 0.09 * x * x * t * t)
                + u * x * 0.45 * (sin(t**1.35 * pi) ** 0.48) * (1 + 0.13 * t)
                + n
                * (
                    lift * t
                    + 0.18 * sin(pi * t)
                    + 0.098 * x * x * t
                    + 0.043 * x * t * (-1) ** i
                    + 0.016 * sin(x * 13) * t
                )
            )

        grid(
            [[point(j / 16, x / 10) for x in range(-10, 11, 4)] for j in range(0, 17, 4)],
            lambda j, i: gold[1 if j < 4 else 2],
            False,
        )
    knob(p + n * 0.19 * w, n * w * 0.16, w * 0.25, gold[0])
    for i in range(12):
        a = i * 2.4
        t = sqrt(i / 12)
        d = e * cos(a) + f * sin(a)
        q = p + w * (0.29 * t * d + n * (U(0.36, 0.47) - 0.097 * t))
        tube([p + w * 0.126 * n, q], [0.0016, 0.00086], gold[1], 4)
        knob(q, n * 0.003, 0.0024, r.choice(gold[2:]), 5, 3)


def marigold():
    for j in range(29):
        a = 2.4 * j
        d = D(a)
        t = R()
        p = scatter(O, 0.092) - Z * 0.03
        q = d * (0.16 + 0.216 * t) + Z * (0.55 - 0.39 * t + U(-0.07, 0.065))
        arc(p, q, Z * 0.041 - d * 0.041, 0.011, 0.006, r.choice(stem[:4]), 10, 9)
        kidney(q, a, U(0.154, 0.216), U(-0.25, 0.57))
    for i, (x, y, z) in enumerate(
        [
            (-0.32, 0.03, 0.74),
            (-0.15, -0.21, 0.65),
            (0.03, 0.11, 0.92),
            (0.19, -0.08, 0.78),
            (0.355, 0.066, 0.605),
            (-0.19, 0.13, 0.874),
            (0.29, 0.19, 0.856),
            (-0.394, -0.11, 0.53),
            (0.042, -0.25, 0.565),
        ]
    ):
        p = scatter(O, 0.083) - Z * 0.017
        q = V((x, y, z))
        d = D(i * 2.4)
        pts = arc(p, q, d * 0.04, 0.011, 0.0058, r.choice(stem[:3]), 12, 9)
        a = atan2(y, x) + U(-1.3, 1.3)
        leafp = pts[7] + Z * 0.053 + D(a) * 0.063
        arc(pts[7], leafp, Z * 0.007, 0.006, 0.004, stem[1])
        kidney(leafp, a, 0.11, 0.43)
        if i in (6, 7):
            knob(q, Z * 0.046, 0.028, stem[4])
            knob(q + Z * 0.021, Z * 0.032, 0.022, gold[1])
            continue
        flower(q, unit(V((x * 1.46, U(-1, -0.27), U(0.37, 1)))), U(0.081, 0.106))


def horsetail():
    bark = palette("9e622f 773f21 955835 754526 c5a56f")
    fern = palette("68952e 6a982c 7f9d32 759332 538429 67a036 97b741 a9bd4c bdd45b")
    for j, (x, y, h) in enumerate(
        [
            (-0.288, 0.01, 0.89),
            (-0.045, 0.117, 1.084),
            (0.24, 0.097, 0.92),
            (0.324, -0.1, 0.57),
            (-0.178, -0.15, 0.59),
            (0.086, -0.122, 0.78),
            (-0.336, -0.08, 0.395),
            (0.15, -0.205, 0.38),
        ]
    ):
        q = V((x, y, h))
        p = V((x * 0.69, y * 0.76, -0.028))
        d = D(2.4 * j)
        tiers = round(h * 12)
        n = tiers + 3
        w = 0.0085 + 0.004 * h
        pts = [
            p.lerp(q, t / n) + d * sin(pi * t / n) * 0.05 + X * sin(t / n * tau) * 0.016 for t in range(n + 1)
        ]
        tube(pts, [w * (1 - 0.77 * (t / n) ** 2) for t in range(n + 1)], lambda a, i: stem[(i % 2) + 1], 12)
        for i in range(1, n):
            c = pts[i]
            v = unit(pts[i + 1] - pts[i - 1])
            e, f = axes(v)
            t = i / n
            ww = w * (1 - 0.77 * t * t)
            a0 = U(0, tau)
            tube(
                [c - v * ww, c, c + v * ww, c + v * ww * 1.78],
                [ww, ww * 1.34, ww * 1.36, ww * 0.97],
                lambda a, i: bark[2 if a == 0 else 3 if a == 1 else 4],
                10,
            )
            if i < 3:
                continue
            count = r.randint(9, 13)
            maxL = (0.09 + h * 0.146) * (1 - 0.82 * t**4) * min(1, 0.72 + 0.18 * (i - 3))
            for a in range(count):
                theta = tau * a / count + a0 + U(-0.096, 0.096)
                ray = e * cos(theta) + f * sin(theta)
                side = v.cross(ray)
                L = maxL * U(0.79, 1.15)
                sag = U(0.81, 1.12) * (1.14 - t**3)
                curl = U(-0.2, 0.2)

                def pos(k):
                    return c + L * (
                        ray * k + v * (k * (0.58 + 0.55 * t**3) - sag * k * k) + side * curl * k * k
                    )

                col = r.choice(fern[round(t * 4) : round(t * 4) + 4])
                grid(
                    [[pos(t) + side * sign * (0.005 - 0.004 * t) for sign in [-1, 1]] for t in (0, 0.46, 1)],
                    col,
                    False,
                )


def serrate(p, d, w, fall, col):
    u = unit(Z.cross(d))
    slope = U(0.26, 0.65)
    tilt = U(-0.45, 0.45)

    def at(t, x):
        b = (sin(t * pi) ** 0.76) * (1.1 - 0.46 * t) * (0.38 + 0.077 * (round(t * 33) % 3 == 1))
        return p + w * (
            d * t
            + u * x * b
            + Z
            * (
                t * (slope - fall * t)
                + b * (0.18 * abs(x) + x * tilt + 0.045 * sin(7 * pi * (t - 0.17 * abs(x))) - 0.17 * x * x)
            )
        )

    grid([[at(i / 5, j) for j in (-1, 0, 1)] for i in range(6)], col, False)


def compound(p, a, w):
    d = D(a)
    u = Z.cross(d)
    f = U(0.26, 0.6)
    q = p + w * (d + Z * f)
    pts = arc(p, q, Z * (w * 0.17), 0.004, 0.0016, stem[5], 10)
    c = r.choice(leaf[:5])
    for i in (2, 4, 5, 7):
        for sign in (-1, 1):
            serrate(pts[i], unit(d * 0.51 + u * sign), w * (0.21 if i == 4 else 0.54), U(0.51, 0.93), c)
    serrate(q, d, 0.76 * w, 0.96, c)
    for sign in (-1, 1):
        serrate(q, unit(0.85 * d + 0.61 * u * sign), 0.50 * w, 0.92, c)


def sweet():
    for j in range(12):
        a = j * 2.4
        d = D(a)
        p = scatter(O, 0.11) - Z * 0.023
        q = d * 0.143 + Z * U(0.116, 0.37)
        arc(p, q, Z * 0.032, 0.007, 0.004, stem[3])
        compound(q, a, U(0.162, 0.244))
    for j, (x, y, h) in enumerate(
        [
            (-0.296, 0.11, 0.83),
            (-0.111, -0.09, 1.073),
            (0.094, 0.126, 0.938),
            (0.308, 0.042, 0.753),
            (0.147, -0.15, 0.606),
            (-0.328, -0.113, 0.562),
        ]
    ):
        p = V((x * 0.45, y * 0.66, -0.024))
        q = V((x, y, h))
        d = D(j * 2.4)
        pts = arc(p, q, d * 0.048, 0.008, 0.0035, stem[5], 14, 8)
        for i in [3, 7, 10]:
            compound(pts[i], j * 2.4 + i * 1.38, (0.248 - 0.013 * i) * U(0.8, 1))
        for k in range(0, 11, 2):
            a = k * 2.4 + j
            d = D(a)
            cen = q + d * U(0.085, 0.141) * (1 - k / 12) + Z * (0.010 * k + U(-0.062, 0.022))
            arc(pts[12 + k // 5], cen, -Z * 0.021, 0.0026, 0.0015, stem[4], 5, 4)
            for b0 in range(3):
                c = cen + D(b0 * 2.4) * U(0.014, 0.045) + Z * U(0.004, 0.052)
                tube([cen, c], [0.0014, 0.00083], stem[4], 4)
                knob(c, Z * 0.024, 0.026, r.choice(white[:3]), 5, 3)


def build(idx):
    r.seed(780 + idx)
    verts.clear()
    faces.clear()
    colors.clear()
    [marigold, horsetail, sweet][idx - 1]()
    return verts, faces, colors
