"""Studio fit check of live Godot pose data. Materials approximate the game shaders.

From project root:
godot --headless -s tools/player/fighter_sheet.gd
blender -b --factory-startup --python tools/blender/player/fighter_sheet.py [-- draft]
"""
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector


OUT = Path.cwd() / 'screenshots/creative'
DRAFT = 'draft' in sys.argv
scene = bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()


def surfaces(path):
    """Five packed Godot arrays per surface, prefixed with the byte count."""
    with path.open('rb') as f:
        def block():
            return f.read(int.from_bytes(f.read(4), 'little'))

        while header := block():
            arrays = [np.frombuffer(block(), kind).reshape(-1, stride)
                      for kind, stride in [('f', 3), ('f', 3), ('i', 3), ('f', 4), ('f', 2)]]
            yield json.loads(header), *arrays


def apply_skin(tree, texture, inputs, info):
    # Blend the portrait tile into the body atlas with the game's UV transform.
    base = texture.outputs['Color']
    if info['node'] == 'Head':
        scale = tree.nodes.new('ShaderNodeVectorMath')
        scale.operation = 'MULTIPLY_ADD'
        scale.inputs[1].default_value = (4, 4, 1)
        scale.inputs[2].default_value = (-368/128, 200/128 - 3, 0)
        uv = tree.nodes.new('ShaderNodeTexCoord')
        tree.links.new(uv.outputs['UV'], scale.inputs[0])
        portrait = tree.nodes.new('ShaderNodeTexImage')
        portrait.extension = 'CLIP'
        portrait.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/player/face_albedo.png'))
        portrait.image.alpha_mode = 'CHANNEL_PACKED'
        tree.links.new(scale.outputs[0], portrait.inputs['Vector'])
        mix = tree.nodes.new('ShaderNodeMixRGB')
        tree.links.new(portrait.outputs['Alpha'], mix.inputs[0])
        tree.links.new(base, mix.inputs[1])
        tree.links.new(portrait.outputs['Color'], mix.inputs[2])
        base = mix.outputs[0]
    tint = tree.nodes.new('ShaderNodeVectorMath')
    tint.operation = 'MULTIPLY'
    tint.inputs[1].default_value = info.get('tint', [.78, .66, .58])
    tree.links.new(base, tint.inputs[0])
    tree.links.new(tint.outputs[0], inputs['Base Color'])


def material(mesh, info, colors):
    name = info['material']
    mat = bpy.data.materials.new(name or info['node'])
    mesh.materials.append(mat)
    tree = mat.node_tree
    inputs = tree.nodes['Principled BSDF'].inputs
    shader = info.get('shader', '')
    inputs['Metallic'].default_value = info.get('metal', 0)
    inputs['Roughness'].default_value = info.get('rough', .58)
    rgb = info.get('albedo', info.get('hair_color', [.12, .071, .036]))
    inputs['Base Color'].default_value = (*rgb, 1)
    if name in ('skin', 'eye', 'beard', 'hair', 'brow', 'lash'):
        image = dict(skin='skin_albedo', eye='eye_brownlight', beard='hair_strands',
                     hair='hair_strands', brow='eyebrow009', lash='eyelashes02')[name]
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(Path.cwd() / f'assets/textures/player/{image}.png'),
                                         check_existing=True)
        if name == 'skin':
            apply_skin(tree, tex, inputs, info)
        elif name == 'eye':
            shade = tree.nodes.new('ShaderNodeVectorMath')
            shade.operation = 'SCALE'
            shade.inputs['Scale'].default_value = .67
            tree.links.new(tex.outputs['Color'], shade.inputs[0])
            tree.links.new(shade.outputs[0], inputs['Base Color'])
            inputs['Roughness'].default_value = .22
        else:
            tree.links.new(tex.outputs['Alpha'], inputs['Alpha'])
    if shader == 'knight.gdshader':
        idx = (colors[:, 0] * 10).round().astype(int)
        palette = [[.45, .5, .57], [.86, .51, .15], [.019, .014, .012], [.018, .079, .235],
                   [.145, .156, .18], [.123, .043, .017], [.095, .126, .172], [.014, .11, .39]]
        dye = np.array(palette)[idx] * colors[:, 1:2]
        metal = np.array([.87, .85, .03, 0, .76, .02, .83, .38])[idx]
        rough = np.array([.29, .255, .74, .83, .46, .54, .33, .15])[idx]
    elif shader == 'rust_armor.gdshader':
        palette = [[.132, .046, .022], [.32, .15, .055], [.04, .019, .013],
                   [.17, .016, .015], [.026, .024, .023]]
        idx = (colors[:, 0] * 4).round().astype(int)
        dye = np.array(palette)[idx] * colors[:, 2:3] + colors[:, 1:2] * .1
        metal = np.array([.42, .77, .01, 0, 0])[idx]
        rough = np.array([.58, .44, .66, .9, .9])[idx]
    elif shader == 'weathered_bone.gdshader':
        dye = np.array([.56, .43, .26]) * (.05 + .95 * colors[:, 0:1]**2)
        dye += colors[:, 1:2] * .2
        metal = np.zeros(len(dye))
        rough = .72 - .25 * colors[:, 1]
    else:
        return

    def channel(name, rgb, alpha):
        attr = mesh.color_attributes.new(name=name, type='FLOAT_COLOR', domain='POINT')
        attr.data.foreach_set('color', np.column_stack((rgb, alpha)).astype('f').ravel())
        node = tree.nodes.new('ShaderNodeVertexColor')
        node.layer_name = name
        return node.outputs

    paint = channel('Dye', dye, metal)
    finish = channel('Finish', colors[:, 2:3] * np.array([2.6, .37, .04]), rough)
    tree.links.new(paint['Color'], inputs['Base Color'])
    tree.links.new(paint['Alpha'], inputs['Metallic'])
    tree.links.new(finish['Alpha'], inputs['Roughness'])
    if shader == 'weathered_bone.gdshader':
        tree.links.new(finish['Color'], inputs['Emission Color'])
        inputs['Emission Strength'].default_value = 1
    # Use a procedural microrelief to approximate the fragment shaders.
    rust = shader == 'rust_armor.gdshader'
    noise = tree.nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 74 if rust else 195
    noise.inputs['Detail'].default_value = 5
    coord = tree.nodes.new('ShaderNodeTexCoord')
    tree.links.new(coord.outputs['Object'], noise.inputs['Vector'])
    bump = tree.nodes.new('ShaderNodeBump')
    bump.inputs['Distance'].default_value = .0018 if rust else .00036
    bump.inputs['Strength'].default_value = .56 if rust else .34
    tree.links.new(noise.outputs['Fac'], bump.inputs['Height'])
    tree.links.new(bump.outputs['Normal'], inputs['Normal'])
    if rust:
        # Cooler exposed metal, dark oxide and light orange deposits.
        rust_mask = ((idx == 0) * (1 - colors[:, 1])).clip(0, 1)
        mask = channel('Wear', colors[:, :3], rust_mask)
        ramp = tree.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements.remove(ramp.color_ramp.elements[1])
        ramp.color_ramp.elements[0].color = (.065, .074, .085, 1)
        for value, color in [(.4, (.065, .074, .085)), (.5, (.060, .015, .006)),
                             (.58, (.195, .06, .016)), (.68, (.35, .102, .023))]:
            ramp.color_ramp.elements.new(value).color = (*color, 1)
        tree.links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
        mix = tree.nodes.new('ShaderNodeMixRGB')
        tree.links.new(mask['Alpha'], mix.inputs[0])
        tree.links.new(paint['Color'], mix.inputs[1])
        tree.links.new(ramp.outputs[0], mix.inputs[2])
        tree.links.new(mix.outputs[0], inputs['Base Color'])


