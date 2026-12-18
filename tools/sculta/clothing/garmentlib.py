"""Shared garment-authoring helpers for every garment generator in tools/sculta/clothing/.

A garment generator (e.g. leather_tunic/gen_leather_tunic.py) builds its pieces in
Sculta space (metres, Z up, the figure faces -Y, its left is +X) around the default
MakeHuman body, then calls `Garment.write()`, which produces:

  build/<piece>.obj          geometry of every generated piece (loaded by the .sculta)
  <garment>.sculta           assembly: loads the pieces, adds Sculta-modelled hardware,
                             assigns material names, exports build/<garment>.glb
  build/attributes.json      per-vertex garment data keyed by position (see below)
  build/rig.json             extra bones, spring chains and body colliders

Per-vertex attributes (all consumed by tools/clothing/bake_garment.gd and the
garment shaders):
  edge  (distance to the piece's free edge in metres, arc length along that edge)
        -> edge binding, saddle stitching, edge wear
  seam  (distance to the nearest sewn seam, length along it) -> seam stitching
  color (ambient occlusion, wear, dye variation, spare)
  rig   explicit weights to garment bones; the remainder is filled by weights
        transferred from the body skin at bake time.
"""
import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PLAYER_DIR = os.path.normpath(os.path.join(HERE, "..", "player"))
ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, PLAYER_DIR)

import meshops as mo  # noqa: E402
import clothing  # noqa: E402
import gen_player  # noqa: E402

SCULTA = os.environ.get("SCULTA", "/Users/havardvd/git/clones/sculta/sculta/target/release/sculta")
BLENDER = os.environ.get("BLENDER", "/Applications/Blender.app/Contents/MacOS/Blender")
EDGE_REACH = 0.06  # attributes further than this from an edge/seam are clamped
# Hip joint centres of the PlayerRig skeleton (scripts/player/player_rig.gd): the thigh bones
# pivot here, not at MakeHuman's upper-leg joints.
HIP_JOINT_HEIGHT = 0.955
HIP_JOINT_HALF_WIDTH = 0.095


def godot(p):
    """Sculta (Z up, facing -Y) -> Godot model space (Y up, facing +Z)."""
    return (p[0], p[2], -p[1])


# ---------------------------------------------------------------- body
class Body:
    """The default player body (same morphs, pose and scale as gen_player.py)."""

    def __init__(self):
        mesh, positions, joints = gen_player.build_base()
        self.mesh = mesh
        self.positions, self.faces = gen_player.group_mesh(mesh, positions, "body")
        self.normals = mo.vertex_normals(self.positions, self.faces)
        self.joints = joints
        self.landmarks = clothing.Landmarks(joints, self.positions)
        self.all_positions = positions

    @property
    def skin(self):
        return (self.positions, self.faces, self.normals)

    def j(self, name):
        return self.joints[name]

    def region_of(self, p):
        """'arm_l', 'arm_r' or 'trunk' for a body point (A-pose arms are separated by distance)."""
        j = self.joints
        trunk = min(mo.segment_distance(p, j["pelvis"], j["neck"]),
                    mo.segment_distance(p, j["l-upper-leg"], j["l-knee"]),
                    mo.segment_distance(p, j["r-upper-leg"], j["r-knee"]),
                    mo.segment_distance(p, j["neck"], j["head"]))
        for side in ("l", "r"):
            arm = min(mo.segment_distance(p, j[side + "-shoulder"], j[side + "-elbow"]),
                      mo.segment_distance(p, j[side + "-elbow"], j[side + "-hand"]))
            if arm < trunk - 0.02 and (p[0] > 0.12 if side == "l" else p[0] < -0.12):
                return "arm_" + side
        return "trunk"

    def trunk_mesh(self):
        """Body faces without the arms (collision proxy for draping)."""
        return mo.submesh(self.positions, self.faces,
                          lambda f: self.region_of(mo.centroid([self.positions[v] for v in f])) == "trunk")[:2]

    def slice_hull(self, z, keep=None, axis=2):
        """Convex hull (2D, x/y) of the trunk's horizontal section at height z."""
        if keep is None:
            keep = lambda p: self.region_of(p) == "trunk"
        points = clothing.plane_section(self.positions, self.faces, axis, z, keep)
        return clothing.convex_hull_2d([(p[0], p[1]) for p in points])


