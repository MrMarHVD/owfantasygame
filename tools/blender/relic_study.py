"""Studio portraits of the three equipped game meshes. Materials approximate Godot.
blender -b --factory-startup --python tools/blender/relic_study.py [-- draft]
"""

import sys
from math import atan, cos, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector


OUT = Path("screenshots/creative").resolve()
OUT.mkdir(parents=True, exist_ok=True)
DRAFT = 'draft' in sys.argv
CLOTH = [(.062, .081, .103), (.26, .179, .103), (.32, .168, .037)]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 2 if DRAFT else 8
scene.cycles.max_bounces = 3
scene.cycles.use_denoising = True
scene.render.resolution_x, scene.render.resolution_y = 880, 1320
scene.render.resolution_percentage = 50 if DRAFT else 100
scene.world = bpy.data.worlds.new("Overcast")
scene.world.color = (.092, .103, .134)
scene.view_settings.look = "AgX - Medium High Contrast"


def finish(name, rough, metal, relief, scale):
    """Metre-scale wear and pitting anchored to posed surface coordinates."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new
    shader = nodes["Principled BSDF"].inputs
    shader['Roughness'].default_value = rough
    shader['Metallic'].default_value = metal
    coords = nodes.new('ShaderNodeTexCoord').outputs['Object']

    def noise(frequency, detail):
        tex = nodes.new('ShaderNodeTexNoise')
        link(coords, tex.inputs['Vector'])
        tex.inputs['Scale'].default_value = frequency
        tex.inputs['Detail'].default_value = detail
        tex.inputs['Roughness'].default_value = .68
        return tex.outputs['Fac']

    def ramp(source, stops):
        node = nodes.new("ShaderNodeValToRGB")
        elements = node.color_ramp.elements
        for i, (position, rgb) in enumerate(stops):
            e = elements[i] if i < 2 else elements.new(position)
            e.position = position
            e.color = (*rgb, 1)
        link(source, node.inputs[0])
        return node.outputs[0]

    def mix(a, b, amount=None):
        node = nodes.new("ShaderNodeMixRGB")
        if amount is None:
            node.blend_type = 'MULTIPLY'
            node.inputs[0].default_value = 1
        else:
            link(amount, node.inputs[0])
        link(a, node.inputs[1])
        link(b, node.inputs[2])
        return node.outputs[0]

    mottle = noise(scale, 5)
    grain = noise(scale * 13, 2)
    bump = nodes.new('ShaderNodeBump')
    bump.inputs["Distance"].default_value = relief
    bump.inputs["Strength"].default_value = .49
    link(grain, bump.inputs["Height"])
    link(bump.outputs[0], shader["Normal"])
    if name == "Sweep":
        wash = ramp(mottle, [(.27, (.018, .016, .014)), (.74, (.128, .106, .089))])
        link(wash, shader["Base Color"])
        return mat

    tint = nodes.new('ShaderNodeVertexColor')
    tint.layer_name = "Patina"
    base = tint.outputs['Color']
    if name == "Steel":
        # Suppress corrosion on polished edges. Keep pits in the metal between scales.
        polished = nodes.new('ShaderNodeMath')
        polished.operation = 'MULTIPLY_ADD'
        link(tint.outputs['Alpha'], polished.inputs[0])
        polished.inputs[1].default_value = -.23
        link(mottle, polished.inputs[2])
        weather = polished.outputs[0]
        oxide = ramp(weather, [(.475, (0,)*3), (.587, (1,)*3)])
        rust = ramp(weather, [(.49, (.058, .022, .011)), (.68, (.23, .068, .022))])
        base = mix(base, rust, oxide)
        link(ramp(oxide, [(0, (.86,)*3), (1, (.04,)*3)]), shader['Metallic'])
        link(ramp(oxide, [(0, (.39,)*3), (1, (.84,)*3)]), shader['Roughness'])
    else:
        stain = ramp(mottle, [(.30, (.26, .18, .12)), (.62, (1.13, 1.09, 1))])
        base = mix(base, stain)
    grit = ramp(grain, [(.325, (.56, .52, .46)), (.647, (1.27,)*3)])
    link(mix(base, grit), shader["Base Color"])
    return mat


def object_mesh(name, positions, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(positions, [], faces)
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=bool))
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    return obj


ivory = finish("Ivory", .72, 0, .00031, 33)
eyes = bpy.data.materials.new("Violet embers")
eyes.use_nodes = True
eye_shader = eyes.node_tree.nodes['Principled BSDF'].inputs
eye_shader['Base Color'].default_value = (.08, .008, .2, 1)
eye_shader['Emission Color'].default_value = (.38, .041, 1, 1)
eye_shader['Emission Strength'].default_value = 9
armor = [
    finish("Steel", .45, .8, .00061, 23),
    finish("Brass", .45, .75, .00033, 41),
    finish("Hide", .61, 0, .00038, 28),
    finish("Cloth", .87, 0, .00029, 39),
]


def read_piece(stream, name, variant):
    n, count = map(int, np.fromfile(stream, '<u4', 2))
    points = np.fromfile(stream, '<f4', 3*n).reshape(n, 3)
    normals = np.fromfile(stream, '<f4', 3*n).reshape(n, 3)
    colors = np.fromfile(stream, '<f4', 4*n).reshape(n, 4)
    faces = np.fromfile(stream, '<u4', count).reshape(-1, 3)[:, ::-1]
    obj = object_mesh(name, points.tolist(), faces.tolist())
    mesh = obj.data
    mesh.normals_split_custom_set_from_vertices(normals.tolist())
    attr = mesh.color_attributes.new(name="Patina", type="FLOAT_COLOR", domain="POINT")
    rgba = np.ones((n, 4), dtype=np.float32)
    if name == "Bones":
        for material in [ivory, eyes]:
            mesh.materials.append(material)
        kinds = (colors[:, 2] > .5).astype(np.int32)
        bone = np.where(colors[:, 1:2] > .5, [.83, .72, .5], [.66, .54, .35])
        rgba[:, :3] = bone * (.05 + .95 * colors[:, :1] ** 2)
    else:
        for material in armor:
            mesh.materials.append(material)
        kinds = np.rint(colors[:, 0] * 4).astype(np.int32)
        lining = (.159, .123, .087) if variant == 2 else (.045, .029, .021)
        base = np.array([(.065, .074, .085), (.235, .105, .031), (.055, .024, .014),
                         CLOTH[variant], lining])[kinds]
        polish = np.array([(.38, .34, .29), (.66, .42, .17), (.227, .113, .056),
                           (.41, .29, .18), (.24, .156, .089)])[kinds]
        tint = colors[:, 2:3] * (.83 + .34 * colors[:, 3:4])
        rgba[:, :3] = (base + (polish - base) * colors[:, 1:2] * .67) * tint
        rgba[:, 3] = colors[:, 1]
    mesh.polygons.foreach_set('material_index', np.minimum(kinds[faces[:, 0]], len(mesh.materials)-1))
    attr.data.foreach_set('color', rgba.ravel())
    return obj, points


def studio():
    # Seamless plaster cyclorama. In the game coordinate system Y is up, +Z faces camera.
    curve = [(0, 5)] + [(1-cos(a), -1-sin(a)) for a in np.linspace(0, np.pi/2, 24)] + [(6, -2)]
    sweep = object_mesh("Cove", [(x, y, z) for y, z in curve for x in [-7, 7]],
                        [(i, i+1, i+3, i+2) for i in range(0, 2*len(curve)-2, 2)])
    sweep.data.materials.append(finish('Sweep', .89, 0, .002, 2.6))
    for location, target, power, size, rgb in [
        ((-1.54, 2.93, 1.84), (0, 1.2, 0), 155, 1.22, (1, .835, .68)),
        ((1.86, 1.66, 1.66), (0, 1.04, 0), 41, 1.72, (.65, .78, 1)),
        ((.91, 2.51, -1.1), (0, 1.3, 0), 135, .99, (1, .85, .69)),
        ((-.81, 1.32, -.91), (0, 1, -2), 22, 1.6, (.77, .825, .96)),
    ]:
        bpy.ops.object.light_add(type='AREA', location=location)
        light = bpy.context.object
        light.rotation_euler = (Vector(target) - light.location).to_track_quat('-Z', 'Y').to_euler()
        light.data.energy = power
        light.data.color = rgb
        light.data.shape = 'DISK'
        light.data.size = size
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.sensor_fit = 'VERTICAL'
    scene.camera.data.sensor_height = 36
    scene.camera.data.lens = 90


def portrait(variant):
    pieces = []
    with Path(f".godot/relic{variant}.bin").open('rb') as stream:
        for name in ['Bones', 'Headgear', 'Torso', 'Skirt', 'Wraps']:
            pieces.append(read_piece(stream, name, variant))
        assert not stream.read(1), 'Unexpected data after fifth mesh'
    points = np.concatenate([p for _, p in pieces])
    # Let the lowest toe rest on the sweep. Frame the widest pose without cropping a hand.
    floor = points[:, 1].min()
    for obj, _ in pieces:
        obj.location.y = -float(floor)
    height = np.ptp(points[:, 1])
    yaw = [.28, .11, .29][variant]
    across = points[:, 0] * cos(yaw) - points[:, 2] * sin(yaw)
    span = max(2.05, height * 1.12, np.ptp(across) * 1.69)
    focus = Vector((0, height * .51, 0))
    camera = scene.camera
    offset = Vector((sin(yaw), .082, cos(yaw))).normalized() * (span * 2.5)
    camera.location = focus + offset
    camera.rotation_euler = (-atan(.082), yaw, 0)
    scene.render.filepath = str(OUT / f"relic{variant}.png")
    bpy.ops.render.render(write_still=True)
    for obj, _ in pieces:
        bpy.data.objects.remove(obj, do_unlink=True)


studio()
for index in range(3):
    portrait(index)
