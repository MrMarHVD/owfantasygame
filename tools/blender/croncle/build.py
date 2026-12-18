"""Rebuild the Croncle from anatomical sweeps and fraying textile panels. Run with Blender -b."""

import bpy
import math
from math import pi, tau, cos, sin
from mathutils import Vector as V
from pathlib import Path
import random
import sys

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
rng = random.Random(695)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def material(name, color, gloss=0.58, glow=0, metal=0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1)
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Roughness"].default_value = gloss
    if glow:
        shader.inputs["Emission Color"].default_value = (*color, 1)
        shader.inputs["Emission Strength"].default_value = glow
    return mat


if "draft" in args:
    mats = {
        "skin": material("skin", (0.016, 0.016, 0.024)),
        "ridge": material("ridge", (0.028, 0.03, 0.05), 0.42),
        "cloth": material("cloth", (0.033, 0.035, 0.054), 0.84),
    }
else:
    import textures

    mats = textures.generate()

mats.update(
    black=material("Shadow", (0.0003, 0.0004, 0.001), 0.93),
    eye=material("Foxfire", (0.48, 0.001, 1), 0.22, 5),
    core=material("Oreum", (0.84, 0.15, 1), 0.15, 8),
    claw=material("Flint", (0.022, 0.018, 0.031), 0.39),
    strap=material("Oxhide", (0.021, 0.013, 0.017), 0.46),
    metal=material("Pewter", (0.24, 0.21, 0.22), 0.32, metal=0.81),
)


# Collect panels directly into material batches. The texture seam runs behind each limb.
class Batch:
    def __init__(self):
        self.verts, self.faces, self.uv, self.surfaces = [], [], [], []

    def add(self, m, rows, scale=(1, 1), caps=False, rev=False):
        first = len(self.verts)
        w = len(rows[0])
        for j, row in enumerate(rows):
            base = len(self.verts)
            self.verts.extend(row)
            for i in range(w):
                self.uv.append((i / (w - 1) * scale[0], j / (len(rows) - 1) * scale[1]))
                if i and j:
                    a = base + i
                    self.faces.append((a - w - 1, a - w, a, a - 1)[:: (-1 if rev else 1)])
                    self.surfaces.append(m)
        if caps:
            for i in range(1, w - 2):
                self.faces.extend([(first, first + i + 1, first + i), (base, base + i, base + i + 1)])
                self.surfaces.extend([m, m])

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.verts, [], self.faces)
        uv = mesh.uv_layers.new()
        names = sorted(set(self.surfaces))
        for k in names:
            mesh.materials.append(mats[k])
        for poly, key in zip(mesh.polygons, self.surfaces):
            poly.use_smooth = True
            poly.material_index = names.index(key)
            for i in poly.loop_indices:
                uv.data[i].uv = self.uv[mesh.loops[i].vertex_index]
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        scene.collection.objects.link(obj)


def interpolate(keys, t):
    t = max(0, min(1, t)) * (len(keys) - 1)
    k = min(int(t), len(keys) - 2)
    u = t - k
    a, b, c, d = [keys[max(0, min(len(keys) - 1, q))] for q in range(k - 1, k + 3)]
    return [
        y + 0.5 * u * (z - x + u * (2 * x - 5 * y + 4 * z - w + u * (3 * (y - z) + w - x)))
        for x, y, z, w in zip(a, b, c, d)
    ]


