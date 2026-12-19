"""Rebuild inventory stills with Blender 5.3 from the project root.

blender -b --factory-startup --python tools/blender/cinematic_gear/render.py
Append -- <item_id> ... to render a subset, or -- --draft for small proofs.
"""

import argparse
import random
import sys
from math import cos, pi, sin, tau
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.world = bpy.data.worlds.new("Softbox")
scene.world.color = (0.14, 0.17, 0.23)
scene.render.engine = "CYCLES"
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 5
scene.render.film_transparent = True
scene.render.image_settings.color_mode = "RGBA"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.resolution_percentage = 100


def finish(name, rgb, metallic=0, rough=0.5, grain=0, depth=0.003, stretch=1):
    mat = bpy.data.materials.new(name)
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    shader = nodes.get("Principled BSDF")
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Base Color"].default_value = (*rgb, 1)
    if grain:
        scale = nodes.new("ShaderNodeVectorMath")
        scale.operation = "MULTIPLY"
        scale.inputs[1].default_value = (grain, grain, grain / stretch)
        link(nodes.new("ShaderNodeTexCoord").outputs["Object"], scale.inputs[0])
        noise = nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = 1
        noise.inputs["Detail"].default_value = 4
        link(scale.outputs[0], noise.inputs[0])
        tint = nodes.new("ShaderNodeValToRGB")
        for stop, value, pos in zip(tint.color_ramp.elements, (0.24, 1.3), (0.28, 0.68)):
            stop.color = (*[c * value for c in rgb], 1)
            stop.position = pos
        link(noise.outputs[0], tint.inputs[0])
        link(tint.outputs[0], shader.inputs["Base Color"])
        bump = nodes.new("ShaderNodeBump")
        bump.inputs["Distance"].default_value = depth
        link(noise.outputs[0], bump.inputs["Height"])
        link(bump.outputs[0], shader.inputs["Normal"])
    return mat


gold = finish("Brass", (0.86, 0.402, 0.075), 0.8, 0.27)
iron = finish("Iron", (0.164, 0.205, 0.26), 0.84, 0.35, 88, 0.0007, 3)
steel = finish("Blue steel", (0.39, 0.49, 0.62), 0.84, 0.29, 140, 0.00035, 3)
edge = finish("Honed", (0.84, 0.9, 0.96), 0.79, 0.23)
oak = finish("Heartwood", (0.4, 0.14, 0.032), grain=55, stretch=12)
tan = finish("Saddle", (0.34, 0.106, 0.04), grain=39)
umber = finish("Oxblood", (0.128, 0.032, 0.014), grain=50)
dark = finish("Lining", (0.039, 0.016, 0.009), grain=75)
linen = finish("Linen", (0.86, 0.67, 0.38), rough=0.84, grain=100)
cord = finish("Flax", (0.45, 0.24, 0.095), rough=0.72, grain=80)
green = finish("Leaves", (0.088, 0.21, 0.022), grain=21)


def mesh(verts, faces, mat, smooth=True):
    data = bpy.data.meshes.new(mat.name)
    data.from_pydata(verts, [], faces)
    data.materials.append(mat)
    if smooth:
        for polygon in data.polygons:
            polygon.use_smooth = True
    obj = bpy.data.objects.new(mat.name, data)
    scene.collection.objects.link(obj)
    return obj


def surface(rows, mat, closed=True, smooth=True):
    n = len(rows[0])
    faces = []
    for j in range(len(rows) - 1):
        for i in range(n if closed else n - 1):
            a, b = j * n + i, j * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    return mesh([v for row in rows for v in row], faces, mat, smooth)


def polar(r, z, a):
    return r * sin(a), -r * cos(a), z


def turn(profile, mat, at=(0, 0, 0), shape=polar, n=80, smooth=True):
    obj = surface([[shape(r, z, i * tau / n) for i in range(n)] for r, z in profile], mat, smooth=smooth)
    obj.location = at
    return obj


def orb(at, radii, mat, rot=(0, 0, 0), n=32):
    angles = [pi * (i / n - 0.5) for i in range(n + 1)]
    obj = turn([(cos(a), sin(a)) for a in angles], mat, at, n=n)
    obj.scale = radii
    obj.rotation_euler = rot
    return obj


def strand(points, radius, mat, loop=False):
    data = bpy.data.curves.new(mat.name, "CURVE")
    data.dimensions = "3D"
    data.bevel_depth = radius
    data.bevel_resolution = 3
    data.use_fill_caps = True
    spline = data.splines.new("POLY")
    spline.points.add(len(points) - 1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1)
    spline.use_cyclic_u = loop
    obj = bpy.data.objects.new(mat.name, data)
    data.materials.append(mat)
    scene.collection.objects.link(obj)
    return obj


