"""Layered travel cloth for the Aptyne. Coordinates in metres, -Y is front."""

from math import cos, exp, pi, sin, tau

import bpy
import numpy as np
from mathutils import Vector


def _knit(x, y, grain):
    """Interlocking wool loops. The upper half passes under the next row."""
    u = x * 16 / tau + 0.03 * np.sin(5 * y + np.sin(4 * x))
    v = y * 16 / tau + 0.06 * np.cos(3 * x + np.sin(3 * y))
    yarn = np.zeros_like(x)
    for phase in (0, 0.5):
        dx = (u + phase + 0.5) % 1 - 0.5
        dy = (v + phase + 1) % 2 - 1
        r = np.hypot(dx * 2.45, dy * 1.26)
        twist = 0.13 * np.cos(8 * np.arctan2(dy, dx) + r * 7 + x * 2)
        height = np.sqrt(np.maximum(0, 0.23 - (r - 0.77) ** 2))
        yarn = np.maximum(yarn, (1 + dy * 0.48 + twist) * height)
    return yarn * 2 - 0.74 + 0.04 * grain


def _finish(name, color, rough=0.7, metal=0, weave=False):
    mat = bpy.data.materials.new("Aptyne | " + name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1)
    nodes, links = mat.node_tree.nodes, mat.node_tree.links
    surf = nodes.get("Principled BSDF")
    surf.inputs["Base Color"].default_value = (*color, 1)
    surf.inputs["Roughness"].default_value = rough
    surf.inputs["Metallic"].default_value = metal
    if not weave:
        return mat

    # A repeating twill with four picks to a stripe, scuffed in patches.
    size = 512
    y, x = np.mgrid[:size, :size] * (tau / size)
    warp = cos(0.23) * np.cos(64 * x + 0.7 * np.sin(5 * y + np.sin(3 * x)))
    weft = np.cos(64 * y + 0.6 * np.sin(2 * x - 3 * y))
    twill = np.sin(16 * (x - y) + 0.2 * np.sin(5 * y))
    nap = warp * (0.5 + 0.45 * twill) + weft * (0.5 - 0.45 * twill)
    rng = np.random.default_rng(3846)
    grain = rng.normal(size=x.shape)
    knit = weave == "knit"
    if knit:
        nap = _knit(x, y, grain)
        surf.inputs["Specular IOR Level"].default_value = 0.27
    fade = np.sin(x + 2 * y + np.sin(5 * x)) * np.sin(y - np.cos(3 * x))
    pixels = np.ones((size, size, 4), dtype=np.float32)
    pixels[:, :, :3] = (
        np.sqrt(color)
        * np.maximum(0.12, 1.06 + (0.96 if knit else 0.29) * nap + 0.11 * grain + 0.17 * fade)[:, :, None]
    )
    for normal in (False, True):
        if normal:
            h = (2.6 if knit else 0.27) * nap + 0.027 * grain
            v = np.stack([-np.gradient(h, axis=1), -np.gradient(h, axis=0), np.ones_like(h)], -1)
            pixels[:, :, :3] = 0.5 + 0.5 * v / np.linalg.norm(v, axis=-1, keepdims=True)
        tex = nodes.new("ShaderNodeTexImage")
        tex.location = (-800, -360 if normal else 330)
        image = bpy.data.images.new(name + " " + ("normal" if normal else "color"), size, size)
        image.colorspace_settings.name = "Non-Color" if normal else "sRGB"
        image.pixels.foreach_set(pixels.clip(0, 1).ravel())
        image.pack()
        tex.image = image
        if normal:
            nm = nodes.new("ShaderNodeNormalMap")
            nm.location = (-520, -320)
            links.new(tex.outputs[0], nm.inputs["Color"])
            links.new(nm.outputs[0], surf.inputs["Normal"])
        else:
            links.new(tex.outputs[0], surf.inputs["Base Color"])
    return mat


