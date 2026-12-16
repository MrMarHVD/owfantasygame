#!/usr/bin/env python3
"""Generates player_male.sculta, the Sculta source of the default male player.

Sculta's language has no conditionals and a macro-call budget, so the organic
cross-sections (face features, hairline, muscle shapes) are computed here and
written out as literal loft sections. Everything else (lofting, subdivision,
smoothing, materials, export) is done by Sculta itself:

    python3 tools/sculta/player/gen_player.py
    sculta eval --no-strict --scene --out assets/models/player/player_male.glb \
        tools/sculta/player/player_male.sculta

Coordinates are Sculta's: metres, Z up, the figure faces -Y, its left side is +X.
Feet stand on z = 0. Arms are modelled in a 45 degree A-pose.

Part naming: "<region>__<piece>". The region prefix (head, hair, eyes, torso,
hands, legs, feet, chest_cloth, legs_cloth, feet_cloth) is what the Godot bake
groups by; see scripts/player/README.md.
"""
import math
import os

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "player_male.sculta")

ARM_ANGLE = 45.0            # degrees below horizontal (A-pose)
SHOULDER = (0.180, 0.02, 1.425)
UPPER_ARM = 0.29
FOREARM = 0.255

SKIN = (0.80, 0.60, 0.48)
HAIR = (0.21, 0.13, 0.075)
LINEN = (0.74, 0.68, 0.56)
WOOL = (0.30, 0.27, 0.23)
LEATHER = (0.34, 0.21, 0.12)
BELT = (0.20, 0.12, 0.07)
SOLE = (0.12, 0.09, 0.07)


def mat(name, color, rough):
    return f'mat("{name}", color=({color[0]:.3f}, {color[1]:.3f}, {color[2]:.3f}), roughness={rough})'


def prof(rx, yf, yb, p=1.0, ox=0.0, oy=0.0, n=24, offset=None, z=0.0):
    """Superelliptic cross-section. yf = extent toward the front (-Y), yb = toward the back.
    offset(t, z) adds a radial displacement per point (features, hair thickness)."""
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        c, s = math.cos(t), math.sin(t)
        x = rx * math.copysign(abs(c) ** p, c)
        ry = yb if s > 0 else yf
        y = ry * math.copysign(abs(s) ** p, s)
        if offset is not None:
            d = offset(t, z)
            x += c * d
            y += s * d
        pts.append((ox + x, oy + y))
    return pts


def loft(sections):
    body = ",\n  ".join(
        f"({z:.4f},[" + ",".join(f"({x:.4f},{y:.4f})" for x, y in pts) + "])" for z, pts in sections)
    return "loft([\n  " + body + "])"


def lerp_table(table, keys, step):
    """Linearly resample a (z, *params) key table to roughly `step` spacing."""
    out = []
    for a, b in zip(table, table[1:]):
        count = max(1, round(abs(b[0] - a[0]) / step))
        for j in range(count):
            f = j / count
            out.append((a[0] + (b[0] - a[0]) * f,
                        {k: a[i + 1] + (b[i + 1] - a[i + 1]) * f for i, k in enumerate(keys)}))
    out.append((table[-1][0], {k: table[-1][i + 1] for i, k in enumerate(keys)}))
    return out


