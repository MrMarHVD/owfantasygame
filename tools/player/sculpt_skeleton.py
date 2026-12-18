# /// script
# requires-python = ">=3.12"
# dependencies = ["numpy==2.5.5", "scipy==1.18.1", "scikit-image==0.26.0", "fast-simplification==0.2.0"]
# ///
"""Run 'uv run tools/player/sculpt_skeleton.py' from the project root.

Original anatomical sculpt in PlayerRig bind space, dimensions in mm. Independent
volumes let rigid bones slide at each joint. The field union rounds ridges and
epiphyses, while cutters excavate foramina, sinuses and fossae. Only the final
skinned .res is distributed with the game.
"""

import itertools
import json
import subprocess
from pathlib import Path

import fast_simplification
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates
from scipy.spatial.transform import Rotation
from skimage.measure import marching_cubes

JOINTS = json.loads(Path("assets/models/player/player_joints.json").read_text())
parts = []


def joint(name):
    return np.array(JOINTS["l-" + name]) * 1000


class Field:
    def __init__(self, minimum, maximum, step):
        self.step = step
        self.origin = np.array(minimum)
        size = np.ceil((np.array(maximum) - self.origin) / step).astype(int)
        self.grid = np.full(size, 100, np.float32)
        self.coords = [np.arange(n, dtype=np.float32) * step + start for n, start in zip(size, minimum)]

    def ell(self, centre, radii, blend=2, rotate=(0, 0, 0), power=2):
        """Soft union, or difference for negative blend. Euler angles in degrees."""
        r = np.broadcast_to(radii, (3,))
        mat = Rotation.from_euler("xyz", rotate, degrees=True).as_matrix()
        extents = abs(mat) @ r + abs(blend) + self.step
        box = tuple(slice(*v.searchsorted([p - e, p + e])) for p, e, v in zip(centre, extents, self.coords))
        xyz = np.ix_(*(v[s] - p for p, s, v in zip(centre, box, self.coords)))
        u = [sum(a * x for a, x in zip(row, xyz) if a != 0) / radius for row, radius in zip(mat.T, r)]
        distance = (sum(abs(x) ** power for x in u) ** (1 / power) - 1) * min(r)
        old = self.grid[box] * np.sign(blend)
        correction = np.maximum(abs(blend) - abs(old - distance), 0) ** 2 / (4 * abs(blend))
        self.grid[box] = np.sign(blend) * (np.minimum(old, distance) - correction)

    def stroke(self, *points, blend=2, flat=(1, 1, 1)):
        """Varying radius brush along a centreline, with ellipsoidal sections."""
        for start, end in itertools.pairwise(points):
            length = np.linalg.norm(np.subtract(end[:3], start[:3]))
            count = max(1, int(np.ceil(length / (0.65 * min(start[3], end[3])))))
            for x, y, z, r in np.linspace(start, end, count + 1):
                self.ell((x, y, z), r * np.array(flat), blend)

    def finish(self, bone, budget, mirror=False, tag=0):
        d = gaussian_filter(self.grid, 0.63)
        assert all(d.take([0, -1], axis=i).min() > 0 for i in range(3)), bone
        v, f, _, _ = marching_cubes(d, level=0, allow_degenerate=False)
        v, f = fast_simplification.simplify(v, f, target_count=min(len(f), budget), agg=5)
        # Local volume occupancy approximates cavity shading. Rigid binding is
        # intentional, right down to the individual vertebrae.
        density = gaussian_filter((d < 0).astype(np.float32), 5 / self.step)
        ao = np.clip(1.28 - map_coordinates(density, v.T) * 1.2, 0.3, 1)
        v = v * self.step + self.origin
        if bone == 5 and not tag:
            # Bury old dirt in the eye sockets, nasal cavity and tooth roots.
            x, y, z = v.T
            socket = ((abs(x) - 32) / 25) ** 2 + ((y - 1687) / 21) ** 2
            sinus = (x / 13) ** 2 + ((y - 1661) / 19) ** 2
            recess = np.clip(1.4 - np.minimum(socket, sinus), 0, 1) * np.clip((143 - z) / 24, 0, 1)
            ao *= 1 - 0.9 * recess
            ao *= 1 - 0.56 * np.clip(1 - abs(y - 1617) / 18, 0, 1) * np.clip((z - 92) / 20, 0, 1)
        if tag == 1:
            # Darken the root where each tooth meets the maxilla or jaw.
            ao *= 0.97 - 0.46 * np.clip((abs(v[:, 1] - 1617) - 6) / 8, 0, 1)
        if not tag:
            # Subtle uneven wear breaks the bilateral symmetry of the face.
            x, y, z = v.T.copy()
            v[:, 2] += 0.82 * np.sin(0.13 * x + 0.09 * y) * np.cos(0.12 * y - 0.03 * z)
            v[:, 0] += 0.45 * np.cos(0.16 * y - 0.03 * x) * np.sin(0.13 * z + 0.04 * y)
            ao *= 1 - 0.13 * (0.5 + 0.5 * np.sin(0.17 * y + 0.21 * z) * np.sin(0.26 * x - 0.23 * y))
        for sign in (1, -1) if mirror else (1,):
            bones = np.full(len(v), bone + (4 if sign == -1 else 0))
            points = v * (sign, 1, 1)
            faces = f if sign == 1 else f[:, ::-1]
            data = np.column_stack([points / 1000, bones, ao, np.full(len(v), tag)])
            parts.append((data, faces.copy()))