class _Fabric:
    """Batch folds, hems, studs and stitching into one mesh per material."""

    def __init__(self, name, *args):
        self.name = name
        self.mat = _finish(name, *args)
        self.points = []
        self.uv = []
        self.quads = []

    def surface(self, fn, nx, ny, us=1.0, vs=1.0):
        # Sample top to bottom so the outward normal is dv cross du.
        for j in range(ny + 1):
            for i in range(nx + 1):
                u, v = i / nx, j / ny
                k = len(self.points)
                self.points.append(fn(u, v))
                self.uv.append((us * u, vs * (1 - v)))
                if i and j:
                    self.quads.append((k - nx - 2, k - 1, k, k - nx - 1))

    def cord(self, path, radius, sections=6):
        path = [Vector(x) for x in path]
        a = Vector((0, 0, 1))
        for i, p in enumerate(path):
            t = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
            if abs(t.dot(a)) > 0.98:
                a = t.orthogonal().normalized()
            a = (a - a.dot(t) * t).normalized()
            b = t.cross(a)
            for j in range(sections):
                r = radius(i / (len(path) - 1)) if callable(radius) else radius
                angle = tau * j / sections
                k = len(self.points)
                self.points.append(p + r * (cos(angle) * a + sin(angle) * b))
                self.uv.append((i / sections, j / sections))
                if i:
                    nxt = k + 1 if j < sections - 1 else k + 1 - sections
                    self.quads.append((k - sections, nxt - sections, nxt, k))

    def finish(self):
        mesh = bpy.data.meshes.new(self.name)
        mesh.from_pydata(self.points, [], self.quads)
        mesh.materials.append(self.mat)
        indices = np.asarray(self.quads).ravel()
        uv = mesh.uv_layers.new()
        uv.data.foreach_set("uv", np.array(self.uv, dtype=np.float32)[indices].ravel())
        mesh.polygons.foreach_set("use_smooth", np.ones(len(self.quads), dtype=bool))
        mesh.update()
        obj = bpy.data.objects.new("Aptyne | " + self.name, mesh)
        bpy.context.collection.objects.link(obj)


def _ring(a, width, front, back, z, r=0):
    return Vector(((width + r) * sin(a), (front + back) * 0.5 - ((back - front) * 0.5 + r) * cos(a), z))


def _cowl(cloth, seam, yarn):
    # The raised outer folds turn into the lining. Their hems cross above
    # the continuous underlayer as the fabric gathers on the shoulders.
    def lining(u, v):
        a = tau * (u - 0.5)
        front = (0.5 + 0.5 * cos(a)) ** 3
        drop = 0.074 + 0.097 * front + 0.008 * cos(2 * a) + 0.045 * (0.5 - 0.5 * cos(a)) ** 2
        return _ring(
            a,
            0.082 + 0.086 * v,
            -0.109 - 0.058 * v,
            0.033 + 0.05 * v,
            1.769 - drop * v + 0.018 * abs(sin(a)) - 0.016 * front * (1 - v),
        )

    cloth.surface(lining, 104, 14, 8, 1.9)
    for layer in range(7):

        def fold(u, v, lip=0, layer=layer):
            a = tau * (u - 0.5)
            k = (layer + v * 1.55) / 7.55
            front = (0.5 + 0.5 * cos(a)) ** 3
            pleat = 0.003 * sin(9 * a + v * 1.7 + layer) + 0.002 * sin(16 * a - 0.8 * layer - v)
            rolled = 0.013 * sin(v * pi * 0.93) + 0.004 * exp(-(((v - 0.935) / 0.05) ** 2))
            hang = (
                1.784
                + 0.005 * sin(a * 2 + 0.7 * layer)
                + 0.003 * sin(a * 5 + 0.7 * layer)
                - (0.089 + 0.108 * front + 0.016 * cos(2 * a)) * k
                - 0.007 * front
                - 0.042 * (0.5 - 0.5 * cos(a)) ** 2 * k
            )
            hang += 0.022 * ((sin(a) ** 2 + 0.012) ** 0.5 - 0.06) - 0.005 * sin(v * tau)
            hang += 0.016 * exp(7.15 * (cos(a + 2.2) - 1)) * k
            hang -= 0.016 * (0.5 + 0.5 * cos(a)) ** 2 * exp(-((k / 0.16) ** 2))
            hang += 0.011 * sin(2.3 * a + 1.8 * layer) * front * (0.5 + 0.5 * k)
            hang -= 0.011 * exp(-(((a - 0.51) / 0.45) ** 2) - (k / 0.10) ** 2)
            hang += 0.008 * sin(3 * a + 0.5) * front * sin(2.13 * layer)
            return _ring(
                a, 0.082 + 0.106 * k, -0.124 - 0.048 * k, 0.030 + 0.044 * k, hang, rolled + pleat + lip
            )

        cloth.surface(fold, 156, 19, 6 + layer, 0.43)
        # Bound edge with two twisted threads, plus discrete lockstitches.
        edge = [fold(i / 360, 0.68, 0.002) for i in range(361)]
        seam.cord(edge, 0.0013)
        for turn in [0, pi]:
            yarn.cord(
                [
                    fold(i / 800, 0.68, 0.002 + 0.00145 * cos(turn + tau * 160 * i / 800))
                    + Vector((0, 0, 0.00145 * sin(turn + tau * 160 * i / 800)))
                    for i in range(801)
                ],
                0.0011,
                4,
            )
        for i in range(90):
            yarn.cord(
                [fold((i + j * 0.25) / 90, 0.5 + j * 0.011, 0.0013 * sin(j * pi * 0.5)) for j in range(3)],
                0.0005,
                4,
            )