def smoothstep(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def bump(t, centre, width):
    """Periodic gaussian-like bump in angle t around `centre`."""
    return math.exp((math.cos(t - centre) - 1) / (width * width))


FRONT = -math.pi / 2


def away_from_front(t):
    return abs(math.atan2(math.sin(t - FRONT), math.cos(t - FRONT)))


# ---------------------------------------------------------------- head
HEAD_KEYS = ["rx", "yf", "yb", "p", "nose", "nw", "eye", "cheek", "lip", "chin", "jaw", "oy"]
HEAD = [  # z, rx, yf, yb, p, nose, nose_width, eye, cheek, lip, chin, jaw, oy
    (1.470, .063, .055, .060, 1.0, 0, .15, 0, 0, 0, 0, 0, .015),
    (1.555, .060, .054, .060, 1.0, 0, .15, 0, 0, 0, 0, 0, .012),
    (1.570, .054, .078, .064, .9, 0, .15, 0, 0, 0, .008, .004, 0),
    (1.584, .064, .088, .071, .8, 0, .15, 0, 0, 0, .016, .007, 0),
    (1.598, .068, .089, .078, .75, 0, .15, 0, 0, 0, .008, .004, 0),
    (1.610, .069, .090, .083, .75, 0, .15, 0, 0, .012, 0, 0, 0),
    (1.617, .070, .091, .086, .75, 0, .15, 0, 0, .005, 0, 0, 0),
    (1.624, .071, .091, .089, .75, 0, .15, 0, 0, .012, 0, 0, 0),
    (1.636, .072, .090, .093, .75, .016, .20, 0, 0, 0, 0, 0, 0),
    (1.645, .073, .090, .096, .75, .036, .17, 0, .002, 0, 0, 0, 0),
    (1.655, .075, .090, .099, .75, .040, .14, 0, .006, 0, 0, 0, 0),
    (1.668, .076, .090, .102, .78, .030, .11, 0, .008, 0, 0, 0, 0),
    (1.680, .077, .089, .104, .8, .022, .10, .010, .004, 0, 0, 0, 0),
    (1.690, .078, .089, .106, .8, .017, .10, .016, 0, 0, 0, 0, 0),
    (1.700, .078, .090, .107, .8, .012, .10, .012, 0, 0, 0, 0, 0),
    (1.712, .079, .094, .108, .85, .004, .10, -.004, 0, 0, 0, 0, 0),
    (1.726, .079, .093, .108, .85, 0, .10, 0, 0, 0, 0, 0, 0),
    (1.745, .078, .088, .106, .85, 0, .10, 0, 0, 0, 0, 0, 0),
    (1.772, .071, .076, .097, .9, 0, .10, 0, 0, 0, 0, 0, 0),
    (1.792, .055, .056, .075, 1.0, 0, .10, 0, 0, 0, 0, 0, 0),
    (1.804, .025, .025, .035, 1.0, 0, .10, 0, 0, 0, 0, 0, 0),
]


def face_offset(P):
    def offset(t, _z):
        f = FRONT
        return (P["nose"] * bump(t, f, P["nw"])
                - P["eye"] * (bump(t, f - .40, .17) + bump(t, f + .40, .17))
                + P["cheek"] * (bump(t, f - .8, .25) + bump(t, f + .8, .25))
                + P["lip"] * bump(t, f, .32)
                + P["chin"] * bump(t, f, .3)
                + P["jaw"] * (bump(t, f - 1.2, .3) + bump(t, f + 1.2, .3)))
    return offset


def hair_offset(t, z):
    phi = away_from_front(t)
    line = 1.760 - 0.150 * (1 - math.cos(phi)) / 2 - 0.014 * bump(t, FRONT - .78, .2) - 0.014 * bump(t, FRONT + .78, .2)
    cover = smoothstep(line - 0.003, line + 0.008, z)
    thick = 0.006 + 0.004 * smoothstep(1.70, 1.79, z)
    return -0.004 + cover * (thick + 0.004)


def beard_offset(t, z):
    phi = away_from_front(t)
    top = 1.643 + 0.050 * smoothstep(0.45, 1.28, phi)
    back = 0.95 + 0.38 * smoothstep(1.552, 1.60, z)
    cover = smoothstep(back + 0.06, back - 0.04, phi) * smoothstep(top + 0.003, top - 0.004, z) * smoothstep(1.546, 1.558, z)
    mouth = smoothstep(0.50, 0.38, phi) * smoothstep(1.601, 1.607, z) * smoothstep(1.632, 1.626, z)
    return -0.004 + cover * (1 - mouth) * 0.0115


def head_loft(levels, extra=None, n=40):
    sections = []
    for z, P in levels:
        feature = face_offset(P)
        if extra is None:
            offset = feature
        else:
            offset = (lambda feature_fn: (lambda t, zz: feature_fn(t, zz) + extra(t, zz)))(feature)
        sections.append((z, prof(P["rx"], P["yf"], P["yb"], P["p"], oy=P["oy"], n=n, offset=offset, z=z)))
    return loft(sections)


def head_parts():
    levels = lerp_table(HEAD, HEAD_KEYS, 0.006)
    hair_levels = [lv for lv in levels if lv[0] > 1.58]
    beard_levels = [lv for lv in levels if 1.52 < lv[0] < 1.72]
    s_skin = mat("skin", SKIN, 0.55)
    s_hair = mat("hair", HAIR, 0.85)
    return [
        f"head__skin = {head_loft(levels)} | subsurf(1) | smooth(80) | {s_skin}",
        f"head__ears = [sphere(0.03, segs=20) | scale(0.28, 0.62, 1.0) | rot(0, 0, s*-12) | move(s*0.079, 0.012, 1.672) for s in [-1, 1]] | smooth(70) | {s_skin}",
        f"head__lids = [sphere(0.0136, segs=24) | cut(box(0.04, 0.04, 0.04), at=(0, 0, -0.0165)) | rot(-8, 0, 0) | move(s*0.034, -0.070, 1.690) for s in [-1, 1]]"
        f" + [sphere(0.0134, segs=24) | cut(box(0.04, 0.04, 0.04), at=(0, 0, 0.0255)) | rot(10, 0, 0) | move(s*0.034, -0.070, 1.690) for s in [-1, 1]] | smooth(70) | {s_skin}",
        f"eyes__white = [sphere(0.0125, segs=20, at=(s*0.034, -0.070, 1.690)) for s in [-1, 1]] | smooth(70) | {mat('eye_white', (0.85, 0.83, 0.78), 0.2)}",
        f"eyes__iris = [sphere(0.0062, segs=16) | scale(1, 0.5, 1) | move(s*0.034, -0.0815, 1.690) for s in [-1, 1]] | smooth(70) | {mat('eye_iris', (0.16, 0.20, 0.24), 0.15)}",
        f"hair__cap = {head_loft(hair_levels, hair_offset)} | subsurf(1) | smooth(80) | {s_hair}",
        f"head__beard = {head_loft(beard_levels, beard_offset)} | subsurf(1) | smooth(80) | {s_hair}",
        f"head__brows = [tube([(s*0.014, -0.090, 1.711), (s*0.034, -0.093, 1.716), (s*0.056, -0.080, 1.712)], r=0.0045) for s in [-1, 1]] | smooth(70) | {s_hair}",
    ]


# ---------------------------------------------------------------- torso
TORSO = [  # z, rx, yf, yb, p, oy
    (0.850, .090, .050, .060, 1.0, .015),
    (0.880, .140, .072, .095, .95, .012),
    (0.930, .160, .084, .112, .95, .010),
    (1.000, .158, .090, .100, .95, .010),
    (1.060, .150, .098, .084, .95, .010),
    (1.120, .150, .104, .084, .95, .010),
    (1.200, .160, .114, .090, .9, .010),
    (1.280, .170, .118, .096, .9, .012),
    (1.350, .180, .112, .100, .9, .015),
    (1.390, .184, .104, .096, .9, .018),
    (1.425, .180, .090, .090, .9, .020),
    (1.450, .165, .076, .082, .95, .020),
    (1.472, .125, .062, .068, 1.0, .018),
    (1.492, .080, .050, .056, 1.0, .016),
    (1.510, .064, .048, .054, 1.0, .015),
]
TORSO_KEYS = ["rx", "yf", "yb", "p", "oy"]


HANG_PROFILE = {"rx": .168, "yf": .090, "yb": .114, "p": .95, "oy": .010}


def torso_loft(grow=0.0, z_min=-1.0, z_max=9.0, hem_flare=0.0, hang_below=None, n=32):
    sections = []
    for z, P in lerp_table(TORSO, TORSO_KEYS, 0.03):
        if z < z_min - 1e-6 or z > z_max + 1e-6:
            continue
        g = grow + hem_flare * smoothstep(z_min + 0.08, z_min, z)
        if hang_below is not None and z < hang_below:
            P = HANG_PROFILE  # a hem hangs straight down instead of following the crotch
        sections.append((z, prof(P["rx"] + g, P["yf"] + g, P["yb"] + g, P["p"], oy=P["oy"], n=n)))
    return loft(sections)


# ---------------------------------------------------------------- arms (local: shoulder at origin, arm along -Z)
ARM = [  # local z, rx (side-to-side), yf, yb
    (0.030, .036, .036, .040),
    (0.018, .050, .050, .055),
    (0.000, .058, .056, .060),
    (-0.060, .056, .054, .055),
    (-0.150, .046, .050, .046),
    (-0.240, .040, .044, .041),
    (-0.290, .037, .040, .040),
    (-0.335, .042, .042, .038),
    (-0.420, .035, .034, .030),
    (-0.505, .028, .026, .022),
    (-0.545, .026, .024, .020),
]


def arm_loft(grow=0.0, z_min=-1.0, z_max=1.0, cuff=0.0, n=20):
    sections = []
    for z, rx, yf, yb in ARM:
        if z < z_min - 1e-6 or z > z_max + 1e-6:
            continue
        g = grow + cuff * smoothstep(-0.44, -0.53, z)
        sections.append((z, prof(rx + g, yf + g, yb + g, 1.0, n=n)))
    if sections[0][0] > sections[-1][0]:
        sections.reverse()
    return loft(sections)


def arm_place(side):
    sx, sy, sz = SHOULDER
    return f"rot(0, {-side * ARM_ANGLE:.1f}, 0) | move({side * sx:.4f}, {sy:.4f}, {sz:.4f})"


def hand_local(side):
    """Hand along local -Z from the wrist at the origin; palm faces local -X*side."""
    wrist = -(UPPER_ARM + FOREARM)
    palm = [  # z, half width across the palm (y), half thickness (x)
        (0.012, .022, .019), (-0.020, .036, .018), (-0.060, .042, .016), (-0.095, .041, .014), (-0.108, .036, .012)]
    sections = [(wrist + z, prof(th, w, w, 0.8, ox=-side * 0.002, n=20)) for z, w, th in palm]
    sections.reverse()
    palm_src = loft(sections)
    fingers = []
    for y, length, r in [(-0.026, 0.074, 0.0098), (-0.009, 0.080, 0.0102), (0.009, 0.076, 0.0098), (0.025, 0.062, 0.0090)]:
        z0 = wrist - 0.096
        p0 = (0.0, y, z0 + 0.01)
        p1 = (-side * 0.006, y * 1.02, z0 - length * 0.45)
        p2 = (-side * 0.018, y * 1.04, z0 - length * 0.82)
        p3 = (-side * 0.030, y * 1.04, z0 - length * 1.0)
        pts = ",".join(f"({a:.4f},{b:.4f},{c:.4f})" for a, b, c in [p0, p1, p2, p3])
        fingers.append(f"tube([{pts}], r={r})")
        fingers.append(f"sphere({r * 0.98:.4f}, segs=12, at=({p3[0]:.4f},{p3[1]:.4f},{p3[2]:.4f}))")
    thumb = [(-side * 0.006, -0.026, wrist - 0.020), (-side * 0.020, -0.046, wrist - 0.050),
             (-side * 0.028, -0.054, wrist - 0.074), (-side * 0.034, -0.054, wrist - 0.092)]
    fingers.append("tube([" + ",".join(f"({a:.4f},{b:.4f},{c:.4f})" for a, b, c in thumb) + "], r=0.0105)")
    fingers.append(f"sphere(0.0103, segs=12, at=({thumb[-1][0]:.4f},{thumb[-1][1]:.4f},{thumb[-1][2]:.4f}))")
    fingers.append(f"sphere(0.018, segs=16) | scale(0.75, 0.9, 1.5) | move({-side * 0.008:.4f}, -0.030, {wrist - 0.042:.4f})")
    return palm_src, fingers


# ---------------------------------------------------------------- legs (along Z, hip at the top)
LEG = [  # z, rx, yf, yb, ox (outward), oy
    (1.000, .078, .078, .090, .080, .010),
    (0.920, .081, .080, .088, .086, .008),
    (0.820, .076, .078, .074, .093, .004),
    (0.680, .064, .066, .060, .097, .000),
    (0.560, .054, .058, .052, .099, -.004),
    (0.505, .051, .054, .050, .100, -.006),
    (0.450, .048, .048, .056, .101, -.002),
    (0.380, .050, .044, .066, .102, .004),
    (0.290, .042, .040, .052, .103, .010),
    (0.190, .034, .034, .036, .104, .016),
    (0.110, .031, .032, .030, .105, .022),
    (0.070, .030, .034, .030, .105, .024),
]


def leg_loft(side, grow=0.0, z_min=-1.0, z_max=9.0, taper_below=None, n=24):
    sections = []
    for z, rx, yf, yb, ox, oy in LEG:
        if z < z_min - 1e-6 or z > z_max + 1e-6:
            continue
        g = grow
        if taper_below is not None:
            g = grow * (0.35 + 0.65 * smoothstep(taper_below - 0.12, taper_below + 0.1, z))
        sections.append((z, prof(rx + g, yf + g, yb + g, 1.0, ox=side * ox, oy=oy, n=n)))
    sections.reverse()
    return loft(sections)


# ---------------------------------------------------------------- feet (local u from heel along +Z, height along +Y)
FOOT = [  # u, half width, bottom, top, x offset (outward)
    (0.000, .022, .030, .055, .000),
    (0.012, .032, .016, .075, .000),
    (0.045, .036, .014, .100, .000),
    (0.090, .039, .014, .090, .002),
    (0.140, .044, .014, .066, .005),
    (0.185, .048, .014, .046, .006),
    (0.225, .046, .014, .036, .006),
    (0.255, .037, .016, .030, .004),
    (0.270, .022, .020, .028, .002),
]
HEEL_Y = 0.075
FOOT_X = 0.105


def foot_loft(side, grow=0.0, sole=0.0, top_grow=None, top_abs=None, n=20):
    top_grow = grow if top_grow is None else top_grow
    sections = []
    for u, w, bottom, top, ox in FOOT:
        uu = u * (1.0 + grow * 1.2) - grow * 0.9
        lo = bottom - sole
        hi = top + top_grow if top_abs is None else top_abs
        half = (hi - lo) / 2
        sections.append((uu, prof(w + grow, half, half, 0.75, ox=side * ox, oy=lo + half, n=n)))
    return loft(sections) + f" | rot(90, 0, 0) | move({side * FOOT_X:.4f}, {HEEL_Y:.4f}, 0)"


# ---------------------------------------------------------------- assembly
def build():
    s_skin = mat("skin", SKIN, 0.55)
    lines = ["# GENERATED by gen_player.py -- edit the generator, not this file.",
             "# Default male player. Metres, Z up, facing -Y, feet on z=0, 45 degree A-pose."]
    lines += head_parts()

    # Bare body (shown when the matching equipment slot is empty).
    lines.append(f"torso__body = {torso_loft(z_max=1.50)} | subsurf(1) | smooth(80) | {s_skin}")
    for side, tag in [(1, "l"), (-1, "r")]:
        lines.append(f"torso__arm_{tag} = {arm_loft()} | subsurf(1) | smooth(80) | {arm_place(side)} | {s_skin}")
        palm, fingers = hand_local(side)
        lines.append(f"hands__palm_{tag} = {palm} | subsurf(1) | smooth(80) | {arm_place(side)} | {s_skin}")
        lines.append(f"hands__fingers_{tag} = [{', '.join(fingers)}] | smooth(80) | {arm_place(side)} | {s_skin}")
        lines.append(f"legs__leg_{tag} = {leg_loft(side)} | subsurf(1) | smooth(80) | {s_skin}")
        lines.append(f"feet__foot_{tag} = {foot_loft(side)} | subsurf(1) | smooth(80) | {s_skin}")
    lines.append(f"legs__underwear = {torso_loft(grow=0.006, z_min=0.86, z_max=1.03)} | subsurf(1) | smooth(80) | {mat('underwear', (0.62, 0.57, 0.48), 0.9)}")

    # Default clothing: chest = linen shirt, legs = wool trousers + belt, feet = leather boots.
    s_linen = mat("linen", LINEN, 0.92)
    s_wool = mat("wool", WOOL, 0.95)
    s_leather = mat("leather", LEATHER, 0.62)
    lines.append(f"chest_cloth__shirt = {torso_loft(grow=0.020, z_min=0.89, z_max=1.492, hem_flare=0.016, hang_below=0.97)} | subsurf(1) | smooth(80) | {s_linen}")
    for side, tag in [(1, "l"), (-1, "r")]:
        lines.append(f"chest_cloth__sleeve_{tag} = {arm_loft(grow=0.014, z_min=-0.53, z_max=0.05, cuff=-0.004)} | subsurf(1) | smooth(80) | {arm_place(side)} | {s_linen}")
        lines.append(f"legs_cloth__trouser_{tag} = {leg_loft(side, grow=0.016, z_min=0.25, z_max=1.0, taper_below=0.36)} | subsurf(1) | smooth(80) | {s_wool}")
        lines.append(f"feet_cloth__boot_{tag} = {foot_loft(side, grow=0.010, sole=0.008, top_grow=0.012)} | subsurf(1) | smooth(80) | {s_leather}")
        lines.append(f"feet_cloth__shaft_{tag} = {leg_loft(side, grow=0.014, z_min=0.07, z_max=0.40)} | subsurf(1) | smooth(80) | {s_leather}")
        lines.append(f"feet_cloth__sole_{tag} = {foot_loft(side, grow=0.013, sole=0.014, top_abs=0.024)} | smooth(80) | {mat('sole', SOLE, 0.8)}")
    lines.append(f"legs_cloth__waist = {torso_loft(grow=0.012, z_min=0.85, z_max=1.02)} | subsurf(1) | smooth(80) | {s_wool}")
    lines.append(f"legs_cloth__belt = {torso_loft(grow=0.027, z_min=0.985, z_max=1.035, n=40)} | smooth(80) | {mat('belt', BELT, 0.55)}")
    lines.append(f"legs_cloth__buckle = box(0.042, 0.010, 0.036, at=(0, -0.124, 1.01)) | cut(box(0.028, 0.05, 0.022, at=(0, -0.124, 1.01))) | {mat('iron', (0.45, 0.44, 0.42), 0.4)}")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    with open(OUT, "w") as f:
        f.write(build())
    print("wrote", OUT)
