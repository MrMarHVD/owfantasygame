"""Textured head and skin parts of the player (used by gen_player.py).

Sculta drops texture coordinates, so every part that needs UVs bypasses it and is
written by this module straight into assets/models/player/player_male_detail.glb:

- `skin__body`: the MakeHuman skin, Catmull-Clark subdivided once in Python with its
  CC0 MakeHuman UVs carried along (face-varying), so the CC0 MakeHuman skin texture fits.
- `eyes__*`: MakeHuman's high-poly eyes (fitted proxy, CC0) with their iris texture
  UVs, plus a cornea shell; per-vertex colour carries the lid occlusion.
- `head__brows`, `head__lashes`: MakeHuman eyebrow/eyelash card proxies (CC0).
- hair and beard cards from hair_cards.py.

Coordinates are Sculta's (metres, Z up, facing -Y) until `write_glb`, which converts
to glTF/Godot axes (Y up, facing +Z).
"""
import json
import math
import os
import struct

import meshops as mo

HERE = os.path.dirname(os.path.abspath(__file__))
PROXY_DIR = os.path.join(HERE, "base", "proxies")


# ---------------------------------------------------------------- MakeHuman proxies
def fit_proxy(name, positions):
    """Places a MakeHuman proxy (base/proxies/<name>.obj + .mhclo) on the morphed base
    mesh. Each proxy vertex is a weighted sum of three base vertices plus an offset scaled
    by the base mesh's current size (MakeHuman's own fitting rule). Returns
    (positions, faces as [(vertex, uv), ...], uvs) in Sculta space."""
    references = []
    scales = {}
    in_verts = False
    with open(os.path.join(PROXY_DIR, name + ".mhclo")) as f:
        for line in f:
            words = line.split()
            if not words or words[0].startswith("#"):
                continue
            if words[0] in ("x_scale", "y_scale", "z_scale"):
                scales[words[0][0]] = (int(words[1]), int(words[2]), float(words[3]))
                continue
            if words[0] == "verts":
                in_verts = True
                continue
            if in_verts:
                if len(words) == 1 and words[0].isdigit():
                    references.append(((int(words[0]), 0, 0), (1.0, 0.0, 0.0), (0.0, 0.0, 0.0)))
                elif len(words) == 9 and words[0].isdigit():
                    references.append(((int(words[0]), int(words[1]), int(words[2])),
                                       tuple(float(w) for w in words[3:6]), tuple(float(w) for w in words[6:9])))
                else:
                    in_verts = False

    # MakeHuman axes x, y (up), z (forward) are Sculta x, z, -y.
    def axis_scale(key, sculta_axis):
        a, b, denominator = scales[key]
        return abs(positions[a][sculta_axis] - positions[b][sculta_axis]) / denominator

    sx, sy, sz = axis_scale("x", 0), axis_scale("y", 2), axis_scale("z", 1)
    fitted = []
    for (i, j, k), (wi, wj, wk), (dx, dy, dz) in references:
        p = mo.add(mo.add(mo.mul(positions[i], wi), mo.mul(positions[j], wj)), mo.mul(positions[k], wk))
        fitted.append(mo.add(p, (dx * sx, -dz * sz, dy * sy)))

    uvs, faces = [], []
    with open(os.path.join(PROXY_DIR, name + ".obj")) as f:
        for line in f:
            if line.startswith("vt "):
                _, u, v = line.split()[:3]
                uvs.append((float(u), float(v)))
            elif line.startswith("f "):
                face = []
                for token in line.split()[1:]:
                    parts = token.split("/")
                    face.append((int(parts[0]) - 1, int(parts[1]) - 1))
                faces.append(face)
    return fitted, faces, uvs


