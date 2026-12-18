#!/usr/bin/env python3
"""Wool cape (CLOAK slot) for the default player: run via tools/clothing/build.sh wool_cape.

A half-circle cape: its neckline sits around the base of the neck over the tunic's
collar and over the shoulders, its front corners are held at the collarbones by two
bronze clasps joined by a short chain, and it falls over the back to below the knees.

The mantle is lofted through fitted sections from clasp to shoulder to back.
Seven spring chains animate the pleated lower panel while the yoke follows
the upper chest.

Sculta space: metres, Z up, facing -Y, left = +X.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "leather_tunic"))

import garmentlib as gl  # noqa: E402
from garmentlib import mo, clothing  # noqa: E402
import gen_leather_tunic as tunic  # noqa: E402

WOOL = (0.30, 0.09, 0.07)
BRONZE = (0.58, 0.42, 0.22)
IRON = (0.42, 0.41, 0.40)

COLUMNS, ROWS = 47, 66
CHAINS = 7
CHAIN_BONES = 5
YOKE_ROWS = 16


class _NoRig:
    """Stand-in garment for building the tunic as a collision proxy (its rig is unused)."""

    def __init__(self):
        self.chains = []
        self.layer_colliders = []

    def add_bone(self, *args):
        pass


def tunic_proxy(body):
    """Body (without the A-pose arms) plus the tunic's outer layers, merged into one mesh."""
    centre = (0.0, -0.02)
    jerkin_piece = tunic.jerkin(body)
    pieces = [jerkin_piece, tunic.collar(body, jerkin_piece)]
    pieces += tunic.skirt_tabs(body, _NoRig(), centre)
    belt_piece, _ = tunic.belt(pieces, centre)
    pieces.append(belt_piece)
    positions, faces = body.trunk_mesh()
    positions = list(positions)
    faces = [list(f) for f in faces]
    for piece in pieces:
        base = len(positions)
        positions += piece.positions
        faces += [[base + v for v in f] for f in piece.faces]
    return positions, faces


def section(points, t):
    """Catmull-Rom interpolation through the fitted stations."""
    x = t * (len(points) - 1)
    i = min(int(x), len(points) - 2)
    a, b, c, d = points[max(i - 1, 0)], points[i], points[i + 1], points[min(i + 2, len(points) - 1)]
    f = x - i
    return tuple(q + 0.5 * f * (r - p + f * (2 * p - 5 * q + 4 * r - s + f * (3 * (q - r)+s - p)))
                 for p, q, r, s in zip(a, b, c, d))


def mantle(body):
    """Half sections run from the centre back around to the front closure.
    The free edge sweeps back above the arm, so it cannot trap the sleeve.
    """
    profiles = [
        [(0, 0.106, 1.51), (0.082, 0.102, 1.515), (0.123, 0.044, 1.531), (0.118, -0.048, 1.524), (0.067, -0.144, 1.454)],
        [(0, 0.134, 1.49), (0.088, 0.126, 1.498), (0.154, 0.066, 1.519), (0.158, -0.047, 1.505), (0.103, -0.147, 1.428)],
        [(0, 0.154, 1.453), (0.087, 0.141, 1.466), (0.168, 0.107, 1.49), (0.208, 0.007, 1.482), (0.167, -0.11, 1.465)],
        [(0, 0.167, 1.398), (0.073, 0.161, 1.407), (0.143, 0.144, 1.424), (0.199, 0.103, 1.449), (0.24, 0.006, 1.47)],
        [(0, 0.179, 1.333), (0.062, 0.174, 1.334), (0.124, 0.166, 1.338), (0.185, 0.151, 1.348), (0.231, 0.124, 1.369)],
    ]
    positions = []
    for row in range(ROWS):
        v = min(1.0, row / YOKE_ROWS)
        drop = max(0.0, (row - YOKE_ROWS) / (ROWS - 1 - YOKE_ROWS))
        for column in range(COLUMNS):
            u = 2 * column / (COLUMNS - 1) - 1
            x, y, z = section([section(profile, abs(u)) for profile in profiles], v)
            x = math.copysign(x + 0.074 * drop * abs(u), u)
            y += 0.082 * mo.smoothstep(0.0, 0.61, drop) - 0.025 * drop * u * u
            z -= drop * (0.925 - 0.05 * u * u)
            # Deep pleats open into shallow ridges over the shoulders.
            fold = math.cos(17 * u + 0.63 * math.sin(5 * u + 4 * drop)) + 0.28 * math.sin(31 * u + drop)
            y += (0.014 + 0.012 * drop) * v * fold
            z += 0.006 * fold * math.sin(math.pi * v) + body.landmarks.neck[2] - 1.55335
            # Leave room for the raised leather collar and rotating shoulders.
            shoulder = mo.smoothstep(0.04, 0.14, abs(x)) * (1.0 - mo.smoothstep(0.05, 0.155, abs(y)))
            z += (0.035 + 0.032 * mo.smoothstep(0.145, 0.204, abs(x))) * shoulder + 0.013 * (1 - v)
            y -= (0.014 + 0.026 * mo.smoothstep(0.112, 0.18, abs(x))) * mo.smoothstep(-0.01, -0.085, y)
            positions.append((x, y, z))
    return positions