def rim(r, z, width, mat, at=(0, 0, 0), shape=polar):
    obj = strand([shape(r, z, i * tau / 100) for i in range(100)], width, mat, True)
    obj.location = at
    return obj


def weapon(name):
    path = ROOT / "assets/models/weapons" / (name + ".glb")
    bpy.ops.import_scene.gltf(filepath=str(path))
    for part in scene.objects:
        if part.type != "MESH":
            continue
        if part.name in ("handle", "leather"):
            part.data.materials[0] = umber
        if part.name == "limbs":
            part.data.materials[0] = oak
        if part.name in ("brass", "fittings"):
            part.data.materials[0] = gold


def longsword():
    weapon("longsword")


def bow():
    weapon("bow")
    strand([(0, 0.16, -0.747), (0, 0.16, 0.747)], 0.0026, linen)
    for sign in (1, -1):
        strand([(0, 0.16, 0.70 * sign), (0, 0.16, 0.747 * sign)], 0.004, cord)
    # An arrow poised across the grip, resting against the string.
    shaft = (-0.022, 0.16, 0.044)
    tip = (-0.022, -0.54, 0.044)
    strand([shaft, tip], 0.007, oak)
    for i in range(3):
        angle = tau * i / 3
        vane = mesh([(0, 0.015, 0), (0, 0.042, 0.024), (0, 0.08, 0.024), (0, 0.144, 0)], [(0, 1, 2, 3)], linen)
        vane.location = (-0.022, 0.002, 0.044)
        vane.rotation_euler.y = angle
        vane.modifiers.new("Quill", "SOLIDIFY").thickness = 0.003
    for y in (0.012, 0.142, -0.532):
        strand([(-0.022, y, 0.044), (-0.022, y + 0.012, 0.044)], 0.009, gold)
    head = [(0, 0, 0), (0, 0.023, 0.029), (0, -0.071, 0), (0, 0.023, -0.029), (-0.01, 0, 0), (0.01, 0, 0)]
    mesh(head, [(i, (i + 1) % 4, j) for i in range(4) for j in (4, 5)], steel, False).location = tip


def axe():
    # Stations from FellingAxe._forge(), converted from Godot Y-up.
    haft = [
        (-0.24, 0, 0.022),
        (-0.23, 0.003, 0.031),
        (-0.20, 0.003, 0.03),
        (-0.17, 0, 0.021),
        (0.04, 0, 0.019),
        (0.28, 0.012, 0.02),
        (0.49, 0.009, 0.023),
        (0.68, 0, 0.026),
        (0.776, 0, 0.022),
        (0.778, 0, 0),
    ]
    surface(
        [[(x + r * sin(i * tau / 40), -0.78 * r * cos(i * tau / 40), z) for i in range(40)] for z, x, r in haft],
        oak,
    )
    for i in range(9):
        rim(
            0.026,
            0.521 + i * 0.012,
            0.006,
            umber,
            (0.006, 0, 0),
            lambda r, z, a: (r * sin(a), -0.78 * r * cos(a), z + 0.004 * sin(a)),
        )
    sections = [
        (0.084, 0.657, 0.75, 0),
        (0.083, 0.652, 0.756, 0.025),
        (0.062, 0.646, 0.764, 0.032),
        (0, 0.625, 0.77, 0.038),
        (-0.049, 0.65, 0.768, 0.024),
        (-0.103, 0.642, 0.773, 0.013),
        (-0.151, 0.613, 0.785, 0.007),
        (-0.175, 0.60, 0.796, 0.0006),
    ]
    rows = []
    for x, low, high, depth in sections:
        ring = []
        for side in (-1, 1):
            for i in range(17):
                t = (i if side == -1 else 16 - i) / 16
                dx = 0.005 * t - 0.009 * sin(pi * t) if x < -0.14 else 0
                ring.append((x + dx, side * depth, low + (high - low) * t))
        rows.append(ring)
    surface(rows[:-1], iron, smooth=False)
    surface(rows[-2:], edge, smooth=False)
    for x in (-0.014, 0.017):
        orb((x, -0.037, 0.703), (0.006, 0.004, 0.006), gold)


