#!/usr/bin/env python3
"""Leather tunic (CHEST slot) for the default player: run via tools/clothing/build.sh leather_tunic.

Layers, inside out (all fitted to the CC0 MakeHuman body, see garmentlib.Body):
  linen undershirt   tapered sleeves gathered into a stitched wristband, collar showing above the leather;
                     it runs at least SHIRT_OVERLAP under every edge of the jerkin, so no
                     gap opens between the layers
  leather jerkin     sleeveless (a 15th/16th c. jerkin worn over the shirt): stiff panels with
                     sewn seams (centre back, side, princess, back yoke, shoulder), a laced V
                     at the chest, standing collar, bound edges. Real armholes: an oval cut
                     around the arm root, from inside the shoulder point down to ARMHOLE_DROP
                     below the armpit, with the leather thinning to a bound edge that lies on
                     the shirt
  belt               wide belt with iron buckle, keeper, hanging tongue, studs and a pouch
  skirt tabs         six split tabs below the belt; each is a kinematic three-bone chain
                     (bones Tab<n>_1.._3) that GarmentDeflector rotates out of the thigh/knee
                     colliders every frame, so the legs lift the leather instead of passing
                     through it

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

BELT_LOW, BELT_HIGH = 1.098, 1.150
JERKIN_HEM = BELT_LOW - 0.003
TAB_TOP, TAB_BOTTOM = BELT_LOW + 0.021, 0.685
TAB_COUNT = 6
TAB_WIDTH_DEG = 63.0
TAB_BONES = 3
TAB_FOLLOW = {30: 0.24, 90: 0.10, 150: 0.0}  # share of the thigh's rotation, by |tab angle|

JERKIN_OFFSET = 0.019        # leather panels stand this far off the skin (over the shirt)
JERKIN_EDGE_OFFSET = 0.0125  # ... and come down to this at the armholes and the V, onto the shirt
EDGE_TAPER = 0.035           # distance from an edge over which the leather comes down
LEATHER_THICKNESS = 0.004
ARMHOLE_TOP_INSET = 0.022    # armhole top this far inside the shoulder joint (x)
ARMHOLE_DROP = 0.045         # armhole bottom this far below the armpit
SHIRT_OVERLAP = 0.05         # the shirt runs at least this far under the jerkin's edges
TAB_HINGE = BELT_LOW - 0.014  # the tabs swing about the belt's lower edge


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


def piece_from(name, mesh, material):
    positions, faces = mesh
    return gl.Piece(name, positions, faces, material)


# ---------------------------------------------------------------- linen undershirt
def undershirt(body, jerkin_piece):
    """Linen shirt: full sleeves with folds bunching at the cuff, a collar above the leather,
    and wherever the jerkin is open (armholes, V) plus SHIRT_OVERLAP under its edges. Deep
    under the leather it is left out (never seen, and it would only fight the jerkin)."""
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

    under_jerkin = jerkin_cover(jerkin_piece)

    def visible(p):
        """> 0 where the shirt can show or lies near an edge of the jerkin."""
        collar = p[2] - (neck[2] - 0.16)
        sleeve = abs(p[0]) - (shoulder_x + 0.01)
        return max(collar, sleeve, under_jerkin(p))

    def keep(p):
        # A waist cut across the entire A-pose also removes the lower sleeves.
        above_waist = max(p[2] - (BELT_HIGH + 0.005), abs(p[0]) - 0.32)
        return min(above_waist, neckline(p), wrist_planes[0](p), wrist_planes[1](p), visible(p))

    def offset(p, n):
        d = 0.007
        warp = mo.fbm(mo.mul(p, 7), 2, 13) - 0.5
        for s, shoulder, axis, cuff in sleeve_axes:
            if (p[0] > 0) != (s == "l"):
                continue
            along, angle = clothing.ring_coordinates(p, shoulder, axis)
            sleeve = mo.smoothstep(0.055, 0.125, along)
            if sleeve <= 0.0:
                continue
            # Ease across the depth of the arm. A downward offset in the
            # A-pose becomes inward bulging when the shoulder rotates to idle.
            to_cuff = mo.dot(mo.sub(cuff, p), axis)
            elbow = mo.length(mo.sub(j[s + "-elbow"], shoulder))
            bend = math.exp(-((along - elbow) / 0.061) ** 2)
            gather = math.exp(-((to_cuff - 0.081) / 0.043) ** 2)
            bias = along + 0.021 * math.cos(angle + 0.9) + 0.022 * warp
            pleat = clothing.folds(bias, 0.046, 1.7)
            tension = math.sin(6 * angle + 13 * along + 2.4 * warp)
            ease = 0.001 + 0.004 * n[1] ** 2 + 0.0017 * tension
            ease += (0.008 * bend + 0.009 * gather) * (pleat - 0.15)
            # A doubled band flattens the gathered folds at the wrist.
            band = mo.smoothstep(0.045, 0.032, to_cuff)
            d += sleeve * ((1.0 - band) * ease - 0.001 * band)
        # A little fullness at the collar so the linen stands proud of the skin.
        d += 0.003 * mo.smoothstep(1.42, 1.5, p[2])
        d += 0.0015 * (mo.fbm(mo.mul(p, 18), 3, 7) - 0.5)
        return max(d, 0.004)

    mesh = clothing.grow(*clothing.select_patch(positions, faces, normals, keep), offset,
                         subdivisions=1, relax=8, hem=0.0, keep_out=0.7)
    piece = piece_from("chest__undershirt", mesh, gl.mat("linen", LINEN, 0.92))
    # Restore fold peaks after relaxing the cloth. Keep the elbow centred
    # on the joint so the fitted sleeve bends with the underlying arm.
    normals = piece.normals()
    for i, p in enumerate(piece.positions):
        s, shoulder, axis, cuff = sleeve_axes[0 if p[0] > 0 else 1]
        along, angle = clothing.ring_coordinates(p, shoulder, axis)
        if along < 0.045 or abs(p[0]) < shoulder_x:
            continue
        to_cuff = mo.dot(mo.sub(cuff, p), axis)
        elbow = mo.length(mo.sub(j[s + "-elbow"], shoulder))
        band = math.exp(-((to_cuff - 0.036) / 0.006) ** 2)
        bend = math.exp(-((along - elbow) / 0.069) ** 2)
        gather = math.exp(-((to_cuff - 0.086) / 0.04) ** 2)
        bias = along + 0.019 * math.cos(angle + 0.9) + 0.006 * math.sin(3 * angle + 16 * along)
        ridge = clothing.folds(bias, 0.045, 1.8)
        relief = 0.003 * band + (bend + gather) * 0.005 * (ridge - 0.35)
        piece.positions[i] = mo.add(p, mo.mul(normals[i], relief))
        # Signed distance keeps the inset stitch lines continuous across
        # triangles straddling the join between sleeve and cuff.
        if to_cuff < 0.10:
            piece.seam[i] = (to_cuff - 0.036, angle * 0.038)
        if along > 0.14:
            side = "Left" if s == "l" else "Right"
            lower = mo.smoothstep(elbow - 0.067, elbow + 0.067, along)
            piece.rig[i] = {side + "UpperArm": 1.0 - lower, side + "LowerArm": lower}
    gl.compute_edges(piece)
    gl.compute_shading(piece, wear_scale=0.3, tint=0.5, seed=1)
    gl.add_hem(piece, 0.003)
    return piece


# ---------------------------------------------------------------- jerkin
def jerkin_cover(jerkin_piece):
    """Field over body points: > 0 unless the point is under the jerkin, further than
    SHIRT_OVERLAP from any of its edges."""
    cell = 0.03
    grid = {}
    for i, p in enumerate(jerkin_piece.positions):
        if jerkin_piece.edge[i][0] == 0.0 or p[2] < BELT_HIGH + 0.03:
            continue  # hem band; the bottom hem is under the belt, the shirt needn't reach it
        grid.setdefault(tuple(math.floor(c / cell) for c in p), []).append(i)

    def field(p):
        key = tuple(math.floor(c / cell) for c in p)
        best, best_d = None, 0.045
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for dz in (-1, 0, 1):
                    for i in grid.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                        d = mo.length(mo.sub(jerkin_piece.positions[i], p))
                        if d < best_d:
                            best, best_d = i, d
        if best is None:
            return 1.0
        return SHIRT_OVERLAP - jerkin_piece.edge[best][0]
    return field


def armpit_height(body):
    """Top of the trunk's side wall under the arm (the armpit)."""
    shoulder = body.j("l-shoulder")
    side = [p for p in body.positions if shoulder[0] - 0.06 < abs(p[0]) < shoulder[0] and abs(p[1] - shoulder[1]) < 0.05
            and body.region_of(p) == "trunk" and p[2] < shoulder[2]]
    return max(p[2] for p in side)


