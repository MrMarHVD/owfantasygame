"""Small pure-Python mesh helpers used by gen_player.py (no dependencies).

Meshes are (positions, faces): positions a list of (x, y, z) tuples, faces a list
of vertex-index lists (quads or triangles).
"""
import math


# ---------------------------------------------------------------- vectors
def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def length(a):
    return math.sqrt(dot(a, a))


def normalize(a):
    n = length(a)
    return (a[0] / n, a[1] / n, a[2] / n) if n > 1e-12 else (0.0, 0.0, 0.0)


def lerp(a, b, t):
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def smoothstep(edge0, edge1, value):
    t = min(1.0, max(0.0, (value - edge0) / (edge1 - edge0)))
    return t * t * (3.0 - 2.0 * t)


def rotate(v, axis, angle):
    """Rodrigues rotation of v about the unit vector axis."""
    c, s = math.cos(angle), math.sin(angle)
    k = axis
    return add(add(mul(v, c), mul(cross(k, v), s)), mul(k, dot(k, v) * (1.0 - c)))


def segment_distance(p, a, b):
    ab = sub(b, a)
    t = max(0.0, min(1.0, dot(sub(p, a), ab) / max(dot(ab, ab), 1e-12)))
    return length(sub(p, add(a, mul(ab, t))))


def centroid(points):
    n = float(len(points))
    return (sum(p[0] for p in points) / n, sum(p[1] for p in points) / n, sum(p[2] for p in points) / n)


# ---------------------------------------------------------------- mesh topology
def submesh(positions, faces, face_filter):
    """Faces for which face_filter(face) is true, compactly re-indexed. Returns (positions, faces, old_indices)."""
    kept = [f for f in faces if face_filter(f)]
    used = sorted({v for f in kept for v in f})
    remap = {old: new for new, old in enumerate(used)}
    return [positions[i] for i in used], [[remap[v] for v in f] for f in kept], used


def vertex_normals(positions, faces):
    normals = [(0.0, 0.0, 0.0)] * len(positions)
    for f in faces:
        # Newell normal works for quads and triangles, area weighted.
        n = (0.0, 0.0, 0.0)
        for i in range(len(f)):
            a, b = positions[f[i]], positions[f[(i + 1) % len(f)]]
            n = add(n, ((a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])))
        for v in f:
            normals[v] = add(normals[v], n)
    return [normalize(n) for n in normals]


def neighbours(vertex_count, faces):
    result = [set() for _ in range(vertex_count)]
    for f in faces:
        for i in range(len(f)):
            a, b = f[i], f[(i + 1) % len(f)]
            result[a].add(b)
            result[b].add(a)
    return result


def boundary_vertices(faces):
    edge_count = {}
    for f in faces:
        for i in range(len(f)):
            key = tuple(sorted((f[i], f[(i + 1) % len(f)])))
            edge_count[key] = edge_count.get(key, 0) + 1
    result = set()
    for (a, b), count in edge_count.items():
        if count == 1:
            result.add(a)
            result.add(b)
    return result


def laplacian_smooth(positions, faces, iterations, factor=0.5, weights=None, pinned=()):
    """Moves vertices toward their neighbour average. weights[i] scales the step per vertex."""
    nbrs = neighbours(len(positions), faces)
    pinned = set(pinned)
    current = list(positions)
    for _ in range(iterations):
        nxt = list(current)
        for i, ns in enumerate(nbrs):
            if not ns or i in pinned:
                continue
            avg = centroid([current[j] for j in ns])
            w = factor * (1.0 if weights is None else weights[i])
            nxt[i] = lerp(current[i], avg, w)
        current = nxt
    return current