# ---------------------------------------------------------------- skin with UVs
def subdivided_skin(mesh, positions):
    """The body group, one Catmull-Clark step, with face-varying UVs subdivided
    linearly alongside (face point = average, edge point = midpoint of that face's
    corners), so UV seams stay sharp. Returns a Part."""
    raw_faces = mesh.groups["body"]
    vertex_faces = [[v for v, _ in f] for f in raw_faces]
    used = sorted({v for f in vertex_faces for v in f})
    remap = {old: new for new, old in enumerate(used)}
    base_positions = [positions[i] for i in used]
    base_faces = [[remap[v] for v in f] for f in vertex_faces]
    new_positions, new_faces = mo.catmull_clark(base_positions, base_faces)
    corner_uvs = []
    for f in raw_faces:
        uv = [(mesh.uvs[t][0], 1.0 - mesh.uvs[t][1]) for _, t in f]  # OBJ v points up, glTF v down
        k = len(f)
        centre = (sum(u for u, _ in uv) / k, sum(v for _, v in uv) / k)
        for i in range(k):
            previous, current, following = uv[i - 1], uv[i], uv[(i + 1) % k]
            corner_uvs.append([current, _mid(current, following), centre, _mid(previous, current)])
    normals = mo.vertex_normals(new_positions, new_faces)
    part = Part("skin")
    for face, uvs in zip(new_faces, corner_uvs):
        part.add_polygon([(new_positions[v], normals[v], uv) for v, uv in zip(face, uvs)], keys=face)
    part.compute_tangents()
    return part, new_positions, new_faces, normals


def _mid(a, b):
    return ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5)


# ---------------------------------------------------------------- generic part
class Part:
    """Triangle mesh with per-vertex position, normal, uv and optional uv2, colour and
    tangent (Sculta space). Vertices are shared by `key` + uv so seams split cleanly."""

    def __init__(self, material):
        self.material = material
        self.positions, self.normals, self.uvs, self.uv2s, self.colors, self.tangents = [], [], [], [], [], []
        self.indices = []
        self._lookup = {}

    def vertex(self, position, normal, uv, uv2=(0.0, 0.0), color=(1.0, 1.0, 1.0, 1.0), tangent=None, key=None):
        if key is not None:
            lookup_key = (key, round(uv[0], 6), round(uv[1], 6))
            if lookup_key in self._lookup:
                return self._lookup[lookup_key]
        index = len(self.positions)
        self.positions.append(position)
        self.normals.append(normal)
        self.uvs.append(uv)
        self.uv2s.append(uv2)
        self.colors.append(color)
        self.tangents.append(tangent if tangent is not None else (1.0, 0.0, 0.0, 1.0))
        if key is not None:
            self._lookup[lookup_key] = index
        return index

    def add_polygon(self, corners, keys=None):
        """corners: [(position, normal, uv), ...] (fan-triangulated; quads split on the shorter diagonal)."""
        ids = [self.vertex(p, n, uv, key=None if keys is None else keys[i]) for i, (p, n, uv) in enumerate(corners)]
        self.add_indices(ids)

    def add_indices(self, ids):
        if len(ids) == 4:
            d02 = mo.length(mo.sub(self.positions[ids[0]], self.positions[ids[2]]))
            d13 = mo.length(mo.sub(self.positions[ids[1]], self.positions[ids[3]]))
            if d13 < d02:
                ids = [ids[1], ids[2], ids[3], ids[0]]
        for i in range(1, len(ids) - 1):
            self.indices += [ids[0], ids[i], ids[i + 1]]

    def compute_tangents(self):
        """Per-vertex tangents (with handedness in w) from the UV layout, for normal maps."""
        count = len(self.positions)
        tan = [[0.0, 0.0, 0.0] for _ in range(count)]
        bit = [[0.0, 0.0, 0.0] for _ in range(count)]
        for t in range(0, len(self.indices), 3):
            i, j, k = self.indices[t:t + 3]
            e1, e2 = mo.sub(self.positions[j], self.positions[i]), mo.sub(self.positions[k], self.positions[i])
            du1, dv1 = self.uvs[j][0] - self.uvs[i][0], self.uvs[j][1] - self.uvs[i][1]
            du2, dv2 = self.uvs[k][0] - self.uvs[i][0], self.uvs[k][1] - self.uvs[i][1]
            det = du1 * dv2 - du2 * dv1
            if abs(det) < 1e-12:
                continue
            r = 1.0 / det
            sdir = mo.mul(mo.sub(mo.mul(e1, dv2), mo.mul(e2, dv1)), r)
            tdir = mo.mul(mo.sub(mo.mul(e2, du1), mo.mul(e1, du2)), r)
            for v in (i, j, k):
                for a in range(3):
                    tan[v][a] += sdir[a]
                    bit[v][a] += tdir[a]
        for v in range(count):
            n = self.normals[v]
            t = tuple(tan[v])
            t = mo.sub(t, mo.mul(n, mo.dot(n, t)))
            if mo.length(t) < 1e-12:
                t = mo.cross(n, (0.0, 0.0, 1.0)) if abs(n[2]) < 0.9 else mo.cross(n, (1.0, 0.0, 0.0))
            t = mo.normalize(t)
            w = -1.0 if mo.dot(mo.cross(n, t), tuple(bit[v])) < 0.0 else 1.0
            self.tangents[v] = (t[0], t[1], t[2], w)

    def triangle_count(self):
        return len(self.indices) // 3


