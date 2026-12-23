#!/usr/bin/env python3
"""Belted wool tunic for the default player. Keep the original leather_tunic equipment ID.

Run tools/clothing/build.sh leather_tunic. Sculta space is metres, Z up, front -Y.
The wool chart uses metres from the embroidered edge and along it. See tunic_weave.py.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))

import garmentlib as gl  # noqa: E402
from garmentlib import mo, clothing  # noqa: E402


WOOL = gl.mat("twill", (0.24, 0.29, 0.34), 0.89)
DARK_LEATHER = (0.285, 0.175, 0.105)
LINEN = (0.74, 0.68, 0.56)
BRASS = (0.74, 0.53, 0.26)
BELT_LOW, BELT_HIGH = 1.092, 1.127
TAB_TOP, TAB_BOTTOM = BELT_LOW + 0.022, 0.565
TAB_BONES = 3
TAB_FOLLOW = {30: 0.24, 90: 0.10, 150: 0.0}
CLOTH_THICKNESS = 0.003
TAB_HINGE = BELT_LOW - 0.014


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


def bodice(body):
    """One continuous shoulder, sleeve and torso shell gathered above the belt."""
    positions, faces, normals = body.skin
    j = body.joints
    wrist_planes, sleeve_axes = [], []
    for s in ("l", "r"):
        axis = mo.normalize(mo.sub(j[s + "-hand"], j[s + "-elbow"]))
        cuff = mo.sub(j[s + "-hand"], mo.mul(axis, 0.03))
        wrist_planes.append(clothing.plane(cuff, mo.mul(axis, -1.0)))
        sleeve_axes.append((s, j[s + "-shoulder"], mo.normalize(mo.sub(j[s + "-hand"], j[s + "-shoulder"])), cuff))
    neckline = neck_field(body, 0.065, 0.012, 0.074)

    shoulder_x = body.j("l-shoulder")[0]

    def keep(p):
        # A waist cut across the entire A-pose also removes the lower sleeves.
        above_waist = max(p[2] - (BELT_LOW + 0.007), abs(p[0]) - 0.32)
        return min(above_waist, neckline(p), wrist_planes[0](p), wrist_planes[1](p))

    def offset(p, n):
        d = 0.012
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
            ease += (0.014 * bend + 0.014 * gather) * (pleat - 0.15)
            # A doubled band flattens the gathered folds at the wrist.
            band = mo.smoothstep(0.045, 0.032, to_cuff)
            d += sleeve * ((1.0 - band) * ease - 0.002 * band)

        d += 0.003 * mo.smoothstep(1.42, 1.5, p[2])
        d += 0.0015 * (mo.fbm(mo.mul(p, 18), 3, 7) - 0.5)
        pit = math.exp(-((abs(p[0])-.217)/.055)**2 - ((p[2]-1.35)/.062)**2)
        return max(d*(1-.75*pit), .003)


    mesh = clothing.grow(*clothing.select_patch(positions, faces, normals, keep), offset,
                         subdivisions=1, relax=7, hem=0.0, keep_out=0.7)
    piece = gl.Piece("chest__tunic", *mesh, WOOL)
    normals = piece.normals()
    for i, p in enumerate(piece.positions):
        x, y, z = p
        s, shoulder, axis, cuff = sleeve_axes[0 if x > 0 else 1]
        along, angle = clothing.ring_coordinates(p, shoulder, axis)
        if along < 0.045 or abs(x) < shoulder_x:
            # Ease under the arms. Short diagonal compression folds cross the
            # longer pleats pulled down into the waist.
            h = z - BELT_HIGH
            a = math.atan2(x, -.02 - y)
            phase = 16*a + 2*math.sin(5*a) + 8*h
            drape = .5*math.cos(phase) + .3*math.sin(21*a-15*h) + .2*math.cos(31*a+19*h)
            roll = math.cos(109*h + 1.8*math.sin(5*a) + 11*x)
            puff = math.exp(-((h-.035)/.061)**2)
            ease = mo.smoothstep(-.006, .019, h)*mo.smoothstep(.35, .15, h)
            relief = ease*(.007 + .004*drape + puff*(.013 + .014*drape + .009*roll))
            relief *= mo.smoothstep(.218, .153, abs(x))
            piece.positions[i] = mo.add(p, mo.mul(normals[i], relief))
            piece.edge[i] = (z - 1, x + .38*y)
            piece.seam[i] = (y + .022, z)
            if h < .005:
                piece.rig[i] = {"Hips": 1.0}
            continue
        to_cuff = mo.dot(mo.sub(cuff, p), axis)
        elbow = mo.length(mo.sub(j[s + "-elbow"], shoulder))
        band = math.exp(-((to_cuff - 0.036) / 0.006) ** 2)
        bend = math.exp(-((along - elbow) / 0.069) ** 2)
        gather = math.exp(-((to_cuff - 0.086) / 0.04) ** 2)
        bias = along + 0.023 * math.cos(angle + 0.9) + 0.006 * math.sin(3 * angle + 16 * along)
        ridge = clothing.folds(bias, 0.045, 1.8)
        relief = 0.003 * band + (bend + gather) * 0.010 * (ridge - 0.35)
        piece.positions[i] = mo.add(p, mo.mul(normals[i], relief))
        piece.edge[i] = (max(0, to_cuff), angle * .046)
        # Signed distance keeps the inset stitch lines continuous across
        # triangles straddling the join between sleeve and cuff.
        if to_cuff < 0.10:
            piece.seam[i] = (to_cuff - 0.036, angle * 0.038)
        if along > 0.14:
            side = "Left" if s == "l" else "Right"
            lower = mo.smoothstep(elbow - 0.067, elbow + 0.067, along)
            piece.rig[i] = {side + "UpperArm": 1.0 - lower, side + "LowerArm": lower}

    # Relax the compressed underside of the sleeve and the cut neck edge.
    neighbours = mo.neighbours(len(piece.positions), piece.faces)
    for _ in range(5):
        relaxed = piece.positions.copy()
        for i, (x, y, z) in enumerate(piece.positions):
            if (.17 < abs(x) < .263 and 1.299 < z < 1.399) or (abs(x) < .1 and z > 1.482):
                relaxed[i] = mo.lerp(piece.positions[i], mo.centroid([piece.positions[k] for k in neighbours[i]]), .56)
        piece.positions = relaxed
    gl.compute_shading(piece, wear_scale=.55, seed=1)
    gl.add_hem(piece, CLOTH_THICKNESS)
    return piece


def collar(body, linen=False):
    """Two standing bands with an open, flared throat and a linen lip."""
    rows, cols = 8, 65
    points, chart = [], []
    for j in range(rows):
        t = j/(rows-1)
        for k in range(cols):
            gap = (.025 + .108*t) if linen else (.115 + .21*t)
            angle = gap + (math.tau - 2*gap)*k/(cols-1)
            front = .5 + .5*math.cos(angle)
            z = body.landmarks.neck[2] - .034 - .046*front + .057*t + (.009 if linen else 0)
            radius = .096 - .010*t - (.005 if linen else 0)
            radius += .0018*math.cos(4*angle+2*t) + .002*math.sin(math.pi*t)
            points.append((1.08*radius*math.sin(angle), -.014 - radius*math.cos(angle)-.005*front, z))
            chart.append(((1-t)*.049, k/(cols-1)*.512))
    faces = clothing.orient_outward(points, gl.grid_faces(rows, cols), lambda p: (0, -.014, p[2]))
    piece = gl.Piece("chest__linen" if linen else "chest__collar", points, faces,
                     gl.mat("linen", LINEN, .9) if linen else WOOL)
    if linen:
        gl.compute_edges(piece)
    else:
        piece.edge = chart
    gl.compute_shading(piece, wear_scale=.25, seed=3)
    gl.add_hem(piece, .0025)
    return piece


def placket(shell):
    """Taper the two sides of the woven facing to a mitred point on the sternum."""
    rows, cols = 29, 13
    points, chart = [], []
    front = [p for p in shell.positions if abs(p[0]) < .065 and p[1] < -.06 and p[2] > 1.27]
    for j in range(rows):
        t = j/(rows-1)
        for k in range(cols):
            side = 2*k/(cols-1) - 1
            x = side*(.027 + .009*t)
            z = 1.316 + .173*t + .022*abs(side)*(1-t)
            near = sorted(front, key=lambda p: (p[0]-x)**2 + (p[2]-z)**2)[:7]
            weights = [1/(.00004+(p[0]-x)**2+(p[2]-z)**2) for p in near]
            y = sum(w*p[1] for w, p in zip(weights, near))/sum(weights)
            y -= .005 + .004*math.sin(abs(side)*math.pi)
            points.append((x, y, z))
            chart.append(((1-abs(side))*.037, t*.177))
    piece = gl.Piece("chest__facing", points, gl.grid_faces(rows, cols), WOOL)
    piece.faces = clothing.orient_outward(points, piece.faces, lambda p: (p[0], 0, p[2]))
    piece.edge = chart
    gl.compute_shading(piece, wear_scale=.32)
    gl.add_hem(piece, .002)
    return piece


def outer_radius(pieces, z_low, z_high, centre, count=96):
    """Per-angle max radius of the given pieces' vertices in a height band (smoothed)."""
    radii = [0.0] * count
    for piece in pieces:
        for p in piece.positions:
            if z_low <= p[2] <= z_high and abs(p[0]) < .23:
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
    heights = [BELT_LOW, BELT_LOW + 0.006, (BELT_LOW + BELT_HIGH)/2, BELT_HIGH - 0.006, BELT_HIGH]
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