def _waist(a, z, r=0):
    # The leading leg draws the wrap forward as it passes the hip.
    lift = min(1.0, max(0.0, (1.055 - z) / 0.275))
    flare = min(1.0, max(0.0, (1.148 - z) / 0.214))
    width = 0.138 + 0.057 * flare + 0.004 * exp(-(((z - 1.143) / 0.044) ** 2))
    side = (abs(sin(a)) ** 2.5 + abs(cos(a)) ** 2.5) ** (-0.4)
    p = _ring(a, width * side, -0.117 * side, 0.108 * side, z, r)
    p.y += lift * (0.68 * p.x - 0.06 + 0.006 * exp(8 * (cos(a + 2.45) - 1)))
    return p


def _rags(cloth, seam, yarn):
    # The full under-wrap covers the pelvis even underneath the open split.
    for layer, start, length in [(0, -pi, tau), (1, -1.04, 2.36), (2, -1.62, 1.67)]:

        def panel(u, v, offset=0, layer=layer, length=length, start=start):
            a = start + length * u + v * (0.03 * sin(2 * pi * u) - 0.09 * layer)
            notch = 0.055 * abs(sin(13 * a + 0.64 * layer)) ** 28 + 0.012 * sin(51 * a)
            drop = 0.330 + 0.065 * cos(2 * a + 0.96) + 0.017 * sin(7 * a - 0.5) + layer * 0.028 - notch
            if layer:
                drop += 0.147 * (sin(pi * u) ** 0.9 - 0.42) - 0.014 * layer
            z = 1.136 - v * drop + 0.015 * sin(a - 0.5)
            fluting = (
                0.015 * sin(14 * a + v * 2) + 0.005 * sin(29 * a - v * 1.2) + 0.007 * sin(8 * a - v * 0.8)
            )
            billow = v * (0.027 + 0.038 * (0.5 - 0.5 * cos(a)) + fluting)
            return _waist(a, z, 0.004 + layer * (0.002 + 0.012 * v) + billow + offset)

        n = int(56 * length)
        cloth.surface(panel, n, 24, length * 2.1, 3.0)
        seam.cord([panel(i / n, 1) for i in range(n + 1)], 0.0015, 5)
        for side in [0, 1] if layer else []:
            seam.cord([panel(side, i / 44) for i in range(45)], 0.003, 6)
            yarn.cord([panel(0.012 + side * 0.976, i / 44, 0.001) for i in range(45)], 0.0009, 4)
        for j in range(0, n, 3):
            p = panel(j / n, 1)
            yarn.cord(
                [p, p + Vector((0.002 * sin(j), 0.002 * cos(j), -0.009 - 0.007 * sin(j)))],
                lambda v: 0.0011 - 0.0009 * v,
                4,
            )


