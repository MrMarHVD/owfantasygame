#!/usr/bin/env python3
"""Leather tunic (CHEST slot) for the default player: run via tools/clothing/build.sh leather_tunic.

Layers, inside out (all fitted to the CC0 MakeHuman body, see garmentlib.Body):
  linen undershirt   long loose sleeves gathered at the wrist, collar showing above the leather
  leather jerkin     stiff panels with sewn seams (centre back, side, princess, back yoke,
                     shoulder), a laced V at the chest, standing collar, bound edges
  shoulder caps      two overlapping leather lames per shoulder
  belt               wide belt with iron buckle, keeper, hanging tongue, studs and a pouch
  skirt tabs         six overlapping tabs below the belt; each hangs on its own two-bone
                     spring chain (bones Tab<n>_1/_2) so the thighs push them aside instead
                     of poking through

Hardware (buckle, studs, rivets, eyelets, lace, pouch) is modelled with Sculta primitives in
the generated leather_tunic.sculta. Sculta space: metres, Z up, facing -Y, left = +X.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import garmentlib as gl  # noqa: E402
from garmentlib import mo, clothing  # noqa: E402

LEATHER = (0.36, 0.22, 0.12)
DARK_LEATHER = (0.20, 0.12, 0.07)
LINEN = (0.74, 0.68, 0.56)
IRON = (0.42, 0.41, 0.40)
BRASS = (0.62, 0.48, 0.26)

BELT_LOW, BELT_HIGH = 0.978, 1.030
JERKIN_HEM = 0.985
TAB_TOP, TAB_BOTTOM = 1.0, 0.685
TAB_COUNT = 6
TAB_WIDTH_DEG = 63.0


# ---------------------------------------------------------------- helpers
def neck_field(body, front_drop, back_drop, radius):
    neck = body.landmarks.neck

    def field(p):
        front_z, back_z = neck[2] - front_drop, neck[2] - back_drop
        t = mo.smoothstep(neck[1] - 0.09, neck[1] + 0.07, p[1])
        below = (front_z + (back_z - front_z) * t) - p[2]
        outside = math.hypot(p[0] / 1.15, p[1] - neck[1]) - radius
        cap = p[2] - (neck[2] - 0.005)  # nothing above the base of the neck
        return min(max(below, outside), -cap)
    return field


def arm_plane(body, side, along):
    """Plane across the arm `along` metres from the shoulder joint (keep > 0 = body side)."""
    j = body.joints
    axis = mo.normalize(mo.sub(j[side + "-elbow"], j[side + "-shoulder"]))
    point = mo.add(j[side + "-shoulder"], mo.mul(axis, along))
    return lambda p: -mo.dot(mo.sub(p, point), axis)


def piece_from(name, mesh, material):
    positions, faces = mesh
    return gl.Piece(name, positions, faces, material)


# ---------------------------------------------------------------- linen undershirt
def undershirt(body):
    """Linen shirt: torso snug under the jerkin, full sleeves with folds bunching at the cuff."""
    positions, faces, normals = body.skin
    j = body.joints
    wrist_planes, sleeve_axes = [], []
    for s in ("l", "r"):
        axis = mo.normalize(mo.sub(j[s + "-hand"], j[s + "-elbow"]))
        cuff = mo.sub(j[s + "-hand"], mo.mul(axis, 0.03))
        wrist_planes.append(clothing.plane(cuff, mo.mul(axis, -1.0)))
        sleeve_axes.append((s, j[s + "-shoulder"], mo.normalize(mo.sub(j[s + "-hand"], j[s + "-shoulder"])), cuff))
    neckline = neck_field(body, 0.072, 0.012, 0.080)

    neck = body.landmarks.neck
    shoulder_x = body.j("l-shoulder")[0]

    def visible(p):
        """> 0 where the shirt can show: collar, the laced V, the sleeves (the rest is under leather)."""
        collar = p[2] - (neck[2] - 0.16)
        v_area = min(0.07 - abs(p[0]), p[2] - 1.27, -0.02 - p[1])
        sleeve = abs(p[0]) - (shoulder_x - 0.05)
        return max(collar, v_area, sleeve)

    def keep(p):
        return min(p[2] - 0.95, neckline(p), wrist_planes[0](p), wrist_planes[1](p), visible(p))

    def offset(p, n):
        d = 0.007
        warp = mo.fbm(mo.mul(p, 7), 2, 13) - 0.5
        patchy = mo.smoothstep(0.35, 0.7, mo.fbm(mo.mul(p, 5), 2, 17))
        for s, shoulder, axis, cuff in sleeve_axes:
            if (p[0] > 0) != (s == "l"):
                continue
            along, angle = clothing.ring_coordinates(p, shoulder, axis)
            in_sleeve = mo.smoothstep(0.06, 0.14, along)
            if in_sleeve <= 0.0:
                continue
            to_cuff = mo.dot(mo.sub(cuff, p), axis)
            sag = max(0.0, -n[2]) * 0.012
            spiral = along + 0.014 * math.sin(angle + 6 * warp) + 0.02 * warp
            bunch = mo.smoothstep(0.24, 0.03, to_cuff) * (0.4 + 0.6 * patchy) * clothing.folds(spiral, 0.034, 1.5)
            elbow = math.exp(-((along - 0.24) / 0.06) ** 2) * patchy * clothing.folds(spiral * 1.1, 0.028, 1.5)
            gather = mo.smoothstep(0.04, 0.0, to_cuff)
            d += in_sleeve * (0.008 + sag + 0.012 * bunch + 0.007 * elbow - 0.012 * gather)
        # A little fullness at the collar so the linen stands proud of the skin.
        d += 0.003 * mo.smoothstep(1.42, 1.5, p[2])
        d += 0.0015 * (mo.fbm(mo.mul(p, 18), 3, 7) - 0.5)
        return max(d, 0.004)

    mesh = clothing.grow(*clothing.select_patch(positions, faces, normals, keep), offset,
                         subdivisions=1, relax=8, hem=0.0, keep_out=0.7)
    piece = piece_from("chest__undershirt", mesh, gl.mat("linen", LINEN, 0.92))
    gl.compute_edges(piece)
    # Cuff hems and the collar band are sewn: stitch rows 6 mm in from the edge (the
    # shader draws edge stitching from piece.edge), no extra seams.
    gl.compute_shading(piece, wear_scale=0.3, tint=0.5, seed=1)
    gl.add_hem(piece, 0.003)
    return piece


# ---------------------------------------------------------------- jerkin
def jerkin(body):
    positions, faces, normals = body.skin
    neck = body.landmarks.neck
    neckline = neck_field(body, 0.095, 0.03, 0.098)
    v_bottom, v_top = 1.315, neck[2] - 0.095
    shoulder_x = body.j("l-shoulder")[0] - 0.004

    def armhole(p):
        """Sleeveless: a vertical cut at the shoulder joint, and nothing on the arm below it."""
        if p[2] < 1.42 and body.region_of(p) != "trunk":
            return -0.01
        return shoulder_x - abs(p[0])

    def v_opening(p):
        """> 0 outside the laced V at the chest."""
        if p[1] > -0.03:
            return 1.0
        half_width = 0.006 + 0.026 * mo.smoothstep(v_bottom, v_top, p[2])
        if p[2] < v_bottom:
            return 1.0
        return abs(p[0]) - half_width

    def keep(p):
        return min(p[2] - JERKIN_HEM, neckline(p), armhole(p), v_opening(p))

    seams = jerkin_seams(body)

    def offset(p, n):
        d = 0.021
        # Panels puff a little between seams; seams themselves pull in.
        seam_distance = min(abs(f(p)) for f, _ in seams)
        d += 0.0025 * mo.smoothstep(0.004, 0.03, seam_distance) - 0.0018 * math.exp(-(seam_distance / 0.005) ** 2)
        # Leather gathers above the belt in a few broad, soft folds (flanks and small of the back).
        above_belt = mo.smoothstep(1.13, 1.04, p[2]) * mo.smoothstep(JERKIN_HEM, 1.03, p[2])
        warp = mo.fbm(mo.mul(p, 6), 2, 41) - 0.5
        flank = mo.smoothstep(0.04, 0.12, abs(p[0])) * 0.7 + 0.3
        d += above_belt * flank * (0.004 + 0.006 * clothing.folds(p[2] + 0.025 * warp + 0.01 * math.sin(7 * p[0]), 0.045, 1.6))
        # Diagonal stress creases from the armpits toward the waist.
        armpit = math.exp(-((abs(p[0]) - 0.14) / 0.05) ** 2) * math.exp(-((p[2] - 1.28) / 0.08) ** 2)
        d += 0.004 * armpit * clothing.folds(p[2] + 0.55 * abs(p[0]) + 0.02 * warp, 0.04)
        d += 0.0012 * (mo.fbm(mo.mul(p, 14), 3, 9) - 0.5)
        return d

    mesh = clothing.grow(*clothing.select_patch(positions, faces, normals, keep), offset,
                         subdivisions=1, relax=12, relax_factor=0.5, hem=0.0, keep_out=0.8)
    piece = piece_from("chest__jerkin", mesh, gl.mat("leather", LEATHER, 0.55))
    gl.compute_edges(piece)
    gl.compute_seams(piece, seams)

    def occlusion(p):
        under_belt = mo.smoothstep(BELT_HIGH + 0.02, BELT_HIGH, p[2]) * 0.35
        under_collar = mo.smoothstep(neck[2] - 0.06, neck[2] - 0.08, p[2])
        return (1.0 - under_belt) * (1.0 - 0.0 * under_collar)

    gl.compute_shading(piece, occlusion, tint=0.5, seed=2)
    gl.add_hem(piece, 0.004)
    return piece


def jerkin_seams(body):
    """Sewn seams of the jerkin: (signed distance, along) functions in Sculta space."""
    far = lambda p: 1.0
    neck = body.landmarks.neck

    def centre_back(p):
        return p[0] if p[1] > 0.0 and p[2] < 1.36 else 1.0

    def centre_front(p):
        return p[0] if p[1] < -0.03 and p[2] < 1.31 else 1.0

    def side(p):
        return (p[1] + 0.005) if abs(p[0]) > 0.09 and p[2] < 1.33 else 1.0

    def princess(p):
        if p[1] > -0.02:
            return 1.0
        x_seam = 0.085 - 0.012 * mo.smoothstep(1.3, 1.1, p[2]) + 0.02 * mo.smoothstep(1.32, 1.46, p[2])
        return abs(p[0]) - x_seam

    def back_yoke(p):
        if p[1] < 0.0:
            return 1.0
        return p[2] - (1.36 + 0.025 * math.cos(p[0] * 12.0))

    def shoulder(p):
        return (p[1] - 0.0) if p[2] > 1.38 and abs(p[0]) > 0.07 else 1.0

    along_z = lambda p: p[2]
    along_x = lambda p: p[0]
    del far, neck
    return [(centre_back, along_z), (centre_front, along_z), (side, along_z), (princess, along_z),
            (back_yoke, along_x), (shoulder, along_x)]


def collar(body, jerkin_piece):
    """Standing leather collar on the jerkin's neckline, open at the front V."""
    neck = body.landmarks.neck
    centre = (0.0, neck[1] + 0.01)
    loop_points = [p for p in jerkin_piece.positions[:] if p[2] > neck[2] - 0.12]
    # Neckline = the jerkin's top edge: highest jerkin point per angle around the neck.
    count = 44
    start, end = math.radians(-73.0), math.radians(253.0)  # angles from +X, front gap at -90 deg
    by_angle = {}
    for i, p in enumerate(jerkin_piece.positions):
        if jerkin_piece.edge[i][0] > 0.002 or p[2] < neck[2] - 0.13:
            continue
        angle = math.atan2(p[1] - centre[1], p[0] - centre[0])
        if angle < -math.pi / 2:
            angle += 2 * math.pi
        k = round((angle - start) / (end - start) * (count - 1))
        if 0 <= k < count:
            best = by_angle.get(k)
            if best is None or p[2] > best[2]:
                by_angle[k] = p
    del loop_points
    base = []
    for k in range(count):
        if k in by_angle:
            base.append(by_angle[k])
        else:
            base.append(None)
    # Fill gaps by interpolation.
    known = [k for k in range(count) if base[k] is not None]
    for k in range(count):
        if base[k] is None:
            lower = max([q for q in known if q < k], default=known[0])
            upper = min([q for q in known if q > k], default=known[-1])
            t = 0.0 if upper == lower else (k - lower) / (upper - lower)
            base[k] = mo.lerp(base[lower], base[upper], t)
    # Smooth the base ring.
    for _ in range(3):
        base = [base[0]] + [mo.lerp(base[k], mo.centroid([base[k - 1], base[k + 1]]), 0.5) for k in range(1, count - 1)] + [base[-1]]
    rows = []
    heights = [-0.006, 0.0, 0.012, 0.022, 0.026]
    for h in heights:
        row = []
        for p in base:
            radial = mo.normalize((p[0] - centre[0], p[1] - centre[1], 0.0))
            out = 0.004 + 0.003 * (h / 0.026) - 0.0015 * max(0.0, h - 0.02) / 0.006
            row.append(mo.add(p, (radial[0] * out, radial[1] * out, h)))
        rows.append(row)
    positions = [p for row in rows for p in row]
    faces = gl.grid_faces(len(rows), count)
    faces = clothing.orient_outward(positions, faces, lambda p: (centre[0], centre[1], p[2]))
    piece = gl.Piece("chest__collar", positions, faces, gl.mat("leather", LEATHER, 0.55))
    gl.compute_edges(piece)
    gl.compute_shading(piece, tint=0.45, seed=3)
    gl.add_hem(piece, 0.004)
    return piece