def petal(start, tip, width, side, mat, lift):
    rows = []
    axis = Vector(tip) - Vector(start)
    normal = axis.cross(Vector(side)).normalized()
    for i in range(17):
        t = i / 16
        row = []
        for j in range(-4, 5):
            u = j / 4
            bend = sin(t * pi) ** 0.77
            row.append(
                Vector(start)
                + t * axis
                + Vector(side) * width * bend * u
                + normal * bend * (lift + 0.3 * abs(u) * width)
            )
        rows.append(row)
    surface(rows, mat, False)
    if mat == green:
        strand([row[4] for row in rows[:-3]], 0.003, cord)


def apple():
    red = finish("Crimson", (0.82, 0.026, 0.009), rough=0.31, grain=14, depth=0.0017, stretch=4)

    def contour(r, z, angle):
        return polar(r * (1 + 0.018 * cos(angle * 5)), z + 0.022 * r * cos(angle * 5), angle)

    turn(
        [
            (
                0.48 * sin(pi * t / 120) * (1 - 0.22 * cos(pi * t / 120)),
                -0.444 * cos(pi * t / 120)
                + 0.07 * max(0, 1 - t / 17) ** 2
                - 0.115 * max(0, t / 18 - 102 / 18) ** 2,
            )
            for t in range(121)
        ],
        red,
        shape=contour,
        n=140,
    )
    strand([(0, 0, 0.31), (0.022, 0, 0.46), (0.046, 0, 0.52), (0.083, 0, 0.59)], 0.021, umber)
    petal((0.039, 0, 0.51), (0.55, 0.012, 0.57), 0.123, (0, 0.67, 0.68), green, -0.06)
    for _ in range(95):
        t, a = random.uniform(0.46, 2.68), random.uniform(0, tau)
        r = 0.48 * sin(t) * (1 - 0.22 * cos(t))
        size = random.uniform(0.001, 0.005)
        orb(contour(r, -0.444 * cos(t), a), (size,) * 3, cord, n=6)


def tonic():
    glass = finish("Turquoise glaze", (0.01, 0.32, 0.31), 0.24, 0.12, 8, 0.001)
    cork = finish("Cork", (0.54, 0.23, 0.071), grain=69, depth=0.01)
    turn(
        [
            (0, -0.36),
            (0.18, -0.36),
            (0.24, -0.34),
            (0.3, -0.27),
            (0.35, -0.15),
            (0.35, -0.05),
            (0.32, 0.042),
            (0.27, 0.114),
            (0.18, 0.19),
            (0.117, 0.21),
            (0.108, 0.32),
            (0.13, 0.34),
            (0.14, 0.36),
            (0.14, 0.39),
            (0.114, 0.409),
            (0, 0.41),
        ],
        glass,
    )
    turn([(0.103, 0.403), (0.113, 0.493), (0.092, 0.51), (0, 0.51)], cork)
    for r, z, h in [
        (0.224, -0.34, 0.015),
        (0.274, -0.303, 0.009),
        (0.119, 0.254, 0.018),
        (0.119, 0.29, 0.009),
        (0.137, 0.37, 0.008),
        (0.137, 0.394, 0.008),
    ]:
        rim(r, z, h, gold)
    for i in range(5):
        rim(0.117, 0.199 + i * 0.011, 0.009, umber)
    # Stamped brass sun pendant on a loose cord.
    strand(
        [
            (-0.11, 0, 0.22),
            (-0.10, -0.12, 0.202),
            (-0.093, -0.21, 0.163),
            (-0.065, -0.282, 0.106),
            (0, -0.35, 0.01),
            (0.065, -0.282, 0.106),
            (0.093, -0.21, 0.163),
            (0.10, -0.12, 0.202),
            (0.119, 0, 0.22),
        ],
        0.008,
        cord,
    )
    orb((0, -0.355, -0.081), (0.105, 0.022, 0.105), gold)
    orb((0, -0.361, -0.081), (0.09, 0.022, 0.09), iron)
    orb((0, -0.386, -0.081), (0.039, 0.015, 0.039), gold)
    for i in range(16):
        a = i * tau / 16
        orb((0.061 * sin(a), -0.383, -0.081 + 0.061 * cos(a)), (0.005, 0.005, 0.015), gold, (0, a, 0), 12)


