"""Vesper's paired feeding rosettes. All local dimensions in millimetres."""

from math import cos, pi, sin, sqrt, tau
from random import Random

import bpy
import numpy as np
from mathutils import Vector


# Bezier centre lines traced outwards from the right eye, rim to luminous tip.
# The outer lobes curl back onto the temple, the shorter lobes frame the nose.
LOBES = (
    ((-9, 6), (-19, 15), (-10, 25), (-25, 39), 11.9, 3.7),
    ((3, 10), (5, 26), (23, 32), (23, 53), 14.2, 3.1),
    ((10, 3), (27, 3), (37, 22), (53, 17), 11.5, 1.4),
    ((9, -6), (19, -18), (36, -18), (38, -37), 13.1, 2.2),
    ((0, -10), (-3, -23), (-14, -30), (-8, -49), 11.7, 4.8),
    ((-10, -2), (-17, -2), (-30, -1), (-32, -14), 9.2, 1.8),
)


def _material(name, color, roughness, glow=0.0, use_color=False):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    surface = tree.nodes.get('Principled BSDF')
    surface.inputs['Base Color'].default_value = (*color, 1)
    surface.inputs['Roughness'].default_value = roughness
    if glow:
        surface.inputs['Emission Strength'].default_value = glow
        surface.inputs['Emission Color'].default_value = (*color, 1)
    if use_color:
        pigment = tree.nodes.new('ShaderNodeVertexColor')
        pigment.layer_name = 'Pigment'
        pigment.location = (-350, 200)
        tree.links.new(pigment.outputs['Color'], surface.inputs['Base Color'])
    return material


def _iris_material():
    """Pack the luminous radial fibres for use in both Cycles and glTF."""
    uv = np.linspace(-1, 1, 512, dtype=np.float32)
    x, z = np.meshgrid(uv, uv)
    radius = np.hypot(x, z)
    angle = np.arctan2(z, x)

    def band(center, spread):
        return np.exp(-((radius - center) / spread)**2)

    swirl = angle + 0.024 * np.sin(9*angle + 5*radius) + 0.018 * np.cos(27*angle - 3*radius)
    rays = 0.5 + 0.5 * np.cos(45*swirl + 6*radius + np.sin(15*angle + 11*radius))
    detail = 0.5 + 0.5 * np.sin(139*swirl + 9*radius)
    length = 0.14 + 0.07*np.sin(30*angle + 7*radius) + 0.02*np.cos(99*angle)
    flame = (rays**5 * 0.79 + detail**7 * 0.4) * band(0.43, length)
    ring = band(0.332, 0.033) + band(0.798, 0.028) * 0.25
    pigment = np.stack((
        0.042*flame + 0.09*ring,
        0.011*band(0.55, 0.26) + 0.32*flame + 0.33*ring,
        0.25*band(0.5, 0.24) + 0.94*flame + 0.74*ring + 0.20*band(0.8, 0.03),
        np.ones_like(radius),
    ), axis=2)
    pigment[radius < 0.302] = (0.0003, 0.0004, 0.002, 1)
    pixels = bpy.data.images.new("Vesper • coronal fibres", 512, 512, alpha=False)
    pixels.colorspace_settings.name = 'sRGB'
    pixels.pixels.foreach_set(pigment.clip(0, 1).ravel())
    pixels.pack()
    material = _material("Noctilucent iris", (0.001, 0.003, 0.017), .18, 4.4)
    tree = material.node_tree
    tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = .12
    texture = tree.nodes.new('ShaderNodeTexImage')
    texture.image = pixels
    texture.location = (-360, -180)
    tree.links.new(texture.outputs['Color'], tree.nodes['Principled BSDF'].inputs['Emission Color'])
    return material


class _Surface:
    """Batch each bilateral structure into a single object with continuous normals."""
    def __init__(self, material):
        self.material = material
        self.vertices = []
        self.data = []
        self.faces = []

    def vertex(self, co, data=None):
        self.vertices.append(co * .001)
        self.data.append(data)
        return len(self.vertices) - 1

    def bridge(self, a, b, reverse=False):
        count = max(len(a), len(b))
        for i in range(count):
            j = (i + 1) % count
            if len(a) == 1:
                face = (a[0], b[j], b[i])
            elif len(b) == 1:
                face = (a[i], a[j], b[0])
            else:
                face = (a[i], a[j], b[j], b[i])
            self.faces.append(face[::-1] if reverse else face)

    def ellipsoid(self, center, radii, segments=6, steps=4, pupil=False):
        scale = Vector(radii)
        previous = []
        for i in range(steps + 1):
            a = pi*i/steps
            row = []
            for j in range(1 if i in (0, steps) else segments):
                theta = tau*j/segments
                p = Vector((sin(a)*cos(theta), -cos(a), sin(a)*sin(theta)))
                uv = (0.5 + 0.5*p.x, 0.5 + 0.5*p.z) if pupil else None
                row.append(self.vertex(center + p*scale, uv))
            if previous:
                self.bridge(previous, row, True)
            previous = row

    def finish(self):
        name = self.material.name
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, (), self.faces)
        mesh.materials.append(self.material)
        if self.data[0] is not None:
            if len(self.data[0]) == 2:
                uv = mesh.uv_layers.new()
                for loop in mesh.loops:
                    uv.data[loop.index].uv = self.data[loop.vertex_index]
            else:
                pigment = mesh.color_attributes.new('Pigment', 'BYTE_COLOR', 'POINT')
                for entry, rgb in zip(pigment.data, self.data):
                    entry.color = (*rgb, 1)
        mesh.polygons.foreach_set("use_smooth", [True]*len(mesh.polygons))
        mesh.update()
        bpy.context.collection.objects.link(bpy.data.objects.new(name, mesh))


