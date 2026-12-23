"""Parametric mesh patches, swept sections and shared material batches."""

from math import cos, sin, pi, tau
from mathutils import Vector as V, Matrix
import bpy
import bmesh

MATS = {}


def sample(seq, t):
    """Uniform Catmull-Rom on [0, number of control intervals]."""
    i = min(int(t), len(seq) - 2)
    s = t - i
    a, b, c, d = seq[max(0, i - 1)], seq[i], seq[i + 1], seq[min(i + 2, len(seq) - 1)]
    return b + 0.5*s*((c-a) + s*((2*a - 5*b + 4*c - d) + s*(3*(b-c) + d-a)))


class Batch:
    def __init__(self):
        self.points, self.faces, self.uvs, self.materials = [], [], [], []

    def grid(self, mat, rows, uv=(1, 1), flip=False, caps=False):
        first = len(self.points)
        n = len(rows[0])
        for j, row in enumerate(rows):
            self.points.extend(row)
            for i in range(n):
                self.uvs.append((i * uv[0] / (n-1), j * uv[1] / (len(rows)-1)))
                idx = first + n * j + i
                if i and j:
                    f = (idx-n-1, idx-n, idx, idx-1)
                    self.faces.append(f[::-1] if flip else f)
                    self.materials.append(mat)
        if caps:
            for start, reverse in [(first, True), (first + (len(rows)-1)*n, False)]:
                f = tuple(range(start, start + n - 1))
                self.faces.append(f[::-1] if reverse != flip else f)
                self.materials.append(mat)

    def tube(self, mat, points, radii, sides=12, steps=3, up=(1,0,0), scale=1.0):
        points = list(map(V, points))
        radii = [V((r, r)) if isinstance(r, (float, int)) else V(r) for r in radii]
        count = steps * (len(points)-1)
        spine = [sample(points, i/steps) for i in range(count+1)]
        axis = V(up)
        rows = []
        for i, p in enumerate(spine):
            tangent = (spine[min(i+1,count)]-spine[max(i-1,0)]).normalized()
            axis = axis - tangent*axis.dot(tangent)
            if axis.length < 1e-5:
                axis = tangent.orthogonal()
            axis.normalize()
            across = tangent.cross(axis)
            x, y = sample(radii, i / steps)
            a, b = axis * max(.0001,x), across * max(.0001,y)
            rows.append([p+a*cos(tau*j/sides)+b*sin(tau*j/sides) for j in range(sides+1)])
        length = sum((a-b).length for a,b in zip(spine, spine[1:]))
        width = pi * max(r.x + r.y for r in radii)
        uv = (1., 1.) if mat == 'horn' else (width*scale/1.1, length*scale/1.1)
        self.grid(mat, rows, uv, caps=True)

    def ball(self, mat, center, xyz_radii, sides=16, rings=10, rotation=None, scale=1.0):
        c = V(center)
        axes = Matrix.Diagonal(V(xyz_radii))
        if rotation is not None:
            axes = (rotation if isinstance(rotation, Matrix) else rotation.to_matrix()) @ axes
        rows = []
        for j in range(rings+1):
            t = (j/rings-.5)*(pi-.004)
            rows.append([c+axes@V((cos(t)*cos(i*tau/sides), cos(t)*sin(i*tau/sides), sin(t)))
                         for i in range(sides+1)])
        x,y,z = xyz_radii
        self.grid(mat, rows, (pi*(x+y)*scale/1.1, pi*z*scale/1.1), caps=True)

    def finish(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        keys = list(dict.fromkeys(self.materials))
        for m in keys:
            mesh.materials.append(MATS[m])
        layer = mesh.uv_layers.new()
        layer.data.foreach_set('uv', [f for loop in mesh.loops for f in self.uvs[loop.vertex_index]])
        mesh.polygons.foreach_set('material_index', [keys.index(m) for m in self.materials])
        mesh.polygons.foreach_set('use_smooth', [True] * len(self.faces))
        # glTF tangent generation accepts triangles and quads. Triangulate
        # end caps only, keeping the authored diagonals on curved patch grids.
        bm = bmesh.new()
        bm.from_mesh(mesh)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(mesh)
        bm.free()
        mesh.update()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        print(name, sum(len(f)-2 for f in self.faces), 'triangles')
        return obj