def skirt_tabs(garment, centre, tab_prefix=""):
    """Six linked panels. The front and back share a seam, with vents over the thighs."""
    columns, rows = 33, 28
    pieces = []
    for index, centre_deg in enumerate(tab_centres()):
        points, chart, profiles = [], [], []
        for j in range(rows):
            t = j/(rows-1)
            for k in range(columns):
                s = k/(columns-1)
                a = math.radians(centre_deg + 60*(s-.5))
                # Open the front-side seams just above the knee.
                split = mo.smoothstep(.62, 1, t)
                if abs(centre_deg) == 30:
                    a *= 1 - .041*split
                elif abs(centre_deg) == 90:
                    a += math.copysign(.029, centre_deg)*split*mo.smoothstep(1.65, 1.04, abs(a))
                dx, dy = math.sin(a), -math.cos(a)
                hem = TAB_BOTTOM + .005*math.cos(5*a) + .004*math.sin(8*a) + .003*math.sin(15*a)
                z = TAB_TOP + (hem-TAB_TOP)*t
                hip = 1 - math.exp(-6*t)
                width = .165 + .039*hip + .047*t
                depth = .137 + .037*hip + .029*t
                # A full seat and flatter front, easing smoothly out from the waist.
                radius = ((abs(dx)/width)**2.55 + (abs(dy)/depth)**2.55)**(-1/2.55)
                radius -= .035*max(0, dy)**2*(1-hip)
                radius += .009*abs(math.sin(2*a))*hip
                # Clear the trouser waistband even at the widest hip setting.
                radius += (.012 + .012*abs(dx)**3)*math.exp(-((z-1.012)/.049)**2)
                phase = 17*a + 1.7*math.sin(4*a) + .8*math.sin(6*a+3*t)
                folds = (.009*math.cos(phase) + .006*math.sin(24*a+1.8*t)
                         + .003*math.cos(35*a-2.3*t) + .003*math.sin(11*a+5*t))
                radius += mo.smoothstep(0, .12, t)*(.008 + folds*(.78+.46*t))
                # Let a resting palm press the pleats in at the outer thigh.
                hand = mo.smoothstep(.60, .81, abs(dx))*mo.smoothstep(.97, .85, z)*mo.smoothstep(.63, .74, z)
                pressed = .243 + .003*math.cos(19*a+3*t) - .036*(z-.79)
                pressed -= .009*math.exp(-((z-.795)/.035)**2 - ((abs(a)-1.14)/.125)**2)
                radius += hand*(pressed-radius)
                if j == 0:
                    profiles.append(((dx, dy), radius, .17))
                points.append((centre[0]+dx*radius, centre[1]+dy*radius, z))
                chart.append((z-hem, a*1.536/math.tau))
        faces = clothing.orient_outward(points, gl.grid_faces(rows, columns), lambda p: (*centre, p[2]))
        piece = gl.Piece("chest__tab%d" % index, points, faces, WOOL)
        rig_tab(garment, piece, index, centre_deg, centre, profiles, columns, rows, tab_prefix)
        piece.edge = chart
        gl.compute_shading(piece, lambda p: 1-.4*mo.smoothstep(BELT_LOW-.03, BELT_LOW, p[2]),
                           wear_scale=.66, seed=10+index)
        if abs(centre_deg) == 30:
            # Turn a narrower strip of the braid up each vent. It inherits the
            # underlying cloth weights all the way to the top of the slit.
            facing = vent_facing(piece, columns, rows, centre_deg > 0)
            pieces.append(facing)
        gl.add_hem(piece, CLOTH_THICKNESS)
        pieces.append(piece)
    return pieces


