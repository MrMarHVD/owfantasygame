"""Clothing, hair and beard shells grown from the skin surface (used by gen_player.py).

Every piece starts as a patch of the skin mesh selected by a smooth scalar field
(> 0 keeps). Its border vertices are slid onto the field's zero level so hems are
clean curves instead of quad stair-steps, the patch is Catmull-Clark subdivided,
pushed outward along the normal by a per-piece offset function (ease, drape,
folds, hair thickness), relaxed, and finished with a hem band turned in toward
the body so the edge shows fabric thickness. Pieces are single surfaces; the
Godot cloth shader renders both faces.

All coordinates are Sculta's: metres, Z up, figure faces -Y, left = +X.
"""
import math

import meshops as mo


class Landmarks:
    """Anatomical reference points derived from the MakeHuman joints and the skin."""

    def __init__(self, joints, skin_positions):
        self.j = joints
        self.eye_z = joints["l-eye"][2]
        self.head_centre = (0.0, joints["head"][1], self.eye_z + 0.02)
        side = [p for p in skin_positions if abs(p[2] - (self.eye_z - 0.02)) < 0.03 and abs(p[1] - joints["head"][1]) < 0.06]
        self.ear_x = max(abs(p[0]) for p in side)
        self.ear = (self.ear_x - 0.01, joints["head"][1] + 0.005, self.eye_z - 0.022)
        self.mouth = (0.0, min(p[1] for p in skin_positions if abs(p[0]) < 0.005 and abs(p[2] - (self.eye_z - 0.085)) < 0.004),
                      self.eye_z - 0.085)
        self.neck = joints["neck"]


# ---------------------------------------------------------------- generic piece builder
def numeric_gradient(field, p, h=1e-3):
    return ((field((p[0] + h, p[1], p[2])) - field((p[0] - h, p[1], p[2]))) / (2 * h),
            (field((p[0], p[1] + h, p[2])) - field((p[0], p[1] - h, p[2]))) / (2 * h),
            (field((p[0], p[1], p[2] + h)) - field((p[0], p[1], p[2] - h))) / (2 * h))


def select_patch(skin_positions, skin_faces, skin_normals, keep):
    positions, faces, used = mo.submesh(skin_positions, skin_faces,
                                        lambda f: keep(mo.centroid([skin_positions[v] for v in f])) > 0)
    normals = [skin_normals[i] for i in used]
    border = mo.boundary_vertices(faces)
    border_neighbours = {v: [] for v in border}
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            if a in border and b in border:
                border_neighbours[a].append(b)
                border_neighbours[b].append(a)

    def slide(v, p):
        """Moves p along the surface (tangent plane) onto keep == 0; keeps it if that fails."""
        start, n = p, normals[v]
        for _ in range(10):
            value = keep(p)
            if abs(value) < 2e-4:
                break
            g = numeric_gradient(keep, p)
            g = mo.sub(g, mo.mul(n, mo.dot(g, n)))
            gg = mo.dot(g, g)
            if gg < 1e-10:
                break
            step = mo.mul(g, -value / gg)
            if mo.length(step) > 0.005:
                step = mo.mul(mo.normalize(step), 0.005)
            p = mo.add(p, step)
        if abs(keep(p)) > 0.002 or mo.length(mo.sub(p, start)) > 0.03:
            return start
        return p

    for v in border:
        positions[v] = slide(v, positions[v])
    # Even out the hem line along itself, then put it back on the level set.
    for _ in range(3):
        smoothed = {}
        for v in border:
            ns = [n for n in border_neighbours[v]]
            if len(ns) == 2:
                smoothed[v] = mo.lerp(positions[v], mo.centroid([positions[ns[0]], positions[ns[1]]]), 0.5)
        for v, p in smoothed.items():
            positions[v] = slide(v, p)
    return positions, faces