def flower():
    rose = finish("Pink", (0.78, 0.077, 0.32), rough=0.65)
    lilac = finish("Lilac", (0.55, 0.22, 0.86), rough=0.63)
    pollen = finish("Pollen", (1, 0.47, 0.015), grain=50)
    cream = finish("Cream", (0.96, 0.77, 0.5), rough=0.77)
    stems = [
        (-0.3, 0, 0.47, rose),
        (0.27, 0, 0.315, lilac),
        (0.08, 0.04, 0.674, cream),
        (0.16, -0.13, 0.48, rose),
        (-0.094, -0.15, 0.324, cream),
        (-0.12, 0.06, 0.56, lilac),
    ]
    for index, (x, y, z, mat) in enumerate(stems):
        pos = Vector((x, y, z))
        strand(
            [
                (-0.24 * x, -0.21 * y, -0.46 + 0.1 * random.random()),
                (0.11 * x, 0.09 * y, -0.061),
                (0.68 * x, 0.53 * y, 0.156),
                pos,
            ],
            0.009,
            green,
        )
        side = (-1) ** index
        petal(
            (0.11 * x, 0.09 * y, -0.08),
            (0.38 * side, -0.094, 0.016 + 0.09 * (index % 3)),
            0.071,
            (0, 0.3, side * 0.9),
            green,
            0.07,
        )
        axis = Vector((x * 2, -1, 0.19 + z * 0.9)).normalized()
        facing = axis.to_track_quat("Z", "Y")
        for j in range(10):
            a = tau * j / 10
            base = facing @ Vector((cos(a), sin(a), 0))
            end = pos + base * random.uniform(0.10, 0.148) + axis * random.uniform(0.036, 0.08)
            petal(pos, end, 0.041, axis.cross(base), mat, -0.027)
        orb(pos + axis * 0.024, (0.039,) * 3, pollen)
        for j in range(16):
            a = tau * j / 16
            orb(pos + facing @ Vector((0.033 * cos(a), 0.033 * sin(a), 0.048)), (0.008,) * 3, gold, n=8)
    for i in range(6):
        rim(0.05, -0.082 + i * 0.012, 0.01, cord)
    strand([(0, -0.046, -0.042), (0.084, -0.063, -0.119), (0.178, -0.08, -0.167)], 0.01, cord)
    strand([(0, -0.046, -0.042), (-0.068, -0.084, -0.139), (-0.08, -0.071, -0.259)], 0.01, cord)


def oatcake():
    biscuit = finish("Honey", (0.62, 0.226, 0.049), rough=0.69, grain=31, depth=0.021)
    for i in range(3):
        offset = Vector((random.uniform(-0.036, 0.036), random.uniform(-0.044, 0.044), i * 0.133))
        turn(
            [(0, 0), (0.324, 0), (0.39, 0.022), (0.407, 0.062), (0.398, 0.1), (0.34, 0.132), (0, 0.14)],
            biscuit,
            offset,
            lambda r, z, a, i=i: polar(r * (1 + 0.016 * cos(a * 12 + i) + 0.011 * sin(a * 7 + i)), z, a),
        )
        for j in range(320 if i == 2 else 90):
            r, a = 0.39 * random.random() ** 0.5, random.uniform(0, tau)
            pos = Vector(polar(r, 0.138 - 0.75 * max(r - 0.335, 0), a)) + offset
            orb(pos, (0.014, 0.029, 0.007), random.choice([linen, cord, oak]), (0, 0, j), 8)


def bandage():
    fabric = finish("Cloth", (0.79, 0.67, 0.46), rough=0.85, grain=140, depth=0.009)
    # One continuous linen strip, spiralling outward and trailing off the roll.
    path = []
    for i in range(12 * 104 + 1):
        a = i * tau / 104
        r = 0.097 + 0.217 * i / (12 * 104)
        path.append((r * sin(a), -r * cos(a)))
    for i in range(1, 65):
        t = i / 64
        path.append((0.53 * t, -r + 0.045 * (1 - cos(t * 7))))
    rows = [
        [(x, y, z + 0.005 * sin(i * 0.27 + z * 8)) for i, (x, y) in enumerate(path)]
        for z in (-0.24, -0.21, 0, 0.21, 0.24)
    ]
    roll = surface(rows, fabric, False)
    roll.modifiers.new("Fold", "SOLIDIFY").thickness = 0.017
    bevel = roll.modifiers.new("Selvedge", "BEVEL")
    bevel.width = 0.004
    bevel.segments = 3
    for z in (-0.205, 0.205):
        strand(
            [(x, y - 0.003, z + 0.005 * sin(i * 0.27 + z * 8)) for i, (x, y) in enumerate(path[-165:])],
            0.004,
            cord,
        )