def armhole_field(body):
    """Signed distance-like field of the jerkin's armholes: > 0 on the jerkin, < 0 cut away.

    Each armhole is the side of a near-vertical plane through the armhole's top (on the
    shoulder, inside the shoulder point) and its bottom (below the armpit), above a rounded
    floor at the bottom's height: an oval around the arm root like a real pattern's scye.
    The arms themselves are always cut."""
    shoulder = body.j("l-shoulder")
    top = (shoulder[0] - ARMHOLE_TOP_INSET, shoulder[2] + 0.05)
    bottom = (shoulder[0] - 0.06, armpit_height(body) - ARMHOLE_DROP)
    # Plane normal in the x/z plane (pointing outward, slightly down), through bottom and top.
    dx, dz = top[0] - bottom[0], top[1] - bottom[1]
    length = math.hypot(dx, dz)
    nx, nz = dz / length, -dx / length
    rounding = 0.03

    def field(p):
        x = abs(p[0])
        outside_plane = (x - bottom[0]) * nx + (p[2] - bottom[1]) * nz
        above_floor = p[2] - bottom[1]
        # Smooth minimum: the cut is where both are positive, with a rounded bottom corner.
        cut = 0.5 * (outside_plane + above_floor - math.sqrt((outside_plane - above_floor) ** 2 + rounding ** 2))
        if p[2] < shoulder[2] - 0.04 and body.region_of(p) != "trunk":
            cut = max(cut, 0.01)  # the arm below the shoulder (A-pose)
        return -cut
    return field