# ---------------------------------------------------------------- eyes
EYE_RADIUS = 0.0122


def eye_parts(mesh, positions, joints, skin_positions):
    """MakeHuman's high-poly eyes (CC0, iris texture UVs), shrunk about their front to a
    real eyeball radius, plus a slightly bulging cornea shell per eye. Vertex colour R
    holds the eyelid occlusion (dark where the lids sit close over the ball)."""
    fitted, faces, uvs = fit_proxy("eyes_high-poly", positions)
    # The proxy carries its own cornea shell, mapped to the texture's white disc in the
    # corner; it is replaced by our glossy cornea, so keep only the ball.
    faces = [f for f in faces if not all(uvs[t][0] > 0.85 and uvs[t][1] < 0.15 for _, t in f)]
    ball_vertices = {v for f in faces for v, _ in f}
    eyeball = Part("eye")
    cornea = Part("cornea")
    grid = PointGrid(skin_positions, 0.01)
    for side in ("l", "r"):
        helper = mesh.group_vertex_indices(f"helper-{side}-eye")
        centre = mo.centroid([positions[i] for i in helper])
        gaze = mo.normalize(mo.sub(joints[side + "-eye-target"], joints[side + "-eye"]))
        sign = 1.0 if side == "l" else -1.0
        side_vertices = {i for i in ball_vertices if fitted[i][0] * sign > 0}
        proxy_radius = sum(mo.length(mo.sub(fitted[i], centre)) for i in side_vertices) / len(side_vertices)
        front = mo.add(centre, mo.mul(gaze, proxy_radius))
        scale = EYE_RADIUS / proxy_radius
        new_centre = mo.sub(front, mo.mul(gaze, EYE_RADIUS + 0.0005))
        # Keep the rig pivot on the resized ball, not the original proxy helper.
        joints[side + '-eye-pivot'] = new_centre
        placed = {}
        for i in side_vertices:
            placed[i] = mo.add(new_centre, mo.mul(mo.sub(fitted[i], centre), scale))
        for face in faces:
            if face[0][0] not in side_vertices:
                continue
            corners = []
            for v, t in face:
                p = placed[v]
                n = mo.normalize(mo.sub(p, new_centre))
                occlusion = _lid_occlusion(p, n, grid)
                corners.append((p, n, (uvs[t][0], 1.0 - uvs[t][1]), occlusion))
            ids = [eyeball.vertex(p, n, uv, color=(occ, occ, occ, 1.0), key=("e", side, v))
                   for (p, n, uv, occ), (v, _) in zip(corners, face)]
            eyeball.add_indices(ids[::-1] if _faces_inward(corners, new_centre) else ids)
        _add_cornea(cornea, new_centre, gaze, side)
    return eyeball, cornea


def _faces_inward(corners, centre):
    a, b, c = corners[0][0], corners[1][0], corners[2][0]
    normal = mo.cross(mo.sub(b, a), mo.sub(c, a))
    return mo.dot(normal, mo.sub(a, centre)) < 0