def stem(m, keys, n=10, steps=3, rough=0, anchor=(1, 0, 0), side=1):
    """Vary cross-sections along an interpolated central bone or tendon."""
    keys = [(side * x, y, z, r, rest[0] if rest else r) for x, y, z, r, *rest in keys]
    L = (len(keys) - 1) * steps
    center = [interpolate(keys, j / L) for j in range(L + 1)]
    rows = []
    xaxis = V(anchor)
    seed = rng.random() * tau
    for j, (x, y, z, rx, ry) in enumerate(center):
        v = j / L
        p = V((x, y, z))
        normal = (V(center[min(j + 1, L)][:3]) - V(center[max(0, j - 1)][:3])).normalized()
        if abs(normal.dot(xaxis)) > 0.996:
            xaxis = V((0, 1, 0)) if abs(normal.y) < 0.95 else V((0, 0, 1))
        yaxis = normal.cross(xaxis).normalized()
        xaxis = yaxis.cross(normal).normalized()
        row = []
        for i in range(n + 1):
            t = tau * i / n + pi / 2
            h = t + 0.46 * v + 0.053 * cos(10 * v + seed + t * 2)
            furrows = 0.51 * sin(7 * h + seed) + 0.31 * cos(13 * h) + 0.18 * cos(23 * h + v * 16)
            k = 1 + rough * furrows
            row.append(p + k * (xaxis * max(0.0001, rx) * cos(t) + yaxis * max(0.0001, ry) * sin(t)))
        rows.append(row)
    batch.add(m, rows, caps=True)


def bead(m, p, r, n=12):
    x, y, z = p
    rx, ry, rz = r
    keys = [(x, y, z - rz * cos(pi * f / 8), rx * sin(pi * f / 8), ry * sin(pi * f / 8)) for f in range(9)]
    stem(m, keys, n, 1)


def core():
    stem(
        "skin",
        [
            (0, 0.04, 1.026, 0.073, 0.067),
            (0, 0.032, 1.14, 0.213, 0.129),
            (0, 0.03, 1.24, 0.203, 0.128),
            (0, 0.02, 1.385, 0.16, 0.113),
            (0, 0.01, 1.49, 0.17, 0.12),
            (0, 0.006, 1.6, 0.21, 0.14),
            (0, 0.005, 1.73, 0.263, 0.165),
            (0, 0.01, 1.82, 0.294, 0.171),
            (0, 0.023, 1.913, 0.293, 0.15),
            (0, 0.027, 1.976, 0.18, 0.12),
            (0, 0, 2.04, 0.105, 0.106),
            (0, -0.03, 2.18, 0.09, 0.093),
        ],
        56,
        5,
        0.075,
    )
    for s in [-1, 1]:
        stem(
            "skin",
            [
                (0.05, -0.065, 1.69, 0.027),
                (0.117, -0.092, 1.758, 0.128, 0.104),
                (0.145, -0.091, 1.855, 0.146, 0.106),
                (0.19, -0.054, 1.944, 0.063),
            ],
            24,
            4,
            0.1,
            side=s,
        )
        # Oblique plates join the narrow abdomen to the breastbone.
        for k in range(5):
            z = 1.27 + k * 0.084
            x = 0.147 + abs(1.392 - z) * 0.29
            stem(
                "skin",
                [
                    (x, -0.031, z + 0.112, 0.011),
                    (x * 0.68, -0.086, z + 0.068, 0.048, 0.028),
                    (0.055, -0.113 - 0.021 * k / 5, z + 0.01, 0.055, 0.029),
                    (0.012, -0.11, z - 0.024, 0.004),
                ],
                14,
                4,
                0.13,
                side=s,
            )
        for i in range(4):
            stem(
                "ridge",
                [
                    (0.07 + 0.018 * i, -0.058, 1.175, 0.015),
                    (0.143 + 0.012 * i, -0.056 + 0.029 * i, 1.32, 0.024, 0.013),
                    (0.161 + 0.011 * i, -0.044 + 0.028 * i, 1.44, 0.015),
                    (0.221, -0.038, 1.63, 0.001),
                ],
                10,
                4,
                0.12,
                side=s,
            )