# ---------------------------------------------------------------- pieces
class Piece:
    """A garment piece: geometry plus per-vertex attributes (see module doc)."""

    def __init__(self, name, positions, faces, material):
        self.name = name
        self.positions = [tuple(p) for p in positions]
        self.faces = [list(f) for f in faces]
        self.material = material
        count = len(self.positions)
        self.edge = [(EDGE_REACH, 0.0)] * count
        self.seam = [(EDGE_REACH, 0.0)] * count
        self.color = [(1.0, 0.0, 0.5, 0.0)] * count
        self.rig = [None] * count  # None = body weights only; else {bone: weight}, rest from body

    def normals(self):
        return mo.vertex_normals(self.positions, self.faces)


def boundary_loops(faces):
    """Ordered vertex loops along the open borders of a mesh."""
    edge_uses = {}
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            key = (min(a, b), max(a, b))
            edge_uses.setdefault(key, []).append((a, b))
    nxt = {}
    for key, uses in edge_uses.items():
        if len(uses) == 1:
            a, b = uses[0]
            nxt[a] = b
    loops = []
    seen = set()
    for start in list(nxt):
        if start in seen:
            continue
        loop = [start]
        seen.add(start)
        v = nxt[start]
        while v != start and v in nxt and v not in seen:
            loop.append(v)
            seen.add(v)
            v = nxt[v]
        loops.append(loop)
    return loops


class SegmentGrid:
    """Spatial hash of line segments for nearest-segment queries."""

    def __init__(self, segments, cell=0.03):
        self.cell = cell
        self.segments = segments  # (a, b, along_a, along_b)
        self.grid = {}
        for index, (a, b, _, _) in enumerate(segments):
            lo = [min(a[k], b[k]) for k in range(3)]
            hi = [max(a[k], b[k]) for k in range(3)]
            for ix in range(math.floor(lo[0] / cell), math.floor(hi[0] / cell) + 1):
                for iy in range(math.floor(lo[1] / cell), math.floor(hi[1] / cell) + 1):
                    for iz in range(math.floor(lo[2] / cell), math.floor(hi[2] / cell) + 1):
                        self.grid.setdefault((ix, iy, iz), []).append(index)

    def nearest(self, p, reach):
        cell = self.cell
        r = int(math.ceil(reach / cell))
        cx, cy, cz = (math.floor(p[k] / cell) for k in range(3))
        best = (reach, 0.0)
        checked = set()
        for ix in range(cx - r, cx + r + 1):
            for iy in range(cy - r, cy + r + 1):
                for iz in range(cz - r, cz + r + 1):
                    for index in self.grid.get((ix, iy, iz), ()):
                        if index in checked:
                            continue
                        checked.add(index)
                        a, b, along_a, along_b = self.segments[index]
                        ab = mo.sub(b, a)
                        denominator = mo.dot(ab, ab)
                        t = 0.0 if denominator < 1e-14 else max(0.0, min(1.0, mo.dot(mo.sub(p, a), ab) / denominator))
                        d = mo.length(mo.sub(p, mo.add(a, mo.mul(ab, t))))
                        if d < best[0]:
                            best = (d, along_a + (along_b - along_a) * t)
        return best


def compute_edges(piece, loops=None):
    """Fills piece.edge from the piece's open borders (or the given vertex loops)."""
    if loops is None:
        loops = boundary_loops(piece.faces)
    segments = []
    for loop in loops:
        along = 0.0
        for i in range(len(loop)):
            a, b = piece.positions[loop[i]], piece.positions[loop[(i + 1) % len(loop)]]
            length = mo.length(mo.sub(b, a))
            segments.append((a, b, along, along + length))
            along += length
    if not segments:
        return
    grid = SegmentGrid(segments)
    piece.edge = [grid.nearest(p, EDGE_REACH) for p in piece.positions]


def compute_seams(piece, seams):
    """Fills piece.seam from analytic seams: list of (distance(p), along(p)) functions.
    distance should be metric (signed or not) near the seam."""
    result = []
    for p in piece.positions:
        best = (EDGE_REACH, 0.0)
        for distance, along in seams:
            d = abs(distance(p))
            if d < best[0]:
                best = (d, along(p))
        result.append(best)
    piece.seam = result