def build_cape(body, garment):
    proxy = tunic_proxy(body)
    draped = mantle(body)
    faces = clothing.orient_outward(draped, gl.grid_faces(ROWS, COLUMNS), lambda p: (0., -.05, p[2]))
    neck = body.landmarks.neck
    piece = gl.Piece("cloak__cape", draped, faces, gl.mat("wool", WOOL, 0.9))
    rig_cape(piece, draped, garment, body)
    gl.compute_edges(piece)

    def occlusion(p):
        return 1.0 - 0.25 * mo.smoothstep(neck[2] - 0.04, neck[2] - 0.1, p[2]) * mo.smoothstep(neck[2] - 0.2, neck[2] - 0.12, p[2])

    gl.compute_shading(piece, occlusion, tint=0.5, wear_scale=0.4, seed=21)
    gl.add_hem(piece, 0.0035)
    return piece, draped, proxy


def column_arc_lengths(draped, column):
    lengths = [0.0]
    for r in range(1, ROWS):
        a, b = draped[(r - 1) * COLUMNS + column], draped[r * COLUMNS + column]
        lengths.append(lengths[-1] + mo.length(mo.sub(b, a)))
    return lengths


def point_at_arc(draped, column, lengths, s):
    for r in range(1, ROWS):
        if lengths[r] >= s or r == ROWS - 1:
            t = 0.0 if lengths[r] == lengths[r - 1] else (s - lengths[r - 1]) / (lengths[r] - lengths[r - 1])
            t = max(0.0, min(1.0, t))
            return mo.lerp(draped[(r - 1) * COLUMNS + column], draped[r * COLUMNS + column], t)
    return draped[-1]


