"""Woodland colonies. Surfaces carry linear pigment at each vertex."""

import random as R
from mathutils import Vector as V
from math import sin, cos, pi, sqrt

u = R.uniform
Z = V((0, 0, 1))
X = V((1, 0, 0))
O = Z * 0
T = 2 * pi


def radial(a):
    return V((cos(a), sin(a), 0))


def turn(v):
    return Z.cross(v).normalized()


def mix(a, b, x):
    return a * (1 - x) + b * x


def c(h):
    return V(tuple((int(h[i : i + 2], 16) / 255) ** 2.2 for i in (0, 2, 4)))


vs = []
fs = []
cs = []


def grid(N, M, f, mat=0, loop=False):
    if loop:
        M = 3 if M < 9 else 5
        N = max(1, N // 3)
    offset = len(vs)
    for i in range(N + 1):
        for j in range(M + 1 - int(loop)):
            p, C = f(i / N, j / M)
            vs.append(tuple(p))
            cs.extend((*C, 1))
            if i < N and j < M:
                W = M + 1 - int(loop)
                a = offset + i * W + j
                b = offset + i * W + (j + 1) % W
                fs.append((a, a + W, b + W, b))


def tube(path, r, C, n=9, m=5, mat=0):
    def pt(t, v):
        d = (path(min(1, t + 0.001)) - path(max(0, t - 0.001))).normalized()
        a = d.cross(X if abs(d.x) < 0.95 else Z).normalized()
        return path(t) + (a * cos(T * v) + d.cross(a) * sin(T * v)) * (r(t) if callable(r) else r), (
            C(t) if callable(C) else C
        )

    grid(n, m, pt, mat, True)


def ball(p, r, C, mat=1, q=4, rock=0):
    def pt(t, v):
        b = pi * (t - 0.5)
        return p + V((cos(b) * cos(T * v) * r[0], cos(b) * sin(T * v) * r[1], sin(b) * r[2])) * (
            1 + u(-rock, rock)
        ), C * (0.66 + 0.55 * t)

    grid(max(q, 6), q * 2, pt, mat, True)


def blade(P, D, W, C, finger=0):
    E = turn(D)
    L = D.length
    tw = u(-0.2, 0.2)

    def pos(t, s):
        w = (0.012 + sin(pi * t) ** 0.74) * W
        if finger:
            w *= 0.78 + 0.23 * cos(t * T * 3.5) + 0.048 * sin(t * T * 10)
        return (
            P
            + D * t
            + E * w * s
            + Z
            * (
                L * (0.147 * sin(pi * t) - 0.089 * t * t)
                + w * (0.19 * abs(s) + s * tw + 0.048 * sin(t * 11 + s * 3))
            )
        )

    grid(6, 3, lambda t, v: (pos(t, v * 2 - 1), C * (0.78 + 0.3 * t + 0.09 * cos(v * 24))), 0)


def anemone():
    for idx, (x, y, h) in enumerate(
        [
            (-0.69, 0.05, 1.46),
            (-0.14, 0.27, 2.13),
            (0.63, 0.14, 1.81),
            (0.22, -0.46, 1.23),
            (-0.99, 0.31, 1.99),
            (0.91, -0.19, 1.14),
        ]
    ):
        P = V((x * 0.78, y * 0.79, 0))
        D = V((x * 0.22, y * 0.21, h))
        E = radial(u(0, T)) * u(0.07, 0.22)

        def stem(t):
            return P + D * t + E * sin(pi * t)

        tube(stem, lambda t: 0.023 - 0.012 * t, lambda t: mix(c("7e4931"), c("98ae48"), t), 24, 8)
        for j in range(3):
            a = idx * 2.36 + j * T / 3
            root = stem(0.58)
            B = root + radial(a) * 0.21 + Z * 0.067
            tube(lambda t: mix(root, B, t), 0.012, c("79903b"))
            C = c(R.choice(["598e34", "538437", "3b7530", "6a9437"]))
            for k in range(-2, 3):
                L = (0.535 - 0.085 * abs(k)) * u(0.81, 1.12)
                blade(B, radial(a + k * 0.49) * L + Z * u(-0.135, 0.101), L * 0.212, C * u(0.74, 1.1), 1)
        A = stem(1)
        normal = V((u(-0.6, 0.6), u(-1.33, -0.51), u(0.5, 1.25))).normalized()
        U = turn(normal)
        W = normal.cross(U)

        def axis(a):
            return U * cos(a) + W * sin(a)

        bud = idx >= 4
        L = u(0.31, 0.37) if not bud else 0.188
        for j in range(7):
            angle = T * j / 7
            d = axis(angle)
            e = axis(angle + pi / 2)
            tilt = u(-0.15, 0.17)

            def petal(t, v):
                s = v * 2 - 1
                w = L * (0.175 if bud else 0.258) * (0.012 + sin(pi * t) ** 0.53) * (1 + 0.6 * t)
                z = L * (t * 0.86 if bud else (0.088 * sin(t * pi) + t * (0.035 + tilt))) + w * (
                    0.31 * s * s + s * 0.15 + 0.035 * cos(s * 16)
                )
                l = L * (0.417 * sin(pi * 0.83 * t) if bud else t)
                return A + d * l + e * w * s + normal * z, mix(
                    c("e5bcaf") if bud else c("edd8ab"), c("fffaf6"), min(1, 2.3 * t)
                ) * (0.94 + 0.06 * cos(s * 14))

            grid(5, 5, petal, 2)
        if bud:
            continue
        ball(A + normal * 0.046, (0.062, 0.062, 0.053), c("d2b734"), 2, 7)
        for j in range(15):
            a = j * 2.4
            d = axis(a)
            r = 0.106 * sqrt(j / 15)
            F = A + normal * (0.119 - 0.54 * r + u(-0.014, 0.011)) + d * r
            tube(lambda t: mix(A + d * r * 0.49, F, t), 0.0037, c("ffe077"), 3, 4, 2)
            ball(F, (0.011, 0.011, 0.014), c("eda317" if j > 14 else "b7ae34"), 2, 3)
    for i in range(7):
        a = i * 2.4
        P = radial(a) * 0.66
        B = P + radial(a + 0.34) * 0.23 + Z * u(0.32, 0.6)
        tube(lambda t: mix(P, B, t) + Z * 0.055 * sin(pi * t), 0.011, c("755432"))
        for j in range(-2, 3):
            C = c(R.choice(["528234", "365d2e", "447737"]))
            blade(B, radial(a + j * 0.5) * u(0.33, 0.45) - Z * 0.118, 0.083, C, 1)


def fern():
    for i in range(11):
        a = i * 2.4
        tall = i < 4
        L = u(0.65, 1.22) if tall else u(1, 1.63)
        h = u(2.12, 2.82) if tall else u(1.2, 2.04)
        B = radial(a) * u(0.05, 0.33)
        D = radial(a)
        E = turn(D)
        twist = u(-0.43, 0.43)

        def stem(t):
            return B + D * (L * t**1.78) + Z * h * (1.94 * t - 1.07 * t * t) + E * twist * sin(pi * t)

        tube(stem, lambda t: 0.016 * (1.1 - 0.84 * t), c("382223"), 22, 7)
        C = c(R.choice(["73a93f", "6aa03e", "478339", "55933e", "91b139", "619d42"]))

        def fan(P, d, e, size):
            e = e.normalized()
            d = d.normalized()
            C1 = C * u(0.73, 1.35)
            curl = u(-0.38, 0.26)

            def pos(t, v):
                s = v * 2 - 1
                ang = s * 0.846
                dent = (1 - abs(sin(5 * pi * v)) ** 0.31) * 0.134 + 0.022 * cos(v * 38 * pi)
                k = t * size * (1 - dent * t**4)
                return P + k * (
                    d * cos(ang) + e * sin(ang) + Z * (curl * t - 0.23 * t * t + 0.123 * sin(ang * 5) * s)
                )

            grid(1, 5, lambda t, v: (pos(t, v), C1 * (0.69 + 0.42 * t + 0.11 * cos(10 * pi * v))))

        for j in range(10):
            t = 0.32 + j * 0.069
            side = (-1) ** j
            P = stem(t)
            d = (E * side + D * (0.21 + 0.82 * t) + Z * u(-0.38, 0.49)).normalized()
            length = 0.65 * (1.18 - 0.88 * t * t)
            e = turn(d) + Z * u(-0.49, 0.5)

            def frond(k):
                return P + d * length * k + Z * 0.102 * sin(k * pi)

            tube(frond, lambda k: 0.006 * (1.17 - k * 0.82), c("432f24"), 9, 5)
            size = u(0.155, 0.221) * (1.14 - 0.26 * t)
            count = int(length / 0.084)
            for l in range(count):
                k = 0.19 + l * 0.75 / count
                ss = (-1) ** l
                dd = (d * (0.32 + 0.53 * k) + e * ss + Z * u(-0.48, 0.42)).normalized()
                p = frond(k)
                fan(p, dd, turn(dd) + Z * u(-0.49, 0.49), size * (1.03 - 0.26 * k))
            fan(frond(1), d, e, size * 0.87)
        fan(stem(1), D - Z * 0.32, E, 0.198)


def ginger():
    for i, (x, y, h, a, L, bend) in enumerate(
        [
            (-0.7, 0.3, 1.3, -2.4, 0.91, -0.16),
            (0.13, 0.52, 1.52, -1.84, 1.19, -0.49),
            (0.64, 0.4, 1.12, 0.08, 1, 0.34),
            (-0.73, 0.03, 0.67, 3.7, 0.84, -0.26),
            (0.19, 0.07, 0.97, -1.07, 1.02, -0.49),
            (0.9, -0.12, 0.69, -0.43, 0.67, -0.27),
            (-0.42, -0.25, 0.8, -1.99, 0.79, -0.34),
            (-0.17, 0.44, 1.22, 2.18, 0.68, 0.2),
            (0.76, 0.23, 1.38, -1.17, 0.66, -0.19),
            (-0.14, -0.26, 0.51, -0.73, 0.54, -0.26),
        ]
    ):
        A = V((x, y, h + (0.16 if h < 1.1 else 0)))
        P = V((x * 0.73, y, 0))
        D = radial(a)
        E = turn(D)
        tube(
            lambda t: mix(P, A, t) - D * 0.157 * sin(t * pi),
            lambda t: 0.024 * (1 - 0.32 * t),
            lambda t: mix(c("793934"), c("83964a"), t),
            16,
            8,
        )
        C = c(R.choice(["366633", "427632", "386c38", "416d30", "375d32", "527f34"]))
        twist = u(-0.39, 0.39)

        def pos(t, v):
            s = (v - 0.5) * 2
            theta = s * 2.91
            d = (0.78 + 0.23 * cos(theta) - 0.181 * abs(sin(theta)) - 0.27 * abs(s) ** 4) * t
            x = cos(theta) * d
            y = sin(theta) * d * 0.975
            z = (
                x * bend
                + y * twist
                + 0.157 * sin(pi * t)
                - 0.08 * t
                + 0.07 * abs(sin(theta * 5.3)) * t * (1 - t)
                + 0.018 * sin(theta * 8) * t * t
            )
            return A + L * (x * D + y * E + z * Z)

        grid(
            7,
            32,
            lambda t, v: (
                pos(t, v),
                C
                * (
                    0.92
                    + 0.21 * sin(pi * t)
                    + 0.098 * cos(19 * pi * v)
                    + 0.062 * cos(t * 48 + v * 32)
                    + u(-0.064, 0.064)
                ),
            ),
        )
        for j in range(-4, 5):
            v = 0.5 + j * 0.107
            tube(
                lambda t: pos(t, v) + Z * 0.003,
                lambda t: 0.0081 * L * (1 - 0.85 * t),
                mix(C, c("a3bd6a"), 0.55),
                19,
                5,
            )
    for i, (x, y, s) in enumerate(
        [(-0.36, -0.76, 0.97), (0.58, -0.68, 0.77), (-0.98, -0.39, 0.81), (-0.09, -0.53, 0.74)]
    ):
        A = V((x, y - 0.122, 0.149))
        U = V((0, -0.65, 0.76))
        W = U.cross(X)
        ang = i * 2.1

        def axis(a):
            return X * cos(a) + W * sin(a)

        def bell(t, v):
            r = 0.053 + 0.052 * sin(pi * t) + 0.031 * t
            return A + (U * t * 0.106 + axis(v * T) * r) * s, mix(c("441623"), c("ab4425"), t**3)

        tube(lambda t: A - Z * (0.22 * t), 0.021, c("653229"))
        grid(4, 10, bell)
        ball(A, (0.081, 0.071, 0.063), c("3c1014"), 1, 7)
        for j in range(3):

            def lobe(t, v):
                a = ang + j * T / 3 + (v - 0.5) * 2.12 * (1 - t**1.53)
                y = 0.106 + 0.13 * t - 0.15 * t * t + 0.042 * sin(v * pi) * sin(t * pi)
                return A + (U * y + axis(a) * (0.084 + 0.15 * t)) * s, mix(c("852f1e"), c("c96738"), t) * (
                    0.82 + 0.19 * cos(38 * v)
                )

            grid(4, 4, lobe)
        for j in range(10):
            ball(A + s * (U * 0.067 + axis(j * 0.628) * 0.042), (0.012, 0.012, 0.013), c("f4bf68"), 2, 4)


def build(species):
    R.seed(61 + species)
    vs.clear()
    fs.clear()
    cs.clear()
    [anemone, fern, ginger][species - 1]()
    return vs, fs, list(zip(*[iter(cs)] * 4))