def catmull_clark(positions, faces):
    """One Catmull-Clark subdivision step (quads/triangles in, quads out). Open boundaries
    use the standard crease rules, so hems keep their outline."""
    face_points = [centroid([positions[v] for v in f]) for f in faces]
    edge_faces = {}
    for fi, f in enumerate(faces):
        for i in range(len(f)):
            key = tuple(sorted((f[i], f[(i + 1) % len(f)])))
            edge_faces.setdefault(key, []).append(fi)
    edge_index = {}
    new_positions = list(positions)
    edge_points = {}
    for key, adjacent in edge_faces.items():
        a, b = positions[key[0]], positions[key[1]]
        if len(adjacent) == 2:
            p = centroid([a, b, face_points[adjacent[0]], face_points[adjacent[1]]])
        else:
            p = lerp(a, b, 0.5)
        edge_points[key] = p
    # Vertex points.
    vertex_faces = [[] for _ in positions]
    vertex_edges = [[] for _ in positions]
    for fi, f in enumerate(faces):
        for v in f:
            vertex_faces[v].append(fi)
    for key in edge_faces:
        vertex_edges[key[0]].append(key)
        vertex_edges[key[1]].append(key)
    for v, p in enumerate(positions):
        if not vertex_faces[v]:
            continue
        boundary = [k for k in vertex_edges[v] if len(edge_faces[k]) == 1]
        if boundary:
            if len(boundary) == 2:
                m = add(lerp(positions[boundary[0][0]], positions[boundary[0][1]], 0.5),
                        lerp(positions[boundary[1][0]], positions[boundary[1][1]], 0.5))
                new_positions[v] = add(mul(p, 0.75), mul(m, 0.125))
            continue
        n = len(vertex_faces[v])
        f_avg = centroid([face_points[fi] for fi in vertex_faces[v]])
        r_avg = centroid([lerp(positions[k[0]], positions[k[1]], 0.5) for k in vertex_edges[v]])
        new_positions[v] = mul(add(add(f_avg, mul(r_avg, 2.0)), mul(p, n - 3.0)), 1.0 / n)
    base = len(new_positions)
    face_index = []
    for fp in face_points:
        face_index.append(len(new_positions))
        new_positions.append(fp)
    for key, p in edge_points.items():
        edge_index[key] = len(new_positions)
        new_positions.append(p)
    new_faces = []
    for fi, f in enumerate(faces):
        k = len(f)
        for i in range(k):
            prev_key = tuple(sorted((f[i - 1], f[i])))
            next_key = tuple(sorted((f[i], f[(i + 1) % k])))
            new_faces.append([f[i], edge_index[next_key], face_index[fi], edge_index[prev_key]])
    del base
    return new_positions, new_faces


def write_obj(path, positions, faces):
    with open(path, "w") as out:
        out.write("# generated by tools/sculta/player/gen_player.py\n")
        for p in positions:
            out.write("v %.6f %.6f %.6f\n" % p)
        for f in faces:
            out.write("f " + " ".join(str(v + 1) for v in f) + "\n")


# ---------------------------------------------------------------- noise
def _hash3(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 144665) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def value_noise(p, seed=0):
    """Smooth deterministic 3D value noise in [0, 1] with unit lattice spacing."""
    x, y, z = p
    ix, iy, iz = math.floor(x), math.floor(y), math.floor(z)
    fx, fy, fz = x - ix, y - iy, z - iz
    ux, uy, uz = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy), fz * fz * (3 - 2 * fz)
    result = 0.0
    for dx in (0, 1):
        wx = ux if dx else 1 - ux
        for dy in (0, 1):
            wy = uy if dy else 1 - uy
            for dz in (0, 1):
                wz = uz if dz else 1 - uz
                result += wx * wy * wz * _hash3(ix + dx, iy + dy, iz + dz, seed)
    return result


def fbm(p, octaves=3, seed=0):
    total, amplitude, norm = 0.0, 1.0, 0.0
    for octave in range(octaves):
        total += amplitude * value_noise((p[0] * 2 ** octave, p[1] * 2 ** octave, p[2] * 2 ** octave), seed + octave)
        norm += amplitude
        amplitude *= 0.5
    return total / norm