def shoulder_caps(body):
    """Two overlapping leather lames per shoulder (upper lame over the lower one)."""
    positions, faces, normals = body.skin
    pieces = []
    for side in ("l", "r"):
        sign = 1.0 if side == "l" else -1.0
        for lame, (start, stop, extra) in enumerate(((-0.01, 0.075, 0.009), (0.055, 0.125, 0.0))):
            begin = arm_plane(body, side, start)
            finish = arm_plane(body, side, stop)
            j = body.joints
            axis = mo.normalize(mo.sub(j[side + "-elbow"], j[side + "-shoulder"]))

            def keep(p, begin=begin, finish=finish, sign=sign, axis=axis, side=side):
                if p[0] * sign < 0.1:
                    return -1.0
                # Covers the top and outside of the arm only (not the armpit).
                along, angle = clothing.ring_coordinates(p, j[side + "-shoulder"], axis)
                up = mo.normalize(mo.sub((0.0, 0.0, 1.0), mo.mul(axis, axis[2])))
                rel = mo.sub(p, mo.add(j[side + "-shoulder"], mo.mul(axis, along)))
                height = mo.dot(mo.normalize(rel), up)
                return min(-begin(p), finish(p), height + 0.25)

            def offset(p, n, extra=extra):
                return 0.032 + extra + 0.001 * (mo.fbm(mo.mul(p, 12), 2, 5) - 0.5)

            mesh = clothing.grow(*clothing.select_patch(positions, faces, normals, keep), offset,
                                 subdivisions=1, relax=6, relax_factor=0.5, hem=0.0, keep_out=0.85)
            piece = piece_from("chest__cap_%s%d" % (side, lame), mesh, gl.mat("leather", LEATHER, 0.55))
            gl.compute_edges(piece)
            gl.compute_shading(piece, tint=0.42 + 0.06 * lame, seed=4 + lame)
            gl.add_hem(piece, 0.004)
            pieces.append(piece)
    return pieces