def leg(s):
    front = s == 1
    y = -0.13 if front else 0.23
    stem(
        "skin",
        [
            (0.26, y, 0.067, 0.055),
            (0.26, y, 0.148, 0.052, 0.069),
            (0.246, y + 0.027, 0.29, 0.061, 0.083),
            (0.233, y * 0.89, 0.43, 0.084, 0.11),
            (0.225, y * 0.83, 0.544, 0.079, 0.098),
            (0.232, y * 0.73 - 0.062, 0.64, 0.083, 0.09),
            (0.204, y * 0.56 - 0.041, 0.738, 0.092, 0.114),
            (0.172, y * 0.3, 0.925, 0.122, 0.146),
            (0.14, 0.047, 1.101, 0.129, 0.151),
            (0.122, 0.033, 1.24, 0.088, 0.088),
        ],
        32,
        5,
        0.103,
        side=s,
    )
    for k in range(3):
        stem(
            "ridge",
            [
                (0.236 + 0.025 * k, y - 0.055, 0.082, 0.006),
                (0.23 + 0.027 * k, y - 0.035, 0.22, 0.018, 0.011),
                (0.217 + 0.031 * k, y * 0.89 - 0.058, 0.413, 0.025, 0.014),
                (0.226 + 0.03 * k, y * 0.73 - 0.08, 0.548, 0.011),
                (0.25 + 0.039 * k, y * 0.73 - 0.04, 0.62, 0.001),
            ],
            10,
            3,
            0.14,
            side=s,
        )
    stem(
        "skin",
        [
            (0.236, y * 0.73 - 0.09, 0.50, 0.006),
            (0.241, y * 0.73 - 0.105, 0.602, 0.059, 0.036),
            (0.239, y * 0.73 - 0.11, 0.664, 0.065, 0.043),
            (0.24, y * 0.73 - 0.085, 0.757, 0.002),
        ],
        16,
        4,
        0.16,
        side=s,
    )
    # Hip flanges grow into the silhouette above the thighs.
    for i in range(5):
        x = 0.142 + 0.018 * i
        yy = -0.083 + 0.048 * i
        stem(
            "ridge",
            [
                (x - 0.01, yy, 0.919 + 0.045 * i, 0.003),
                (x + 0.035, yy - 0.033, 1.117, 0.037, 0.023),
                (x + 0.048, yy - 0.015, 1.222, 0.043, 0.025),
                (x + 0.078, yy, 1.31 + 0.014 * i, 0.021, 0.012),
                (x + 0.043, yy + 0.048, 1.35 + 0.026 * i, 0.001),
            ],
            12,
            4,
            0.13,
            side=s,
        )
    stem(
        "skin",
        [
            (0.262, y + 0.066, 0.055, 0.042, 0.038),
            (0.26, y, 0.074, 0.074, 0.074),
            (0.265, y - 0.085, 0.069, 0.074, 0.065),
            (0.289, y - 0.188, 0.053, 0.086, 0.049),
            (0.304, y - 0.242, 0.039, 0.066, 0.031),
        ],
        18,
        4,
        0.06,
        side=s,
    )
    for i in range(5):
        x = 0.237 + 0.034 * i
        d = 0.285 - 0.014 * abs(i - 1)
        stem(
            "skin",
            [
                (x - 0.016, y - 0.15, 0.051, 0.02),
                (x - 0.012, y - 0.207, 0.047, 0.026, 0.032),
                (x, y - d, 0.029, 0.021, 0.025),
            ],
            10,
            3,
            0.09,
            side=s,
        )
        stem(
            "claw",
            [
                (x - 0.008, y - d + 0.028, 0.044, 0.013),
                (x, y - d, 0.038, 0.017, 0.014),
                (x + 0.009, y - d - 0.043, 0.009, 0.001),
            ],
            10,
            3,
            side=s,
        )