def rig_cape(piece, draped, garment, body):
    """Seven chains of five bones from the upper back to the hem; per-vertex weights blend
    the two nearest chains across and the two nearest bones down. Above the chains the
    cape follows the upper chest (and a little the shoulders)."""
    chain_columns = [round((0.07 + 0.86 * k / (CHAINS - 1)) * (COLUMNS - 1)) for k in range(CHAINS)]
    chain_bones = []
    for k, column in enumerate(chain_columns):
        lengths = column_arc_lengths(draped, column)
        total = lengths[-1]
        root_s = lengths[YOKE_ROWS]
        joints = [point_at_arc(draped, column, lengths, root_s + (total - root_s) * b / CHAIN_BONES)
                  for b in range(CHAIN_BONES + 1)]
        # Bones run a little inside the cloth so the joints' collision spheres sit on it.
        names = []
        for b in range(CHAIN_BONES):
            name = "Cape%d_%d" % (k, b + 1)
            parent = "UpperChest" if b == 0 else names[-1]
            garment.add_bone(name, parent, joints[b], joints[b + 1])
            names.append(name)
        edge = k in (0, CHAINS - 1)
        # Sample the cloth between spring joints so a raised skirt cannot pass
        # through a segment whose endpoints both clear the leg.
        samples = []
        for b in range(CHAIN_BONES):
            points = []
            for c in (column - 2, column, column + 2):
                arcs = column_arc_lengths(draped, c)
                for f in (0.33, 0.67, 1.0):
                    s = arcs[YOKE_ROWS] + (arcs[-1] - arcs[YOKE_ROWS]) * (b + f) / CHAIN_BONES
                    points.append(list(gl.godot(point_at_arc(draped, c, arcs, s))))
            samples.append(points)
        garment.chains.append({
            "bones": names, "samples": samples, "outward": list(gl.godot((0.0, 1.0, 0.0))),
            "root": names[0], "end": names[-1], "end_length": mo.length(mo.sub(joints[-1], joints[-2])) * 0.3,
            "radius": 0.04, "stiffness": 0.5 if not edge else 0.42, "drag": 0.22, "gravity": 1.6,
            "wind_factor": 1.4 if edge else 1.0,
            "colliders": ["upper_back", "lower_back", "hips", "skirt", "thigh_l", "thigh_r", "shin_l", "shin_r", "arm_l", "arm_r"],
        })
        chain_bones.append((names, (total - root_s) / CHAIN_BONES))

    for c in range(COLUMNS):
        lengths = column_arc_lengths(draped, c)
        root_s = lengths[YOKE_ROWS]
        # Neighbouring chains and the blend between them.
        k1 = 0
        while k1 < CHAINS - 2 and chain_columns[k1 + 1] <= c:
            k1 += 1
        k2 = k1 + 1
        across = (c - chain_columns[k1]) / (chain_columns[k2] - chain_columns[k1])
        across = max(0.0, min(1.0, across))
        for r in range(ROWS):
            index = r * COLUMNS + c
            p = draped[index]
            s = lengths[r]
            on_chain = mo.smoothstep(root_s - 0.07, root_s + 0.05, s)
            weights = {}
            # Neckline: upper chest, shoulders at the sides.
            # Only the sewn neckline follows the shoulders; below it the cape hangs from the upper
            # chest so a rolled-forward shoulder does not drag the cloth into the shoulder blades.
            shoulder = 0.45 * mo.smoothstep(0.07, 0.17, abs(p[0])) * mo.smoothstep(0.1, 0.03, s)
            shoulder_bone = "LeftShoulder" if p[0] > 0 else "RightShoulder"
            weights["UpperChest"] = (1 - on_chain) * (1 - shoulder)
            weights[shoulder_bone] = (1 - on_chain) * shoulder
            for k, share in ((k1, 1.0 - across), (k2, across)):
                names, bone_length = chain_bones[k]
                position = max(0.0, s - root_s) / bone_length
                b = min(int(position), CHAIN_BONES - 1)
                frac = position - b
                if frac > 0.5 and b + 1 < CHAIN_BONES:
                    blend = 0.5 * mo.smoothstep(0.5, 1.0, frac)
                    pairs = ((b, 1 - blend), (b + 1, blend))
                elif frac <= 0.5 and b > 0:
                    blend = 0.5 * mo.smoothstep(0.5, 0.0, frac)
                    pairs = ((b, 1 - blend), (b - 1, blend))
                else:
                    pairs = ((b, 1.0),)
                for bone_index, w in pairs:
                    name = names[bone_index]
                    weights[name] = weights.get(name, 0.0) + on_chain * share * w
            piece.rig[index] = {k: w for k, w in weights.items() if w > 1e-4}


def cape_colliders(body):
    limbs = gl.body_colliders(body, thigh=0.12, shin=0.07, upper_arm=0.065, forearm=0.05)
    limbs = [c for c in limbs if not c["name"].startswith("forearm")]
    return limbs + [
        gl.capsule("upper_back", "UpperChest", (-0.17, 0.0, 1.37), (0.17, 0.0, 1.37), 0.118),
        gl.capsule("lower_back", "Spine", (-0.08, -0.035, 1.16), (0.08, -0.035, 1.16), 0.125),
        gl.capsule("hips", "Hips", (-0.09, 0.0, 0.94), (0.09, 0.0, 0.94), 0.17),
        # Envelope of the tunic's skirt tabs, which hang stiffly from the hips (measured from the
        # tunic proxy: back at y 0.17, sides at x 0.27 around z 0.76).
        gl.capsule("skirt", "Hips", (-0.10, 0.0, 0.76), (0.10, 0.0, 0.76), 0.2),
    ]