def _belt(leather, edge, brass, jewel):
    def strap(u, v, offset=0):
        a = (u - 0.5) * tau
        z = 1.168 - 0.069 * v + 0.019 * sin(a - 0.5) + 0.004 * sin(3 * a + 1)
        return _waist(a, z, 0.005 + 0.011 * v + 0.003 * sin(pi * v) + offset)

    leather.surface(strap, 128, 9)
    # Turn in the edges of the heavy strap, showing the leather in profile.
    leather.surface(lambda u, v: strap(u, 0, -0.003 * (1 - v)), 128, 1)
    leather.surface(lambda u, v: strap(u, 1, -0.005 * v), 128, 1)
    for v in (0, 1):
        edge.cord([strap(i / 128, v) for i in range(129)], 0.0031)
        for i in range(114):
            edge.cord([strap((i + k * 0.33) / 114, 0.077 + v * 0.846, 0.0006) for k in range(3)], 0.0008, 4)
    for i in range(18):
        p = strap(i / 18, 0.5, 0.001)
        if abs(i - 9) <= 1:
            continue
        brass.cord(
            [p, strap(i / 18, 0.5, 0.004), strap(i / 18, 0.5, 0.006)],
            lambda t: 0.0045 * (1 - 0.98 * t * t),
            9,
        )
    # A small six-lobed brass clasp with recessed bezel and a polished inset.
    center = strap(0.5, 0.5, 0.005)
    normal = Vector((0, -1, 0))

    def radial(a):
        return Vector((cos(a), 0, sin(a)))

    leather.cord(
        [center + normal * d for d in (-0.011, 0.002, 0.004, 0.0045)],
        lambda t: 0.038 * (1 - t**9) + 0.0001,
        48,
    )
    for r, thickness in [(0.038, 0.003), (0.014, 0.0022)]:
        brass.cord([center + r * radial(i * tau / 72) + normal * 0.004 for i in range(73)], thickness, 8)
    for j in range(6):
        a = j * tau / 6 + pi / 6
        brass.cord(
            [
                center
                + (0.025 - 0.012 * cos(i * tau / 36)) * radial(a)
                + 0.0075 * sin(i * tau / 36) * radial(a + pi / 2)
                + normal * (0.008 + 0.003 * cos(i * tau / 36))
                for i in range(37)
            ],
            0.0018,
        )
    jewel.cord(
        [center + normal * (0.005 + 0.011 * sin(i * pi / 24)) for i in range(13)],
        lambda t: 0.013 * cos(t * pi / 2) + 0.0001,
        18,
    )


def build(skin):
    cloth = _Fabric("Midnight twill", (0.012, 0.010, 0.018), 0.85, 0, True)
    seam = _Fabric("Rolled edges", (0.027, 0.023, 0.037), 0.74)
    yarn = _Fabric("Faded braid", (0.066, 0.058, 0.068), 0.72)
    leather = _Fabric("Oxblood leather", (0.032, 0.015, 0.012), 0.61)
    edge = _Fabric("Burnished leather", (0.112, 0.059, 0.034), 0.56)
    brass = _Fabric("Antique metal", (0.40, 0.216, 0.092), 0.37, 0.82)
    jewel = _Fabric("Lapis", (0.015, 0.054, 0.17), 0.20, 0.34)
    wool = _Fabric("Coal wool", (0.006, 0.0055, 0.0058), 0.68, 0, "knit")
    binding = _Fabric("Binding", (0.007, 0.0068, 0.007), 0.88)
    thread = _Fabric("Braided wool", (0.011, 0.01, 0.0105), 0.73)
    _cowl(wool, binding, thread)
    _rags(cloth, seam, yarn)
    _belt(leather, edge, brass, jewel)
    for batch in [wool, binding, thread, cloth, seam, yarn, leather, edge, brass, jewel]:
        batch.finish()