def _lid_occlusion(p, n, grid):
    """1 = open to the light, toward 0 under the lids (distance to the nearest skin point)."""
    distance = grid.nearest_distance(p)
    return 0.2 + 0.8 * mo.smoothstep(0.0005, 0.005, distance)


def _add_cornea(part, centre, gaze, side):
    """Sphere slightly larger than the eyeball whose front cap bulges over the iris
    (the cornea), as a glossy transparent shell. Built in a local frame around the gaze."""
    up = (0.0, 0.0, 1.0)
    right = mo.normalize(mo.cross(gaze, up))
    up = mo.cross(right, gaze)
    rings, segments = 12, 24
    radius = EYE_RADIUS + 0.0003
    grid_ids = []
    for ring in range(rings + 1):
        theta = math.pi * 0.62 * ring / rings  # cap only: hidden back half omitted
        row = []
        for segment in range(segments):
            phi = 2.0 * math.pi * segment / segments
            # Bulge: the iris region (theta < ~33 deg) rises by up to 0.6 mm.
            bulge = 0.0006 * max(0.0, 1.0 - (theta / 0.58) ** 2)
            r = radius + bulge
            direction = mo.add(mo.mul(gaze, math.cos(theta)),
                               mo.add(mo.mul(right, math.sin(theta) * math.cos(phi)), mo.mul(up, math.sin(theta) * math.sin(phi))))
            p = mo.add(centre, mo.mul(direction, r))
            uv = (0.5 + 0.5 * math.sin(theta) * math.cos(phi), 0.5 + 0.5 * math.sin(theta) * math.sin(phi))
            row.append(part.vertex(p, direction, uv, uv2=(theta, 0.0)))
            if ring == 0:
                break
        grid_ids.append(row)
    for ring in range(rings):
        for segment in range(segments):
            nxt = (segment + 1) % segments
            if ring == 0:
                a = grid_ids[0][0]
                part.indices += [a, grid_ids[1][segment], grid_ids[1][nxt]]
                continue
            a, b = grid_ids[ring][segment], grid_ids[ring][nxt]
            c, d = grid_ids[ring + 1][nxt], grid_ids[ring + 1][segment]
            part.indices += [a, d, c, a, c, b]
    # Make triangles face outward.
    for t in range(0, len(part.indices), 3):
        i, j, k = part.indices[t:t + 3]
        normal = mo.cross(mo.sub(part.positions[j], part.positions[i]), mo.sub(part.positions[k], part.positions[i]))
        if mo.dot(normal, mo.sub(part.positions[i], centre)) < 0:
            part.indices[t + 1], part.indices[t + 2] = k, j


# ---------------------------------------------------------------- brows and lashes
def card_proxy_part(name, material, positions, push=0.0, tangent_along=None):
    """A fitted MakeHuman card proxy (eyebrow or eyelash strip) as a Part. `push` moves it
    outward along its normals (metres) to clear the skin."""
    fitted, faces, uvs = fit_proxy(name, positions)
    normals = mo.vertex_normals(fitted, [[v for v, _ in f] for f in faces])
    part = Part(material)
    for face in faces:
        corners = []
        for v, t in face:
            p = mo.add(fitted[v], mo.mul(normals[v], push))
            corners.append((p, normals[v], (uvs[t][0], 1.0 - uvs[t][1])))
        part.add_polygon(corners, keys=[v for v, _ in face])
    return part