def fighter(side):
    pieces = []
    for info, pos, normals, tri, colors, uv in surfaces(OUT / f'{side}.bin'):
        if info['material'] in ('cornea', 'beard_shell'):
            continue
        mesh = bpy.data.meshes.new(info['node'])
        if not len(tri):
            tri = np.arange(len(pos)).reshape(-1, 3)
        tri = tri[:, ::-1]  # Godot's clockwise winding
        mesh.from_pydata(pos.tolist(), [], tri.tolist())
        mesh.shade_smooth()
        mesh.normals_split_custom_set_from_vertices(normals.tolist())
        if len(uv):
            uvs = mesh.uv_layers.new()
            coords = uv[tri.ravel()]
            coords[:, 1] = 1 - coords[:, 1]
            uvs.data.foreach_set('uv', coords.ravel())
        material(mesh, info, colors)
        piece = bpy.data.objects.new(info['node'], mesh)
        scene.collection.objects.link(piece)
        pieces.append(piece)
    return pieces


def light(position, target, size, energy, color):
    data = bpy.data.lights.new('Studio', 'AREA')
    data.energy = energy
    data.size = size
    data.color = color
    lamp = bpy.data.objects.new('Studio', data)
    scene.collection.objects.link(lamp)
    lamp.location = position
    lamp.rotation_euler = (Vector(target) - lamp.location).to_track_quat('-Z', 'Y').to_euler()


def studio():
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 2 if DRAFT else 8
    scene.cycles.max_bounces = 3
    scene.cycles.use_denoising = True
    scene.render.resolution_percentage = 50 if DRAFT else 100
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.11, .145, .21, 1)
    scene.view_settings.look = 'AgX - Medium High Contrast'
    light((-1.5, 3.0, 2.4), (0, 1.4, 0), 1.2, 185, (1, .84, .7))
    light((1.7, 1.7, 1.5), (0, 1.5, 0), 1.8, 66, (.63, .79, 1))
    light((.8, 2.2, -1.8), (0, 1.3, 0), .95, 285, (1, .88, .69))
    for location, rotation in [((0, -.01, 0), (-1.5708, 0, 0)), ((0, 0, -3), (0, 0, 0))]:
        bpy.ops.mesh.primitive_plane_add(size=20, location=location, rotation=rotation)
        mat = bpy.data.materials.new('Studio')
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.018, .026, .041, 1)
        bpy.context.object.data.materials.append(mat)
    bpy.ops.object.camera_add()
    camera = bpy.context.object
    camera.data.type = 'ORTHO'
    scene.camera = camera


def render(name, width, height, center, span, offset, spacing, yaw):
    for pieces, side in [(knight, -1), (skeleton, 1)]:
        for obj in pieces:
            obj.location.x = side * spacing
            obj.rotation_euler.y = side * yaw
    camera = scene.camera
    camera.location = Vector(center) + Vector(offset)
    camera.rotation_euler = Vector((0, 0, -1)).rotation_difference(-Vector(offset)).to_euler()
    camera.data.ortho_scale = span
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(OUT / f'{name}.png')
    bpy.ops.render.render(write_still=True)


studio()
knight, skeleton = fighter('knight'), fighter('skeleton')
render('fighters', 1600, 1500, (0, .94, 0), 2.22, (0, .38, 4), .46, .37)
render('portraits', 1728, 950, (0, 1.64, 0), 1.08, (0, -.04, 4), .26, .31)
render('profiles', 2048, 1500, (0, .99, 0), 3.04, (0, .28, 4), .49, 2.16)
