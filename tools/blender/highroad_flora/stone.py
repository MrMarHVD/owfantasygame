"""Ledge vegetation. Rosettes share a common ground plane."""

import random as R
from mathutils import Vector as V
from math import *
from random import uniform as U

X, Y, Z = V((1, 0, 0)), V((0, 1, 0)), V((0, 0, 1))


def radial(a):
    return cos(a) * X + sin(a) * Y


def frame(n):
    n = n.normalized()
    e = (Z if abs(n.z) < 0.94 else Y).cross(n).normalized()
    return e, n.cross(e), n


def lerp(a, b, t):
    return a * (1 - t) + b * t


class Geometry:
    def __init__(self):
        self.v = []
        self.f = []
        self.c = []

    def add(self, p, c):
        self.v.append(p)
        self.c.extend((*c, 1.0))
        return len(self.v) - 1

    def row(self, l, r, wrap=True):
        if l:
            for i in range(0 if wrap else 1, len(r)):
                self.f.append((l[i - 1], l[i], r[i], r[i - 1]))
        return r

    def tube(self, pts, r, c, N=7):
        N = 3
        last = []
        e = None
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(0, i - 1)]).normalized()
            if e == None:
                e = frame(d)[0]
            h = d.cross(e).normalized()
            e = h.cross(d)
            rad = r[i] if isinstance(r, list) else r
            color = c[i] if isinstance(c, list) else c
            last = self.row(
                last,
                [self.add(p + rad * (e * cos(t * tau / N) + h * sin(t * tau / N)), color) for t in range(N)],
            )

    def ball(self, p, d, r, c, N=8):
        e, h, n = frame(d)
        l = []
        for i in range(7):
            a = pi * (i / 6 - 0.5)
            l = self.row(
                l,
                [
                    self.add(p + sin(a) * d + cos(a) * r * (cos(j * tau / N) * e + sin(j * tau / N) * h), c)
                    for j in range(N)
                ],
            )