def grow(positions, faces, offset, subdivisions=2, relax=2, hem=0.004, relax_factor=0.4, keep_out=0.6):
    """Subdivides, offsets each vertex by offset(p, n) along its normal, relaxes and adds a hem band.

    Relaxing bridges the body's concavities like real fabric; afterwards every
    vertex is pushed back out to at least keep_out * its offset, so smoothing never
    sinks cloth into the body."""
    for _ in range(subdivisions):
        positions, faces = mo.catmull_clark(positions, faces)
    normals = mo.vertex_normals(positions, faces)
    offsets = [offset(p, n) for p, n in zip(positions, normals)]
    displaced = [mo.add(p, mo.mul(n, d)) for p, n, d in zip(positions, normals, offsets)]
    border = mo.boundary_vertices(faces)
    if relax:
        displaced = mo.laplacian_smooth(displaced, faces, relax, relax_factor, pinned=border)
        for i, (p, n, d) in enumerate(zip(positions, normals, offsets)):
            height = mo.dot(mo.sub(displaced[i], p), n)
            minimum = keep_out * d
            if height < minimum:
                displaced[i] = mo.add(displaced[i], mo.mul(n, minimum - height))
    if hem > 0.0:
        displaced, faces = add_hem(displaced, faces, mo.vertex_normals(displaced, faces), hem)
    return displaced, faces


def orient_outward(positions, faces, centre_of):
    """Flips all faces if the mesh's normals mostly point toward centre_of(p)."""
    normals = mo.vertex_normals(positions, faces)
    score = sum(mo.dot(n, mo.sub(p, centre_of(p))) for p, n in zip(positions, normals))
    return faces if score >= 0 else [list(reversed(f)) for f in faces]


def add_hem(positions, faces, normals, depth):
    """Turns every open border inward by `depth` (a band of quads), so edges read as thick cloth."""
    edges = {}
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            key = (min(a, b), max(a, b))
            edges.setdefault(key, []).append((a, b))
    positions = list(positions)
    faces = [list(f) for f in faces]
    inner = {}
    for key, uses in edges.items():
        if len(uses) != 1:
            continue
        a, b = uses[0]
        for v in (a, b):
            if v not in inner:
                inner[v] = len(positions)
                positions.append(mo.sub(positions[v], mo.mul(normals[v], depth)))
        faces.append([b, a, inner[a], inner[b]])
    return positions, faces


def plane(point, normal):
    n = mo.normalize(normal)
    return lambda p: mo.dot(mo.sub(p, point), n)


def ring_coordinates(p, origin, axis):
    """(distance along axis, angle around it) for fold patterns on limbs."""
    rel = mo.sub(p, origin)
    s = mo.dot(rel, axis)
    radial = mo.sub(rel, mo.mul(axis, s))
    ref = mo.normalize(mo.cross(axis, (0.0, 1.0, 0.0)))
    other = mo.cross(axis, ref)
    return s, math.atan2(mo.dot(radial, other), mo.dot(radial, ref))


def folds(value, wavelength, sharpness=2.0):
    """Rounded ridges: 0 in the valleys, 1 on the crests."""
    return (0.5 + 0.5 * math.sin(2 * math.pi * value / wavelength)) ** sharpness