def jerkin(body):
    positions, faces, normals = body.skin
    neck = body.landmarks.neck
    neckline = neck_field(body, 0.095, 0.03, 0.098)
    v_bottom, v_top = 1.315, neck[2] - 0.095
    armhole = armhole_field(body)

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
        # The leather comes down onto the shirt toward the armholes and the laced V (bound
        # edges lie on the linen instead of floating over it); the neckline less, under the collar.
        to_edge = min(armhole(p), v_opening(p) if p[1] < -0.03 and p[2] > v_bottom - 0.04 else 1.0)
        down = mo.smoothstep(EDGE_TAPER, 0.0, to_edge)
        down = max(down, 0.5 * mo.smoothstep(0.03, 0.0, neckline(p)))
        d = JERKIN_OFFSET + (JERKIN_EDGE_OFFSET - JERKIN_OFFSET) * down
        # Flare the lower hem over the waistband of the trousers.
        d += 0.018 * mo.smoothstep(BELT_HIGH, JERKIN_HEM, p[2])
        # Panels puff a little between seams; seams themselves pull in.
        seam_distance = min(abs(f(p)) for f, _ in seams)
        d += 0.0025 * mo.smoothstep(0.004, 0.03, seam_distance) - 0.0018 * math.exp(-(seam_distance / 0.005) ** 2)
        # Leather gathers above the belt in a few broad, soft folds (flanks and small of the back).
        above_belt = mo.smoothstep(BELT_HIGH + 0.1, BELT_HIGH, p[2]) * mo.smoothstep(BELT_LOW, BELT_HIGH, p[2])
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
    # Carry the panel side through interpolation. Taking absolute values
    # only at the fragment avoids broken princess seams on coarse triangles.
    for i, p in enumerate(piece.positions):
        if p[1] < -0.005 and abs(p[0]) > princess_line(p[2]):
            distance, along = piece.seam[i]
            piece.seam[i] = (-distance, along)
    # Anchor the tucked hem to the belt and blend back to skin weights above it.
    for i, p in enumerate(piece.positions):
        if p[2] < BELT_HIGH + 0.05:
            piece.rig[i] = {"Hips": mo.smoothstep(BELT_HIGH + 0.05, BELT_HIGH, p[2])}

    def occlusion(p):
        under_belt = mo.smoothstep(BELT_HIGH + 0.02, BELT_HIGH, p[2]) * 0.35
        under_collar = mo.smoothstep(neck[2] - 0.06, neck[2] - 0.08, p[2])
        return (1.0 - under_belt) * (1.0 - 0.0 * under_collar)

    gl.compute_shading(piece, occlusion, tint=0.5, seed=2)
    gl.add_hem(piece, LEATHER_THICKNESS)
    return piece