def skull():
    s = Field((-95, 1550, -65), (95, 1815, 186), 1.45)
    s.ell((0, 1719, 48), (75, 78, 94), 9, (-11, 0, 0), 2.23)
    s.ell((0, 1736, 88), (67, 52, 58), 15, (-5, 0, 0))
    s.ell((0, 1695, 25), (70, 46, 69), 9)
    s.ell((0, 1678, 96), (55, 40, 40), 14)
    s.ell((0, 1650, 117), (35, 26, 29), 7, power=2.4)
    s.ell((0, 1637, 120), (33, 13, 26), 4, power=2.4)
    s.ell((0, 1677, 144), (10, 24, 10), 4, (17, 0, 0))
    s.ell((0, 1697, 140), (14, 19, 9), 4)
    for h in [-1, 1]:
        s.ell((h * 27, 1709, 133), (36, 10, 15), 6, (0, h * 13, h * 15))
        s.ell((h * 42, 1663, 114), (27, 13, 17), 5, (0, h * 15, h * 5))
        s.ell((h * 56, 1684, 112), (9, 25, 11), 6, (0, 0, -h * 8))
        s.stroke((h * 63, 1661, 55, 6), (h * 69, 1662, 88, 5), (h * 59, 1667, 110, 8))
        s.ell((h * 57, 1668, 44), (10, 20, 14), 4)
        s.ell((h * 32, 1687, 132), (23.4, 19.6, 33), -4, (0, h * 9, h * 12), 2.45)
        s.ell((h * 81, 1691, 92), (21, 29, 28), -5)
        s.ell((h * 28, 1656, 138), (3, 3, 9), -1)
        s.ell((h * 10, 1670, 145), (6, 12, 10), -2, (15, 0, h * 12))
        s.ell((h * 65, 1667, 48), (10, 5, 6), -1)
    s.ell((0, 1656, 140), (12, 13, 21), -2)
    s.ell((0, 1670, 144), (7, 15, 18), -3)
    # Frontal notch and an old fracture crossing the right orbit.
    s.ell((-48, 1708, 130), (6, 9, 15), -1)
    s.stroke(
        (-46, 1713, 132, 2.2), (-41, 1726, 137, 1.5), (-47, 1735, 132, 1.4), (-41, 1746, 137, 1.3), blend=-1
    )
    s.finish(5, 9180)

    jaw = Field((-75, 1570, 30), (75, 1697, 168), 1.35)
    for h in [-1, 1]:
        jaw.stroke(
            (h * 51, 1662, 54, 7),
            (h * 46, 1605, 68, 11),
            (h * 40, 1601, 96, 9),
            (h * 26, 1597, 125, 9),
            (h * 10, 1595, 136, 10),
            (0, 1595, 138, 10),
            flat=(0.8, 1.34, 1),
        )
        jaw.ell((h * 46, 1620, 78), (7, 27, 14), 4, (5, 0, 0))
        jaw.ell((h * 45, 1635, 87), (6, 21, 7), 3, (4, 0, 0))
        jaw.ell((h * 22, 1598, 137), (2, 2, 7), -1)
        jaw.stroke((h * 36, 1608, 95, 8), (h * 21, 1606, 129, 7), (0, 1605, 136, 7))
    jaw.finish(5, 2170)

    # Each tooth is separate and follows the dental arch. Chip an incisor,
    # omit the lower premolar on the sword side, vary the canines.
    for h in [-1, 1]:
        for i, (x, z, a) in enumerate(
            [
                (4.6, 143, 5),
                (13, 141, 18),
                (20.4, 137, 38),
                (26, 130, 58),
                (30, 122, 72),
                (32, 113, 83),
                (33, 103, 87),
            ]
        ):
            for lower in [0, 1]:
                if lower and h < 0 and i == 3:
                    continue
                y = 1609 if lower else 1626
                x0 = h * (x - 1.6 * lower)
                z0 = z - 2 * lower
                t = Field((x0 - 11, y - 13, z0 - 11), (x0 + 11, y + 13, z0 + 11), 0.94)
                t.ell(
                    (x0, y, z0),
                    (4.35 if i < 4 else 5, 8.8 if i == 2 else 7.85, 4 if i < 2 else 5),
                    1,
                    (0, h * a, 0),
                    3.5,
                )
                if h == 1 and i == 0 and not lower:
                    t.ell((x0 + 4, y - 8, z0 + 3), 4, -0.4)
                if h < 0 and i == 1 and lower:
                    t.ell((x0 - 4, y + 6, z0 + 2), 3, -0.45)
                t.finish(5, 90, tag=1)

        # Pinpricks recessed well inside the sockets.
        t = Field((h * 32 - 9, 1675, 92), (h * 32 + 9, 1700, 124), 1)
        t.ell((h * 32, 1687, 108), (3.4, 4.5, 3.8))
        t.finish(5, 94, tag=2)


