"""Raised thornwork, eclipse pectoral and braided cincture for the Aptyne robe."""

from math import cos, pi, sin, tau
from random import Random

import bpy
from mathutils import Vector

FRONT = Vector((0, -1, 0))
UP = Vector((0, 0, 1))
TILE = 0.36


class _Detail:
    """Sweep an optionally tapered section along a path. UVs follow the yarn."""

    def __init__(self):
        self.points, self.faces, self.uv = [], [], []

    def tube(self, path, radius, sides=6, twist=False, flat=1.0):
        p = list(map(Vector, path))
        distance = 0.0
        v = FRONT
        for i, point in enumerate(p):
            t = (p[min(i + 1, len(p) - 1)] - p[max(0, i - 1)]).normalized()
            if abs(t.dot(v)) > 0.999:
                v = UP if abs(t.z) < 0.9 else FRONT
            u = v.cross(t).normalized()
            v = t.cross(u)
            r = radius[i] if isinstance(radius, list) else radius
            start = len(self.points)
            prev = distance
            if i:
                distance += (point - p[i - 1]).length
            for j in range(sides):
                angle = tau * j / sides
                # Three counterlaid cords roll together along the cincture.
                # Keep vertices on the ridges so smoothing preserves the valleys.
                scale = 1.
                if twist:
                    scale = .69 if j % 4 == 0 else (1.105 if j % 4 == 2 else .994)
                    angle -= tau * 8.5 * distance
                self.points.append(point + (u * cos(angle) + v * sin(angle) * flat) * (r * scale))
                if i:
                    a, b = start + j, start + (j + 1) % sides
                    self.faces.append((a - sides, b - sides, b, a))
                    circumference = tau * r / sides
                    self.uv.extend(((prev, j * circumference), (prev, (j + 1) * circumference),
                                    (distance, (j + 1) * circumference), (distance, j * circumference)))

    def finish(self, name, material):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.points, [], self.faces)
        mesh.materials.append(material)
        layer = mesh.uv_layers.new(name='UVMap')
        for loop, (u, v) in zip(layer.data, self.uv):
            loop.uv = u / TILE, v / TILE
        for face in mesh.polygons:
            face.use_smooth = True
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


def _front(surface, x, z):
    """Find the point where a pattern projected in the robe's front plane lands."""
    a, b = -1.42, 1.42
    for _ in range(12):
        angle = (a + b) / 2
        p = surface(angle, z)
        if p.x < x:
            a = angle
        else:
            b = angle
    return p


def _belt(surface, rope):
    # Two slightly uneven wraps. Both ends tuck under the knot at the hip.
    for side in (-1, 1):
        path = []
        for i in range(127):
            a = 0.69 + tau * i / 126
            z = 1.27 + side * 0.0175 + 0.009 * sin(a - 1.2) + 0.004 * cos(3 * a)
            path.append(surface(a, z) + Vector((sin(a), -cos(a), 0)) * 0.0175)
        # The rope bridges narrow pleats rather than creasing into each one.
        loop = path[:-1]
        loop = [(loop[j - 1] + p * 2 + loop[(j + 1) % len(loop)]) / 4
                for j, p in enumerate(loop)]
        rope.tube(loop + [loop[0]], 0.0195, 12, twist=True)
    center = surface(0.69, 1.264) + Vector((0.013, -0.029, 0))
    path = []
    for i in range(65):
        a = tau * i / 64
        path.append(center + Vector((0.018 * (sin(a) + 2 * sin(2 * a)),
                                     0.025 * sin(3 * a),
                                     0.015 * (cos(a) - 2 * cos(2 * a)))))
    rope.tube(path, 0.0185, 12, twist=True)
    rng = Random(133)
    for s, length in ((-1, 0.52), (1, 0.335)):
        path = []
        for i in range(46):
            t = i / 45
            x = center.x + s * (0.017 + 0.02 * t) - 0.013 * sin(5 * t)
            z = center.z - t * length
            p = _front(surface, x, z)
            path.append(Vector((x, min(path[-1].y if path else center.y, p.y - 0.026), z)))
        # The loose ends hang vertically even where the skirt widens.
        for i in (-2, -3):
            path[i].y = path[-1].y
        for _ in range(6):
            smooth = [(p + q * 2 + r) / 4 for p, q, r in zip(path, path[1:], path[2:])]
            path = [path[0]] + smooth + [path[-1]]
        rope.tube(path, 0.0135, 12, twist=True)
        end = path[-1]
        for j in range(4):
            ring = [end + Vector((0.016 * cos(a * tau / 10), 0.016 * sin(a * tau / 10), 0.006 * (1 - j)))
                    for a in range(11)]
            rope.tube(ring, 0.0046, 5)
        for j in range(16):
            angle = tau * j / 16
            spread = rng.uniform(0.005, 0.026)
            height = rng.uniform(0.085, 0.138)
            strand = []
            for i in range(6):
                t = i / 5
                r = spread * (0.26 + 0.66 * sin(t * 2.8) + 0.22 * t)
                strand.append(end + Vector((r * cos(angle) + t * 0.003 * sin(8 * t + j),
                                            r * sin(angle) - t * 0.012, -height * t)))
            rope.tube(strand, [0.004, 0.0045, 0.004, 0.0036, 0.0029, 0.00035], 3)