def arm(s, grip, axis):
    wrist = V((0.548 * s, -0.137, 1.182))
    stem(
        "skin",
        [
            (0.254, 0.012, 1.867, 0.077),
            (0.305, 0.009, 1.881, 0.125, 0.137),
            (0.356, 0.001, 1.822, 0.111, 0.133),
            (0.409, -0.013, 1.696, 0.092, 0.108),
            (0.449, 0.018, 1.565, 0.069, 0.074),
            (0.456, 0.016, 1.501, 0.068, 0.07),
            (0.496, -0.028, 1.405, 0.077, 0.1),
            (0.53, -0.094, 1.282, 0.057, 0.068),
            (0.548, -0.137, 1.168, 0.048, 0.049),
        ],
        30,
        5,
        0.13,
        side=s,
    )
    for i in range(5):
        stem(
            "skin",
            [
                (0.282 + 0.023 * i, -0.069 + 0.027 * i, 1.945, 0.004),
                (0.335 + 0.022 * i, -0.1 + 0.036 * i, 1.852, 0.036),
                (0.379 + 0.019 * i, -0.101 + 0.03 * i, 1.726, 0.031),
                (0.454 + 0.008 * i, -0.047 + 0.015 * i, 1.54, 0.004),
            ],
            10,
            4,
            0.105,
            side=s,
        )
    # Overlapping chitinous splints, each with a crooked, tapered barb at the elbow.
    for i in range(6):
        x = 0.487 + 0.015 * i
        y = -0.105 + 0.032 * i
        reach = [0.071, 0.127, 0.169, 0.104, 0.211, 0.161][i]
        stem(
            "ridge" if i % 2 == 0 else "skin",
            [
                (0.521 + 0.013 * i, -0.17 + 0.01 * i, 1.144, 0.003),
                (0.528 + 0.018 * i, -0.16 + 0.018 * i, 1.236, 0.023, 0.012),
                (x + 0.025, y - 0.046, 1.38, 0.035, 0.021),
                (x + 0.052 + 0.018 * sin(i * 2), y, 1.477, 0.023, 0.015),
                (x + 0.088 + 0.02 * sin(i * 3), y + 0.028, 1.5 + reach * 0.53, 0.012, 0.007),
                (x + 0.066 + 0.018 * cos(i * 3), y + 0.048, 1.5 + reach, 0.0007),
            ],
            12,
            4,
            0.12,
            side=s,
        )
        stem(
            "skin",
            [
                (0.516 + 0.012 * i, -0.168 + 0.009 * i, 1.186, 0.002),
                (0.528 + 0.021 * i, -0.175 + 0.018 * i, 1.261, 0.015, 0.009),
                (x + 0.07, y - 0.04, 1.351, 0.019, 0.01),
                (x + 0.077 + 0.029 * sin(i * 3), y - 0.002, 1.425 + 0.045 * cos(i * 4), 0.0007),
            ],
            9,
            4,
            0.12,
            side=s,
        )
    back = V((0, 1, 0.15))
    back = (back - axis * back.dot(axis)).normalized()
    tangent = axis.cross(back).normalized()
    if tangent.z < 0:
        tangent = -tangent

    def pt(a, b, c, r):
        return (*list(grip + axis * a + back * b + tangent * c), r)

    stem(
        "skin",
        [
            (*wrist, 0.05),
            pt(-0.017, 0.064, 0.047, 0.061),
            pt(0, 0.048, 0.012, 0.063),
            pt(0, 0.044, -0.035, 0.044),
        ],
        18,
        4,
        0.1,
    )
    for i in range(4):
        v = 0.046 - 0.031 * i
        stem(
            "skin",
            [
                pt(v * 0.54, 0.059, 0.045, 0.018),
                pt(v, 0.044, -0.015, 0.021),
                pt(v, 0.008, -0.044, 0.018),
                pt(v, -0.033, -0.024, 0.017),
                pt(v, -0.032, 0.008, 0.014),
                pt(v, -0.011, 0.03, 0.009),
            ],
            11,
            3,
            0.1,
        )
        bead("ridge", grip + axis * v - 0.033 * back - 0.022 * tangent, (0.012, 0.011, 0.013))
    stem(
        "skin",
        [
            pt(0.023, 0.051, 0.021, 0.027),
            pt(0.054, 0.016, 0.049, 0.023),
            pt(0.035, -0.026, 0.042, 0.018),
            pt(0.005, -0.042, 0.009, 0.01),
        ],
        12,
        4,
        0.11,
    )