def wood():
    bark = finish("Bark", (0.16, 0.047, 0.015), grain=58, stretch=6, depth=0.018)
    end = finish("End grain", (0.59, 0.265, 0.075), grain=32)
    for index, (x, y) in enumerate([(-0.166, 0), (0.166, 0), (0, 0.281)]):
        length = random.uniform(0.41, 0.49)
        at = (x, y, 0)

        def contour(r, z, a):
            rough = 0.038 * sin(9 * a + z * 3) + 0.029 * sin(19 * a + z * 2) + 0.015 * sin(33 * a + z)
            return polar(r * (1 + rough), z + 0.005 * sin(3 * a), a)

        turn([(0.164, j * length / 12) for j in range(-12, 13)], bark, at, contour)
        for side in (1, -1):
            z = side * length
            turn([(0.169, z), (0.146, z + 0.005 * side), (0, z + 0.005 * side)], end, at, contour)
            for i in range(1, 9):
                rim(i * 0.017, z + 0.006 * side, 0.002, oak, at, contour)
            for j in range(4):
                a = j * tau / 4 + index * 0.4
                crack = [
                    contour(r, z + 0.008 * side, a + d)
                    for r, d in [(0.156, 0), (0.112, 0.015), (0.092, 0.07), (0.052, 0.052)]
                ]
                strand(crack, 0.003, umber).location = at
    for z in (-0.245, 0.245):
        for j in range(3):
            path = []
            for i, (x, y) in enumerate([(0.166, 0), (0, 0.281), (-0.166, 0)]):
                for step in range(28):
                    a = i * tau / 3 + step * tau / 81
                    path.append((x + 0.176 * sin(a), y - 0.176 * cos(a), z + j * 0.024))
            strand(path, 0.014, cord, True)


def hide():
    suede = finish("Suede", (0.49, 0.21, 0.08), grain=70, rough=0.76)
    for k in range(2):
        # Soft rolls with an irregular cut and a visible spiral edge.
        def point(t, u, k=k):
            a = t * tau * 3.25
            r = 0.064 + t * 0.133
            z = u * 0.42 + 0.014 * sin(a * 2.5) + 0.01 * sin(a * 6) + 0.019 * cos(a)
            return ((k - 0.5) * 0.397 + r * sin(a), -r * cos(a), z)

        rows = [[point(i / 300, j / 12) for i in range(301)] for j in range(-12, 13)]
        obj = surface(rows, tan if k == 0 else umber, False)
        obj.data.materials.append(suede)
        shell = obj.modifiers.new("Raw edges", "SOLIDIFY")
        shell.thickness = 0.033
        shell.material_offset_rim = 1
        bevel = obj.modifiers.new("Round", "BEVEL")
        bevel.width = 0.004
        bevel.segments = 2
    for z in (-0.23, 0.23):
        for j in range(3):
            path = []
            for side in (1, -1):
                for step in range(41):
                    a = step * pi / 40
                    path.append((side * (0.197 + 0.207 * sin(a)), -side * 0.207 * cos(a), z + j * 0.023))
            strand(path, 0.013, cord, True)


def oreic_keys():
    def ring(x, z, r, w, mat):
        rim(r, 0, w, mat, (x, 0, z)).rotation_euler.x = pi / 2

    ring(0, 0.336, 0.188, 0.016, iron)
    for sign in (-1, 1):
        # Each key hangs from a swivel loop through its pierced bow.
        x, z = sign * 0.151, 0.078
        rim(0.053, 0, 0.011, gold, (x, 0, 0.206)).rotation_euler.y = pi / 2
        ring(x, z, 0.095, 0.017, gold)
        ring(x, z, 0.074, 0.007, iron)
        for j in range(4):
            ring(x + 0.041 * cos(j * pi / 2), z + 0.041 * sin(j * pi / 2), 0.03, 0.007, gold)
        length = 0.46 + 0.053 * sign
        strand([(x, 0, 0), (x, 0, -length)], 0.024, steel)
        for h in (-0.04, -0.063, -0.12, -length + 0.118, -length + 0.093, -length):
            rim(0.025, h, 0.008, gold, (x, 0, 0))
        for j in range(4):
            h = -length + 0.014 + j * 0.02
            reach = x + sign * (0.084 if j == 1 else 0.126)
            strand([(x, 0, h), (reach, 0, h)], 0.012, gold)


def plate(rows, mat, thickness=0.016):
    obj = surface(rows, mat, False)
    obj.data.materials.append(dark)
    lining = obj.modifiers.new("Lining", "SOLIDIFY")
    lining.thickness = thickness
    lining.material_offset = 1
    bevel = obj.modifiers.new("Edge", "BEVEL")
    bevel.width = 0.005
    bevel.segments = 3