def _lobe(side, spec, t, theta):
    a, b, c, d, width, lift = spec
    u = 1-t
    x, z = a*u**3 + 3*b*t*u*u + 3*c*u*t*t + d*t**3
    dx, dz = ((b-a)*u*u + (c-b)*2*t*u + (d-c)*t*t).normalized()
    # The blade is inflated near the root, then tapers into a curled filament.
    shape = (u**2 * (.44 + 3.5*t + 5*t*t) + .017)
    ridge = 4.4*pi*sin(theta) + .7*sin(8*t + lift) + .25*sin(3*theta + 6*t)
    vein = (.5 + .5*cos(2*ridge))**3
    w = sin(theta) * width * shape
    x, z = x+w*dz, z-w*dx
    temple = max(0, x)/53
    depth = -155 + 32*temple**1.95 - lift*sin(pi*t) - 10*t**6
    depth -= (width*.70 + vein*.95 + .3*sin(ridge*3))*shape*cos(theta)
    base = Vector((.009, .003, .023))
    ridges = Vector((.11, .042, .068)) * (.85 + .77*vein + .24*sin(2.6*ridge))
    bud = base.lerp(ridges, t**.9).lerp(Vector((.47, .17, .062)), t**5)
    return Vector((side*(39+x), depth, 1914+z)), bud


def _petals(side, flesh, spots, tips, rng):
    for controls in LOBES:
        spec = [Vector(p) for p in controls[:4]] + list(controls[4:])
        # Unequal arc sampling reserves 75% of the flutes for the visible face.
        angles = [pi*(i/33 - .5) for i in range(33)] + [pi*(.5+i/11) for i in range(11)]
        last = []
        for i in range(25):
            row = [flesh.vertex(*_lobe(side, spec, i/24, theta)) for theta in angles]
            if last:
                flesh.bridge(last, row, side < 0)
            else:
                flesh.faces.append(tuple(row[::-1] if side > 0 else row))
            last = row
        flesh.faces.append(tuple(last[::-1] if side < 0 else last))
        tip, _ = _lobe(side, spec, 1, 0)
        tips.ellipsoid(tip, (.54, .55, .82), 12, 8)
        # Each pearly follicle sits on the actual fluted surface.
        visible = []
        for _ in range(110):
            t = rng.triangular(.11, .90, .43)
            location, _ = _lobe(side, spec, t, rng.uniform(-1.25, 1.25))
            if any((other - location).length_squared < 2.15 for other in visible):
                continue
            visible.append(location)
            r = rng.uniform(.085, .27)
            spots.ellipsoid(location, (r, r+.075, r), segments=5, steps=3)


def _lashes(side, lash, center):
    for k in range(25):
        angle = tau * k / 25
        radius = Vector((cos(angle), 0, sin(angle)))
        tangent = Vector((-sin(angle), 0, cos(angle)))
        previous = []
        size = .73+.24*cos(k*11)
        for i in range(8):
            t = i/7
            r = (1.68 * (1-t**1.6) + .04) * size
            origin = center + radius * (9.4 + size*t**1.3*5.6)
            origin.y -= 1.2 + 6.8*sin(t*2.83)
            origin += tangent * (side*1.9*t**1.45)
            row = []
            for j in range(8):
                v = tau*j/8
                p = origin + tangent * (r*cos(v)) + Vector((0, r*sin(v), 0))
                row.append(lash.vertex(p, (.012+t*.016, .003+t*.008, .031+t*.045)))
            if previous:
                lash.bridge(previous, row, True)
            else:
                lash.faces.append(tuple(row))
            previous = row
        lash.faces.append(tuple(previous[::-1]))


def build(skin):
    """Add a pair of mirrored, self-lit rosettes with individually scattered pores."""
    rng = Random(743)
    lobes = _Surface(_material('Calyx • fluted membrane', (.12, .05, .1), .42, use_color=True))
    lashes = _Surface(_material('Calyx • hooked rim', (.021, .009, .06), .31, use_color=True))
    iris = _Surface(_iris_material())
    glints = _Surface(_material('Corneal reflections', (.74, .9, 1), .14, 3.7))
    tips = _Surface(_material('Amber sensory buds', (1, .38, .044), .22, 15.0))
    spots = _Surface(_material('Phosphor flecks', (.52, .63, 1.0), .26, 1.26))
    for side in (-1, 1):
        center = Vector((39*side, -158, 1914))
        _petals(side, lobes, spots, tips, rng)
        _lashes(side, lashes, center)
        iris.ellipsoid(center, (10.5, 8.5, 10.5), 64, 28, True)
        for x, z, r in [(-2.5, 3.45, .61), (-1, 4.27, .22), (3.8, -2.4, .19)]:
            y = -8.5*sqrt(1-(x*x+z*z)/10.5**2)
            glints.ellipsoid(center + Vector((x, y, z)), (r, r*.45, r), 10, 6)
    for surface in (lobes, lashes, iris, glints, tips, spots):
        surface.finish()