def clasps(garment, draped, proxy):
    """Bronze disc brooches on the front corners and an iron chain between them."""
    lines = garment.sculta_lines
    bronze = gl.mat("bronze", BRONZE, 0.34, 0.9)
    iron = gl.mat("iron", IRON, 0.4, 0.9)
    normals = mo.vertex_normals(draped, gl.grid_faces(ROWS, COLUMNS))
    centres = []
    for side, column in (("l", COLUMNS - 2), ("r", 1)):
        index = 3 * COLUMNS + column
        p = draped[index]
        n = normals[index]
        if n[1] > 0:  # face the front of the wearer
            n = mo.mul(n, -1.0)
        n = mo.normalize(mo.add(n, (0.0, -2.0, 0.15)))
        centre = mo.add(p, mo.mul(n, 0.006))
        centres.append((centre, n))
        rx, ry, rz = gl.frame_rotation(n, (1.0, 0.0, 0.0))
        rot = "rot(%.3f, %.3f, %.3f) | move%s" % (rx, ry, rz, gl.v3(centre))
        lines.append("_clasp_disc_%s = cyl(0.021, 0.004, segs=40) | bevel(all, 0.0012)" % side)
        lines.append("_clasp_rim_%s = torus(0.0205, 0.0022, segs=40, rings=8) | move(0, 0, 0.0022)" % side)
        lines.append("_clasp_ring_%s = torus(0.012, 0.0014, segs=32, rings=6) | move(0, 0, 0.0028)" % side)
        lines.append("_clasp_boss_%s = sphere(0.0065, segs=16, rings=8) | scale(1, 1, 0.7) | move(0, 0, 0.003)" % side)
        lines.append("_clasp_beads_%s = [sphere(0.0022, segs=8, rings=4) | move(%s) for i in range(8)]"
                     % (side, "0.0165 * cos(i * pi / 4), 0.0165 * sin(i * pi / 4), 0.0027"))
        lines.append("cloak__clasp_%s = _clasp_disc_%s | add(_clasp_rim_%s) | add(_clasp_ring_%s) | add(_clasp_boss_%s) | add(_clasp_beads_%s) | %s | smooth(40) | %s"
                     % (side, side, side, side, side, side, rot, bronze))
    # Chain: alternating links hanging in a slight sag between the clasps, resting on
    # the front of the tunic (pushed out of the proxy surface where the straight line
    # would pass through the chest).
    (a, na), (b, nb) = centres
    front_points = [q for q in proxy[0] if q[1] < -0.02 and q[2] > a[2] - 0.12]

    def resting(point):
        nearby = [q[1] for q in front_points if abs(q[0] - point[0]) < 0.012 and abs(q[2] - point[2]) < 0.012]
        if not nearby:
            return point
        return (point[0], min(point[1], min(nearby) - 0.006), point[2])

    links = max(8, round(mo.length(mo.sub(b, a)) / 0.019))
    previous = None
    for i in range(links):
        t = (i + 0.5) / links
        sag = 0.015 * math.sin(math.pi * t)
        p = resting(mo.add(mo.lerp(a, b, t), (0.0, 0.0, -sag)))
        if previous is None:
            previous = mo.lerp(a, b, 0.0)
        direction = mo.normalize(mo.sub(p, previous))
        previous = p
        normal = (0.0, -1.0, 0.0) if i % 2 == 0 else mo.normalize(mo.cross(direction, (0.0, -1.0, 0.0)))
        rx, ry, rz = gl.frame_rotation(normal, direction)
        lines.append("cloak__chain%d = torus(0.0085, 0.0017, segs=14, rings=6) | scale(1.4, 1, 1) | rot(%.3f, %.3f, %.3f) | move%s | smooth(60) | %s"
                     % (i, rx, ry, rz, gl.v3(p), iron))


def main():
    body = gl.Body()
    garment = gl.Garment("wool_cape", HERE)
    cape, draped, proxy = build_cape(body, garment)
    garment.add(cape)
    clasps(garment, draped, proxy)
    garment.colliders = cape_colliders(body)
    garment.write()
    garment.export(render=os.path.join(gl.ROOT, "screenshots", "player", "sculta_wool_cape.png"))


if __name__ == "__main__":
    main()