def vent_facing(panel, columns, rows, right):
    points, chart, weights = [], [], []
    count = 11
    for j in range(rows-count, rows):
        for k in range(3):
            i = j*columns + (columns-1-k if right else k)
            x, y, z = panel.positions[i]
            points.append((x, y-.0016, z))
            chart.append((k*.019, panel.edge[i][0]))
            weights.append(panel.rig[i])
    faces = clothing.orient_outward(points, gl.grid_faces(count, 3), lambda p: (p[0], 0, p[2]))
    piece = gl.Piece(panel.name+"_braid", points, faces, WOOL)
    piece.edge = chart
    piece.rig = weights
    gl.compute_shading(piece, wear_scale=.25)
    return piece


def tab_bone_names(index):
    return ["Tab%d_%d" % (index, b + 1) for b in range(TAB_BONES)]


def rig_tab(garment, piece, index, centre_deg, centre, column_profiles, columns, rows, tab_prefix=""):
    """Kinematic chain of TAB_BONES bones down the tab's middle (slightly inside the fabric).

    GarmentDeflector keeps sample points of the tab's inner surface (both edges, the middle
    and between, at the middle and the end of every bone) outside the leg colliders, so a
    raised thigh lifts the whole tab at the knee. Rows blend smoothly between bones;
    where tabs overlap, the edge partly follows the neighbouring tab so the layers move
    together."""
    direction, top_r, slope = column_profiles[columns // 2]
    names = [tab_prefix + name for name in tab_bone_names(index)]
    joints_z = [TAB_HINGE + (TAB_BOTTOM - TAB_HINGE) * b / TAB_BONES for b in range(TAB_BONES + 1)]

    def axis_point(z, inset=0.012):
        r = top_r + slope * (TAB_TOP - z) - inset
        # Locate the front hinge in the fabric plane so the inner corner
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
                inner = (p[0] - radial[0] * CLOTH_THICKNESS, p[1] - radial[1] * CLOTH_THICKNESS, p[2])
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
        # The panels meet at the seam, then move independently below the
        # vent. Keep the raised knee from pulling the opposite hem inward.
        shared = .5 * mo.smoothstep(.72, 1, abs(s))
        if {abs(centre_deg), abs(tab_centres()[neighbour])} == {30, 90}:
            shared *= 1 - mo.smoothstep(.58, .81, t)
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
                bone = tab_prefix + tab_bone_names(tab)[bone_index]
                weights[bone] = weights.get(bone, 0.0) + on_chain * share * w
        piece.rig[i] = {k: w for k, w in weights.items() if w > 1e-4}


def hardware(garment, belt_radii, centre, include_purse=True, tab_prefix="", buckle_material=None):
    """Buckle, tail and keeper. Return the anchor frame for a separately authored purse."""
    lines = garment.sculta_lines
    brass = gl.mat("brass", BRASS, .35, .9)
    leather = gl.mat("belt", DARK_LEATHER, .5)
    belt_mid = (BELT_LOW + BELT_HIGH)/2

    def belt_point(angle_deg, outward=0.0, z=belt_mid):
        direction = front_angle_to_xy(angle_deg)
        polar = math.atan2(direction[1], direction[0])
        k = int(round((polar % (2 * math.pi)) / (2 * math.pi) * len(belt_radii))) % len(belt_radii)
        r = belt_radii[k] + 0.006 + 0.008 * abs(direction[1]) + outward
        return (centre[0] + direction[0] * r, centre[1] + direction[1] * r, z), (direction[0], direction[1], 0.0)

    # Buckle: rounded rectangular brass frame with a centre bar and prong, just left of centre front.
    p, n = belt_point(-5.0, 0.004)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("_buckle_frame = box(0.051, 0.046, 0.007) | cut(box(0.039, 0.035, 0.02)) | bevel(all, 0.002, segs=2)")
    lines.append("_buckle_bar = cyl(0.0032, 0.042, axis=y, segs=12)")
    lines.append("_buckle_prong = cyl(0.0022, 0.024, axis=x, segs=10) | move(0.012, 0, 0.004)")
    lines.append("chest__buckle = _buckle_frame | add(_buckle_bar) | add(_buckle_prong) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(p), buckle_material or brass))
    # Leather keeper loop beside the buckle and the belt's free end (tongue) through it.
    p, n = belt_point(11.0, 0.004, belt_mid + 0.004)
    tangent = mo.cross((0.0, 0.0, 1.0), n)
    rx, ry, rz = gl.frame_rotation(n, tangent)
    lines.append("chest__keeper = box(0.013, 0.043, 0.006) | bevel(all, 0.002) | rot(%.3f, %.3f, %.3f) | move%s | smooth(40) | %s"
                 % (rx, ry, rz, gl.v3(p), leather))

    # Recesses along the adjustment strap. Their occlusion stays on the belt
    # even if the character bends at the waist.
    for i, angle in enumerate((-29, -23, -17, 4)):
        center, normal = belt_point(angle, .0005)
        along = mo.cross((0, 0, 1), normal)
        points = [center]
        for k in range(10):
            a = k*math.tau/10
            points.append(mo.add(center, mo.add(mo.mul(along, .0023*math.cos(a)), (0, 0, .0023*math.sin(a)))))
        piece = gl.Piece("chest__hole%d" % i, points, [[0, k+1, (k+1)%10+1] for k in range(10)], leather)
        piece.rig = [{"Hips": 1.0} for _ in points]
        piece.color = [(.04, 0, .5, 0)] * len(points)
        piece.edge = [(0, 0)] * len(points)
        garment.add(piece)

    def hide(name, rows, cols, position, normal, closed=False):
        points = [position(j/(rows-1), k/(cols if closed else cols-1)) for j in range(rows) for k in range(cols)]
        faces = clothing.orient_outward(points, gl.grid_faces(rows, cols, closed=closed), normal)
        piece = gl.Piece("chest__"+name, points, faces, leather)
        # Hang the bag from the upper front panel. The strap bridges the
        # moving panel and the rigid belt. The tongue straddles the front seam.
        for i, (_, _, z) in enumerate(points):
            move = mo.smoothstep(BELT_LOW+.01, TAB_HINGE-.015, z)
            share = .38 if name == "tongue" else 0
            piece.rig[i] = {"Hips": 1-move, tab_prefix+"Tab3_1": move*(1-share), tab_prefix+"Tab2_1": move*share}
        gl.compute_edges(piece)
        gl.compute_shading(piece, wear_scale=.85, seed=6)
        gl.add_hem(piece, .003)
        garment.add(piece)

    origin, _ = belt_point(11, .003)

    def tail(t, u):
        x = origin[0] - .022*t + .004*math.sin(6*t)
        width = .013*(1-.78*mo.smoothstep(.89, 1, t))
        y = origin[1] - .074*(1-math.exp(-7*t)) - .004*math.sin(9*t)
        return (x+(2*u-1)*width, y+.002*(2*u-1)**2, belt_mid-.258*t)
    hide("tongue", 22, 5, tail, lambda p: (p[0], 0, p[2]))

    if not include_purse:
        return belt_point(32, .074, belt_mid-.085)
    origin, n = belt_point(32, .074, belt_mid-.085)
    tangent = mo.cross((0, 0, 1), n)

    def frame(x, depth, z):
        return mo.add(mo.add(origin, mo.mul(tangent, x)), mo.add(mo.mul(n, depth), (0, 0, z)))

    def purse(t, u):
        a = math.tau*u
        # Rounded corners, softened walls and a turned-in base.
        def rounded(v):
            return math.copysign(abs(v)**.52, v)
        scale = math.sqrt(max(0, 1 - max(0, 1-4*t)**2))*.82 + .18
        width = .062 + .003*math.sin(5*t)
        depth = .029 + .003*math.cos(9*t+2*a)
        return frame(width*rounded(math.cos(a))*scale, depth*rounded(math.sin(a))*scale,
                     -.066+.118*t)
    hide("purse", 14, 36, purse, lambda p: (*origin[:2], p[2]), True)

    def lid(t, u):
        return frame(.061*(2*u-1), .064*t-.029, .054+.006*math.sin(t*math.pi))
    hide("lid", 7, 17, lid, lambda p: (p[0], p[1], 0))

    def flap(t, u):
        across = 2*u-1
        width = .063 - .01*t*t
        depth = .034 - .011*across**4 + .004*math.sin(t*math.pi)
        return frame(width*across, depth, .055-t*(.08-.027*abs(across)**1.45))
    hide("flap", 10, 21, flap, lambda p: mo.sub(p, n))
    for side in (-1, 1):
        def loop(t, u):
            return frame(.041*side + .018*(u-.5), -.069+.083*t, .102-.061*t*t)
        hide("loop%d" % (side+1), 10, 4, loop, lambda p: mo.sub(p, n))
    lines.append("chest__button = sphere(0.008, segs=16, rings=8) | move%s | smooth(80) | %s"
                 % (gl.v3(frame(0, .038, -.007)), brass))


def main():
    body = gl.Body()
    garment = gl.Garment("leather_tunic", HERE)
    centre = (0.0, -0.02)
    shell = garment.add(bodice(body))
    garment.add(collar(body))
    garment.add(collar(body, linen=True))
    garment.add(placket(shell))
    tabs = [garment.add(t) for t in skirt_tabs(garment, centre)]
    belt_piece, radii = belt([shell] + tabs, centre)
    garment.add(belt_piece)
    hardware(garment, radii, centre)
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
        colliders.append(gl.capsule("thigh_lower_" + side, prefix + "UpperLeg", along(0.5, 0.024, 0.002), along(0.86, 0.008), 0.11))
        colliders.append(gl.sphere("knee_" + side, prefix + "LowerLeg", along(1.0, 0.004), 0.091))
        # The boot shaft below the knee (it rises to the tabs when the knee comes up).
        shin_end = mo.lerp(knee, j[side + "-ankle"], 0.3)
        colliders.append(gl.capsule("shin_" + side, prefix + "LowerLeg", mo.lerp(knee, j[side + "-ankle"], 0.08), shin_end, 0.072))
    return colliders


if __name__ == "__main__":
    main()
