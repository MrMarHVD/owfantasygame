"""Croncle swords. The local X axis runs from the middle of the grip to the tip."""
from math import cos, sin, tau

import bpy
from mathutils import Vector


# Linear albedos. Keep the cutting planes and old wire inlay lighter than
# the heat-blue flats so the edge reads even under diffuse overcast skies.
STEEL, EDGE, FULLER, IRON, SILVER, HIDE, LACE, GEM = range(8)
FINISHES = (
    ("Blued steel", (.120, .154, .204), .88, .32),
    ("Honed edge", (.48, .54, .62), .88, .21),
    ("Fuller", (.033, .044, .067), .83, .37),
    ("Black iron", (.046, .052, .075), .85, .34),
    ("Old silver", (.30, .33, .38), .88, .29),
    ("Hide", (.012, .008, .011), .02, .69),
    ("Binding", (.035, .026, .028), .04, .58),
    ("Cabochon", (.073, .026, .145), .45, .19),
)


def _material(label, color, metal, roughness):
    name = 'Croncle sword · ' + label
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1)
    bsdf = mat.node_tree.nodes.get('Principled BSDF')
    bsdf.inputs['Base Color'].default_value = mat.diffuse_color
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = roughness
    return mat


def equip(grip, axis, scale=1.0):
    """Link one sword in world coordinates and return the object."""
    length = axis.normalized()
    up = Vector((0, 0, 1)) if abs(length.z) < .9999 else Vector((1, 0, 0))
    normal = length.cross(up).normalized()
    width = normal.cross(length)
    verts, faces, finish, smooth = [], [], [], []

    def face(indices, material, rounded=False):
        faces.append(indices)
        finish.append(material)
        smooth.append(rounded)

    def loft(rings, mat, rounded=False):
        """Connect CCW sections viewed from the far end of the sweep."""
        start = len(verts)
        n = len(rings[0])
        materials = [mat] * n if isinstance(mat, int) else mat
        for i, ring in enumerate(rings):
            base = len(verts)
            verts.extend(ring)
            if i:
                for j in range(n):
                    a, b = base + j, base + (j + 1) % n
                    face((a - n, b - n, b, a), materials[j], rounded)
        face(tuple(reversed(range(start, start + n))), materials[0])
        face(tuple(range(len(verts) - n, len(verts))), materials[0])

    def lathe(profile, mat, n=12, aspect=1, rounded=False):
        loft([[(x, r * cos(i * tau / n), r * aspect * sin(i * tau / n))
               for i in range(n)] for x, r in profile], mat, rounded)

    def chase(path, mat, n=5, aspect=1, rounded=False):
        """Sweep an elliptical rib on an XY curve, using its true tangent."""
        rings = []
        for j, (x, y, z, radius) in enumerate(path):
            a, b = path[max(j - 1, 0)], path[min(j + 1, len(path) - 1)]
            u = Vector((a[1] - b[1], b[0] - a[0], 0)).normalized()
            rings.append([(x + u.x * radius * cos(i * tau / n),
                           y + u.y * radius * cos(i * tau / n),
                           z + radius * aspect * sin(i * tau / n))
                          for i in range(n)])
        loft(rings, mat, rounded)

    # Blade with a recessed narrow fuller, stepped shoulders and a long
    # taper. The cutting bevel widens at the transition into the point.
    sections = [
        (.119, .029, .0065), (.175, .029, .0065), (.194, .034, .006),
        (.220, .028, .0057), (.315, .025, .005), (.62, .021, .0044),
        (.98, .016, .0037), (1.155, .011, .003), (1.26, .0001, .0001)]
    cross = [(1, 0), (.77, .73), (.24, 1), (.18, .73),
             (-.18, .73), (-.24, 1), (-.77, .73), (-1, 0)]
    cross += [(-y, -z) for y, z in cross[1:-1]]
    loft([[(x, y * w, z * h) for y, z in cross] for x, w, h in sections],
         [EDGE, STEEL, SILVER, FULLER, SILVER, STEEL, EDGE] * 2)

    # A pointed langet extends from the collar over the heel of the blade.
    def diamond(profile, mat):
        loft([[(x, w, 0), (x, .42*w, .81*h), (x, 0, h), (x, -.42*w, .81*h),
               (x, -w, 0), (x, -.42*w, -.81*h), (x, 0, -h), (x, .42*w, -.81*h)]
              for x, w, h in profile], mat)

    diamond([(.076, .012, .013), (.102, .051, .023), (.119, .057, .024),
             (.144, .035, .018), (.158, .026, .014), (.23, .001, .004)], IRON)

    for side in (-1, 1):
        # Winged guard and outer thorn. Each sweep has a raised silver
        # arris on both sides that forks at the base.
        quillon = [(.112, .026, .032), (.109, .049, .024), (.109, .070, .017),
                   (.113, .090, .012), (.122, .112, .009), (.135, .129, .005),
                   (.158, .149, .0004)]
        chase([(x, side*y, 0, r) for x, y, r in quillon],
              [IRON, STEEL, IRON, IRON, IRON, STEEL, IRON, IRON], 8, .78)
        chase([(.109, side*.072, 0, .013), (.094, side*.087, 0, .009),
               (.078, side*.097, 0, .005), (.051, side*.101, 0, .0003)], IRON, 6)
        chase([(.123, side*.035, 0, .019), (.142, side*.043, 0, .011),
               (.161, side*.044, 0, .006), (.193, side*.036, 0, .0003)], IRON, 8, .65)
        for f in (-1, 1):
            chase([(x, side*y, f*r*.78, .12*r) for x, y, r in quillon], SILVER, 4)
            chase([(.138, side*.021, f*.014, .0024), (.149, side*.017, f*.012, .0015),
                   (.163, side*.010, f*.011, .001), (.21, 0, f*.007, .0003)], SILVER, 4)
            # The same forked motif is repeated in miniature as inlaid wire.
            for x, w, h in sections[3:5]:
                chase([(x, 0, f*h*.8, .0011), (x+.022, side*w*.48, f*h*.90, .0010),
                       (x+.033, side*w*.35, f*h*.95, .0008),
                       (x+.049, 0, f*h*.71, .0004)], SILVER, 4)
                chase([(x+.013, side*w*.25, f*h, .0007),
                       (x+.022, side*w*.69, f*h*.77, .0004)], SILVER, 4)

    for f in (-1, 1):
        # Octagonal stone in a filigree silver setting.
        rings = []
        for depth, r in [(.015, .018), (.023, .021), (.026, .019), (.0265, .015)]:
            rings.append([(.115 + r * cos(i*tau/12), f*r*sin(i*tau/12), f*depth)
                          for i in range(12)])
        loft(rings, SILVER)
        loft([[ (.115 + r * cos(i*tau/8), f*r*sin(i*tau/8), f*depth)
                 for i in range(8)] for depth, r in [(.026, .0157), (.031, .012), (.034, .007)]], GEM)

        # Four bent claws anchoring each jewel.
        for i in range(4):
            angle = tau * (i + .5) / 4
            loft([[ (.115 + r*cos(angle) + size*cos(j*tau/6),
                     f * (r*sin(angle) + size*sin(j*tau/6)), f*depth)
                    for j in range(6)]
                  for r, size, depth in [(.018, .003, .023), (.017, .0029, .027),
                                        (.014, .0024, .030), (.013, .001, .031)]], STEEL)

    # Two overlapping leather windings over the oval core.
    lathe([(-.113, .020), (-.093, .018), (-.014, .019), (.080, .020), (.092, .021)], HIDE, 16, .88)
    for strand in (0, 1):
        rings = []
        for i in range(145):
            t = i / 144
            theta = -t * tau * 9 + strand * tau/2
            r = .018 + .002*t
            rings.append([(-.098 + .18*t + d, (r+h)*cos(theta), (r+h)*.88*sin(theta))
                          for d, h in [(-.005, 0), (-.004, .002), (0, .003), (.005, .001), (.005, -.001)]])
        loft(rings, LACE if strand else HIDE, True)

    for x in [-.105, .085]:
        lathe([(x-.011, .019), (x-.007, .024), (x+.007, .024), (x+.011, .019)], IRON, 16)
        for offset in [-.005, .005]:
            c = x + offset
            lathe([(c-.0018, .023), (c, .025), (c+.0018, .023)], SILVER, 16)
    # Pointed scent-stopper pommel.
    lathe([(-.19, .0005), (-.173, .016), (-.144, .029), (-.136, .029),
           (-.121, .018), (-.112, .015)], [STEEL, IRON] * 5, 10, .86)
    lathe([(-.146, .028), (-.143, .031), (-.137, .031), (-.134, .027)], SILVER, 10, .86)
    for side in (-1, 1):
        chase([(-.135, .020*side, 0, .009), (-.127, .034*side, 0, .005),
               (-.112, .045*side, 0, .0004)], IRON)

    name = "Croncle · " + ("longsword" if scale >= 1 else "shortsword")
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([scale * (x * length + y * width + z * normal) for x, y, z in verts], [], faces)
    for style in FINISHES:
        mesh.materials.append(_material(*style))
    mesh.polygons.foreach_set("material_index", finish)
    mesh.polygons.foreach_set("use_smooth", smooth)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = grip
    bpy.context.collection.objects.link(obj)
    return obj