def armour_metals():
    # Broad polished reflections should remain legible in the smaller equipment slots.
    for mat in (iron, steel, tan, umber):
        nodes = mat.node_tree.nodes
        ramp = next(n for n in nodes if n.type == "VALTORGB").color_ramp
        stops = ramp.elements
        base = stops[1].color[:3]
        stops[0].color = (*[x * 0.52 for x in base], 1)
        next(n for n in nodes if n.type == "BUMP").inputs["Strength"].default_value = 0.42


def helm():
    def skull(r, z, a):
        return (0.94 * r * sin(a), -1.04 * r * cos(a), z - 0.068 * r * cos(a))

    dome = [(0.407, 0.051), (0.41, 0.127), (0.4, 0.22), (0.358, 0.324), (0.281, 0.417), (0.16, 0.493), (0, 0.546)]
    turn(dome, steel, shape=skull)
    turn([(0.38, 0.04), (0.42, 0.04), (0.423, 0.12), (0.406, 0.14)], iron, shape=skull)
    for z in (0.048, 0.128):
        rim(0.42, z, 0.009, gold, shape=skull)
    for i in range(20):
        a = i * tau / 20
        orb(skull(0.423, 0.085, a), (0.014,) * 3, gold, n=14)
        if i % 5 == 0:
            strand([skull(r + 0.004, z, a) for r, z in dome[1:]], 0.019, iron)
            for r, z in dome[2:-1]:
                orb(skull(r + 0.018, z, a), (0.011,) * 3, gold, n=12)
    orb((0, 0, 0.546), (0.041, 0.041, 0.024), gold)
    # Lobed ear flaps leave the padded hood visible through the face opening.
    rows = []
    for r, z, cut in [(0.47, -0.364, 0.69), (0.444, -0.294, 0.73), (0.409, -0.158, 0.78), (0.408, 0.061, 0.86)]:
        rows.append(
            [
                skull(r, z + 0.059 * sin(2.7 * t) * min(1, max(0, -z * 4)), t)
                for t in [cut + (tau - 2 * cut) * i / 72 for i in range(73)]
            ]
        )
    plate(rows, iron, 0.038)
    strand(rows[0], 0.011, gold)
    for end in (0, -1):
        strand([row[end] for row in rows], 0.014, steel)
    turn([(0, 0.018), (0.398, 0.027), (0.388, 0.056)], dark, shape=skull)
    for side in (-1, 1):
        orb((side * 0.335, -0.247, -0.026), (0.047, 0.041, 0.047), gold)
        orb((side * 0.355, -0.273, -0.026), (0.03, 0.03, 0.03), iron)


def cuirass():
    def body(r, z, a):
        return (r * sin(a), -0.74 * r * cos(a), z - 0.072 * max(cos(a), 0) ** 6)

    # Waist and articulated belly lames.
    for i in range(4):
        z = -0.535 + i * 0.116
        r = 0.383 - 0.046 * sin(i * 0.84)
        turn(
            [(r - 0.021, z), (r, z + 0.008), (r, z + 0.033), (r - 0.017, z + 0.131), (r - 0.049, z + 0.16)],
            umber if i % 2 else tan,
            shape=body,
        )
        rim(r, z + 0.013, 0.008, iron, shape=body)
        for a in (-1.16, -0.59, 0.59, 1.16):
            orb(body(r, z + 0.038, a), (0.011,) * 3, gold, n=12)
    turn(
        [
            (0.37, -0.094),
            (0.386, -0.071),
            (0.444, 0.151),
            (0.44, 0.231),
            (0.37, 0.333),
            (0.196, 0.416),
            (0.177, 0.399),
            (0.15, 0.375),
        ],
        tan,
        shape=body,
    )
    for z, r in [(-0.082, 0.382), (-0.058, 0.392), (0.35, 0.342), (0.402, 0.231)]:
        rim(r, z, 0.011, steel, shape=body)
    turn(
        [(0.19, 0.375), (0.207, 0.413), (0.218, 0.468), (0.186, 0.47), (0.154, 0.33), (0, 0.216)], iron, shape=body
    )
    rim(0.213, 0.469, 0.012, gold, shape=body)
    # Steel breast bands and a paired row of hand-set brass tacks.
    for side in (-1, 1):
        path = [
            body(r + 0.011, z, side * a)
            for r, z, a in [
                (0.39, -0.055, 0.185),
                (0.427, 0.079, 0.402),
                (0.448, 0.153, 0.59),
                (0.446, 0.231, 0.734),
                (0.379, 0.331, 0.92),
                (0.286, 0.371, 1.19),
            ]
        ]
        strand(path, 0.021, iron)
        for x, y, z in path:
            orb((x, y - 0.017, z), (0.012,) * 3, gold, n=14)
        for i in range(3):
            shoulder = (side * (0.391 + 0.071 * i), 0.0, 0.282 - 0.076 * i)
            turn(
                [(0.161, -0.071), (0.157, 0.022), (0.128, 0.094), (0.077, 0.126), (0, 0.128)],
                umber if i == 0 else tan,
                shoulder,
            )
            rim(0.161, -0.066, 0.018, iron, shoulder)
            rim(0.163, -0.076, 0.006, gold, shoulder)
            for j in range(8):
                orb(Vector(shoulder) + Vector(polar(0.162, -0.02, j * tau / 8)), (0.012,) * 3, gold, n=14)
    orb((0, -0.334, 0.131), (0.08, 0.019, 0.08), iron)
    orb((0, -0.349, 0.131), (0.066, 0.013, 0.066), gold)
    orb((0, -0.361, 0.131), (0.048, 0.013, 0.048), umber)