# ---------------------------------------------------------------- belt
def outer_radius(pieces, z_low, z_high, centre, count=96):
    """Per-angle max radius of the given pieces' vertices in a height band (smoothed)."""
    radii = [0.0] * count
    for piece in pieces:
        for p in piece.positions:
            if z_low <= p[2] <= z_high:
                angle = math.atan2(p[1] - centre[1], p[0] - centre[0])
                k = int(round((angle % (2 * math.pi)) / (2 * math.pi) * count)) % count
                radii[k] = max(radii[k], math.hypot(p[0] - centre[0], p[1] - centre[1]))
    for _ in range(4):
        radii = [max(radii[k], (radii[k - 1] + radii[(k + 1) % count]) / 2) for k in range(count)]
        radii = [(radii[k - 1] + 2 * radii[k] + radii[(k + 1) % count]) / 4 for k in range(count)]
    return radii


def belt(under, centre):
    count = 96
    radii = outer_radius(under, BELT_LOW - 0.01, BELT_HIGH + 0.01, centre, count)
    heights = [BELT_LOW, BELT_LOW + 0.004, BELT_HIGH - 0.004, BELT_HIGH]
    rows = []
    for h in heights:
        edge = h in (BELT_LOW, BELT_HIGH)
        row = []
        for k in range(count):
            angle = 2 * math.pi * k / count
            r = radii[k] + 0.004 + (0.0 if edge else 0.0015)
            row.append((centre[0] + r * math.cos(angle), centre[1] + r * math.sin(angle), h))
        rows.append(row)
    positions = [p for row in rows for p in row]
    faces = gl.grid_faces(len(rows), count, closed=True)
    faces = clothing.orient_outward(positions, faces, lambda p: (centre[0], centre[1], p[2]))
    piece = gl.Piece("chest__belt", positions, faces, gl.mat("belt", DARK_LEATHER, 0.5))
    gl.compute_edges(piece)
    gl.compute_shading(piece, tint=0.5, seed=6, wear_scale=1.3)
    gl.add_hem(piece, 0.005)
    return piece, radii