def compute_shading(piece, occlusion=None, tint=0.5, wear_scale=1.0, seed=0):
    """Vertex colour: r = cavity/occlusion AO, g = wear (convex ridges, edges), b = dye tint.

    Cavity comes from the mesh Laplacian (folds and creases darken, crests wear);
    `occlusion(p)` adds garment-specific contact shadow (under belts, layers)."""
    normals = piece.normals()
    nbrs = mo.neighbours(len(piece.positions), piece.faces)
    colors = []
    for i, p in enumerate(piece.positions):
        ns = nbrs[i]
        curvature = 0.0
        if ns:
            avg = mo.centroid([piece.positions[j] for j in ns])
            spacing = sum(mo.length(mo.sub(piece.positions[j], p)) for j in ns) / len(ns)
            curvature = mo.dot(mo.sub(avg, p), normals[i]) / max(spacing, 1e-4)  # >0 concave
        ao = 1.0 - 0.9 * mo.smoothstep(0.0, 0.35, curvature)
        if occlusion is not None:
            ao *= occlusion(p)
        edge_distance = piece.edge[i][0]
        noise = mo.fbm(mo.mul(p, 18.0), 3, 101 + seed)
        wear = mo.smoothstep(0.0, -0.3, curvature) * 0.7 + mo.smoothstep(0.012, 0.0, edge_distance) * 0.6
        wear = max(0.0, min(1.0, wear * wear_scale * (0.4 + 1.2 * noise)))
        colors.append((max(0.25, min(1.0, ao)), wear, tint, 0.0))
    piece.color = colors


def add_hem(piece, depth):
    """Turns every open border inward by `depth` (thickness band); band vertices copy
    their parent's attributes, with edge distance 0 (they *are* the edge)."""
    normals = piece.normals()
    edge_uses = {}
    for f in piece.faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            edge_uses.setdefault((min(a, b), max(a, b)), []).append((a, b))
    inner = {}
    for key, uses in edge_uses.items():
        if len(uses) != 1:
            continue
        a, b = uses[0]
        for v in (a, b):
            if v not in inner:
                inner[v] = len(piece.positions)
                piece.positions.append(mo.sub(piece.positions[v], mo.mul(normals[v], depth)))
                piece.edge.append((0.0, piece.edge[v][1]))
                piece.seam.append(piece.seam[v])
                c = piece.color[v]
                piece.color.append((c[0] * 0.8, c[1], c[2], c[3]))
                piece.rig.append(piece.rig[v])
        piece.faces.append([b, a, inner[a], inner[b]])


# ---------------------------------------------------------------- grids
def grid_faces(rows, columns, closed=False):
    """Quad faces of a rows x columns vertex grid (row-major); closed wraps the columns."""
    faces = []
    last_column = columns if closed else columns - 1
    for r in range(rows - 1):
        for c in range(last_column):
            c2 = (c + 1) % columns
            faces.append([r * columns + c, r * columns + c2, (r + 1) * columns + c2, (r + 1) * columns + c])
    return faces


def ray_hull_radius(hull, centre, angle):
    """Distance from centre to a convex 2D hull along `angle` (0 if no hit)."""
    direction = (math.cos(angle), math.sin(angle))
    best = 0.0
    for i in range(len(hull)):
        a, b = hull[i], hull[(i + 1) % len(hull)]
        ex, ey = b[0] - a[0], b[1] - a[1]
        det = direction[0] * (-ey) - direction[1] * (-ex)
        if abs(det) < 1e-12:
            continue
        rx, ry = a[0] - centre[0], a[1] - centre[1]
        t = (rx * (-ey) - ry * (-ex)) / det
        u = (direction[0] * ry - direction[1] * rx) / det
        if t > 0 and -1e-9 <= u <= 1 + 1e-9:
            best = max(best, t)
    return best


# ---------------------------------------------------------------- sculta helpers
def v3(p):
    return "(%.5f,%.5f,%.5f)" % (p[0], p[1], p[2])


def mat(name, color, roughness, metallic=0.0):
    return 'mat("%s", color=(%.3f, %.3f, %.3f), roughness=%.2f, metallic=%.2f)' % (name, color[0], color[1], color[2], roughness, metallic)