def _eclipse(surface, disc, metal):
    center = surface(0, 1.55) + FRONT * 0.013

    def polar(a, r, depth):
        return center + Vector((sin(a) * r, -depth, -cos(a) * r))

    # Convex black woven inset enclosed in a worn double lip.
    rings = [(0, 0.012), (0.038, 0.011), (0.074, 0.008), (0.098, 0.003),
             (0.103, -0.003), (0.098, -0.026), (0, -0.026)]
    for i, (r, depth) in enumerate(rings):
        for j in range(48):
            a = j * tau / 48
            disc.points.append(polar(a, r, depth))
            if i:
                k = i * 48 + j
                n = i * 48 + (j + 1) % 48
                face = (k - 48, k, n, n - 48)
                if i == 1:
                    face = face[:3]
                if i == len(rings) - 1:
                    face = (k - 48, k, n - 48)
                disc.faces.append(face)
    for face in disc.faces:
        disc.uv.extend((disc.points[k].x, disc.points[k].z) for k in face)
    for r, depth, thickness in ((0.099, 0.003, 0.0065), (0.091, 0.005, 0.0018)):
        metal.tube([polar(tau * j / 52, r, depth) for j in range(53)], thickness, 5)
    for j in range(28):
        angle = tau * j / 28
        length = (0.038 + 0.089 * max(0, cos(angle)) ** 2) * (0.79 if j % 2 else 1)
        # Only the little clasps on the rim continue beneath the capelet.
        if cos(angle) < 0.01:
            length = 0.006
        start = polar(angle, 0.091, 0.005)
        mid = polar(angle, 0.105, 0.002)
        tip = polar(angle, 0.105 + length, 0)
        if cos(angle) >= 0.01:
            tip = _front(surface, tip.x, tip.z) + FRONT * 0.005
        metal.tube([start, (start + mid) / 2 + FRONT * 0.006, mid, mid.lerp(tip, 0.55), tip],
                   [0.002, 0.0045, 0.005, 0.0029, 0.0003], 4)


def _thornwork(surface, metal, thread):
    # Two crossing vines taper to one long point a hand's width above the hem.
    for side in (-1, 1):
        points, roots, radii = [], [], []
        for i in range(85):
            t = i / 84
            z = 1.394 - 1.245 * t
            angle = 4.5 * pi * t
            width = 0.067 * (1 - 0.81 * t ** 4)
            x = width * cos(angle) * side
            p = _front(surface, x, z)
            points.append(p + FRONT * (0.006 + 0.0033 * side * sin(angle)))
            # The inner yarn loops back across the thorns and narrows near the hem.
            inner = width * 0.72 * cos(angle + 0.74 * sin(t * pi)) * side
            roots.append(_front(surface, inner, z) + FRONT * 0.003)
            radii.append(0.0032 * min(1, (1 - t) * 8 + 0.04, t * 45 + 0.04))
        thread.tube(roots, [r * 0.58 for r in radii], 4, flat=0.55)
        metal.tube(points, radii, 4, flat=0.7)
        for i in range(4, 79, 9):
            p = points[i]
            x = p.x
            sign = 1 if x >= 0 else -1
            path = []
            for j in range(6):
                t = j / 5
                z = p.z + 0.086 * t
                offset = (0.096 * sign - x) * (t * t * 0.68 + t * 0.32)
                path.append(_front(surface, x + offset, z) + FRONT * 0.005)
            metal.tube(path, [0.0028, 0.0026, 0.0023, 0.0017, 0.001, 0.0002], 4)


def build(surface, materials):
    metal = bpy.data.materials.new('Aptyne | Tarnished pewter')
    metal.use_nodes = True
    shader = metal.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value = (0.205, 0.148, 0.099, 1)
    shader.inputs['Metallic'].default_value = 0.76
    shader.inputs['Roughness'].default_value = 0.48
    rope, disc, pewter, thread = (_Detail() for _ in range(4))
    _belt(surface, rope)
    _eclipse(surface, disc, pewter)
    _thornwork(surface, pewter, thread)
    return [rope.finish('Cincture and tassels', materials['rope']),
            disc.finish('Black sun', materials['disc']),
            pewter.finish('Sun rays and thorns', metal),
            thread.finish('Couched thread', materials['thread'])]