# ---------------------------------------------------------------- spatial queries
class PointGrid:
    def __init__(self, points, cell):
        self.points = points
        self.cell = cell
        self.cells = {}
        for i, p in enumerate(points):
            self.cells.setdefault(self._key(p), []).append(i)

    def _key(self, p):
        return (math.floor(p[0] / self.cell), math.floor(p[1] / self.cell), math.floor(p[2] / self.cell))

    def nearest(self, p, max_reach=4):
        kx, ky, kz = self._key(p)
        best, best_index = float("inf"), -1
        for reach in range(1, max_reach + 1):
            for dx in range(-reach, reach + 1):
                for dy in range(-reach, reach + 1):
                    for dz in range(-reach, reach + 1):
                        if max(abs(dx), abs(dy), abs(dz)) != reach and reach > 1:
                            continue
                        for i in self.cells.get((kx + dx, ky + dy, kz + dz), ()):
                            q = self.points[i]
                            d = (q[0] - p[0]) ** 2 + (q[1] - p[1]) ** 2 + (q[2] - p[2]) ** 2
                            if d < best:
                                best, best_index = d, i
            if best_index >= 0 and math.sqrt(best) < reach * self.cell:
                break
        return best_index, math.sqrt(best)

    def nearest_distance(self, p):
        return self.nearest(p)[1]


# ---------------------------------------------------------------- glTF writer
def write_glb(path, parts):
    """Writes {node name: Part} as a binary glTF 2.0 file (one mesh + material per part),
    converting Sculta axes (Z up, facing -Y) to glTF (Y up, facing +Z)."""
    binary = bytearray()
    buffer_views, accessors, meshes, nodes, materials = [], [], [], [], []
    material_index = {}

    def add_view(data, target):
        while len(binary) % 4:
            binary.append(0)
        buffer_views.append({"buffer": 0, "byteOffset": len(binary), "byteLength": len(data), "target": target})
        binary.extend(data)
        return len(buffer_views) - 1

    def add_accessor(values, kind, width):
        flat = [c for v in values for c in v] if width > 1 else list(values)
        view = add_view(struct.pack("<%df" % len(flat), *flat), 34962)
        accessor = {"bufferView": view, "componentType": 5126, "count": len(values), "type": kind}
        if kind == "VEC3" and width == 3:
            accessor["min"] = [min(v[i] for v in values) for i in range(3)]
            accessor["max"] = [max(v[i] for v in values) for i in range(3)]
        accessors.append(accessor)
        return len(accessors) - 1

    def godot(v):
        return (v[0], v[2], -v[1])

    for name, part in parts.items():
        if not part.indices:
            continue
        if part.material not in material_index:
            material_index[part.material] = len(materials)
            materials.append({"name": part.material, "pbrMetallicRoughness": {"metallicFactor": 0.0}})
        attributes = {
            "POSITION": add_accessor([godot(p) for p in part.positions], "VEC3", 3),
            "NORMAL": add_accessor([mo.normalize(godot(n)) for n in part.normals], "VEC3", 3),
            "TEXCOORD_0": add_accessor(part.uvs, "VEC2", 2),
            "TEXCOORD_1": add_accessor(part.uv2s, "VEC2", 2),
            "COLOR_0": add_accessor(part.colors, "VEC4", 4),
            "TANGENT": add_accessor([godot(t[:3]) + (t[3],) for t in part.tangents], "VEC4", 4),
        }
        index_view = add_view(struct.pack("<%dI" % len(part.indices), *part.indices), 34963)
        accessors.append({"bufferView": index_view, "componentType": 5125, "count": len(part.indices), "type": "SCALAR"})
        meshes.append({"name": name, "primitives": [{"attributes": attributes, "indices": len(accessors) - 1,
                                                     "material": material_index[part.material]}]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    document = {
        "asset": {"version": "2.0", "generator": "tools/sculta/player/head_detail.py"},
        "scene": 0, "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes, "meshes": meshes, "materials": materials,
        "accessors": accessors, "bufferViews": buffer_views, "buffers": [{"byteLength": len(binary)}],
    }
    json_bytes = json.dumps(document, separators=(",", ":")).encode()
    json_bytes += b" " * ((4 - len(json_bytes) % 4) % 4)
    while len(binary) % 4:
        binary.append(0)
    total = 12 + 8 + len(json_bytes) + 8 + len(binary)
    with open(path, "wb") as out:
        out.write(struct.pack("<III", 0x46546C67, 2, total))
        out.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        out.write(json_bytes)
        out.write(struct.pack("<II", len(binary), 0x004E4942))
        out.write(binary)