def torso():
    for i in range(24):
        y = 1035 + 26 * i
        z = np.interp(y, [1035, 1110, 1210, 1370, 1490, 1550, 1633], [-37, -23, -33, -55, -34, 11, 39])
        r = 20 - 9 * i / 23
        b = Field((-55, y - 24, z - 65), (55, y + 25, z + 35), 2.35)
        b.ell((0, y, z), (r, 14.2, r * 0.88), power=3.3)
        b.ell((0, y, z - r * 0.81), (r * 1.32, 10, r * 0.65))
        b.stroke((0, y, z - r, 8), (0, y - 10, z - r * 2.17, 5))
        b.ell((0, y, z - r * 0.62), (r * 1.78, 6, 7))
        b.finish(int(np.searchsorted([1079, 1206, 1347, 1553], y)), 340)
    # Sternum joins only the first seven pairs. The costal margin
    # collects the next three pairs and leaves the floating tips exposed.
    cage = Field((-174, 1110, -106), (174, 1510, 170), 2.8)
    for i, width in enumerate([73, 98, 120, 130, 136, 142, 145, 148, 146, 138, 119, 97]):
        y = 1488 - 24 * i
        z = np.interp(y, [1200, 1370, 1490], [-39, -62, -42])
        for h in [-1, 1]:
            points = [(h * 13, y, z, 6)]
            extent = np.interp(i, [0, 6, 9, 11], [3.0, 3.04, 2.45, 1.65])
            for a in np.linspace(0.22, extent, 19):
                depth = np.interp(i, [0, 4, 8, 11], [63, 95, 94, 77])
                x = h * width * np.sin(a)
                ry = y - 43 * (a / extent) - 25 * np.sin(a * 0.95) ** 2
                rz = z + depth * (1 - np.cos(a)) - 15 * np.sin(a)
                points.append((x, ry, rz, 5.6))
            if 7 <= i <= 9:
                points.extend([(h * 57, 1274 - (i - 7) * 11, 112, 5), (h * 29, 1286, 117, 6)])
            if i < 10:
                points.append(
                    (h * 9, max(1295, y - 50), np.interp(y, [1250, 1430, 1490], [114, 111, 67]), 6)
                )
            cage.stroke(*points, blend=1, flat=(1, 1.43, 1))
    cage.stroke(
        (0, 1445, 67, 17), (0, 1402, 110, 12), (0, 1318, 117, 12), (0, 1271, 110, 4), flat=(1, 1, 0.7)
    )
    cage.finish(2, 10900)
    scap = Field((0, 1290, -118), (250, 1522, 112), 2.6)
    scap.ell((116, 1401, -54), (52, 83, 8), 5, (7, -28, -19))
    scap.stroke((73, 1426, -87, 7), (144, 1442, -53, 8), (208, 1464, 15, 10))
    scap.stroke((23, 1453, 72, 12), (74, 1466, 64, 7), (144, 1462, 21, 9), (204, 1463, 22, 10))
    scap.finish(6, 740, True)

    pelvis = Field((-160, 861, -105), (160, 1109, 112), 2.85)
    pelvis.ell((0, 993, -44), (48, 66, 21), 7, (-20, 0, 0))
    for h in [-1, 1]:
        pelvis.ell((h * 81, 1015, -26), (66, 67, 19), 9, (0, -h * 40, -h * 28))
        pelvis.ell((h * 88, 1058, 22), (52, 47, 38), -5)
        pelvis.stroke(
            (h * 82, 1023, -6, 23),
            (h * 82, 961, -3, 26),
            (h * 64, 901, -13, 16),
            (h * 20, 911, 55, 11),
            (0, 925, 64, 12),
        )
        pelvis.stroke((h * 81, 964, 2, 20), (h * 46, 941, 50, 11), (0, 925, 64, 12))
        pelvis.ell((h * 110, 954, -3), (22, 24, 20), -4)
        for i in range(4):
            pelvis.ell((h * (17 + i), 963 + 17 * i, -42), (4, 5, 42), -2)
    pelvis.finish(0, 2460)


