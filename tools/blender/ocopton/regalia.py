"""Ocopton's tooled waist harness, champlevé clasp and suspended reliquaries."""

from math import ceil, cos, sin, tau
from random import Random

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))
WAIST = 1.155


class Metalwork:
    """Batch the small disconnected pieces by finish."""

    def __init__(self, name, color, metal=.83, rough=.35):
        self.material = bpy.data.materials.new('Ocopton | ' + name)
        self.material.use_nodes = True
        shader = self.material.node_tree.nodes.get('Principled BSDF')
        shader.inputs['Base Color'].default_value = (*color, 1)
        shader.inputs['Metallic'].default_value = metal
        shader.inputs['Roughness'].default_value = rough
        self.verts, self.faces = [], []

    def finish(self, smooth=True):
        mesh = bpy.data.meshes.new(self.material.name)
        mesh.from_pydata(self.verts, [], self.faces)
        mesh.materials.append(self.material)
        mesh.polygons.foreach_set('use_smooth', np.full(len(self.faces), smooth))
        mesh.update()
        obj = bpy.data.objects.new(mesh.name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj

    def rings(self, rows):
        for i, row in enumerate(rows):
            start, n = len(self.verts), len(row)
            self.verts.extend(row)
            if i:
                for j in range(n):
                    a, b = start + j, start + (j + 1) % n
                    self.faces.append((a - n, b - n, b, a))

    def wire(self, path, radius, sides=5):
        normal = FRONT
        rings = []
        for i, p in enumerate(path):
            tangent = (path[min(i+1, len(path)-1)] - path[max(0, i-1)]).normalized()
            if abs(tangent.dot(normal)) > .998:
                normal = tangent.orthogonal()
            u = normal.cross(tangent).normalized()
            normal = tangent.cross(u)
            r = radius[i] if isinstance(radius, list) else radius
            rings.append([p + r * (u*cos(a) + normal*sin(a)) for a in _angles(sides)])
        self.rings(rings)

    def lathe(self, origin, profile, sides=8, axis=UP):
        u = Vector((1, 0, 0))
        v = axis.cross(u)
        self.rings([[origin + axis*z + (u*cos(a) + v*sin(a))*r for a in _angles(sides)]
                    for z, r in profile])

    def stud(self, center, radius):
        self.lathe(center, [(-radius, .0001), (0, radius), (radius, .0001)], 6)


def _angles(n):
    return [tau*i/n for i in range(n)]


def _leather(surface, gilt, bronze):
    """Bridge narrow pleats. Roll the edges over a darker inlaid strip."""
    def fit(a, h, relief):
        z = WAIST + h + .004*sin(a) + .004*(1-cos(2*a))
        out = Vector((sin(a), -cos(a), 0))
        support = max(surface(a+j*.034, z).dot(out) for j in range(-2, 3))
        p = surface(a, z)
        return p + out*(support - p.dot(out) + .007 + relief + .005*max(-h/.044, 0)**3)

    leather = Metalwork('Night hide', (.018, .023, .031), .07, .56)
    section = [(-.038, -.009), (-.044, -.002), (-.044, .002), (-.041, .004),
               (-.035, .003), (-.031, .001), (-.028, .003), (0, .005)]
    section += [(-z, d) for z, d in reversed(section[:-1])]
    segments = 128
    rows = [[fit(a, z, d) for a in _angles(segments)] for z, d in section]
    leather.rings(rows)

    def point(a, h=0, relief=0):
        # Follow the cut leather between seams instead of following the
        # cloth underneath, which would bury the inlay in the thicker seams.
        j = next(i for i in range(2, len(section)-1) if section[i][0] >= h)
        v = (h-section[j-1][0]) / (section[j][0]-section[j-1][0])
        u = (a/tau % 1)*segments
        i, k = int(u), (int(u)+1) % segments
        low = rows[j-1][i].lerp(rows[j-1][k], u-i)
        high = rows[j][i].lerp(rows[j][k], u-i)
        return low.lerp(high, v) + Vector((sin(a), -cos(a), 0))*relief

    belt = leather.finish()
    uv = belt.data.uv_layers.new()
    for i, face in enumerate(belt.data.polygons):
        v, u = divmod(i, segments)
        for loop, du, dv in zip(face.loop_indices, (0, 1, 1, 0), (0, 0, 1, 1)):
            uv.data[loop].uv = ((u+du)*4/segments, .5+section[v+dv][0]*4)

    # Fine grain and worn, stretched creases in the hide.
    rng = np.random.default_rng(261)
    grain = rng.normal(0, .04, (512, 512))
    for axis in (0, 1):
        grain += .42*np.roll(grain, 1, axis)
    grain += np.abs(rng.normal(0, .06, (512, 32)).repeat(16, axis=1))
    grain = sum(np.roll(grain, i, 1) for i in range(-2, 3)) / 5
    dx, dy = [np.roll(grain, 1, axis) - np.roll(grain, -1, axis) for axis in (1, 0)]
    data = np.stack((dx+.5, dy+.5, np.ones_like(dx), np.ones_like(dx)), -1)
    image = bpy.data.images.new('Ocopton | Goatskin', 512, 512, alpha=False, is_data=True)
    image.pixels.foreach_set(data.astype('f').ravel())
    image.pack()
    tree = leather.material.node_tree
    texture = tree.nodes.new('ShaderNodeTexImage')
    texture.image = image
    normal = tree.nodes.new('ShaderNodeNormalMap')
    tree.links.new(texture.outputs[0], normal.inputs['Color'])
    tree.links.new(normal.outputs[0], tree.nodes['Principled BSDF'].inputs['Normal'])

    # Twin wave of metal inlay with a raised boss wherever the strands cross.
    for side in (-1, 1):
        bronze.wire([point(a, side*.031, .001) for a in _angles(128)+[0]], .00175)
        gilt.wire([point(a, side*.024*sin(12*a), .0009 + side*.0006*cos(12*a))
                   for a in _angles(264)+[0]], .00125, 4)
        for a in _angles(96):
            bronze.wire([point(a+t, side*.038, .0004) for t in (0, .023, .043)], .0008, 3)
    for a in _angles(24):
        gilt.stud(point(a, 0, .002), .0047)
        bronze.stud(point(a+tau/48, 0, .001), .007)
    return point


def _clasp(center, bronze, gilt, silver, gem):
    def polar(a, r, depth):
        return center + Vector((r*cos(a), -depth, r*sin(a)))

    bronze.lathe(center, [(-.012, .001), (-.01, .049), (-.006, .055), (-.002, .056),
                          (.002, .054), (.003, .051), (0, .047), (0, .043),
                          (.002, .039), (.005, .023), (.009, .019), (.009, .001)], 60, FRONT)
    for r, d, width in [(.054, .001, .0016), (.049, .003, .001), (.042, .003, .0016),
                        (.021, .008, .0025), (.017, .012, .0016)]:
        gilt.wire([polar(a, r, d) for a in _angles(60)+[0]], width, 6)
    for i, a in enumerate(_angles(60)):
        silver.stud(polar(a, .0455, .001), .0022 if i % 5 else .0033)
    for i, a in enumerate(_angles(12)):
        # Pierced leaves on the convex disc and tiny folded claws on the stone.
        for side in (-1, 1):
            leaf = [polar(a+side*.193*sin(t*tau/2), .019+.022*t, .010-.005*t)
                    for t in (0, .12, .25, .44, .60, .81, 1.)]
            gilt.wire(leaf, [.001, .0018, .0022, .0021, .0018, .0014, .0009])
        silver.wire([polar(a, .022, .008), polar(a, .029, .009), polar(a, .037, .006)],
                    [.0005, .0025, .0004])
        if i % 2 == 0:
            silver.wire([polar(a, .019, .007), polar(a, .017, .015), polar(a, .014, .017)], .0019)
        if i % 3 == 0:
            gilt.wire([polar(a-.18, .051, 0), polar(a, .065, .003), polar(a+.18, .051, 0)], .002)
            silver.stud(polar(a, .058, .003), .0035)
    gem.lathe(center, [(.008, .015), (.014, .016), (.021, .011), (.024, .0001)], 10, FRONT)


def _chains(surface, anchor, bronze, gilt, silver, gem, gown):
    rng = Random(481)
    cloth = BVHTree.FromObject(gown, bpy.context.evaluated_depsgraph_get()) if gown else None

    def front(x, z):
        if cloth:
            # The outer panels flare over the pleats. Rest the links on
            # those panels rather than threading them into the inner robe.
            depths = [cloth.ray_cast(Vector((x+dx, -.6, z)), -FRONT)[0]
                      for dx in (-.007, 0, .007)]
            if all(depths):
                return Vector((x, min(p.y for p in depths)-.009, z))
        lo, hi = -1.38, 1.38
        for _ in range(10):
            a = (lo+hi)*.5
            if surface(a, z).x < x:
                lo = a
            else:
                hi = a
        flare = min(.08, max(0., (1.13-z)*.27))
        return Vector((x, surface(a, z).y - .015 - flare, z))

    def chain(path):
        # Pin the drape at each crest, keep links equally spaced along its arc.
        for _ in range(3):
            path = [path[0]] + [(p + 2*q + r)*.25 for p, q, r in zip(path, path[1:], path[2:])] + [path[-1]]
        lengths = np.cumsum([0.] + [(p-q).length for p, q in zip(path, path[1:])])
        count = ceil(lengths[-1]/.0105)
        for i in range(count+1):
            s = lengths[-1]*i/count
            j = min(len(path)-1, max(1, np.searchsorted(lengths, s)))
            p, q = path[j-1], path[j]
            origin = p.lerp(q, (s-lengths[j-1])/(lengths[j]-lengths[j-1]))
            axis = (q-p).normalized()
            across = axis.cross(FRONT).normalized()
            side = across*.81 + axis.cross(across)*(.59 if i%2 else -.59)
            metal = gilt if i%3 else silver
            metal.wire([origin + axis*(.0069*cos(a)) + side*(.0038*sin(a))
                        for a in _angles(8)+[0]], .0012, 4)
        return path[-1]

    for s in (-1, 1):
        start = anchor(s*.86, -.018, .004)
        gilt.stud(start, .007)
        for k in range(2):
            inner = anchor(s*(.13+.097*k), -.032, .012)
            path = [start]
            for i in range(1, 32):
                t = i/32
                p = start.lerp(inner, t)
                z = p.z - 4*t*(1-t)*(.108 - .048*k + .008*s)
                path.append(front(p.x, z) + FRONT*.004*k)
            path.append(inner)
            chain(path)

        # Uneven lengths and a slight shared windward sweep.
        for k in range(2):
            a = s*(.72-.195*k)
            root = anchor(a, -.024, .004)
            bronze.stud(root, .008)
            gilt.stud(root + FRONT*.006, .004)
            length = .222+.04*s-.083*k
            path = [root]
            for i in range(1, 29):
                t = i/28
                x = root.x + .016*t*t + .004*sin(4*t)
                path.append(front(x, root.z-length*t) + FRONT*.012)
            tip = path[-1]
            # Keep the cage clear of the fold below the chain end.
            tilt = min(0., front(tip.x, tip.z-.065).y - tip.y - .007)
            if tilt < 0:
                for i, p in enumerate(path):
                    p.y += (i/28)**4*tilt
            tip = chain(path)
            gilt.lathe(tip, [(-.021, .006), (-.019, .014), (-.016, .014), (-.013, .006), (-.009, .007),
                             (-.006, .005), (-.004, .007), (.002, .002)], 10)
            gem.lathe(tip, [(-.053, .0002), (-.032, .009), (-.019, .006)], 8)
            for j in range(7):
                angle = tau*j/7
                radius = rng.uniform(.009, .014)
                end = rng.uniform(.054, .096) if not k else .054
                loop = [tip + Vector((radius*cos(angle)+.009*t*t, radius*sin(angle)-.017*t,
                                      -.017-end*t)) for t in (0, .23, .45, .7, 1)]
                bronze.wire(loop, [.0018, .0012, .001, .001, .0002], 4)
                gilt.stud(loop[-1], .0025)


def build(surface, gown=None):
    bronze = Metalwork('Blackened bronze', (.168, .104, .059), .79, .44)
    gilt = Metalwork('Worn vermeil', (.64, .435, .211))
    silver = Metalwork('Pale electrum', (.73, .66, .49), .90, .29)
    gem = Metalwork('Midnight spinel', (.009, .095, .238), .36, .15)
    anchor = _leather(surface, gilt, bronze)
    _clasp(anchor(0, 0, .012), bronze, gilt, silver, gem)
    _chains(surface, anchor, bronze, gilt, silver, gem, gown)
    for part in (bronze, gilt, silver, gem):
        part.finish(smooth=part != gem)