# ---------------------------------------------------------------- skirt tabs
def tab_centres():
    """Tab centre angles (degrees from the front, positive toward the wearer's left)."""
    return [-150.0, -90.0, -30.0, 30.0, 90.0, 150.0]


def front_angle_to_xy(angle_deg):
    """Direction for an angle measured from the front (-Y) toward the left (+X)."""
    a = math.radians(angle_deg)
    return (math.sin(a), -math.cos(a))


def skirt_tabs(body, garment, centre):
    """Six leather tabs hanging from under the belt, each on its own spring chain."""
    hulls = {}
    z_samples = [TAB_BOTTOM + (TAB_TOP - TAB_BOTTOM) * k / 14 for k in range(15)]
    for z in z_samples:
        points = clothing.plane_section(body.positions, body.faces, 2, z, lambda p: body.region_of(p) == "trunk")
        hulls[z] = clothing.convex_hull_2d([(p[0], p[1]) for p in points])
    pieces = []
    columns, rows = 17, 22
    for index, centre_deg in enumerate(tab_centres()):
        outer = index in (0, 2, 3, 5)  # front and back tabs lie over the side tabs
        layer = 0.011 if outer else 0.0
        half = TAB_WIDTH_DEG / 2
        # Profile per column: radius needed at each height (hull + trousers + clearance),
        # then a straight (stiff leather) line from the top that clears all of them.
        column_profiles = []
        for c in range(columns):
            s = c / (columns - 1) * 2 - 1
            angle = centre_deg + s * half
            direction = front_angle_to_xy(angle)
            polar = math.atan2(direction[1], direction[0])
            needed = []
            for z in z_samples:
                r = gl.ray_hull_radius(hulls[z], centre, polar)
                needed.append((z, r + 0.034 + layer))
            top_r = needed[-1][1]
            slope = 0.0
            for z, r in needed[:-1]:
                slope = max(slope, (r - top_r) / (TAB_TOP - z))
            slope = max(slope, 0.10) + 0.03  # a slight A-line flare
            column_profiles.append((direction, top_r, slope))
        positions = []
        for r_index in range(rows):
            t = r_index / (rows - 1)
            for c in range(columns):
                s = c / (columns - 1) * 2 - 1
                direction, top_r, slope = column_profiles[c]
                # Rounded bottom corners.
                corner = max(0.0, abs(s) - 0.62) / 0.38
                bottom = TAB_BOTTOM + 0.035 * (1 - math.sqrt(max(0.0, 1 - corner * corner)))
                z = TAB_TOP + (bottom - TAB_TOP) * t
                drop = TAB_TOP - z
                cup = 0.004 * (1 - s * s)  # slight cupping: the middle bulges out
                wave = 0.002 * math.sin(3.0 * s + index) * t
                r = top_r + slope * drop + cup + wave
                positions.append((centre[0] + direction[0] * r, centre[1] + direction[1] * r, z))
        faces = gl.grid_faces(rows, columns)
        faces = clothing.orient_outward(positions, faces, lambda p: (centre[0], centre[1], p[2]))
        name = "chest__tab%d" % index
        piece = gl.Piece(name, positions, faces, gl.mat("leather", LEATHER, 0.55))
        # Rig: two-bone chain down the tab's middle, slightly inside the leather.
        mid = column_profiles[columns // 2]
        direction, top_r, slope = mid
        z_mid = TAB_TOP + (TAB_BOTTOM - TAB_TOP) * 0.5

        def axis_point(z, inset=0.012):
            r = top_r + slope * (TAB_TOP - z) - inset
            return (centre[0] + direction[0] * r, centre[1] + direction[1] * r, z)

        bone1, bone2 = "Tab%d_1" % index, "Tab%d_2" % index
        garment.add_bone(bone1, "Hips", axis_point(TAB_TOP), axis_point(z_mid))
        garment.add_bone(bone2, bone1, axis_point(z_mid), axis_point(TAB_BOTTOM))
        if centre_deg not in (-30.0, 30.0):
            # Garments worn over the tunic (a cape) slide over the side and back tabs.
            for bone, top, bottom in ((bone1, TAB_TOP - 0.06, z_mid), (bone2, z_mid, TAB_BOTTOM + 0.02)):
                garment.layer_colliders.append(gl.capsule("tab%d_%s" % (index, bone[-1]), bone,
                                                          axis_point(top, 0.0), axis_point(bottom, 0.0), 0.04))
        garment.chains.append({"root": bone1, "end": bone2, "end_length": (TAB_TOP - TAB_BOTTOM) * 0.5,
                               "radius": 0.015, "stiffness": 9.0, "drag": 0.3, "gravity": 0.5,
                               "colliders": ["thigh_l", "thigh_r", "hips"]})
        # Where tabs overlap, each edge partly follows the neighbouring tab's chain so
        # overlapping leather moves together instead of poking through.
        count = len(tab_centres())
        for i, p in enumerate(positions):
            t = (TAB_TOP - p[2]) / (TAB_TOP - TAB_BOTTOM)
            s = (i % columns) / (columns - 1) * 2 - 1
            on_chain = mo.smoothstep(0.0, 0.1, t)
            lower = mo.smoothstep(0.35, 0.65, t)
            neighbour = (index - 1) % count if s < 0 else (index + 1) % count
            shared = 0.5 * mo.smoothstep(0.72, 1.0, abs(s))
            weights = {"Hips": 1.0 - on_chain}
            for tab, share in ((index, 1.0 - shared), (neighbour, shared)):
                weights["Tab%d_1" % tab] = weights.get("Tab%d_1" % tab, 0.0) + on_chain * (1 - lower) * share
                weights["Tab%d_2" % tab] = weights.get("Tab%d_2" % tab, 0.0) + on_chain * lower * share
            piece.rig[i] = {k: w for k, w in weights.items() if w > 1e-4}
        gl.compute_edges(piece)
        # Decorative stitched channel down the middle of each tab.
        tab_direction = front_angle_to_xy(centre_deg)
        tangent = (-tab_direction[1], tab_direction[0], 0.0)
        middle = (centre[0], centre[1], 0.0)
        gl.compute_seams(piece, [(lambda p, t=tangent, m=middle: mo.dot(mo.sub((p[0], p[1], 0.0), m), t)
                                  if p[2] < BELT_LOW - 0.03 else 1.0, lambda p: p[2])])

        def occlusion(p, outer=outer):
            under_belt = mo.smoothstep(BELT_LOW - 0.035, BELT_LOW, p[2]) * 0.45
            return (1.0 - under_belt) * (1.0 if outer else 0.85)

        gl.compute_shading(piece, occlusion, tint=0.35 + 0.06 * index, seed=10 + index)
        gl.add_hem(piece, 0.004)
        pieces.append(piece)
    return pieces


# ---------------------------------------------------------------- hardware (Sculta)
def surface_frame(pieces, target, prefer_outward=None):
    """Nearest vertex to `target` among pieces -> (position, outward normal)."""
    best = None
    for piece in pieces:
        normals = piece.normals()
        for i, p in enumerate(piece.positions):
            if piece.edge[i][0] == 0.0:
                continue  # hem band
            d = mo.length(mo.sub(p, target))
            if best is None or d < best[0]:
                best = (d, p, normals[i])
    _, p, n = best
    if prefer_outward is not None and mo.dot(n, prefer_outward) < 0:
        n = mo.mul(n, -1.0)
    return p, n


def hardware(garment, body, jerkin_piece, belt_piece, belt_radii, tabs, centre):
    lines = garment.sculta_lines
    iron = gl.mat("iron", IRON, 0.38, 0.9)
    brass = gl.mat("brass", BRASS, 0.35, 0.9)
    leather = gl.mat("belt", DARK_LEATHER, 0.5)
    belt_mid = (BELT_LOW + BELT_HIGH) / 2

    def belt_point(angle_deg, outward=0.0, z=belt_mid):
        direction = front_angle_to_xy(angle_deg)
        polar = math.atan2(direction[1], direction[0])
        k = int(round((polar % (2 * math.pi)) / (2 * math.pi) * len(belt_radii))) % len(belt_radii)
        r = belt_radii[k] + 0.006 + outward
        return (centre[0] + direction[0] * r, centre[1] + direction[1] * r, z), (direction[0], direction[1], 0.0)

    # Buckle: rounded rectangular iron frame with a centre bar and prong, just left of centre front.
    p, n = belt_point(4.0, 0.004)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("_buckle_frame = box(0.062, 0.064, 0.007) | cut(box(0.046, 0.048, 0.02)) | bevel(all, 0.0025, segs=2)")
    lines.append("_buckle_bar = cyl(0.0032, 0.058, axis=y, segs=12)")
    lines.append("_buckle_prong = cyl(0.0022, 0.03, axis=x, segs=10) | move(0.012, 0, 0.004)")
    lines.append("chest__buckle = _buckle_frame | add(_buckle_bar) | add(_buckle_prong) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(p), iron))
    # Leather keeper loop beside the buckle and the belt's free end (tongue) through it.
    p, n = belt_point(-12.0, 0.004)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("chest__keeper = box(0.014, 0.060, 0.006) | bevel(all, 0.002) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(p), leather))
    # Studs along the belt (brass domes), skipping the buckle area.
    studs = []
    for angle in range(30, 331, 20):
        if 345 > angle > 15:
            q, n = belt_point(angle if angle <= 180 else angle - 360, 0.0)
            studs.append((q, n))
    for k, (q, n) in enumerate(studs):
        rx, ry, rz = gl.frame_rotation(n, (0.0, 0.0, 1.0))
        lines.append("chest__stud%d = sphere(0.0055, segs=8, rings=4) | scale(1, 1, 0.55) | rot(%.3f, %.3f, %.3f) | move%s | smooth(80) | %s"
                     % (k, rx, ry, rz, gl.v3(q), brass))
    # Pouch on the right hip, hanging from the belt.
    q, n = belt_point(-44.0, 0.022, belt_mid - 0.07)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("_pouch_body = box(0.115, 0.125, 0.042) | bevel(all, 0.016, segs=4)")
    lines.append("_pouch_flap = box(0.121, 0.074, 0.005) | bevel(all, 0.002) | move(0, 0.03, 0.022) | rot(5, 0, 0)")
    lines.append("chest__pouch = _pouch_body | add(_pouch_flap) | rot(%.3f, %.3f, %.3f) | move%s | smooth(35) | %s"
                 % (rx, ry, rz, gl.v3(q), gl.mat("leather", LEATHER, 0.55)))
    toggle_point = mo.add(q, mo.add(mo.mul(n, 0.031), (0.0, 0.0, -0.012)))
    lines.append("chest__pouch_toggle = cyl(0.0045, 0.03, axis=x, segs=10) | bevel(all, 0.0015) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(toggle_point), gl.mat("bone", (0.78, 0.72, 0.6), 0.6)))
    strap_top, _ = belt_point(-44.0, 0.006, BELT_LOW + 0.004)
    lines.append("chest__pouch_strap = tube([%s, %s], r=0.004) | scale(1, 1, 1) | smooth(40) | %s"
                 % (gl.v3(strap_top), gl.v3(mo.add(q, mo.add(mo.mul(n, -0.01), (0.0, 0.0, 0.06)))), leather))

    # Rivets: two per skirt tab, just under the belt.
    rivet_index = 0
    for piece, angle in zip(tabs, tab_centres()):
        for side_offset in (-11.0, 11.0):
            direction = front_angle_to_xy(angle + side_offset)
            target = (centre[0] + direction[0] * 0.3, centre[1] + direction[1] * 0.3, BELT_LOW - 0.016)
            # Nearest tab vertex to a point far outside along this direction and height.
            best = min(range(len(piece.positions)), key=lambda i: (piece.positions[i][2] - target[2]) ** 2 * 4
                       + (math.atan2(piece.positions[i][1] - centre[1], piece.positions[i][0] - centre[0])
                          - math.atan2(direction[1], direction[0])) ** 2 * 0.02 + (0 if piece.edge[i][0] > 0 else 1))
            q = piece.positions[best]
            n = mo.normalize((q[0] - centre[0], q[1] - centre[1], 0.0))
            rx, ry, rz = gl.frame_rotation(n, (0.0, 0.0, 1.0))
            lines.append("chest__rivet%d = sphere(0.0042, segs=8, rings=4) | scale(1, 1, 0.5) | rot(%.3f, %.3f, %.3f) | move%s | smooth(80) | %s"
                         % (rivet_index, rx, ry, rz, gl.v3(mo.add(q, mo.mul(n, 0.0005))), iron))
            rivet_index += 1

    # Laced V: eyelets along both edges and a criss-cross lace with hanging ends.
    neck = body.landmarks.neck
    v_bottom, v_top = 1.315, neck[2] - 0.095
    eyelets = {"l": [], "r": []}
    count = 5
    for k in range(count):
        z = v_bottom + 0.012 + (v_top - v_bottom - 0.02) * k / (count - 1)
        half_width = 0.006 + 0.026 * mo.smoothstep(v_bottom, v_top, z) + 0.009
        for side, sign in (("l", 1.0), ("r", -1.0)):
            target = (sign * half_width, -0.3, z)
            best = min((p for p in jerkin_piece.positions if abs(p[2] - z) < 0.01 and p[0] * sign > 0 and p[1] < -0.05),
                       key=lambda p: abs(p[0] - target[0]))
            eyelets[side].append(best)
    jerkin_normals = None
    for side in ("l", "r"):
        for k, q in enumerate(eyelets[side]):
            n = (0.0, -1.0, 0.25)
            rx, ry, rz = gl.frame_rotation(n, (1.0, 0.0, 0.0))
            lines.append("chest__eyelet_%s%d = torus(0.0034, 0.0011, segs=10, rings=5) | rot(%.3f, %.3f, %.3f) | move%s | smooth(80) | %s"
                         % (side, k, rx, ry, rz, gl.v3(mo.add(q, (0.0, -0.0012, 0.0))), brass))
    del jerkin_normals
    lace = []
    for k in range(count):
        a = eyelets["l"][k] if k % 2 == 0 else eyelets["r"][k]
        b = eyelets["r"][k] if k % 2 == 0 else eyelets["l"][k]
        lace += [mo.add(a, (0.0, -0.002, 0.0)), mo.add(b, (0.0, -0.003, 0.0))]
    top_l, top_r = eyelets["l"][-1], eyelets["r"][-1]
    knot = ((top_l[0] + top_r[0]) / 2, min(top_l[1], top_r[1]) - 0.006, top_l[2] - 0.004)
    lace.append(knot)
    lines.append("chest__lace = tube([%s], r=0.0016) | smooth(60) | %s" % (",".join(gl.v3(p) for p in lace), leather))
    lines.append("chest__lace_knot = sphere(0.0045, segs=12) | move%s | smooth(80) | %s" % (gl.v3(knot), leather))
    for k, sway in enumerate((-1.0, 1.0)):
        tail = [knot, mo.add(knot, (0.004 * sway, -0.004, -0.03)), mo.add(knot, (0.009 * sway, -0.006, -0.06)),
                mo.add(knot, (0.011 * sway, -0.006, -0.075))]
        lines.append("chest__lace_end%d = tube([%s], r=0.0015) | smooth(60) | %s" % (k, ",".join(gl.v3(p) for p in tail), leather))


# ---------------------------------------------------------------- main
def main():
    body = gl.Body()
    garment = gl.Garment("leather_tunic", HERE)
    centre = (0.0, -0.02)
    shirt = garment.add(undershirt(body))
    jerkin_piece = garment.add(jerkin(body))
    garment.add(collar(body, jerkin_piece))
    for cap in shoulder_caps(body):
        garment.add(cap)
    tabs = [garment.add(t) for t in skirt_tabs(body, garment, centre)]
    belt_piece, belt_radii = belt([jerkin_piece, shirt] + tabs, centre)
    garment.add(belt_piece)
    hardware(garment, body, jerkin_piece, belt_piece, belt_radii, tabs, centre)
    garment.colliders = default_colliders(body)
    garment.write()
    garment.export(render=os.path.join(gl.ROOT, "screenshots", "player", "sculta_leather_tunic.png"))


def default_colliders(body):
    """Thigh capsules (the tabs' joints are pushed out of them) and the pelvis."""
    limbs = [c for c in gl.body_colliders(body, thigh=0.072) if c["name"].startswith("thigh")]
    pelvis = body.j("pelvis")
    return limbs + [gl.sphere("hips", "Hips", (0.0, pelvis[1] + 0.01, pelvis[2] - 0.01), 0.125)]


if __name__ == "__main__":
    main()
