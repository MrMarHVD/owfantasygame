#!/usr/bin/env python3
"""Generates the default male player from the CC0 MakeHuman base mesh.

    python3 tools/sculta/player/gen_player.py      (run by build.sh)

Steps (all deterministic, pure Python):
1. Load base/base.obj (MakeHuman hm08, CC0) and apply morph targets that give a
   lean, somewhat rugged adult male (see MORPHS and reference/MEASUREMENTS.md).
2. Re-pose: straighten the elbows so the arms form a clean A-pose for rigging.
3. Scale to 1.80 m, feet on z = 0, Sculta axes (metres, Z up, facing -Y, left = +X).
4. Write the skin, eyes and the shapes clothing/hair are built from as OBJs into
   build/, and player_male.sculta, which loads them, thickens/smooths clothing,
   adds the belt, assigns materials and exports assets/models/player/player_male.glb.
5. Write assets/models/player/player_joints.json: joint centres (Godot space) that
   PlayerRig uses for bone placement, so the skeleton always matches the mesh.

Part naming in the .sculta: "<region>__<piece>". The Godot bake
(tools/player/bake_player.gd) groups parts by region and splits the single
continuous skin into the body equipment regions itself.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

from makehuman import BaseMesh  # noqa: E402
import meshops as mo  # noqa: E402
import clothing  # noqa: E402
import hair_cards  # noqa: E402
import head_detail  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
BUILD = os.path.join(HERE, "build")
BUILD_REL = "tools/sculta/player/build"  # paths in the .sculta are relative to the project root
SCULTA_OUT = os.path.join(HERE, "player_male.sculta")
JOINTS_OUT = os.path.join(ROOT, "assets", "models", "player", "player_joints.json")
## Parts that need texture coordinates (skin, eyes, hair cards, brows, lashes): Sculta
## drops UVs, so head_detail.py writes these straight to their own GLB.
DETAIL_OUT = os.path.join(ROOT, "assets", "models", "player", "player_male_detail.glb")

STATURE = 1.80

## MakeHuman target -> weight. Macro targets follow MakeHuman's own mixing for
## gender 1.0, age 25, muscle 0.75, weight 0.5, height slightly above average.
MORPHS = {
    "macrodetails_caucasian-male-young": 1.0,
    # Muscle 0.8 / weight 0.6: an active outdoorsman, lean but solid.
    "macrodetails_universal-male-young-maxmuscle-averageweight": 0.4,
    "macrodetails_universal-male-young-maxmuscle-maxweight": 0.2,
    "macrodetails_height_male-young-averagemuscle-averageweight-maxheight": 0.1,
    "macrodetails_height_male-young-maxmuscle-averageweight-maxheight": 0.1,
    "macrodetails_height_male-young-maxmuscle-maxweight-maxheight": 0.05,
    "macrodetails_proportions_male-young-averagemuscle-averageweight-idealproportions": 0.4,
    "macrodetails_proportions_male-young-maxmuscle-averageweight-idealproportions": 0.4,
    "macrodetails_proportions_male-young-maxmuscle-maxweight-idealproportions": 0.2,
    # Face: broader skull, squarer jaw and chin, stronger brow and cheekbones, a slightly bigger nose.
    "head_head-scale-horiz-incr": 0.55,
    "head_head-square": 0.35,
    "head_head-fat-decr": 0.3,
    "chin_chin-width-incr": 0.3,
    "chin_chin-bones-incr": 0.35,
    "chin_chin-prominent-incr": 0.25,
    "forehead_forehead-nubian-incr": 0.2,
    "eyebrows_eyebrows-trans-forward": 0.35,
    "eyebrows_eyebrows-trans-down": 0.2,
    "cheek_l-cheek-bones-incr": 0.35,
    "cheek_r-cheek-bones-incr": 0.35,
    "cheek_l-cheek-inner-decr": 0.3,
    "cheek_r-cheek-inner-decr": 0.3,
    "nose_nose-hump-incr": 0.25,
    "nose_nose-volume-incr": 0.15,
    "nose_nose-width2-incr": 0.15,
    # Body: thicker neck, V-shaped torso, fuller thighs and forearms (ANSUR comparison).
    "neck_neck-scale-horiz-incr": 0.4,
    "torso_torso-vshape-incr": 0.25,
    "torso_torso-muscle-pectoral-incr": 0.2,
    "torso_torso-muscle-dorsi-incr": 0.2,
    "armslegs_l-upperleg-muscle-incr": 0.4,
    "armslegs_r-upperleg-muscle-incr": 0.4,
    "armslegs_l-lowerarm-muscle-incr": 0.4,
    "armslegs_r-lowerarm-muscle-incr": 0.4,
    "armslegs_l-lowerarm-scale-depth-incr": 0.2,
    "armslegs_r-lowerarm-scale-depth-incr": 0.2,
    # Default expression: relaxed, alert. Open the lids out of the base mesh's squint,
    # lift the mouth corners out of a frown, a faintly lowered inner brow (focus).
    "eyes_l-eye-height1-incr": 0.25,
    "eyes_r-eye-height1-incr": 0.25,
    "eyes_l-eye-height2-incr": 0.42,
    "eyes_r-eye-height2-incr": 0.42,
    "eyes_l-eye-height3-incr": 0.25,
    "eyes_r-eye-height3-incr": 0.25,
    "eyes_l-eye-eyefold-up": 0.3,
    "eyes_r-eye-eyefold-up": 0.3,
    "eyes_l-eye-bag-decr": 0.3,
    "eyes_r-eye-bag-decr": 0.3,
    "mouth_mouth-angles-up": 0.2,
    "eyebrows_eyebrows-angle-down": 0.15,
}


# ---------------------------------------------------------------- base mesh
def joint(mesh, positions, name):
    return mo.centroid([positions[i] for i in mesh.group_vertex_indices("joint-" + name)])


def build_base():
    mesh = BaseMesh()
    for name, weight in MORPHS.items():
        mesh.apply_target(name, weight)
    positions = mesh.positions_sculta()
    joints = {g[len("joint-"):]: joint(mesh, positions, g[len("joint-"):]) for g in mesh.groups if g.startswith("joint-")}
    positions, joints = straighten_arms(positions, joints)
    positions, joints = relax_fingers(positions, joints)
    positions, joints = normalise_scale(mesh, positions, joints)
    shape_arms(positions, joints)
    return mesh, positions, joints


def sculpt_portrait(positions):
    """C. Shape the facial planes in millimetres before fitting the eye and hair proxies.
    Confine the sculpt to the front of the skull. Preserve the neck seam and rig.
    """
    for i, point in enumerate(positions):
        sx, depth, z = (v * 1000 for v in point)
        x = abs(sx)
        front = mo.smoothstep(56, 122, -depth) * mo.smoothstep(1555, 1576, z)
        if not front or z > 1760:
            continue

        def area(cx, cz, width, height):
            return math.exp(-((x - cx) / width) ** 2 - ((z - cz) / height) ** 2)

        # High zygomatic arch, hollow beneath, angular mandibular corner, projected chin.
        cheek = area(49, 1664, 18, 15)
        hollow = area(51, 1630, 15, 23)
        chin = area(0, 1584, 31, 17)
        dx = 2.4 * cheek - 2.1 * hollow + 3.0 * area(53, 1599, 20, 18)
        forward = 3.2 * cheek - 3.6 * hollow + 4.8 * chin
        dz = -3.1 * chin + 1.4 * area(41, 1588, 17, 16)
        # Straight bridge, a narrower tip, slight lateral deviation.
        dx -= 1.7 * area(12, 1653, 10, 14)
        forward += 3.5 * area(0, 1671, 9, 20) + 2.1 * area(0, 1649, 8, 10)
        dz -= 1.2 * area(0, 1648, 10, 9)
        # A softer lip closure, more lower lip volume and a raised outer corner.
        mouth = area(0, 1618, 31, 10)
        dz += 1.7 * area(25, 1617, 10, 9) - 1.2 * math.tanh((z - 1618) / 2.4) * mouth
        forward += 2.6 * area(0, 1612, 18, 6) - 1.1 * area(0, 1625, 20, 5)
        dx += 1.5 * area(23, 1618, 13, 9)
        # Firm brow with a shallow outer arch and a relaxed upper lid.
        forward += 1.6 * area(22, 1703, 19, 8)
        dz += 2.9 * area(43, 1705, 13, 9) - 3.4 * area(15, 1705, 14, 10)
        dz -= 2.0 * area(31, 1692, 14, 5) * mo.smoothstep(125, 142, -depth)
        dx *= mo.smoothstep(0, 12, x)
        lateral = dx if sx >= 0 else -dx
        lateral += .7 * area(0, 1651, 14, 17)
        positions[i] = mo.add(point, mo.mul((lateral, -forward, dz), .001 * front))


def shape_arms(positions, joints):
    """Refine the relaxed arm cross-section in its straightened local frame.

    Keep the sagittal volume of the biceps and triceps. Ease the transverse
    reduction at the elbow and out before the narrower wrist and shoulder.
    """
    for side in ("l", "r"):
        shoulder, elbow, wrist = (joints[side + "-" + k] for k in ("shoulder", "elbow", "hand"))
        axis = mo.normalize(mo.sub(wrist, shoulder))
        across = mo.normalize(mo.cross(axis, (0.0, 1.0, 0.0)))
        upper, lower = math.dist(shoulder, elbow), math.dist(elbow, wrist)
        for i, p in enumerate(positions):
            offset = mo.sub(p, elbow)
            along = mo.dot(offset, axis)
            t = along / (upper if along < 0 else lower)
            if not -0.88 < t < 0.80:
                continue
            distance = mo.length(mo.sub(offset, mo.mul(axis, along)))
            mask = 1.0 - mo.smoothstep(0.078, 0.104, distance)
            if mask == 0:
                continue
            taper = mo.smoothstep(-0.88, -0.54, t) * (1.0 - mo.smoothstep(0.3, 0.80, t))
            reduction = 0.075 + 0.035 * mo.smoothstep(0.0, 0.23, abs(t))
            positions[i] = mo.sub(p, mo.mul(across, mo.dot(offset, across) * mask * taper * reduction))


def straighten_arms(positions, joints):
    """Rotates each forearm (and hand) about the elbow until it continues the upper
    arm in a straight line. Weights fade smoothly across the elbow, so the skin
    stays continuous; only vertices closer to the arm than to the torso move."""
    result = list(positions)
    for side in ("l", "r"):
        shoulder, elbow, wrist = joints[side + "-shoulder"], joints[side + "-elbow"], joints[side + "-hand"]
        upper_dir = mo.normalize(mo.sub(elbow, shoulder))
        fore_dir = mo.normalize(mo.sub(wrist, elbow))
        axis = mo.normalize(mo.cross(fore_dir, upper_dir))
        angle = math.acos(max(-1.0, min(1.0, mo.dot(fore_dir, upper_dir))))
        bisector = mo.normalize(mo.add(upper_dir, fore_dir))
        sign = 1.0 if side == "l" else -1.0
        torso_top, pelvis = joints["neck"], joints["pelvis"]
        for i, p in enumerate(result):
            if p[0] * sign < 0.15:
                continue
            d_arm = min(mo.segment_distance(p, shoulder, elbow), mo.segment_distance(p, elbow, wrist),
                        mo.segment_distance(p, wrist, mo.add(wrist, mo.mul(fore_dir, 0.2))))
            d_body = min(mo.segment_distance(p, pelvis, torso_top),
                         mo.segment_distance(p, joints[side + "-upper-leg"], joints[side + "-knee"]))
            membership = mo.smoothstep(-0.01, 0.03, d_body - d_arm)
            w = membership * mo.smoothstep(-0.035, 0.035, mo.dot(mo.sub(p, elbow), bisector))
            if w > 0.0:
                result[i] = mo.add(elbow, mo.rotate(mo.sub(p, elbow), axis, angle * w))
        # Joints beyond the elbow move rigidly.
        for name, p in joints.items():
            if name.startswith(side + "-hand") or name.startswith(side + "-finger"):
                joints[name] = mo.add(elbow, mo.rotate(mo.sub(p, elbow), axis, angle))
    return result, joints


## Relaxed-hand flexion per finger (MakeHuman finger 1 = thumb .. 5 = little finger):
## degrees at the knuckle (MCP), middle (PIP) and end (DIP) joints.
FINGER_CURL = {1: (0.0, 8.0, 10.0), 2: (8.0, 18.0, 10.0), 3: (12.0, 22.0, 12.0), 4: (16.0, 26.0, 14.0), 5: (20.0, 30.0, 16.0)}


def relax_fingers(positions, joints):
    """Curls the straight, splayed base-mesh fingers into a relaxed hand. Each finger's
    vertices (those nearer to it than to any other finger) bend about its joints, with
    the rotation fading in across each joint so the skin stays smooth."""
    result = list(positions)
    for side in ("l", "r"):
        sign = 1.0 if side == "l" else -1.0
        fj = lambda f, k: joints[f"{side}-finger-{f}-{k}"]
        knuckles = mo.centroid([fj(f, 1) for f in range(2, 6)])
        across = mo.sub(fj(2, 1), fj(5, 1))
        along = mo.normalize(mo.sub(knuckles, joints[side + "-hand"]))
        palm_normal = mo.normalize(mo.cross(across, along))
        if mo.dot(mo.sub(fj(1, 4), knuckles), palm_normal) < 0:
            palm_normal = mo.mul(palm_normal, -1.0)
        chains = {f: [fj(f, k) for k in range(1, 5)] for f in range(1, 6)}
        hand_vertices = [i for i, p in enumerate(result) if p[0] * sign > 0.4 and mo.length(mo.sub(p, knuckles)) < 0.14]

        def chain_distance(p, chain):
            tip_extension = mo.add(chain[3], mo.mul(mo.normalize(mo.sub(chain[3], chain[2])), 0.02))
            points = chain + [tip_extension]
            return min(mo.segment_distance(p, points[k], points[k + 1]) for k in range(4))

        membership = {}
        for i in hand_vertices:
            d = {f: chain_distance(result[i], chains[f]) for f in chains}
            for f in chains:
                others = min(d[g] for g in chains if g != f)
                membership[(i, f)] = mo.smoothstep(-0.002, 0.004, others - d[f])
        for f, angles in FINGER_CURL.items():
            for k, angle_deg in enumerate(angles):
                if angle_deg == 0.0:
                    continue
                pivot = fj(f, k + 1)
                direction = mo.normalize(mo.sub(fj(f, k + 2), pivot))
                axis = mo.normalize(mo.cross(direction, palm_normal))
                angle = math.radians(angle_deg)
                half_width = 0.012 if k == 0 else 0.007
                for i in hand_vertices:
                    m = membership[(i, f)]
                    if m <= 0.0:
                        continue
                    w = m * mo.smoothstep(-half_width, half_width, mo.dot(mo.sub(result[i], pivot), direction))
                    if w > 0.0:
                        result[i] = mo.add(pivot, mo.rotate(mo.sub(result[i], pivot), axis, angle * w))
                for kk in range(k + 2, 5):
                    name = f"{side}-finger-{f}-{kk}"
                    joints[name] = mo.add(pivot, mo.rotate(mo.sub(joints[name], pivot), axis, angle))
    return result, joints


def normalise_scale(mesh, positions, joints):
    body = mesh.group_vertex_indices("body")
    z_min = min(positions[i][2] for i in body)
    z_max = max(positions[i][2] for i in body)
    scale = STATURE / (z_max - z_min)

    def transform(p):
        return (p[0] * scale, p[1] * scale, (p[2] - z_min) * scale)

    return [transform(p) for p in positions], {k: transform(p) for k, p in joints.items()}


# ---------------------------------------------------------------- outputs
def group_mesh(mesh, positions, group):
    faces = [[v for v, _ in f] for f in mesh.groups[group]]
    sub_positions, sub_faces, _ = mo.submesh(positions, faces, lambda f: True)
    return sub_positions, sub_faces


def write_joints(joints):
    def godot(p):
        return [round(p[0], 5), round(p[2], 5), round(-p[1], 5)]

    with open(JOINTS_OUT, "w") as out:
        json.dump({name: godot(p) for name, p in sorted(joints.items())}, out, indent=1)
        out.write("\n")


def mat(name, color, roughness):
    return f'mat("{name}", color=({color[0]:.3f}, {color[1]:.3f}, {color[2]:.3f}), roughness={roughness})'


LINEN = (0.74, 0.68, 0.56)
WOOL = (0.30, 0.27, 0.23)
LEATHER = (0.34, 0.21, 0.12)
BELT = (0.20, 0.12, 0.07)
SOLE = (0.12, 0.09, 0.07)
IRON = (0.45, 0.44, 0.42)
PAINT_OUT = os.path.join(ROOT, "assets", "models", "player", "player_skin_paint.txt")


def belt_rings(tunic_positions, z_low, z_high, count=72, gap=0.003):
    """Rows of belt points hugging the tunic between z_low and z_high (for Sculta's sheet())."""
    band = [p for p in tunic_positions if z_low - 0.01 < p[2] < z_high + 0.01 and abs(p[0]) < 0.25]
    centre_y = sum(p[1] for p in band) / len(band)
    radii = [0.0] * count
    for p in band:
        angle = math.atan2(p[1] - centre_y, p[0])
        k = int(round((angle % (2 * math.pi)) / (2 * math.pi) * count)) % count
        radii[k] = max(radii[k], math.hypot(p[0], p[1] - centre_y))
    for _ in range(3):  # fill empty bins and smooth
        radii = [max(radii[k], (radii[k - 1] + radii[(k + 1) % count]) / 2) for k in range(count)]
        radii = [(radii[k - 1] + 2 * radii[k] + radii[(k + 1) % count]) / 4 for k in range(count)]
    rows = []
    for z, extra in [(z_low, 0.0), (z_low + 0.004, 0.002), (z_high - 0.004, 0.002), (z_high, 0.0)]:
        row = []
        for k in range(count):
            angle = 2 * math.pi * k / count
            r = radii[k] + gap + extra
            row.append((r * math.cos(angle), centre_y + r * math.sin(angle), z))
        rows.append(row)
    front = min(rows[1], key=lambda q: q[1])
    return rows, front


def sculta_points(rows):
    return "[" + ",".join("[" + ",".join(f"({x:.4f},{y:.4f},{z:.4f})" for x, y, z in row) + "]" for row in rows) + "]"


def loft_source(sections):
    return "loft([" + ",".join(f"({z:.4f},[" + ",".join(f"({x:.4f},{y:.4f})" for x, y in ring) + "])" for z, ring in sections) + "], segs=40)"


def boot_lines(skin_positions, skin_faces, landmarks, tuck_ease=0.0):
    """Boots modelled in Sculta: a foot loft (heel to toe, built along Z and rotated so
    local Z becomes -Y) unioned with a calf shaft loft, standing on an extruded sole."""
    lines = []
    for side in ("l", "r"):
        foot, shaft, sole = clothing.boot_lofts(skin_positions, skin_faces, landmarks, side, tuck_ease)
        # Foot sections are (y, [(x, z)]); loft along local Z = -y, with local Y = z.
        foot_local = [(-y, [(x, z) for x, z in ring]) for y, ring in reversed(foot)]
        lines.append(f"_boot_foot_{side} = {loft_source(foot_local)} | rot(90, 0, 0)")
        lines.append(f"_boot_shaft_{side} = {loft_source(shaft)}")
        lines.append(f"feet_cloth__boot_{side} = _boot_foot_{side} | add(_boot_shaft_{side}) | smooth(50) | {mat('leather', LEATHER, 0.62)}")
        outline = ",".join(f"({x:.4f},{y:.4f})" for x, y in reversed(sole))
        lines.append(f"feet_cloth__sole_{side} = extrude2d([{outline}], 0.0, 0.013) | bevel(all, 0.003) | smooth(40) | {mat('sole', SOLE, 0.8)}")
    return lines


def write_skin_paint(positions, fields, landmarks, path=PAINT_OUT, facial_hair=True):
    """Per-vertex skin colour multipliers (r g b, 1 = plain skin) at rest positions in Godot
    space. The bake transfers them to the subdivided skin as vertex colours: hair roots
    and stubble under the shells, lips, flushed cheeks/nose/ears, darker eye sockets."""
    hair_root = (0.42, 0.33, 0.28)
    stubble = (0.39, 0.33, 0.31)
    lip = (0.92, 0.70, 0.68)
    flush = (1.03, 0.90, 0.86)
    socket = (0.74, 0.62, 0.6)
    e = landmarks.j["l-eye"]
    with open(path, "w") as out:
        out.write("# x y z r g b -- generated by tools/sculta/player/gen_player.py\n")
        for p in positions:
            colour = (1.0, 1.0, 1.0)
            if p[2] > 1.5:
                grain = mo.fbm(mo.mul(p, 220), 2, 51)
                hair_amount = mo.smoothstep(-0.003, 0.014, fields.hair(p) + 0.008 * (grain - 0.5))
                beard_amount = fields.density(p) * (0.88 + 0.12 * grain) if facial_hair else 0.0
                brow_amount = mo.smoothstep(-0.5, 0.4, fields.brow(p) + 0.4 * (grain - 0.5))
                lip_amount = mo.smoothstep(0.0, 0.35, fields.lips(p))
                x = abs(p[0])
                cheek = math.exp(-(((x - 0.045) / 0.02) ** 2 + ((p[2] - (e[2] - 0.035)) / 0.02) ** 2))
                nose = math.exp(-((x / 0.012) ** 2 + ((p[2] - (e[2] - 0.05)) / 0.015) ** 2)) * mo.smoothstep(e[1] + 0.01, e[1] - 0.03, p[1])
                ear = math.exp(-(((x - landmarks.ear[0]) / 0.015) ** 2 + ((p[2] - landmarks.ear[2]) / 0.03) ** 2))
                eye_socket = math.exp(-(((x - abs(e[0])) / 0.02) ** 2 + ((p[2] - e[2] + 0.002) / 0.013) ** 2)) * (1 - brow_amount)
                colour = mix_colour(colour, flush, min(1.0, 0.7 * cheek + 0.6 * nose + 0.7 * ear))
                colour = mix_colour(colour, socket, 0.8 * eye_socket)
                colour = mix_colour(colour, lip, lip_amount)
                # Inside the lips (the closed mouth's slit) is dark.
                m = landmarks.mouth
                inner = mo.smoothstep(0.002, 0.006, p[1] - m[1]) * mo.smoothstep(0.0, 0.3, fields.lips(p) + 0.3)
                colour = mix_colour(colour, (0.25, 0.12, 0.12), inner)
                colour = mix_colour(colour, stubble, beard_amount)
                colour = mix_colour(colour, hair_root, hair_amount)
            out.write("%.4f %.4f %.4f %.3f %.3f %.3f\n" % (p[0], p[2], -p[1], colour[0], colour[1], colour[2]))


def mix_colour(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def write_detail(mesh, positions, joints, fields, coarse_skin, eye_fit,
                 path=DETAIL_OUT, groom=hair_cards.scalp_hair):
    """Skin, eyes, brows, lashes, hair and beard (all with UVs) -> UV-preserving GLB.
    coarse_skin = (positions, faces, normals) of the unsubdivided skin (beard shells)."""
    skin, skin_positions, skin_faces, skin_normals = head_detail.subdivided_skin(mesh, positions)
    surface = hair_cards.Surface(skin_positions, skin_faces, skin_normals, min_z=1.40)
    eyeball, cornea = head_detail.eye_parts(mesh, eye_fit, joints, [p for p in skin_positions if p[2] > 1.5])
    parts = {
        "skin__body": skin,
        "eyes__eyeballs": eyeball,
        "eyes__corneas": cornea,
        "head__brows": head_detail.card_proxy_part("eyebrow009", "brow", positions, push=0.0004),
        "head__lashes": head_detail.card_proxy_part("eyelashes02", "lash", positions),
        "hair__cards": groom(surface, fields),
    }
    if coarse_skin:
        coarse_surface = hair_cards.Surface(*coarse_skin, min_z=1.40)
        parts["head__beard_shells"], parts["head__beard"] = hair_cards.beard(surface, coarse_surface, fields)
    head_detail.write_glb(path, parts)
    for name, part in parts.items():
        print("  %-16s %7d triangles" % (name, part.triangle_count()))
    print("wrote", path)


def main():
    os.makedirs(BUILD, exist_ok=True)
    mesh, positions, joints = build_base()
    eye_fit = positions.copy()
    sculpt_portrait(positions)
    body_positions, body_faces = group_mesh(mesh, positions, "body")
    body_normals = mo.vertex_normals(body_positions, body_faces)
    skin = (body_positions, body_faces, body_normals)
    landmarks = clothing.Landmarks(joints, body_positions)

    pieces = {}  # part name -> (positions, faces)
    tunic = clothing.tunic_body(skin, landmarks)
    pieces["chest_cloth__tunic"] = tunic
    pieces["chest_cloth__skirt"] = clothing.tunic_skirt(group_mesh(mesh, positions, "helper-skirt"), landmarks)
    pieces["legs_cloth__trousers"] = clothing.trousers(skin, landmarks)
    pieces["legs__underwear"] = clothing.underwear(skin, landmarks)
    fields = clothing.FaceFields(landmarks)
    write_skin_paint(body_positions, fields, landmarks)
    write_detail(mesh, positions, joints, fields, skin, eye_fit)
    write_joints(joints)  # includes the fitted eyeball pivots

    materials = {
        "chest_cloth__tunic": mat("linen", LINEN, 0.92),
        "chest_cloth__skirt": mat("linen", LINEN, 0.92),
        "legs_cloth__trousers": mat("wool", WOOL, 0.95),
        "legs__underwear": mat("underwear", (0.62, 0.57, 0.48), 0.9),
    }
    lines = [
        "# GENERATED by gen_player.py -- edit the generator, not this file.",
        "# Default male player built on the CC0 MakeHuman base mesh (see base/SOURCES.md).",
        "# Metres, Z up, facing -Y, feet on z=0, A-pose. OBJs come from build/ (gen_player.py).",
    ]
    for name, (piece_positions, piece_faces) in pieces.items():
        piece_positions, piece_faces, _ = mo.submesh(piece_positions, piece_faces, lambda f: True)
        mo.write_obj(os.path.join(BUILD, name + ".obj"), piece_positions, piece_faces)
        lines.append(f'{name} = load("{BUILD_REL}/{name}.obj") | smooth(180) | {materials[name]}')

    lines += boot_lines(body_positions, body_faces, landmarks)
    rows, front = belt_rings(tunic[0], 0.982, 1.027)
    lines.append(f"legs_cloth__belt = sheet({sculta_points(rows)}, t=0.004, closed=true) | smooth(60) | {mat('belt', BELT, 0.55)}")
    bx, by, bz = front[0], front[1] - 0.003, (rows[0][0][2] + rows[-1][0][2]) / 2
    lines.append(f"legs_cloth__buckle = box(0.046, 0.007, 0.052, at=({bx:.4f},{by:.4f},{bz:.4f})) | cut(box(0.032, 0.05, 0.036, at=({bx:.4f},{by:.4f},{bz:.4f}))) | bevel(all, 0.0015) | {mat('iron', IRON, 0.4)}")
    with open(SCULTA_OUT, "w") as out:
        out.write("\n".join(lines) + "\n")
    print("wrote", SCULTA_OUT)


if __name__ == "__main__":
    main()