def pleat(t, v):
    q = t + 0.06 * sin(7 * t + 4 * v) + 0.04 * cos(v * 7 + 2 * t)
    return (
        sin(15 * q + 1.3 * v) * 0.56
        + sin(25 * q - 1.3 * v) * 0.32
        + sin(53 * q) * 0.14
        + cos(72 * q - v) * 0.09
    )


mats["black"].node_tree.nodes["Principled BSDF"].inputs["Specular IOR Level"].default_value = 0.03


def hood():
    # A black veil occludes the features. Leave enough depth for the rim to cast real shadows.
    stem(
        "black",
        [
            (0, -0.03, 1.676, 0.068, 0.107),
            (0, -0.053, 1.858, 0.169, 0.172),
            (0, -0.049, 2.025, 0.138, 0.148),
            (0, -0.054, 2.22, 0.109, 0.131),
            (0, -0.047, 2.32, 0.094, 0.094),
            (0, -0.039, 2.404, 0.023, 0.026),
        ],
        36,
        5,
    )
    for side in [-1, 1]:
        x = 0.046 * side
        bead("eye", (x, -0.175, 2.224), (0.021, 0.014, 0.019), 24)
        bead("core", (x, -0.182, 2.224), (0.014, 0.012, 0.014), 20)
    # Cross-sections open into a narrow, ragged ogive before meeting over the crown.
    sections = [
        (1.755, 0.416, 0.236, 0.017, 0.16),
        (1.85, 0.372, 0.221, 0.015, 0.37),
        (1.949, 0.286, 0.217, 0.011, 0.46),
        (2.047, 0.18, 0.221, 0.003, 0.59),
        (2.172, 0.144, 0.206, -0.037, 0.797),
        (2.282, 0.133, 0.19, -0.055, 0.71),
        (2.334, 0.123, 0.176, -0.061, 0.45),
        (2.364, 0.108, 0.158, -0.07, 0),
        (2.404, 0.091, 0.121, -0.058, 0),
        (2.443, 0.05, 0.076, -0.05, 0),
        (2.454, 0.001, 0.002, -0.047, 0),
    ]
    rows = []
    for j in range(61):
        v = j / 60
        z, rx, ry, cy, gap = interpolate(sections, v)
        row = []
        for i in range(121):
            u = i / 120
            t = gap + u * (tau - 2 * gap)
            f = pleat(t, v) * (0.026 - 0.013 * v) * min(1, rx * 14)
            edge = 1 - min(1, min(u, 1 - u) * 32)
            t += edge * 0.024 * sin(153 * v) * min(1, gap * 6)
            drop = (1 - v) ** 9 * (
                0.038 * sin(13 * t) + 0.025 * cos(23 * t) + 0.072 * rng.random() ** 8 + 0.037
            )
            row.append(
                V(
                    (
                        (rx * 1.067 + f) * sin(t),
                        cy - (ry + f) * cos(t) - edge * 0.019,
                        z - drop + 0.006 * sin(t * 7 + v * 2) * min(1, rx * 10),
                    )
                )
            )
        rows.append(row)
    batch.add("cloth", rows, (2, 1.25))
    for k in [0, -1]:
        stem("cloth", [(*row[k], 0.0025) for row in rows[:43]], 6, 1)
        for i in range(8):
            p = rows[rng.randrange(14, 39)][k]
            stem(
                "cloth",
                [
                    (*p, 0.0008),
                    (*(p + V((0.002, 0, -0.01))), 0.0008),
                    (*(p + V((-0.002, 0.002, -rng.uniform(0.018, 0.037)))), 0.00025),
                ],
                5,
                2,
            )