def princess_line(z):
    """Horizontal location of the shaped front seam at a given height."""
    return 0.085 - 0.012 * mo.smoothstep(1.3, 1.1, z) + 0.02 * mo.smoothstep(1.32, 1.46, z)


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
        return abs(p[0]) - princess_line(p[2])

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
            r = radii[k] + 0.004 + 0.008 * abs(math.sin(angle)) + (0.0 if edge else 0.0015)
            row.append((centre[0] + r * math.cos(angle), centre[1] + r * math.sin(angle), h))
        rows.append(row)
    positions = [p for row in rows for p in row]
    faces = gl.grid_faces(len(rows), count, closed=True)
    faces = clothing.orient_outward(positions, faces, lambda p: (centre[0], centre[1], p[2]))
    piece = gl.Piece("chest__belt", positions, faces, gl.mat("belt", DARK_LEATHER, 0.5))
    # Keep the belt rigid about the pelvis as the knees rise.
    piece.rig = [{"Hips": 1.0} for _ in positions]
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
    """Six leather tabs hanging from under the belt, each on its own kinematic chain."""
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
        half = 32.0 if abs(centre_deg) == 90 else TAB_WIDTH_DEG / 2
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
                needed.append((z, r + 0.017 + layer + 0.025 * abs(direction[1])))
            top_r = needed[-1][1]
            slope = 0.0
            for z, r in needed[:-1]:
                slope = max(slope, (r - top_r) / (TAB_TOP - z))
            slope = min(0.255, max(slope, 0.10) + 0.03)  # a slight A-line flare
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
                # Shape the upper hip independently from the flare at the hem.
                hip = mo.smoothstep(0.0, 0.10, drop) * mo.smoothstep(0.25, 0.12, drop)
                r += hip * (0.022 if direction[1] > 0 else 0.026)
                r += 0.006 * abs(direction[0]) ** 4 * mo.smoothstep(0.12, 0.22, drop)
                # Round the crease above the thigh where it meets the belt.
                # Reserve extra depth at the front corner for the raised leg.
                allowance = 0.0
                if abs(centre_deg) == 30:
                    allowance = (0.024 * mo.smoothstep(0.02, 0.04, drop) * mo.smoothstep(0.09, 0.055, drop)
                                 * mo.smoothstep(0.3, 0.6, abs(direction[0])))
                    r += 0.047 * mo.smoothstep(0.01, 0.04, drop) * mo.smoothstep(0.11, 0.06, drop) * abs(direction[0])
                elif abs(centre_deg) == 150:
                    r -= 0.018 * mo.smoothstep(0.08, 0.26, drop)
                    r += 0.007 * mo.smoothstep(0.0, 0.06, drop) * mo.smoothstep(0.14, 0.08, drop)
                else:
                    r -= 0.014 * mo.smoothstep(0.19, 0.28, drop) * (1.0 - abs(s))
                    # Extra room at the forward corners crossing the outer thighs.
                    r += 0.009 * mo.smoothstep(0.06, 0.13, drop) * mo.smoothstep(0.31, 0.23, drop) * mo.smoothstep(0.5, 0.86, abs(s))
                positions.append((centre[0] + direction[0] * r, centre[1] + direction[1] * r - allowance, z))
        faces = gl.grid_faces(rows, columns)
        faces = clothing.orient_outward(positions, faces, lambda p: (centre[0], centre[1], p[2]))
        name = "chest__tab%d" % index
        piece = gl.Piece(name, positions, faces, gl.mat("leather", LEATHER, 0.55))
        rig_tab(garment, piece, index, centre_deg, centre, column_profiles, columns, rows)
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


