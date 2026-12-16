"""Minimal reader for the CC0 MakeHuman hm08 base mesh and its morph targets.

Only data is read (base/base.obj and base/targets/*.target, see base/SOURCES.md);
no MakeHuman code is used. Pure Python, no dependencies.

Coordinates returned by `BaseMesh.positions_sculta()` are Sculta's: metres, Z up,
the figure faces -Y. MakeHuman's own space is decimetres, Y up, facing +Z.
"""
import os

HERE = os.path.dirname(os.path.abspath(__file__))
BASE_DIR = os.path.join(HERE, "base")


class BaseMesh:
    """All vertices of base.obj plus the faces of every group (vertex indices are global)."""

    def __init__(self, path=os.path.join(BASE_DIR, "base.obj")):
        self.vertices = []      # MakeHuman space [x, y, z]
        self.uvs = []
        self.groups = {}        # group name -> list of faces; face = list of (vertex index, uv index)
        group = None
        with open(path) as f:
            for line in f:
                if line.startswith("v "):
                    _, x, y, z = line.split()[:4]
                    self.vertices.append([float(x), float(y), float(z)])
                elif line.startswith("vt "):
                    _, u, v = line.split()[:3]
                    self.uvs.append((float(u), float(v)))
                elif line.startswith("g "):
                    group = line.split()[1]
                    self.groups.setdefault(group, [])
                elif line.startswith("f "):
                    face = []
                    for token in line.split()[1:]:
                        parts = token.split("/")
                        uv = int(parts[1]) - 1 if len(parts) > 1 and parts[1] else -1
                        face.append((int(parts[0]) - 1, uv))
                    self.groups[group].append(face)

    def apply_target(self, name, weight):
        """Adds weight * offsets of base/targets/<name>.target (lines: index dx dy dz)."""
        if weight == 0.0:
            return
        with open(os.path.join(BASE_DIR, "targets", name + ".target")) as f:
            for line in f:
                if not line.strip() or line.startswith("#"):
                    continue
                index, dx, dy, dz = line.split()
                vertex = self.vertices[int(index)]
                vertex[0] += weight * float(dx)
                vertex[1] += weight * float(dy)
                vertex[2] += weight * float(dz)

    def group_vertex_indices(self, group):
        seen = set()
        for face in self.groups[group]:
            for vertex_index, _ in face:
                seen.add(vertex_index)
        return sorted(seen)

    def positions_sculta(self):
        """Every vertex in Sculta space (metres, Z up, facing -Y)."""
        return [(x * 0.1, -z * 0.1, y * 0.1) for x, y, z in self.vertices]