def greaves():
    for side in (-1, 1):
        x = side * 0.256
        stations = [
            (0.145, -0.405),
            (0.127, -0.292),
            (0.137, -0.13),
            (0.169, 0.028),
            (0.181, 0.159),
            (0.163, 0.26),
        ]

        def shield(r, z, a, x=x):
            return (x + r * sin(a), -r * cos(a) - 0.036 * max(0, cos(a)) ** 9, z + 0.035 * cos(a))

        turn(stations, dark, (x, 0, 0))
        rows = [[shield(r + 0.014, z, 2.15 * (i / 36 - 1)) for i in range(73)] for r, z in stations]
        plate(rows, steel, 0.014)
        strand(rows[0], 0.009, gold)
        for end in (0, -1):
            strand([row[end] for row in rows], 0.009, iron)
        for i in (1, 4):
            r, z = stations[i]
            turn(
                [(r + 0.017, z - 0.024), (r + 0.025, z - 0.022), (r + 0.025, z + 0.018), (r + 0.019, z + 0.023)],
                umber,
                shape=shield,
            )
            for a in (-0.74, 0.74):
                orb(shield(r + 0.025, z, a), (0.013,) * 3, gold, n=14)
        rows = [
            [shield(r, z + rise * (1 - abs(i / 28 - 1)), 1.72 * (i / 28 - 1)) for i in range(57)]
            for r, z, rise in [(0.208, 0.207, -0.055), (0.226, 0.281, 0), (0.198, 0.345, 0.104)]
        ]
        plate(rows, iron, 0.024)
        strand(rows[0], 0.009, steel)
        strand(rows[-1], 0.008, gold)
        orb((x, -0.26, 0.313), (0.025, 0.01, 0.025), gold)


def boots():
    for side in (-1, 1):
        x = side * 0.188

        def foot(r, z, a, x=x):
            return (x + r * 0.49 * sin(a), -0.138 - r * cos(a), z)

        turn(
            [(0, -0.388), (0.314, -0.388), (0.322, -0.361), (0.318, -0.332), (0.3, -0.321), (0, -0.321)],
            dark,
            shape=foot,
        )
        rim(0.316, -0.333, 0.009, cord, shape=foot)
        turn(
            [(0.309, -0.33), (0.315, -0.29), (0.293, -0.238), (0.242, -0.21), (0.175, -0.178), (0, -0.127)],
            umber,
            shape=foot,
        )
        at = (x, 0, 0)
        turn(
            [
                (0.134, -0.326),
                (0.154, -0.196),
                (0.132, -0.117),
                (0.147, -0.097),
                (0.14, -0.054),
                (0.157, 0.098),
                (0.173, 0.303),
                (0.15, 0.306),
            ],
            tan,
            at,
        )
        turn([(0.145, 0.304), (0.134, 0.054), (0, 0.042)], dark, at)
        turn([(0.188, 0.178), (0.185, 0.27), (0.179, 0.304), (0.154, 0.313), (0.143, 0.304)], umber, at)
        for r, z in [(0.188, 0.178), (0.171, 0.309), (0.15, -0.096)]:
            rim(r, z, 0.009, cord, at)
        for i in range(7):
            z = -0.134 + i * 0.048
            y = -0.132 - 0.11 * z
            for sign in (1, -1):
                a = (x + sign * 0.065, y, z)
                b = (x - sign * 0.065, y - 0.005, z + 0.048)
                orb(a, (0.014,) * 3, gold, n=12)
                if i < 6:
                    strand([a, (x, y - 0.034, z + 0.024), b], 0.008, cord)
        rows = [
            [foot(r, z, a * 2.32 / 36) for a in range(-18, 19)]
            for r, z in [(0.32, -0.327), (0.32, -0.285), (0.297, -0.231), (0.241, -0.202)]
        ]
        plate(rows, iron)
        strand(rows[-1], 0.008, gold)