def tab_bone_names(index):
    return ["Tab%d_%d" % (index, b + 1) for b in range(TAB_BONES)]


def rig_tab(garment, piece, index, centre_deg, centre, column_profiles, columns, rows):
    """Kinematic chain of TAB_BONES bones down the tab's middle (slightly inside the leather).

    GarmentDeflector keeps sample points of the tab's inner surface (both edges, the middle
    and between, at the middle and the end of every bone) outside the leg colliders, so a
    raised thigh lifts the whole tab like stiff leather. Rows blend smoothly between bones;
    where tabs overlap, the edge partly follows the neighbouring tab so the layers move
    together."""
    direction, top_r, slope = column_profiles[columns // 2]
    names = tab_bone_names(index)
    joints_z = [TAB_HINGE + (TAB_BOTTOM - TAB_HINGE) * b / TAB_BONES for b in range(TAB_BONES + 1)]

    def axis_point(z, inset=0.012):
        r = top_r + slope * (TAB_TOP - z) - inset
        # Locate the front hinge in the leather plane so the inner corner
        # cannot rotate up through the belt when the thigh comes forward.
        forward = 0.038 if abs(centre_deg) == 30 else 0.0
        return (centre[0] + direction[0] * r, centre[1] + direction[1] * r - forward, z)

    for b in range(TAB_BONES):
        garment.add_bone(names[b], "Hips" if b == 0 else names[b - 1], axis_point(joints_z[b]), axis_point(joints_z[b + 1]))
    if centre_deg not in (-30.0, 30.0):
        # Garments worn over the tunic (a cape) slide over the side and back tabs.
        for b in range(TAB_BONES):
            top = max(joints_z[b], TAB_TOP - 0.06) if b == 0 else joints_z[b]
            bottom = joints_z[b + 1] + (0.02 if b == TAB_BONES - 1 else 0.0)
            garment.layer_colliders.append(gl.capsule("tab%d_%d" % (index, b + 1), names[b],
                                                      axis_point(top, 0.0), axis_point(bottom, 0.0), 0.04))

    # Side edges share motion with the adjoining panels. Keep contact probes
    # inside that seam so a single corner cannot lever the whole panel up.
    probes = (1, columns // 2, columns - 2) if abs(centre_deg) == 90 else (
        0, columns // 4, columns // 2, 3 * columns // 4, columns - 1)
    samples = []
    for b in range(TAB_BONES):
        points = []
        for fraction in ((0.5, 0.75, 1.0) if b == 0 else (0.5, 1.0)):
            z = joints_z[b] + (joints_z[b + 1] - joints_z[b]) * fraction
            row = min(rows - 1, round((TAB_TOP - z) / (TAB_TOP - TAB_BOTTOM) * (rows - 1)))
            for c in probes:
                p = piece.positions[row * columns + c]
                radial = column_profiles[c][0]
                inner = (p[0] - radial[0] * LEATHER_THICKNESS, p[1] - radial[1] * LEATHER_THICKNESS, p[2])
                points.append(list(gl.godot(inner)))
        samples.append(points)
    # Front panels lift mostly forward, with a small lateral swing over the outer thigh.
    if abs(centre_deg) == 30:
        direction = front_angle_to_xy(centre_deg * 0.22)
    garment.chains.append({
        "mode": "kinematic", "root": names[0], "end": names[-1], "bones": names,
        "end_length": (TAB_HINGE - TAB_BOTTOM) / TAB_BONES, "radius": 0.007,
        "stiffness": 25.0, "gravity": 0.72 if abs(centre_deg) == 30 else 0.28,
        "colliders": LEG_COLLIDERS, "samples": samples, "outward": list(gl.godot((direction[0], direction[1], 0.0))),
        # Front and side tabs swing with their thigh (lying on it when it is raised); the back
        # tabs only get pushed (a raised thigh moves away from them).
        "follow_bone": ("LeftUpperLeg" if centre_deg > 0 else "RightUpperLeg"),
        "follow": TAB_FOLLOW[abs(round(centre_deg))],
    })

    count = len(tab_centres())
    for i, p in enumerate(piece.positions):
        t = max(0.0, (TAB_HINGE - p[2]) / (TAB_HINGE - TAB_BOTTOM))
        s = (i % columns) / (columns - 1) * 2 - 1
        on_chain = mo.smoothstep(TAB_HINGE + 0.004, TAB_HINGE - 0.012, p[2])
        neighbour = (index - 1) % count if s < 0 else (index + 1) % count
        shared = 0.06 * mo.smoothstep(0.72, 1.0, abs(s))
        if abs(centre_deg) == 90:
            shared = 0.09 * mo.smoothstep(0.55, 1.0, abs(s))
        weights = {"Hips": 1.0 - on_chain}
        position = max(0.0, min(TAB_BONES - 1e-6, t * TAB_BONES))
        b = int(position)
        frac = position - b
        # Blend half a bone either side of each joint.
        if frac > 0.5 and b + 1 < TAB_BONES:
            pairs = ((b, 1.0 - 0.5 * mo.smoothstep(0.5, 1.0, frac)), (b + 1, 0.5 * mo.smoothstep(0.5, 1.0, frac)))
        elif frac <= 0.5 and b > 0:
            pairs = ((b, 1.0 - 0.5 * mo.smoothstep(0.5, 0.0, frac)), (b - 1, 0.5 * mo.smoothstep(0.5, 0.0, frac)))
        else:
            pairs = ((b, 1.0),)
        for tab, share in ((index, 1.0 - shared), (neighbour, shared)):
            for bone_index, w in pairs:
                bone = tab_bone_names(tab)[bone_index]
                weights[bone] = weights.get(bone, 0.0) + on_chain * share * w
        piece.rig[i] = {k: w for k, w in weights.items() if w > 1e-4}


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
    lace = gl.mat("lace", DARK_LEATHER, 0.5)  # thin cords: excluded from the clipping check
    belt_mid = (BELT_LOW + BELT_HIGH) / 2

    def belt_point(angle_deg, outward=0.0, z=belt_mid):
        direction = front_angle_to_xy(angle_deg)
        polar = math.atan2(direction[1], direction[0])
        k = int(round((polar % (2 * math.pi)) / (2 * math.pi) * len(belt_radii))) % len(belt_radii)
        r = belt_radii[k] + 0.006 + 0.008 * abs(direction[1]) + outward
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
    p, n = belt_point(-12.0, 0.004, belt_mid + 0.004)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("chest__keeper = box(0.014, 0.049, 0.006) | bevel(all, 0.002) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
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
    # Hang the pouch high on the right hip so a raised thigh clears its lower edge.
    q, n = belt_point(-30.0, 0.027, belt_mid + 0.013)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("_pouch_body = box(0.084, 0.067, 0.032) | bevel(all, 0.016, segs=4)")
    lines.append("_pouch_flap = box(0.090, 0.041, 0.005) | bevel(all, 0.002) | move(0, 0.013, 0.017) | rot(5, 0, 0)")
    lines.append("chest__pouch = _pouch_body | add(_pouch_flap) | rot(%.3f, %.3f, %.3f) | move%s | smooth(35) | %s"
                 % (rx, ry, rz, gl.v3(q), gl.mat("leather", LEATHER, 0.55)))
    # Folded tongue is cut from the same leather as the pouch flap.
    lines.append("chest__toggle_loop = box(0.010, 0.031, 0.006) | bevel(all, 0.002) | move(0, -0.003, 0.021) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(q), gl.mat("leather", LEATHER, 0.55)))
    for k, x in enumerate((-0.034, 0.034)):
        lines.append("chest__flap_pin%d = sphere(0.0035, segs=8, rings=4) | scale(1, 1, 0.65) | move(%.3f, 0.023, 0.020) | rot(%.3f, %.3f, %.3f) | move%s | smooth(80) | %s"
                     % (k, x, rx, ry, rz, gl.v3(q), brass))
    toggle_point = mo.add(q, mo.add(mo.mul(n, 0.026), (0.0, 0.0, -0.012)))
    lines.append("chest__pouch_toggle = cyl(0.0045, 0.03, axis=x, segs=10) | bevel(all, 0.0015) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(toggle_point), gl.mat("bone", (0.78, 0.72, 0.6), 0.6)))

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
    lace_path = []
    for k in range(count):
        a = eyelets["l"][k] if k % 2 == 0 else eyelets["r"][k]
        b = eyelets["r"][k] if k % 2 == 0 else eyelets["l"][k]
        lace_path += [mo.add(a, (0.0, -0.002, 0.0)), mo.add(b, (0.0, -0.003, 0.0))]
    top_l, top_r = eyelets["l"][-1], eyelets["r"][-1]
    knot = ((top_l[0] + top_r[0]) / 2, min(top_l[1], top_r[1]) - 0.006, top_l[2] - 0.004)
    lace_path.append(knot)
    lines.append("chest__lace = tube([%s], r=0.0016) | smooth(60) | %s" % (",".join(gl.v3(p) for p in lace_path), lace))
    lines.append("chest__lace_knot = sphere(0.0045, segs=12) | move%s | smooth(80) | %s" % (gl.v3(knot), lace))
    for k, sway in enumerate((-1.0, 1.0)):
        tail = [knot, mo.add(knot, (0.004 * sway, -0.004, -0.03)), mo.add(knot, (0.009 * sway, -0.006, -0.06)),
                mo.add(knot, (0.011 * sway, -0.006, -0.075))]
        lines.append("chest__lace_end%d = tube([%s], r=0.0015) | smooth(60) | %s" % (k, ",".join(gl.v3(p) for p in tail), lace))


# ---------------------------------------------------------------- main
def main():
    body = gl.Body()
    garment = gl.Garment("leather_tunic", HERE)
    centre = (0.0, -0.02)
    jerkin_piece = jerkin(body)
    garment.add(undershirt(body, jerkin_piece))
    garment.add(jerkin_piece)
    garment.add(collar(body, jerkin_piece))
    tabs = [garment.add(t) for t in skirt_tabs(body, garment, centre)]
    # Sleeves cross the waist plane in the bind pose and must not size the belt.
    belt_piece, belt_radii = belt([jerkin_piece] + tabs, centre)
    garment.add(belt_piece)
    hardware(garment, body, jerkin_piece, belt_piece, belt_radii, tabs, centre)
    garment.colliders = fit_colliders_to_rest(default_colliders(body), garment.chains)
    garment.write()
    garment.export(render=os.path.join(gl.ROOT, "screenshots", "player", "sculta_leather_tunic.png"))


THIGH_SPHERES = (0.12, 0.21, 0.30, 0.39)  # along hip -> knee
# Smaller spheres for the front of the thigh at the hip crease, which bulges forward when
# the thigh is raised: (along, forward shift, radius).
THIGH_FRONT_SPHERES = ((0.08, 0.06, 0.07), (0.2, 0.055, 0.08))


def leg_collider_names():
    names = []
    for side in ("l", "r"):
        names += ["thigh%d_%s" % (k, side) for k in range(len(THIGH_SPHERES))]
        names += ["thigh_front%d_%s" % (k, side) for k in range(len(THIGH_FRONT_SPHERES))]
        names += ["outer_thigh_" + side, "thigh_lower_" + side, "knee_" + side, "shin_" + side]
    return names


LEG_COLLIDERS = leg_collider_names()


def fit_colliders_to_rest(colliders, chains):
    """Shrinks colliders that reach a tab's samples in the rest pose (the round shapes
    overshoot the thigh near the hip), so the tabs hang untouched until a leg moves."""
    by_name = {c["name"]: c for c in colliders}
    for chain in chains:
        for points in chain.get("samples", []):
            for point in points:
                for name in chain["colliders"]:
                    collider = by_name[name]
                    centre, axis = collider["centre"], collider["axis"]
                    half = max(collider["height"] / 2 - collider["radius"], 0.0)
                    a = [centre[k] - axis[k] * half for k in range(3)]
                    b = [centre[k] + axis[k] * half for k in range(3)]
                    clearance = mo.segment_distance(point, a, b) - chain["radius"] - 0.002
                    if clearance < collider["radius"]:
                        if collider["height"] > 0.0:
                            collider["height"] -= 2 * (collider["radius"] - clearance)
                        collider["radius"] = clearance
    for collider in colliders:
        print("collider %-14s radius %.3f" % (collider["name"], collider["radius"]))
    return colliders


def default_colliders(body):
    """Envelopes of the trouser legs the tabs are kept out of (fitted to the body plus the
    trousers' ~1.5 cm, measured per thigh section): spheres down the upper thigh (each
    shrunk on its own where it would touch a tab at rest, near the hip), a capsule for the
    lower thigh, the knee and the top of the boot shaft. The thigh's cross-section centre
    lies ahead of the hip-knee line, so they are shifted forward."""
    j = body.joints
    colliders = []
    for side, prefix, sign in (("l", "Left", 1.0), ("r", "Right", -1.0)):
        hip = (sign * gl.HIP_JOINT_HALF_WIDTH, j[side + "-upper-leg"][1], gl.HIP_JOINT_HEIGHT)
        knee = j[side + "-knee"]

        def along(t, forward, outward=0.0):
            p = mo.lerp(hip, knee, t)
            return (p[0] + sign * outward, p[1] - forward, p[2])

        for k, t in enumerate(THIGH_SPHERES):
            colliders.append(gl.sphere("thigh%d_%s" % (k, side), prefix + "UpperLeg", along(t, 0.024, 0.004), 0.112))
        for k, (t, forward, radius) in enumerate(THIGH_FRONT_SPHERES):
            colliders.append(gl.sphere("thigh_front%d_%s" % (k, side), prefix + "UpperLeg", along(t, forward), radius))
        # The outer quadriceps protrudes past the central spheres when crouching.
        colliders.append(gl.capsule("outer_thigh_" + side, prefix + "UpperLeg",
                                    along(0.11, 0.058, 0.042), along(0.53, 0.05, 0.044), 0.072))
        colliders.append(gl.capsule("thigh_lower_" + side, prefix + "UpperLeg", along(0.5, 0.024, 0.002), along(0.86, 0.008), 0.1))
        colliders.append(gl.sphere("knee_" + side, prefix + "LowerLeg", along(1.0, 0.004), 0.08))
        # The boot shaft below the knee (it rises to the tabs when the knee comes up).
        shin_end = mo.lerp(knee, j[side + "-ankle"], 0.3)
        colliders.append(gl.capsule("shin_" + side, prefix + "LowerLeg", mo.lerp(knee, j[side + "-ankle"], 0.08), shin_end, 0.072))
    return colliders


if __name__ == "__main__":
    main()