def rags():
    # Diagonal folds, overlapping across the torso and spanning the shoulder cap.
    for s in [1, -1]:
        for k in range(5):
            keys = [
                (-0.224, -0.076, 1.772),
                (-0.138, -0.187, 1.73),
                (-0.033, -0.222, 1.716),
                (0.133, -0.219, 1.802),
                (0.218, -0.169, 1.882),
                (0.273, -0.059, 1.945),
                (0.297, 0.048, 1.939),
                (0.282, 0.133, 1.908),
                (0.101, 0.202, 1.79),
                (-0.059, 0.204, 1.74),
                (-0.257, 0.125, 1.761),
            ]
            rows = []
            for j in range(10):
                v = j / 9
                row = []
                for i in range(58):
                    u = i / 57
                    x, y, z = interpolate(keys, u)
                    t = u * tau
                    b = (k - 2) * 0.034 + (v - 0.5) * 0.104
                    b += 0.008 * sin(k * 3 + u * 21) + 0.011 * cos(9 * u + k) + (s - 1) * 0.019
                    r = (
                        0.015 * cos(7 * v + 3 * t + k)
                        + 0.022 * (1 - v) ** 2
                        + 0.006 * sin(6 * t + k)
                        + k * 0.002
                    )
                    f = math.exp(-(((u - 0.513) / 0.134) ** 2))
                    row.append(
                        V(
                            (
                                s * (x + f * (-b * 1.06 + 0.02 + r + 0.016 * sin(13 * u + k))),
                                y + r * (1 if y > 0 else -1) + (0.012 if y < 0 else -0.012) * -k,
                                z
                                + b * (1 - f * 0.73)
                                + f * (0.048 - 0.055 * cos(v * 1.8))
                                - 0.052 * rng.random() ** 5 * (1 - v) ** 6,
                            )
                        )
                    )
                rows.append(row)
            batch.add("cloth", rows, (2, 0.24), rev=(s < 0))
        # Weathered trailing strands with independent, crooked tips.
        for i in range(19):
            x = rng.uniform(0.193, 0.358)
            y = rng.uniform(-0.13, 0.143)
            z = 1.86 - 0.17 * (x - 0.23)
            L = rng.uniform(0.11, 0.446)
            w = rng.uniform(0.004, 0.022)
            rows = []
            for j in range(10):
                v = j / 9
                rows.append(
                    [
                        V(
                            (
                                s * (x + 0.026 * sin(v * 4 + i) + w * (u - 1) * (1 - v**3)),
                                y + 0.06 * v + 0.026 * cos(4 * v + i),
                                z - L * v + 0.025 * sin(u + i) * v**4,
                            )
                        )
                        for u in range(3)
                    ]
                )
            batch.add("cloth", rows, (0.08, 0.82))
    for k in range(2):
        rows = []
        for j in range(26):
            v = j / 25
            row = []
            for i in range(161):
                t = i / 160 * tau
                a = 0.012 * pleat(t, v) + 0.006 * sin(6 * t + 2 * v)
                rx = 0.225 + 0.12 * (1 - v) + a + k * 0.022
                ry = 0.142 + 0.122 * (1 - v) + a + k * 0.02
                cut = (
                    0.1 * abs(sin(5 * t + 1.315 * k)) ** 0.5
                    + 0.08 * abs(cos(13 * t))
                    + 0.078 * rng.random() ** 5
                )
                hem = 0.69 - 0.32 * (1 - cos(t)) + cut + k * 0.17
                row.append(
                    V((rx * sin(t), 0.024 - ry * cos(t) + 0.22 * (1 - v) ** 2, (1 - v) * hem + v * 1.25))
                )
            rows.append(row)
        batch.add("cloth", rows, (4, 2))
    # Fraying edges with individual detached threads.
    for i in range(31):
        t = rng.uniform(0.85, tau - 0.85)
        x, y = sin(t), -cos(t)
        top = 1.03 + rng.uniform(-0.08, 0.16)
        z = 0.37 + 0.25 * cos(t) + rng.uniform(-0.04, 0.36)
        rows = []
        for j in range(12):
            v = j / 11
            h = (1 - v) * z + v * top
            r = 0.373 - 0.133 * v + 0.016 * sin(i + v * 8)
            row = []
            for u in range(3):
                q = t + 0.044 * (u - 1) * v + 0.15 * (1 - v) * cos(i)
                row.append(
                    V(
                        (
                            r * sin(q),
                            0.034 - (r - 0.105) * cos(q) + 0.213 * (1 - v) ** 2,
                            h + 0.048 * sin(u + i) * ((1 - v) ** 4),
                        )
                    )
                )
            rows.append(row)
        batch.add("cloth", rows, (0.06, 1.4))
    # A separate ragged tabard covers the front between the two knees.
    rows = []
    for j in range(22):
        v = j / 21
        row = []
        for i in range(43):
            u = i / 42 * 2 - 1
            width = 0.144 - 0.031 * v
            z = 0.31 + 0.42 * abs(u) ** 1.4 + 0.079 * rng.random() ** 3
            row.append(
                V(
                    (
                        width * u - 0.076 * (1 - v) ** 2,
                        -0.184 + 0.018 * pleat(u * 0.88, v) - 0.06 * (1 - v) - 0.04 * u,
                        z + (1.231 - z) * v,
                    )
                )
            )
        rows.append(row)
    batch.add("cloth", rows, (0.64, 1.78))
    # Rough linen winding across the waist.
    for k in range(4):
        rows = []
        for j in range(5):
            v = j / 4
            row = []
            for i in range(65):
                t = i / 64 * tau
                radius = 0.011 * pleat(t, v) + 0.012 * cos(4 * v + k)
                row.append(
                    V(
                        (
                            (0.257 - k * 0.02 + radius) * sin(t),
                            0.003 - (0.218 - k * 0.013 + radius) * cos(t),
                            1.129 + 0.057 * k + 0.123 * v + 0.063 * sin(t + k) + 0.008 * sin(11 * t + v + k),
                        )
                    )
                )
            rows.append(row)
        batch.add("cloth", rows, (3, 0.19))