# ---------------------------------------------------------------- pieces
def tunic_body(skin, lm):
    """Linen tunic above the belt: round neck, long loose sleeves gathered at the cuff."""
    positions, faces, normals = skin
    j = lm.j
    wrist_planes = []
    sleeve_axes = []
    for s in ("l", "r"):
        axis = mo.normalize(mo.sub(j[s + "-hand"], j[s + "-elbow"]))
        cuff = mo.sub(j[s + "-hand"], mo.mul(axis, 0.035))
        wrist_planes.append(plane(cuff, mo.mul(axis, -1.0)))
        sleeve_axes.append((s, j[s + "-shoulder"], mo.normalize(mo.sub(j[s + "-hand"], j[s + "-shoulder"])), cuff))
    neck = lm.neck

    def neckline(p):
        front_z, back_z = neck[2] - 0.085, neck[2] - 0.02
        t = mo.smoothstep(neck[1] - 0.09, neck[1] + 0.07, p[1])
        below = (front_z + (back_z - front_z) * t) - p[2]
        outside = math.hypot(p[0] / 1.15, p[1] - neck[1]) - 0.085
        return max(below, outside)

    def keep(p):
        return min(p[2] - 0.955, neckline(p), neck[2] - 0.01 - p[2], wrist_planes[0](p), wrist_planes[1](p))

    def offset(p, n):
        d = 0.012
        warp = mo.fbm(mo.mul(p, 7), 2, 13) - 0.5            # bends fold lines
        patchy = mo.smoothstep(0.35, 0.7, mo.fbm(mo.mul(p, 5), 2, 17))  # folds come and go
        # Blouse over the belt: fuller just above it, with sagging, irregular folds.
        blouse = mo.smoothstep(1.17, 1.075, p[2]) * mo.smoothstep(1.025, 1.06, p[2])
        d += blouse * (0.014 + 0.012 * patchy * folds(p[2] + 0.03 * warp + 0.012 * math.sin(9 * p[0]), 0.034))
        # Loose over the flanks and the small of the back; diagonal pull folds from the armpits.
        d += 0.006 * mo.smoothstep(1.35, 1.15, p[2]) * mo.smoothstep(0.06, 0.14, abs(p[0]))
        armpit = math.exp(-((abs(p[0]) - 0.15) / 0.05) ** 2) * math.exp(-((p[2] - 1.30) / 0.07) ** 2)
        d += 0.007 * armpit * folds(p[2] + 0.6 * abs(p[0]) + 0.02 * warp, 0.03)
        # Sleeves: loose linen that sags below the arm and bunches toward the cuff.
        for s, shoulder, axis, cuff in sleeve_axes:
            if (p[0] > 0) != (s == "l"):
                continue
            along, angle = ring_coordinates(p, shoulder, axis)
            in_sleeve = mo.smoothstep(0.03, 0.10, along)
            if in_sleeve <= 0.0:
                continue
            to_cuff = mo.dot(mo.sub(cuff, p), axis)
            sag = max(0.0, -n[2]) * 0.010
            spiral = along + 0.014 * math.sin(angle + 6 * warp) + 0.02 * warp
            bunch = mo.smoothstep(0.22, 0.03, to_cuff) * (0.4 + 0.6 * patchy) * folds(spiral, 0.036, 1.5)
            elbow = math.exp(-((along - 0.24) / 0.06) ** 2) * patchy * folds(spiral * 1.1, 0.028, 1.5)
            gather = mo.smoothstep(0.045, 0.0, to_cuff)
            d += in_sleeve * (0.006 + sag + 0.010 * bunch + 0.007 * elbow - 0.011 * gather)
        d += 0.002 * (mo.fbm(mo.mul(p, 18), 3, 7) - 0.5)
        return max(d, 0.004)

    return grow(*select_patch(positions, faces, normals, keep), offset, subdivisions=2, relax=10, keep_out=0.7)


def tunic_skirt(skirt, lm):
    """Skirt of the tunic below the belt, from MakeHuman's skirt helper: hangs straight with vertical folds."""
    positions, faces = skirt
    faces = orient_outward(positions, faces, lambda p: (0.0, -0.01, p[2]))
    normals = mo.vertex_normals(positions, faces)
    hem_z = 0.73

    def keep(p):
        return min(1.035 - p[2], p[2] - hem_z)

    def offset(p, n):
        down = mo.smoothstep(1.0, hem_z, p[2])
        angle = math.atan2(p[1], p[0])
        wobble = 0.15 * mo.fbm((p[0] * 6, p[1] * 6, 0.3), 2, 11)
        crest = folds(angle / (2 * math.pi) * 15 + wobble * 2.0, 1.0, 1.2)
        return 0.005 + down * (0.008 + 0.012 * crest) + 0.002 * (mo.fbm(mo.mul(p, 16), 2, 5) - 0.5)

    return grow(*select_patch(positions, faces, normals, keep), offset, subdivisions=2, relax=1)