def frame_rotation(normal, tangent):
    """Sculta rot(rx, ry, rz) (degrees, applied X then Y then Z) that maps local +Z to
    `normal` and local +X to `tangent` (projected perpendicular to the normal)."""
    z = mo.normalize(normal)
    x = mo.normalize(mo.sub(tangent, mo.mul(z, mo.dot(tangent, z))))
    y = mo.cross(z, x)
    # Rotation matrix columns are x, y, z. Extrinsic XYZ (R = Rz * Ry * Rx).
    r20 = x[2]
    ry = math.asin(max(-1.0, min(1.0, -r20)))
    if abs(math.cos(ry)) > 1e-6:
        rx = math.atan2(y[2], z[2])
        rz = math.atan2(x[1], x[0])
    else:
        rx = math.atan2(-z[1], y[1])
        rz = 0.0
    return (math.degrees(rx), math.degrees(ry), math.degrees(rz))


# ---------------------------------------------------------------- colliders
def capsule(name, bone, a, b, radius):
    """Body collider: capsule between Sculta points a and b (stored in Godot model space;
    the bake converts it into the bone's space)."""
    centre = mo.lerp(a, b, 0.5)
    axis = mo.normalize(mo.sub(b, a))
    return {"name": name, "bone": bone, "radius": radius, "height": mo.length(mo.sub(b, a)) + 2 * radius,
            "centre": list(godot(centre)), "axis": list(godot(axis))}


def sphere(name, bone, centre, radius):
    return {"name": name, "bone": bone, "radius": radius, "height": 0.0, "centre": list(godot(centre)), "axis": [0.0, 1.0, 0.0]}


def body_colliders(body, thigh=0.075, shin=0.06, upper_arm=0.06, forearm=0.05):
    """Standard limb colliders on the PlayerRig (the trunk is garment-specific)."""
    j = body.joints
    result = []
    for side, prefix in (("l", "Left"), ("r", "Right")):
        sign = 1.0 if side == "l" else -1.0
        hip = (sign * HIP_JOINT_HALF_WIDTH, j[side + "-upper-leg"][1], HIP_JOINT_HEIGHT)
        result.append(capsule("thigh_" + side, prefix + "UpperLeg", hip, j[side + "-knee"], thigh))
        result.append(capsule("shin_" + side, prefix + "LowerLeg", j[side + "-knee"], mo.lerp(j[side + "-knee"], j[side + "-ankle"], 0.85), shin))
        result.append(capsule("arm_" + side, prefix + "UpperArm", j[side + "-shoulder"], j[side + "-elbow"], upper_arm))
        result.append(capsule("forearm_" + side, prefix + "LowerArm", j[side + "-elbow"], j[side + "-hand"], forearm))
    return result


# ---------------------------------------------------------------- blender
def blender(script, *args):
    """Runs a tools/blender script headless (never with a window)."""
    command = [BLENDER, "-b", "--factory-startup", "--python", os.path.join(ROOT, script), "--"] + [str(a) for a in args]
    result = subprocess.run(command, capture_output=True, text=True)
    if result.returncode != 0 or "GARMENT_OK" not in result.stdout:
        sys.stderr.write(result.stdout[-4000:] + result.stderr[-4000:])
        raise RuntimeError("Blender step failed: " + script)
    return result.stdout


def drape(name, directory, positions, faces, pins, collider, settings=None):
    """Drapes a cloth grid over a collision proxy with Blender (tools/blender/clothing/drape.py).
    Returns the draped positions (same order). `collider` = (positions, faces)."""
    work = os.path.join(directory, "build")
    os.makedirs(work, exist_ok=True)
    cloth_path = os.path.join(work, name + "_drape_in.obj")
    collider_path = os.path.join(work, name + "_drape_collider.obj")
    pins_path = os.path.join(work, name + "_drape_pins.txt")
    out_path = os.path.join(work, name + "_drape_out.obj")
    settings_path = os.path.join(work, name + "_drape_settings.json")
    mo.write_obj(cloth_path, positions, faces)
    mo.write_obj(collider_path, collider[0], collider[1])
    with open(pins_path, "w") as out:
        out.write("\n".join(str(i) for i in pins) + "\n")
    with open(settings_path, "w") as out:
        json.dump(settings or {}, out)
    log = blender("tools/blender/clothing/drape.py", cloth_path, pins_path, collider_path, out_path, settings_path)
    print("blender:", [line for line in log.splitlines() if "GARMENT_OK" in line][0])
    return read_obj_positions(out_path)