def filaments():
    # Split warp fibres, visibly snagged at the shoulder and hips.
    for s in [1, -1]:
        for i in range(26):
            if i < 12:
                x = rng.uniform(0.194, 0.326)
                y = rng.uniform(-0.13, 0.11)
                top = 1.769
                length = rng.uniform(0.106, 0.435)
                w = rng.uniform(0.001, 0.004)
            else:
                x = rng.uniform(0.333, 0.436)
                y = rng.uniform(-0.125, 0.109)
                top = rng.uniform(1.812, 1.934)
                length = rng.uniform(0.127, 0.298) + (s - 1) * 0.016
                w = rng.uniform(0.0015, 0.005)
            end = x + rng.uniform(0.008, 0.05)
            stem(
                "cloth",
                [
                    (x, y, top, w * 2),
                    (x + 0.024, y + 0.013, top - length * 0.36, w * 1.4),
                    (end - 0.007, y + 0.017, top - length * 0.79, w),
                    (end, y + 0.011, top - length, 0.0004),
                ],
                5,
                3,
                side=s,
            )
        # Irregular cords winding over the tibia.
        for k in range(3):
            y = -0.13 if s == 1 else 0.23
            rows = []
            for j in range(6):
                v = j / 5
                row = []
                for i in range(36):
                    t = tau * i / 35
                    r = 0.062 + 0.006 * sin(7 * v + k) + 0.002 * pleat(t, v) + 0.004 * k
                    row.append(
                        V(
                            (
                                s * (0.255 + r * sin(t)),
                                y + 0.012 - (r + 0.017) * cos(t),
                                0.131 + 0.024 * k + 0.053 * v + 0.032 * sin(t + 2 * k + s),
                            )
                        )
                    )
                rows.append(row)
            batch.add("cloth", rows, (0.81, 0.14), rev=(s < 0))
        for i in range(4):
            # Tendons span the joint, continuing each fluted forearm ridge.
            stem(
                "skin",
                [
                    (0.398 + 0.016 * i, -0.087 + 0.009 * i, 1.739, 0.002),
                    (0.427 + 0.016 * i, -0.061, 1.594, 0.016, 0.012),
                    (0.451 + 0.018 * i, -0.049, 1.5, 0.012, 0.009),
                    (0.449 + 0.023 * i, -0.107, 1.417, 0.016, 0.01),
                    (0.504 + 0.012 * i, -0.127, 1.319, 0.001),
                ],
                9,
                4,
                0.14,
                side=s,
            )