def trousers(skin, lm):
    positions, faces, normals = skin
    j = lm.j

    def keep(p):
        return min(1.045 - p[2], p[2] - 0.30, 0.30 - abs(p[0]))

    def offset(p, n):
        side = "l" if p[0] > 0 else "r"
        hip, knee, ankle = j[side + "-upper-leg"], j[side + "-knee"], j[side + "-ankle"]
        warp = mo.fbm(mo.mul(p, 7), 2, 23) - 0.5
        patchy = mo.smoothstep(0.35, 0.7, mo.fbm(mo.mul(p, 5), 2, 29))
        d = 0.011 + 0.006 * mo.smoothstep(0.92, 0.70, p[2]) * mo.smoothstep(0.30, 0.45, p[2])
        # Bunching where the trousers are tucked into the boots.
        shin = mo.smoothstep(0.47, 0.33, p[2])
        along, angle = ring_coordinates(p, knee, mo.normalize(mo.sub(ankle, knee)))
        d += shin * 0.010 * (0.4 + 0.6 * patchy) * folds(along + 0.015 * math.sin(angle + 5 * warp), 0.034, 1.5)
        # Folds behind and over the knee.
        knee_band = math.exp(-((p[2] - knee[2]) / 0.07) ** 2)
        d += knee_band * (0.004 + 0.006 * max(0.0, n[1])) * folds(p[2] + 0.02 * warp + 0.01 * math.sin(25 * p[0]), 0.026)
        # Long drape folds down the thigh and pull lines from the crotch.
        d += 0.005 * patchy * mo.smoothstep(0.55, 0.75, p[2]) * folds(math.atan2(p[1], p[0] - hip[0]) * 0.03 + 0.01 * warp, 0.012, 2.0)
        d += 0.002 * (mo.fbm(mo.mul(p, 15), 3, 3) - 0.5)
        return max(d, 0.006)

    return grow(*select_patch(positions, faces, normals, keep), offset, subdivisions=2, relax=8, keep_out=0.7)


def underwear(skin, lm):
    positions, faces, normals = skin

    def keep(p):
        return min(1.03 - p[2], p[2] - 0.80, 0.25 - abs(p[0]),
                   # leg openings: higher at the sides
                   p[2] - (0.86 + 0.06 * mo.smoothstep(0.03, 0.13, abs(p[0]))))

    return grow(*select_patch(positions, faces, normals, keep), lambda p, n: 0.0035, subdivisions=1, relax=1, hem=0.002)