def read_obj_positions(path):
    positions = []
    with open(path) as f:
        for line in f:
            if line.startswith("v "):
                _, x, y, z = line.split()[:4]
                positions.append((float(x), float(y), float(z)))
    return positions


# ---------------------------------------------------------------- output
class Garment:
    """Collects pieces, Sculta lines and rig data, and writes the generator outputs."""

    def __init__(self, garment_id, directory):
        self.id = garment_id
        self.dir = directory
        self.build = os.path.join(directory, "build")
        os.makedirs(self.build, exist_ok=True)
        gdignore = os.path.join(self.build, ".gdignore")
        if not os.path.exists(gdignore):
            open(gdignore, "w").close()
        self.pieces = []
        self.sculta_lines = []
        self.bones = []      # dicts: name, parent, head, tail (Sculta space)
        self.chains = []     # dicts: root, end, end_length, + spring parameters
        self.colliders = []  # body colliders for this garment's chains (capsule()/sphere())
        self.layer_colliders = []  # shapes garments worn over this one must not pass through

    def add(self, piece):
        self.pieces.append(piece)
        return piece

    def add_bone(self, name, parent, head, tail):
        self.bones.append({"name": name, "parent": parent, "head": head, "tail": tail})

    def write(self):
        rel_build = os.path.relpath(self.build, ROOT)
        lines = [
            "# GENERATED by gen_%s.py -- edit the generator, not this file." % self.id,
            "# Garment '%s' fitted to the default MakeHuman body. Metres, Z up, facing -Y." % self.id,
            "# Pieces are named <group>__<piece>; see docs/clothing-pipeline.md.",
        ]
        attributes = {}
        for piece in self.pieces:
            path = os.path.join(self.build, piece.name + ".obj")
            mo.write_obj(path, piece.positions, piece.faces)
            lines.append('%s = load("%s/%s.obj") | smooth(180) | %s' % (piece.name, rel_build, piece.name, piece.material))
            bone_names = []
            data = {"position": [], "edge": [], "seam": [], "color": [], "rig": []}
            for i, p in enumerate(piece.positions):
                data["position"] += [round(c, 5) for c in godot(p)]
                data["edge"] += [round(piece.edge[i][0], 5), round(piece.edge[i][1], 4)]
                data["seam"] += [round(piece.seam[i][0], 5), round(piece.seam[i][1], 4)]
                data["color"] += [round(c, 3) for c in piece.color[i]]
                rig = piece.rig[i]
                data["rig"].append({k: round(w, 4) for k, w in rig.items()} if rig else None)
            attributes[piece.name] = data
            del bone_names
        lines += self.sculta_lines
        with open(os.path.join(self.dir, self.id + ".sculta"), "w") as out:
            out.write("\n".join(lines) + "\n")
        with open(os.path.join(self.build, "attributes.json"), "w") as out:
            json.dump(attributes, out, separators=(",", ":"))
        rig = {
            "bones": [{"name": b["name"], "parent": b["parent"], "head": godot(b["head"]), "tail": godot(b["tail"])} for b in self.bones],
            "chains": self.chains,
            "colliders": self.colliders,
            "layer_colliders": self.layer_colliders,
        }
        with open(os.path.join(self.build, "rig.json"), "w") as out:
            json.dump(rig, out, indent=1)
        print("wrote", os.path.join(self.dir, self.id + ".sculta"), "with", len(self.pieces), "pieces")

    def export(self, render=None):
        """Runs Sculta on the generated source: build/<id>.glb (+ optional preview PNG)."""
        command = [SCULTA, "eval", "--no-strict", "--scene", "--out", os.path.join(self.build, self.id + ".glb")]
        if render:
            command += ["--render", render, "--size", "900"]
        command.append(os.path.join(self.dir, self.id + ".sculta"))
        result = subprocess.run(command, capture_output=True, text=True, cwd=ROOT)
        status = [line for line in result.stdout.splitlines() if line.startswith(("OK", "ERR"))]
        print("sculta:", status[0] if status else result.stdout[-500:])
        if result.returncode != 0 and not os.path.exists(os.path.join(self.build, self.id + ".glb")):
            sys.stderr.write(result.stdout[-3000:] + result.stderr[-3000:])
            raise RuntimeError("Sculta export failed")