def shaft(bone, a, b, profile, detail=None, step=2.6, budget=1140):
    axis = b - a
    field = Field(np.minimum(a, b) - 66, np.maximum(a, b) + 66, step)
    field.stroke(*[(*(a + axis * t + (dx, 0, dz)), r) for t, dx, dz, r in profile])
    if detail:
        detail(field)
    field.finish(bone, budget, True)


def limbs():
    hip = np.array((95, 955, -3))
    knee = joint("knee")
    ankle = joint("ankle")
    shoulder, elbow, wrist = map(joint, ["shoulder", "elbow", "hand"])

    def femur(b):
        b.ell(hip, 21)
        for h in [-1, 1]:
            b.ell(knee + (h * 17, 8, -6), (16, 24, 28))
        b.ell(knee + (0, 5, 29), (17, 21, 10))

    shaft(
        14,
        hip,
        knee,
        [
            (0, 0, 0, 18),
            (0.08, 37, 0, 19),
            (0.23, 30, 3, 15),
            (0.54, 18, 9, 13),
            (0.84, 4, 2, 15),
            (0.96, 0, -4, 25),
        ],
        femur,
    )

    def shin(b):
        b.stroke(
            (*(knee + (30, -27, -10)), 10),
            (*((knee + ankle) / 2 + (22, 0, -8)), 6),
            (*(ankle + (21, 0, 0)), 10),
        )
        b.ell(knee + (0, -26, 0), (32, 13, 25))
        b.ell(ankle + (0, 8, 0), (22, 15, 17))

    shaft(
        15,
        knee,
        ankle,
        [(0.05, 0, 0, 23), (0.14, -3, 6, 16), (0.56, -8, 2, 11), (0.85, -7, 0, 10), (0.99, -6, 0, 14)],
        shin,
    )
    shaft(
        7,
        shoulder,
        elbow,
        [(0, 0, 0, 24), (0.16, 3, 1, 15), (0.59, 4, -4, 11), (0.89, -3, -4, 14), (0.98, 0, 0, 17)],
        lambda b: b.ell(elbow, (21, 15, 23)),
    )

    def radius(b):
        b.stroke(
            (*(elbow + (0, 0, 12)), 12),
            (*((elbow + wrist) / 2 + (9, 2, 16)), 8),
            (*(wrist + (0, 0, 13)), 13),
        )

    shaft(
        8, elbow, wrist, [(0, 0, -6, 14), (0.27, -4, -14, 9), (0.85, -4, -14, 6), (0.99, 0, -13, 9)], radius
    )

    foot = Field((127, -17, -80), (265, 115, 188), 1.95)
    foot.ell((193, 35, -7), (29, 31, 45))
    foot.ell((191, 57, 28), (28, 26, 37))
    foot.ell((195, 39, 68), (36, 17, 28))
    toes = Field((140, -10, 120), (260, 61, 245), 1.54)
    for i in range(1, 6):
        p = joint(f"toe-{i}-1")
        foot.stroke(
            (174 + i * 7, 37, 70, 10),
            (*(p * 0.45 + (0.55 * np.array([190, 31, 68]))), 6),
            (*p, 10 if i == 1 else 8),
            blend=1,
        )
        for j in range(1, 3 if i == 1 else 4):
            start, end = [joint(f"toe-{i}-{k}") for k in (j, j + 1)]
            r = 7 if i == 1 else 5
            toes.stroke((*start, r), (*((start + end) / 2), r * 0.77), (*end, r * 0.93), blend=0.6)
    foot.finish(16, 1060, True)
    toes.finish(17, 980, True)

    # Grip coordinates follow LongswordPose.wrist_in_sword. Positive U runs
    # down the palm, V is dorsal and W follows the sword grip.
    hand = Field((505, 917, -20), (670, 1086, 146), 1.64)

    def palm(u, v, w, r):
        return (*(wrist + (0.53 * u + 0.848 * v, -0.848 * u + 0.53 * v, w)), r)

    for w in (-16, 0, 16):
        hand.ell(wrist + (8, -8, w), (14, 12, 11))
    for i in range(4):
        w = 82 - 18 * i
        reach = 67 - 1.3 * i
        hand.stroke(
            palm(14, 0, 19 - 12 * i, 7),
            palm(41, -6, w * 0.75 - 3, 4.3),
            palm(reach, -17, w, 6.9),
            blend=0.5,
        )
        for a, b in [(0, 1.08), (1.08, 2.24), (2.24, 3.52 - 0.07 * i)]:
            hand.stroke(
                *[
                    palm(reach + 23 * np.sin(t), -40 + 23 * np.cos(t), w, 6.9 if j != 1 else 4.5)
                    for j, t in enumerate((a, (a + b) * 0.5, b))
                ],
                blend=0.5,
            )
    hand.finish(9, 2080, True)
    # The opposed thumb moves separately when the sword drops. Keep its
    # vertices independent of the fingertips even where they touch.
    thumb = Field((505, 917, -20), (670, 1086, 146), 1.64)
    thumb.stroke(
        palm(11, -5, 19, 8), palm(26, -28, 61, 7), palm(45, -58, 76, 7), palm(72, -67, 62, 6), blend=1
    )
    thumb.finish(9, 240, True, tag=3)


if __name__ == "__main__":
    skull()
    torso()
    limbs()
    vertices = np.concatenate([v for v, f in parts])
    offsets = np.cumsum([0] + [len(v) for v, f in parts])
    faces = np.concatenate([f + n for n, (v, f) in zip(offsets, parts)])
    a, b, c = vertices[faces, :3].transpose(1, 0, 2)
    faces = faces[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-10]
    used, indices = np.unique(faces.ravel(), return_inverse=True)
    vertices = vertices[used]
    faces = indices.reshape(-1, 3)
    print(len(vertices), "vertices,", len(faces), "triangles")
    with Path(".godot/bones.bin").open("wb") as out:
        np.array([len(vertices), len(faces)], "<i4").tofile(out)
        vertices.astype("<f4").tofile(out)
        faces.astype("<i4").tofile(out)
    subprocess.run(["godot", "--headless", "-s", "res://tools/player/bake_skeleton.gd"], check=True)
