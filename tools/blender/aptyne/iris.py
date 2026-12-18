"""Aptyne's paired feeding rosettes. All local dimensions in millimetres."""

from math import cos, pi, sin, sqrt, tau
from random import Random

import bpy
import numpy as np
from mathutils import Vector


# Bezier centre lines traced outwards from the right eye, rim to luminous tip.
# The outer lobes curl back onto the temple, the shorter lobes frame the nose.
LOBES = (
    ((-9, 6), (-23, 13), (-16, 28), (-25, 39), 13.2, 3.7),
    ((3, 10), (1, 31), (29, 31), (24, 53), 15.1, 3.1),
    ((10, 3), (33, -4), (38, 26), (53, 17), 12.9, 1.4),
    ((9, -6), (15, -25), (33, -16), (39, -37), 14.2, 2.2),
    ((0, -10), (2, -27), (-15, -33), (-8, -49), 12.9, 4.8),
    ((-10, -2), (-17, -4), (-32, 5), (-32, -14), 9.2, 1.8),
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

    # Thin glassy radial fibres flare on the lower and left banks. The
    # near-black rim reflects the light from the pupil along a second arc.
    u = angle + .004 * np.sin(9*angle + 5*radius)
    rays = .5 + .5*np.cos(34*u + 1.6*radius + .66*np.sin(15*angle))
    detail = .5 + .5*np.sin(107*u - 6*radius)
    length = .14 + .064*np.sin(27*angle + 5*radius) + .037*np.cos(48*angle)
    azimuth = .78 - .18*np.sin(angle) - .15*np.cos(2*angle-.25)
    flame = (rays**5 + detail**6 * .21) * band(.411, length) * azimuth
    halo = band(.39, .121) * azimuth
    crescent = band(.78, .127) * np.maximum(-z, 0)**2
    blue = band(.565, .222) * (.49 + .45*rays + .2*detail)
    pigment = np.stack((
        .029*flame + .0009*halo,
        .36*flame + .056*halo + .053*crescent + .002*blue,
        .227*blue + 1.32*flame + .53*halo + .185*crescent,
        np.ones_like(radius),
    ), axis=2)
    pigment[radius < .349] = (.00003, .00005, .0005, 1)
    pixels = bpy.data.images.new("Aptyne • coronal fibres", 512, 512, alpha=False)
    pixels.colorspace_settings.name = 'sRGB'
    pixels.pixels.foreach_set(pigment.clip(0, 1).ravel())
    pixels.pack()
    material = _material("Noctilucent iris", (0.001, 0.003, 0.017), .16, 5.5)
    tree = material.node_tree
    tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = .07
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
                co = p*scale
                if pupil and p.y < 0:
                    # Recess the pupil and swell the limbal ring.
                    r = sin(a)
                    co.y += 1.1 * max(0, 1 - (r/.42)**2)**2
                    co.y -= .52 * max(0, 1 - ((r-.76)/.13)**2)**2
                row.append(self.vertex(center + co, uv))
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
    ridge = 6.1*pi*sin(theta) + 1.05*sin(5*t + lift) + .64*sin(4*theta + 7*t)
    vein = (.5 + .5*cos(2*ridge))**4
    w = sin(theta) * width * shape
    x, z = x+w*dz, z-w*dx
    temple = max(0, x)/53
    depth = -161.5 + 31*temple**1.95 - lift*sin(pi*t) - 14*t**6
    # Keep the upper lobes clear of the forehead folds as they arc back.
    if d.y > 30:
        depth -= 3*t*(2-t)
    depth -= (width*.91 + vein*.69 + .18*sin(ridge*3))*shape*cos(theta)
    base = Vector((.003, .001, .010))
    ridges = Vector((.094, .042, .075)) * (.84 + .72*vein + .13*sin(2.6*ridge))
    bud = base.lerp(ridges, t**1.4).lerp(Vector((.47, .17, .062)), t**5)
    return Vector((side*(39+x), depth, 1914+z)), bud


def _petals(side, flesh, spots, tips, rng):
    for controls in LOBES:
        spec = [Vector(p) for p in controls[:4]] + list(controls[4:])
        # Unequal arc sampling reserves most of the flutes for the visible face.
        angles = [pi*(i/84 - .5) for i in range(84)] + [pi*(.5+i/18) for i in range(18)]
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
        tips.ellipsoid(tip, (.72, .69, .92), 12, 8)
        # Each pearly follicle sits on the actual fluted surface.
        visible = []
        for _ in range(136):
            t = rng.triangular(.11, .90, .43)
            location, _ = _lobe(side, spec, t, rng.uniform(-1.25, 1.25))
            if any((other - location).length_squared < 2.0 for other in visible):
                continue
            visible.append(location)
            r = rng.uniform(.128, .311)
            spots.ellipsoid(location, (r, r+.075, r), segments=5, steps=3)


def _lashes(side, lash, center):
    for k in range(31):
        angle = tau * k / 31
        radius = Vector((cos(angle), 0, sin(angle)))
        tangent = Vector((-sin(angle), 0, cos(angle)))
        previous = []
        size = .91+.19*cos(k*11)
        for i in range(8):
            t = i/7
            r = (1.78 * (1-t**1.9) + .04) * size
            origin = center + radius * (9.25 + size*t**1.4*7.65)
            origin.y -= 1.2 + 7.4*sin(t*2.81)
            origin += tangent * (side*2.5*t**1.53)
            row = []
            for j in range(8):
                v = tau*j/8
                p = origin + tangent * (r*cos(v)) + Vector((0, r*sin(v), 0))
                row.append(lash.vertex(p, (.009+t*.012, .003+t*.007, .026+t*.009)))
            if previous:
                lash.bridge(previous, row, True)
            else:
                lash.faces.append(tuple(row))
            previous = row
        lash.faces.append(tuple(previous[::-1]))


def build(skin):
    """Add a pair of mirrored, self-lit rosettes with individually scattered pores."""
    rng = Random(743)
    lobes = _Surface(_material('Calyx • fluted membrane', (.12, .05, .1), .36, use_color=True))
    lashes = _Surface(_material('Calyx • hooked rim', (.021, .009, .06), .265, use_color=True))
    socket = _Surface(_material('Orbital bulbs', (.006, .001, .012), .32))
    iris = _Surface(_iris_material())
    glints = _Surface(_material('Corneal reflections', (.42, .76, 1), .14, 5.9))
    tips = _Surface(_material('Amber sensory buds', (1, .38, .044), .22, 15.0))
    spots = _Surface(_material('Phosphor flecks', (.48, .53, 1.0), .23, 1.72))
    for side in (-1, 1):
        center = Vector((39*side, -164.5, 1914))
        socket.ellipsoid(center + Vector((0, 21, 0)), (25, 22, 25), 48, 24)
        _petals(side, lobes, spots, tips, rng)
        _lashes(side, lashes, center)
        iris.ellipsoid(center, (10.5, 8.5, 10.5), 64, 40, True)
        for x, z, r in [(-2.21, 2.55, .81), (-1.35, 3.08, .39), (-.59, 3.34, .19), (3.6, -2.4, .21)]:
            y = -8.5*sqrt(1-(x*x+z*z)/10.5**2)
            glints.ellipsoid(center + Vector((x, y, z)), (r, r*.45, r), 10, 6)
    for surface in (socket, lobes, lashes, iris, glints, tips, spots):
        surface.finish()