def convex_hull_2d(points):
    pts = sorted(set(points))
    if len(pts) < 3:
        return pts

    def turn(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and turn(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and turn(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def ring_from_hull(hull, centre, count, grow_by, wrinkle=None):
    """Samples a convex outline at `count` evenly spaced angles around centre, grown outward."""
    ring = []
    for k in range(count):
        angle = 2 * math.pi * k / count
        direction = (math.cos(angle), math.sin(angle))
        best = 0.0
        for i in range(len(hull)):
            a, b = hull[i], hull[(i + 1) % len(hull)]
            # Ray centre + t*direction against segment a-b.
            ex, ey = b[0] - a[0], b[1] - a[1]
            det = direction[0] * (-ey) - direction[1] * (-ex)
            if abs(det) < 1e-12:
                continue
            rx, ry = a[0] - centre[0], a[1] - centre[1]
            t = (rx * (-ey) - ry * (-ex)) / det
            u = (direction[0] * ry - direction[1] * rx) / det
            if t > 0 and -1e-9 <= u <= 1 + 1e-9:
                best = max(best, t)
        r = best + grow_by + (wrinkle(angle) if wrinkle else 0.0)
        ring.append((centre[0] + r * direction[0], centre[1] + r * direction[1]))
    return ring


def plane_section(positions, faces, axis, value, keep):
    """Points where mesh edges cross the plane coordinate[axis] == value, filtered by keep."""
    points = []
    seen = set()
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            key = (min(a, b), max(a, b))
            if key in seen:
                continue
            seen.add(key)
            da, db = positions[a][axis] - value, positions[b][axis] - value
            if (da < 0) != (db < 0):
                p = mo.lerp(positions[a], positions[b], da / (da - db))
                if keep(p):
                    points.append(p)
    return points


def boot_lofts(skin_positions, skin_faces, lm, side):
    """Cross-sections (Sculta loft input) for a leather boot fitted to the foot and calf.

    Returns (foot_sections, shaft_sections, sole_outline): the foot loft runs heel to
    toe along its own local Z (rotated into place in Sculta), the shaft loft runs up the
    calf, the sole is an outline extruded under the foot. Leather is 6-9 mm off the skin;
    the shaft gets slight slouch wrinkles."""
    sign = 1.0 if side == "l" else -1.0
    foot = [p for p in skin_positions if p[0] * sign > 0.03 and p[2] < 0.16]
    y_heel = max(p[1] for p in foot if p[2] < 0.05)
    y_toe = min(p[1] for p in foot if p[2] < 0.05)
    foot_sections = []
    count = 40
    steps = 22
    for i in range(steps + 1):
        t = i / steps
        y = y_heel - (y_heel - y_toe) * (0.5 - 0.5 * math.cos(math.pi * t))
        y = min(max(y, y_toe + 0.004), y_heel - 0.004)
        if foot_sections and abs(foot_sections[-1][0] - y) < 0.002:
            continue
        limit = 0.12 - 0.05 * mo.smoothstep(0.3, 0.0, t)
        slice_points = [(p[0], p[2]) for p in plane_section(skin_positions, skin_faces, 1, y,
                                                             lambda p: p[0] * sign > 0.03 and p[2] < limit)]
        if len(slice_points) < 3:
            continue
        hull = convex_hull_2d(slice_points)
        cx = sum(q[0] for q in hull) / len(hull)
        cz = sum(q[1] for q in hull) / len(hull)
        toe_round = 0.006 * mo.smoothstep(0.85, 1.0, t)
        ring = ring_from_hull(hull, (cx, cz), count, 0.007 - toe_round)
        ring = [(x, max(z, 0.010)) for x, z in ring]  # flat bottom resting on the sole
        foot_sections.append((y, ring))
    # Close both ends with small rounded caps.
    for end, direction in ((0, 1.0), (-1, -1.0)):
        y, ring = foot_sections[end]
        cx = sum(q[0] for q in ring) / count
        cz = sum(q[1] for q in ring) / count
        cap = [(cx + (x - cx) * 0.55, cz + (z - cz) * 0.55) for x, z in ring]
        if end == 0:
            foot_sections.insert(0, (y + 0.008 * direction, cap))
        else:
            foot_sections.append((y + 0.008 * direction, cap))

    leg = [p for p in skin_positions if p[0] * sign > 0.03 and p[2] < 0.45]
    shaft_sections = []
    top = 0.37
    z = 0.095
    while z <= top + 1e-6:
        slice_points = [(p[0], p[1]) for p in plane_section(skin_positions, skin_faces, 2, z, lambda p: p[0] * sign > 0.03)]
        hull = convex_hull_2d(slice_points)
        cx = sum(q[0] for q in hull) / len(hull)
        cy = sum(q[1] for q in hull) / len(hull)
        flare = 0.012 * mo.smoothstep(top - 0.07, top, z)
        slouch = mo.smoothstep(0.14, 0.24, z) * (1 - mo.smoothstep(0.3, 0.36, z))
        wrinkle = lambda a, z=z, slouch=slouch: slouch * 0.0025 * math.sin(3 * a + 40 * z) * (0.5 + mo.fbm((math.cos(a) * 3, math.sin(a) * 3, z * 20), 2, 61))
        shaft_sections.append((z, ring_from_hull(hull, (cx, cy), count, 0.008 + flare, wrinkle)))
        z += 0.015
    sole_points = [(p[0], p[1]) for p in foot if p[2] < 0.03]
    sole_hull = convex_hull_2d(sole_points)
    scx = sum(q[0] for q in sole_hull) / len(sole_hull)
    scy = sum(q[1] for q in sole_hull) / len(sole_hull)
    sole_outline = ring_from_hull(sole_hull, (scx, scy), 48, 0.011)
    return foot_sections, shaft_sections, sole_outline


class FaceFields:
    """Scalar fields (> 0 inside) for hair, beard, brows and lips, shared by the
    hair shells and the skin paint so painted roots sit exactly under the shells."""

    def __init__(self, lm):
        self.lm = lm
        self.hc = lm.head_centre
        self.eye = lm.j["l-eye"]
        self.ear = lm.ear
        self.mouth = lm.mouth

    def hair(self, p):
        hc, ear = self.hc, self.ear
        rel = mo.sub(p, hc)
        front = mo.smoothstep(0.02, -0.07, rel[1])  # 1 toward the forehead
        temple = math.exp(-((abs(rel[0]) - 0.052) / 0.018) ** 2) * front
        line = self.eye[2] + 0.068 * front - 0.012 * temple
        line -= (1 - front) * (0.0 + 0.085 * mo.smoothstep(-0.01, 0.07, rel[1]))
        # Sideburns down to the middle of the ear, in front of it.
        sideburn = math.exp(-((rel[1] - (ear[1] - hc[1] - 0.022)) / 0.012) ** 2) * mo.smoothstep(0.05, 0.065, abs(p[0]))
        line -= 0.035 * sideburn
        dx = abs(p[0]) - ear[0]
        ear_gap = math.sqrt(max(dx + 0.012, 0) ** 2 + (p[1] - ear[1]) ** 2 / 1.3 + (p[2] - ear[2]) ** 2 / 0.7) - 0.031
        return min(p[2] - line, ear_gap if abs(p[0]) > 0.045 else 1.0, p[2] - (self.lm.neck[2] + 0.015))

    def beard(self, p):
        e, m, ear = self.eye, self.mouth, self.ear
        x = abs(p[0])
        upper_line = e[2] - 0.012 - 0.04 * mo.smoothstep(0.068, 0.045, x) - 0.008 * mo.smoothstep(0.038, 0.02, x)
        rel_y = p[1] - self.hc[1]
        jaw_back = mo.smoothstep(-0.075, -0.01, rel_y)  # 1 near the jaw angle, 0 at the chin
        lower_line = self.lm.neck[2] - 0.004 + (e[2] - 0.08 - self.lm.neck[2]) * jaw_back
        mouth = math.hypot(p[0] / 0.025, (p[2] - (m[2] - 0.003)) / 0.0078) - 1.0
        behind = (ear[1] - 0.006) - p[1]
        return min(upper_line - p[2], p[2] - lower_line, mouth, behind)

    def brow(self, p):
        e = self.eye
        x = abs(p[0])
        centre_z = e[2] + 0.019 + 0.004 * math.sin(math.pi * mo.smoothstep(0.012, 0.06, x)) - 0.006 * mo.smoothstep(0.045, 0.064, x)
        half_height = 0.0042 + 0.0022 * mo.smoothstep(0.032, 0.014, x)
        return min(1.0 - abs(p[2] - centre_z) / half_height, (x - 0.008) / 0.004, (0.064 - x) / 0.004, (e[1] - p[1]) * 50.0)

    def lips(self, p):
        m = self.mouth
        return 1.0 - math.hypot(p[0] / 0.024, (p[2] - m[2]) / 0.009) - max(0.0, p[1] - (m[1] + 0.012)) * 60


def hair(skin, fields):
    """Short cropped hair: a little volume on top, close at the back and sides, feathered hairline."""
    positions, faces, normals = skin
    hc = fields.hc

    def offset(p, n):
        edge = mo.smoothstep(0.004, 0.03, fields.hair(p))
        top = mo.smoothstep(hc[2] + 0.02, hc[2] + 0.09, p[2])
        strands = mo.fbm((p[0] * 110, p[1] * 22, p[2] * 110), 3, 21)
        clumps = mo.fbm(mo.mul(p, 35), 2, 4)
        return 0.0002 + edge * (0.0025 + 0.0045 * top + 0.0018 * (strands - 0.5) + 0.0015 * (clumps - 0.5))

    return grow(*select_patch(positions, faces, normals, lambda p: fields.hair(p) - 0.006), offset, subdivisions=1, relax=0, hem=0.0)


def beard(skin, fields):
    """Short beard: a thin shell, fuller on the chin; stubble roots are painted on the skin."""
    positions, faces, normals = skin
    m = fields.mouth

    def offset(p, n):
        edge = mo.smoothstep(0.004, 0.02, fields.beard(p))
        chin = math.exp(-(p[0] / 0.028) ** 2) * mo.smoothstep(m[2] - 0.015, m[2] - 0.045, p[2])
        hairs = mo.fbm((p[0] * 140, p[1] * 140, p[2] * 45), 2, 31)
        return 0.0001 + edge * (0.0012 + 0.0025 * chin + 0.0009 * (hairs - 0.5))

    return grow(*select_patch(positions, faces, normals, lambda p: fields.beard(p) - 0.006), offset, subdivisions=0, relax=0, hem=0.0)


def brows(skin, fields):
    positions, faces, normals = skin

    def offset(p, n):
        return 0.0001 + 0.0016 * mo.smoothstep(0.1, 0.7, fields.brow(p)) * (0.7 + 0.6 * mo.fbm((p[0] * 220, 0, p[2] * 70), 2, 41))

    return grow(*select_patch(positions, faces, normals, lambda p: fields.brow(p) - 0.1), offset, subdivisions=2, relax=0, hem=0.0)