def render(item, angle, tilt, output, draft):
    for obj in list(scene.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    random.seed(42)
    item()
    bpy.context.view_layer.update()
    direction = Vector(angle).normalized()
    orientation = direction.to_track_quat("Z", "Y").to_matrix() @ Matrix.Rotation(tilt, 3, "Z")
    view = orientation.transposed()
    # Fit the actual silhouettes to the panel, including curved bindings.
    points = []
    for obj in scene.objects:
        transform = view.to_4x4() @ obj.matrix_world
        if obj.type == "CURVE":
            for spline in obj.data.splines:
                points.extend(transform @ p.co.xyz for p in spline.points)
        elif obj.type == "MESH":
            points.extend(transform @ v.co for v in obj.data.vertices)
    lo = Vector(map(min, zip(*points)))
    hi = Vector(map(max, zip(*points)))
    center = orientation @ ((lo + hi) * 0.5)
    span = max((hi - lo).xy) * 1.09
    for pos, power, color, w, h in [
        ((-0.75, -0.66, 0.67), 21, (1, 0.8, 0.58), 0.39, 1.5),
        ((0.36, -0.87, 0.76), 14, (0.74, 0.9, 1), 0.43, 0.71),
        ((-0.26, 0.72, 0.73), 28, (0.7, 0.88, 1), 1, 0.4),
        ((0.8, 0.42, 0.09), 18, (1, 0.7, 0.34), 0.22, 0.9),
        ((0.65, -1, -0.54), 7, (1, 0.66, 0.37), 0.81, 0.12),
        ((0.91, -0.24, -0.34), 5, (0.57, 0.72, 1), 0.31, 0.56),
    ]:
        origin = Vector((pos[0], pos[2], -pos[1]))
        bpy.ops.object.light_add(type="AREA", location=center + orientation @ origin * span)
        light = bpy.context.object
        light.rotation_euler = (center - light.location).to_track_quat("-Z", "Y").to_euler()
        light.data.energy = power * span**2
        light.data.shape = "RECTANGLE"
        light.data.size = w * span
        light.data.size_y = h * span
        light.data.color = color
    bpy.ops.object.camera_add(location=center + direction * span * 3)
    camera = scene.camera = bpy.context.object
    camera.rotation_euler = orientation.to_euler()
    camera.data.type = "ORTHO"
    camera.data.ortho_scale = span
    scene.render.resolution_x = scene.render.resolution_y = 360 if draft else 1024
    scene.cycles.samples = 3 if draft else 16
    scene.render.filepath = str(output / (item.__name__ + ".png"))
    bpy.ops.render.render(write_still=True)


portraits = [
    (wood, (0.36, -1, 0.84), 0.96),
    (hide, (0.47, -1, 0.78), -0.59),
    (oreic_keys, (0.37, -1, 0.21), 0.48),
    (apple, (0.24, -1, 0.33), -0.22),
    (tonic, (0.125, -1, 0.18), 0.22),
    (flower, (0.22, -1, 0.44), 0.34),
    (oatcake, (0.56, -1, 0.76), 0.13),
    (bandage, (0.36, -1, 0.74), -0.55),
    (longsword, (0.17, -1, 0.16), 0.84),
    (bow, (0.96, -0.31, 0.17), 0.77),
    (axe, (-0.17, -1, 0.24), 0.88),
    (helm, (0.65, -1, 0.17), -0.11),
    (cuirass, (0.45, -1, 0.35), -0.08),
    (boots, (0.81, -1, 0.45), -0.02),
    (greaves, (0.49, -1, 0.28), -0.15),
]
parser = argparse.ArgumentParser()
parser.add_argument("--draft", action="store_true")
parser.add_argument("--out", type=Path)
parser.add_argument("items", nargs="*")
args = parser.parse_args(sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else [])
if not args.out:
    args.out = Path(bpy.app.tempdir).parent / "gear-proofs" if args.draft else ROOT / "assets/textures/cinematic"
unknown = set(args.items) - {item.__name__ for item, _, _ in portraits}
if unknown:
    parser.error(f"Unknown item IDs: {sorted(unknown)}")
for item, angle, tilt in portraits:
    if item is helm:
        armour_metals()
    if not args.items or item.__name__ in args.items:
        render(item, angle, tilt, args.out, args.draft)