def tatters():
    for s in [1, -1]:
        for i in range(18):
            # Frayed shreds at the cowl perimeter.
            q = rng.uniform(-1.16, 1.1)
            x = 0.299 + 0.113 * cos(q)
            y = 0.188 * sin(q)
            length = rng.uniform(0.06, 0.245)
            w = rng.uniform(0.002, 0.023)
            rows = []
            for j in range(9):
                v = j / 8
                r = 0.02 * sin(v * 5 + i)
                rows.append(
                    [
                        V(
                            (
                                s * (x - 0.058 + 0.106 * v + r),
                                y + (u - 1) * w * (1 - v**2) + 0.019 * cos(v * 4 + i),
                                1.969 - length * v - 0.054 * abs(q) + 0.038 * sin(u + i) * v**4,
                            )
                        )
                        for u in range(3)
                    ]
                )
            batch.add("cloth", rows, (0.06, 0.47))
        # High fold over the front opening of the cowl.
        for i in range(3):
            rows = []
            keys = [
                (-0.29, -0.146, 1.89),
                (-0.183, -0.212, 1.849),
                (-0.074, -0.228, 1.816),
                (0.038, -0.236, 1.815),
                (0.163, -0.228, 1.845),
                (0.241, -0.157, 1.907),
                (0.284, -0.06, 1.954),
            ]
            for j in range(7):
                v = j / 6
                row = []
                for k in range(49):
                    x, y, z = interpolate(keys, k / 48)
                    row.append(
                        V(
                            (
                                s * x,
                                y - 0.012 * sin(v * 6 + k / 12 + i) - 0.014 * i,
                                z
                                + 0.017 * sin(k / 8 + i * 2 + s)
                                + 0.085 * (v - 0.52)
                                - 0.047 * i
                                + 0.012 * s
                                + 0.006 * cos(k * 2 + v),
                            )
                        )
                    )
                rows.append(row)
            batch.add("cloth", rows, (1.7, 0.19), rev=(s < 0))


def sling():
    # Narrow shoulder sling with worn iron loops.
    keys = [
        (-0.275, -0.069, 1.979),
        (-0.244, -0.225, 1.896),
        (-0.145, -0.296, 1.78),
        (0.016, -0.31, 1.661),
        (0.188, -0.221, 1.58),
        (0.222, -0.069, 1.602),
        (0.221, 0.092, 1.606),
        (0.164, 0.218, 1.62),
        (-0.117, 0.265, 1.75),
        (-0.288, 0.168, 1.883),
        (-0.321, 0.057, 1.999),
        (-0.275, -0.069, 1.979),
    ]
    stem("strap", [(*p, 0.023, 0.007) for p in keys], 12, 6, anchor=(0, 0, 1))
    for i in [12, 13, 14, 38, 39]:
        a = interpolate(keys, i / 66)
        b = interpolate(keys, (i + 0.42) / 66)
        stem("metal", [(*a, 0.026, 0.01), (*b, 0.026, 0.01)], 12, 1, anchor=(0, 0, 1))


batch = Batch()
core()
for s in [-1, 1]:
    grip = V((0.588 * s, -0.245, 1.078))
    axis = V((-0.75, -0.46, -0.57) if s == -1 else (-0.46, -0.73, -0.65)).normalized()
    arm(s, grip, axis)
    leg(s)
    import swords

    swords.equip(grip, axis, 1 if s == 1 else 0.79)
batch.finish("Croncle • Hide")
batch = Batch()
hood()
rags()
tatters()
filaments()
sling()
batch.finish("Croncle • Rags")
if "draft" not in args:
    bpy.ops.export_scene.gltf(
        filepath=str(ROOT / "assets/models/characters/croncle.glb"),
        export_format="GLB",
        export_yup=True,
        export_tangents=True,
    )
if "render" in args:
    import studio

    studio.render(scene, ROOT, "draft" in args)