def build(k):
    R.seed(41 + k)
    leaf = flower = Geometry()
    green = V((0.14, 0.34, 0.052))
    stem = V((0.17, 0.245, 0.05))
    if k == 1:
        for i in range(22):
            a = 2.4 * i
            d = radial(a)
            t = i / 22
            p = V((-0.05, -0.063, 0))
            q = p + d * (0.59 * sqrt(t)) + Z * (0.754 - 0.515 * t + U(-0.07, 0.07))
            if i == 0:
                q += Y * 0.135 + Z * 0.003 - X * 0.035
            if i == 2:
                q += -Y * 0.10 + Z * 0.053
            pts = [lerp(p, q, j / 12) + Z * 0.108 * sin(pi * j / 12) for j in range(13)]
            leaf.tube(pts, [0.014 - 0.006 * j / 12 for j in range(13)], stem)
            e, h, n = frame(Z + d * U(0.43, 1.24) - Y * 0.31)
            s = U(0.132, 0.222)
            num = R.randint(9, 12)
            col = lerp(V((0.038, 0.209, 0.049)), green, U(0.04, 1.1)) * U(0.8, 1.3)

            def surf(u, b):
                r = s * u * (0.925 + 0.063 * abs(cos(num * b * 0.5)) ** 0.66 + 0.052 * sin(3 * b + a))
                z = s * (
                    0.28 * sqrt(u)
                    - 0.18 * u**3
                    + 0.084 * u * u * sin(4 * b + a)
                    + 0.037 * u * u * cos(num * b)
                )
                return q + r * (cos(b) * e + sin(b) * h) + n * z

            l = []
            for j in range(0, 14, 3):
                u = j / 12
                row = []
                for m in range(num * 2):
                    b = tau * m / (num * 2)
                    c = col * (0.85 + 0.25 * u + 0.12 * cos(num * b))
                    if j in [0, 12]:
                        c = lerp(c, V((0.57, 0.72, 0.12)), 0.44)
                    row.append(leaf.add(surf(u, b), c))
                l = leaf.row(l, row)
        for x, y, z in [(-0.35, 0.1, 1.56), (0.09, 0.16, 1.742), (0.434, 0.14, 1.262)]:

            def sp(t):
                return V((x * (t + 0.2 * sin(pi * t)), y * t, z * t))

            leaf.tube(
                [sp(j / 40) for j in range(41)],
                [0.016 - 0.012 * j / 40 for j in range(41)],
                V((0.29, 0.212, 0.073)),
            )
            for j in range(24):
                u = j / 24
                t = 0.604 + 0.395 * u
                q = sp(t)
                d = radial(j * 2.4)
                c = lerp(V((0.748, 0.759, 0.315)), V((0.239, 0.354, 0.072)), u)
                r = (1 - 0.67 * u**3) * U(0.85, 1.1)
                m = q + (d * 0.045 + Z * 0.015) * r
                flower.tube([q, m], 0.003, stem)
                f = d * 0.033 + Z * (0.059 * (2 * u**4 - 1))
                flower.tube(
                    [m + f * v * r for v in [0, 0.27, 0.72, 0.94, 1]],
                    [r * w for w in [0.006, 0.016, 0.015, 0.012, 0.016]],
                    [stem, c, c, c, c * 1.35],
                    9,
                )

    if k == 2:
        for x, y, z, s, tilt in [
            (-0.121, -0.081, 0.282, 0.371, -0.34),
            (0.344, 0.138, 0.262, 0.284, -0.26),
            (-0.423, 0.277, 0.24, 0.238, -0.15),
            (0.369, -0.327, 0.177, 0.206, -0.61),
            (-0.58, -0.204, 0.182, 0.173, -0.55),
            (0.64, 0.018, 0.241, 0.139, -0.56),
            (0.099, -0.381, 0.148, 0.117, -0.43),
        ]:
            p = V((x, y, 0.095 * s))
            leaf.tube([p - Z * 0.09, p], s * 0.12, stem)
            e, h, n = frame(Z + Y * tilt * 0.24 + X * x * 0.18)
            c0 = lerp(V((0.118, 0.262, 0.104)), V((0.104, 0.265, 0.186)), U(0, 1))
            for j in range(0, 64, 2):
                u = j / 64
                a = 2.39996 * j
                d = e * cos(a) + h * sin(a)
                b = n.cross(d)
                size = s * (1 - 0.72 * u) * U(0.951, 1.07)
                sl = -0.12 + 1.887 * u + U(-0.07, 0.07)
                l = []
                tip = V((0.421, 0.023, 0.045)) * U(0.74, 1.28)
                for i in range(0, 19, 6):
                    t = i / 18
                    w = 0.202 * (sin(pi * t) ** 0.61) * (0.68 + 0.64 * t)
                    ang = sl + 0.17 * t * t
                    center = p + s * n * (u * 0.178) + size * t * (d * cos(ang) + n * sin(ang))
                    normal = n * cos(ang) - d * sin(ang)
                    row = []
                    for m in range(0, 20, 4):
                        v = cos(tau * m / 20)
                        f = sin(tau * m / 20)
                        pt = center + size * w * (b * v + normal * (f * 0.346 + v * v * 0.27))
                        red = min(1, max(0, (t - 0.79 + 0.089 * abs(v) ** 5) * 6)) ** 2
                        c = lerp(lerp(V((0.232, 0.389, 0.077)), c0, t), tip, red)
                        if m in [0, 10]:
                            c = lerp(c, V((0.726, 0.63, 0.331)), 0.34)
                        row.append(leaf.add(pt, c * (0.51 + 0.64 * t)))
                    l = leaf.row(l, row)
    if k == 3:

        def blade(p, d, s, w):
            b = Z.cross(d).normalized()
            l = []
            c = green * U(0.63, 1.1)
            for i in range(0, 14, 3):
                t = i / 12
                q = p + d * s * t + Z * (0.29 * sin(t * pi) * s)
                l = leaf.row(
                    l,
                    [
                        leaf.add(
                            q + w * sin(t * pi) ** 0.72 * (b * u + Z * 0.25 * u * u),
                            c * (1.37 if u == 0 else 1),
                        )
                        for u in [-1, 0, 1]
                    ],
                    False,
                )

        for i in range(54):
            d = radial(i * 2.4)
            blade(
                V((-0.024, -0.044, 0.02)) + d * U(0.018, 0.123),
                d + Z * U(0.024, 0.85),
                U(0.232, 0.507),
                U(0.024, 0.063),
            )

        def bell(p, n, s):
            e, h, n = frame(n)
            a = U(0, tau)
            color = lerp(V((0.154, 0.104, 0.654)), V((0.23, 0.203, 0.779)), U(0, 1))
            l = []
            for j in range(0, 21, 4):
                t = j / 20
                row = []
                for m in range(0, 80, 4):
                    b = tau * m / 80 + a
                    v = cos(5 * (b - a))
                    u = ((v + 1) * 0.5) ** 0.73
                    d = e * cos(b) + h * sin(b)
                    r = 0.48 * sqrt(t) + 0.146 * sin(pi * t) + t**6 * (0.079 + 0.22 * u) + 0.034 * t * v
                    q = p + n * s * (t + 0.22 * u * t**4) + s * r * d
                    c = lerp(color, V((0.53, 0.56, 0.996)), 0.48 * t**3 + 0.13 * v + 0.15 * (m % 16 == 0))
                    row.append(flower.add(q, c))
                l = flower.row(l, row)
            for m in range(5):
                b = tau * m / 5 + a + pi / 5
                d = e * cos(b) + h * sin(b)
                flower.tube(
                    [p - n * s * 0.05, p + s * (d * 0.301 + n * 0.134), p + s * (d * 0.535 + n * 0.323)],
                    [s * 0.061, s * 0.038, 0.0002],
                    stem,
                )
            flower.tube([p, p + n * s * 1.13], s * 0.026, V((0.681, 0.537, 0.854)))
            for m in range(3):
                b = tau * m / 3 + a
                d = e * cos(b) + h * sin(b)
                flower.ball(
                    p + n * s * 1.139 + d * s * 0.044, (n + d) * s * 0.068, s * 0.031, V((0.98, 0.76, 0.39))
                )

        for idx, (x, y, z, sg) in enumerate(
            [
                (-0.558, 0.127, 1.604, -1),
                (-0.192, 0.05, 2.109, 1),
                (0.345, 0.123, 1.883, 1),
                (0.196, -0.121, 1.36, -1),
                (0.675, 0.158, 1.17, 1),
            ]
        ):

            def stalk(t):
                return V((x * t + 0.073 * sin(t * pi * 1.8) * sg - 0.035, y * t - 0.042, z * t))

            leaf.tube([stalk(j / 40) for j in range(41)], [0.011 - 0.007 * j / 40 for j in range(41)], stem)
            for j in range(10):
                t = 0.103 + j * 0.059
                blade(
                    stalk(t), radial(2.4 * j + idx) * 0.83 + Z * 0.915, 0.252 * (1.22 - t), 0.026 * (1.12 - t)
                )
            for j in range(3 if idx < 3 else 2):
                t = 1 - j * 0.135
                p = stalk(t)
                d = V((sg * (-1) ** j, U(-1, 0.34), 0)).normalized()
                if idx == 1 and j == 0:
                    d = V((0.6, -0.8, 0))
                if idx == 1 and j == 2:
                    continue
                n = (d * 0.493 - Z * U(0.55, 1.07) - Y * U(0.08, 0.4)).normalized()
                q = p + (d * 0.237 + Z * 0.042) * U(0.77, 1.27)

                def limb(u):
                    return (
                        p * (1 - u) ** 3
                        + 3 * u * (1 - u) ** 2 * (p + Z * 0.131)
                        + 3 * u * u * (1 - u) * (q - n * 0.164)
                        + q * u**3
                    )

                leaf.tube([limb(j / 20) for j in range(21)], 0.0045, stem)
                if idx == 0 and j == 1:
                    flower.ball(q + n * 0.053, n * 0.077, 0.033, V((0.174, 0.171, 0.491)))
                else:
                    bell(q, n, U(0.165, 0.207))
    return leaf.v, leaf.f, list(zip(*[iter(leaf.c)] * 4))
