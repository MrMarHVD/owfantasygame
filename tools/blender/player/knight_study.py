"""Offline material approximation for the Godot knight_study.gd pose export.
blender -b --factory-startup --python tools/blender/player/knight_study.py [-- draft]
"""
import math
import sys
from pathlib import Path

import bpy
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
import fighter_sheet as sheet
from pngio import write_png
from weapon_sheet import texture_image, weave

scene = sheet.scene


def surface_noise(tree, scale, strength, depth):
    node, link = tree.nodes.new, tree.links.new
    inputs = tree.nodes['Principled BSDF'].inputs
    coord = node('ShaderNodeTexCoord')
    grain = node('ShaderNodeTexNoise')
    grain.inputs['Scale'].default_value = scale
    grain.inputs['Detail'].default_value = 5
    link(coord.outputs['Object'], grain.inputs['Vector'])
    bump = node('ShaderNodeBump')
    bump.inputs['Strength'].default_value = strength
    bump.inputs['Distance'].default_value = depth
    link(grain.outputs['Fac'], bump.inputs['Height'])
    link(bump.outputs['Normal'], inputs['Normal'])
    return grain.outputs['Fac']


def chasing(mesh, tree, inputs, colors):
    """Repeat the game's sixteen-millimetre leaf engraving along each band."""
    finish = (colors[:, 0] * 10).round().astype(int)
    if not mesh.uv_layers.active:
        return
    weave(mesh, tree, inputs, finish)
    if not np.any(finish == 7):
        return
    points = np.empty(len(mesh.loops), 'i')
    mesh.loops.foreach_get('vertex_index', points)
    uv = np.empty((len(points), 2), 'f')
    mesh.uv_layers[0].data.foreach_get('uv', uv.ravel())
    uv[:, 0] /= 16
    uv[:, 1] = colors[points, 2]
    uv[finish[points] != 7] = .5
    mesh.uv_layers.new(name='Chasing').data.foreach_set('uv', uv.ravel())
    v, t = np.mgrid[-1:1:256j, 0:2*np.pi:256j]
    leaf = np.abs(np.abs(v) - np.abs(np.sin(t)) * .54)
    wire = np.clip((abs(v) - .67) / .21, 0, 1)
    bead = np.clip((.235 - np.hypot(np.cos(t), v)) / .115, 0, 1)
    value = 1 - .61 * np.clip((.16 - leaf) / .105, 0, 1)
    rgba = np.ones((*v.shape, 4), 'f')
    rgba[:, :, :3] = value[..., None] * (1 + (.72*wire+bead)[..., None] * [.81, .46, .01])
    rgba[123:133, 123:133] = 1
    mapping = tree.nodes.new('ShaderNodeUVMap')
    mapping.uv_map = 'Chasing'
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image = texture_image('Leaf', rgba)
    tree.links.new(mapping.outputs['UV'], tex.inputs['Vector'])
    multiply = tree.nodes.new('ShaderNodeMixRGB')
    multiply.blend_type = 'MULTIPLY'
    multiply.inputs[0].default_value = 1
    tree.links.new(inputs['Base Color'].links[0].from_socket, multiply.inputs[1])
    tree.links.new(tex.outputs['Color'], multiply.inputs[2])
    tree.links.new(multiply.outputs[0], inputs['Base Color'])


def gauntlets(mesh, tree, inputs):
    """Sample the leather and four lapped finger plates in hand atlas space."""
    hand = np.empty((len(mesh.loops), 2), 'f')
    mesh.uv_layers[0].data.foreach_get('uv', hand.ravel())
    hand[:, 0] = 562.5 + abs(hand[:, 0] * 1000 - 562.5)
    hand[:, 1] = 1000 * (1 - hand[:, 1])
    mesh.uv_layers.new(name='Hand').data.foreach_set('uv', ((hand - [556, 820])/180).astype('f').ravel())
    y, x = np.mgrid[820:1000:512j, 556:736:512j]
    side = np.full_like(x, np.inf)
    along = np.zeros_like(x)
    for x0, y0, dx, dy, width in [(611, 906, -23, 36, 11.2), (636, 938, -13, 46, 10.6),
                                  (656, 938, 24, 48, 10.8), (674, 928, 37, 26, 9.4),
                                  (687, 917, 30, 0, 8)]:
        t = ((x-x0)*dx + (y-y0)*dy) / (dx*dx + dy*dy)
        d = np.maximum(np.hypot(x-x0-t*dx, y-y0-t*dy) / width, abs(t-.5)*1.43)
        along[d < side] = t[d < side]
        side = np.minimum(side, d)
    lap = abs((4*along+.24) % 1 - .5)
    steel = ((side < .92) | (np.hypot(x-635, y-899) < 39)) & ((lap > .07) | (side >= .92))
    rim = steel & (abs(lap-.13) < .045) & (side < .92)
    rgba = np.empty((*x.shape, 4), 'f')
    rgba[:] = (.057, .027, .014, 0)
    rgba[steel] = (.485, .468, .449, .84)
    rgba[rim] = (.697, .487, .28, .84)
    mapping = tree.nodes.new('ShaderNodeUVMap')
    mapping.uv_map = 'Hand'
    texture = tree.nodes.new('ShaderNodeTexImage')
    texture.image = texture_image('Gauntlet', rgba)
    texture.extension = 'EXTEND'
    tree.links.new(mapping.outputs['UV'], texture.inputs[0])
    tree.links.new(texture.outputs['Color'], inputs['Base Color'])
    tree.links.new(texture.outputs['Alpha'], inputs['Metallic'])


def paint(mesh, info, colors):
    shader = info.get('shader', '')
    sheet.material(mesh, info, colors)
    tree = mesh.materials[0].node_tree
    node, link = tree.nodes.new, tree.links.new
    inputs = tree.nodes['Principled BSDF'].inputs
    if info['node'] == 'KnightCloak':
        surface_noise(tree, 415, .56, .0018)
        wool = node('ShaderNodeTexImage')
        wool.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/clothing/wool_albedo.jpg'),
                                          check_existing=True)
        wool.projection = 'BOX'
        wool.projection_blend = .44
        mapping = node('ShaderNodeVectorMath')
        mapping.operation = 'SCALE'
        mapping.inputs['Scale'].default_value = 3.2
        link(node('ShaderNodeTexCoord').outputs['Object'], mapping.inputs[0])
        link(mapping.outputs[0], wool.inputs['Vector'])
        # Match the material's measured texture mean and deep crimson dye.
        dye = node('ShaderNodeVectorMath')
        dye.operation = 'MULTIPLY'
        dye.inputs[1].default_value = (.505, .042, .03)
        link(wool.outputs[0], dye.inputs[0])
        link(dye.outputs[0], inputs['Base Color'])
        inputs['Sheen Weight'].default_value = .105
        inputs['Roughness'].default_value = .88
    elif shader == 'knight_gauntlets.gdshader':
        gauntlets(mesh, tree, inputs)
        inputs['Roughness'].default_value = .35
        surface_noise(tree, 165, .34, .0005)
    elif shader == 'knight.gdshader':
        chasing(mesh, tree, inputs, colors)
        grain = surface_noise(tree, 109, .33, .00039)
        rough = node('ShaderNodeMath')
        rough.operation = 'MULTIPLY_ADD'
        link(grain, rough.inputs[0])
        rough.inputs[1].default_value = .24
        rough.inputs[2].default_value = -.12
        polish = node('ShaderNodeMath')
        polish.operation = 'ADD'
        link(inputs['Roughness'].links[0].from_socket, polish.inputs[0])
        link(rough.outputs[0], polish.inputs[1])
        link(polish.outputs[0], inputs['Roughness'])


def studio():
    sheet.studio()
    scene.cycles.samples = 3 if sheet.DRAFT else 16
    scene.cycles.seed = 18
    scene.view_settings.exposure = -1.0
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.15, .165, .19, 1)
    for obj in scene.objects:
        if obj.type == 'MESH':
            ground = abs(obj.location.z) < .01
            tree = obj.data.materials[0].node_tree
            inputs = tree.nodes['Principled BSDF'].inputs
            inputs['Roughness'].default_value = .85
            grain = surface_noise(tree, 8 if ground else 1.5, .45, .024)
            patina = tree.nodes.new('ShaderNodeMixRGB')
            patina.inputs[1].default_value = (.021, .017, .016, 1)
            patina.inputs[2].default_value = (.17, .151, .128, 1) if ground else (.11, .107, .104, 1)
            tree.links.new(grain, patina.inputs[0])
            tree.links.new(patina.outputs[0], inputs['Base Color'])
    sheet.light((-1.7, 1.7, -.83), (0, 1.23, 0), .61, 116, (1, .79, .58))
    sheet.light((.7, 2.45, 1.0), (0, 1.25, 0), .64, 31, (.98, .88, .73))


def panel(label, width, height, y, span, angle):
    for piece in pieces:
        piece.rotation_euler.y = math.radians(angle)
    camera = scene.camera
    camera.location = (-.062 if label == "back" else 0, y + .14 if span > 1 else y, 4)
    camera.rotation_euler = (-.035 if span > 1 else 0, 0, 0)
    camera.data.ortho_scale = span
    scene.render.resolution_x, scene.render.resolution_y = width, height
    scene.render.filepath = str(sheet.OUT / f'knight_{label}.png')
    bpy.ops.render.render(write_still=True)
    frame = bpy.data.images.load(scene.render.filepath)
    result = np.empty((frame.size[1], frame.size[0], 4), 'f')
    frame.pixels.foreach_get(result.ravel())
    bpy.data.images.remove(frame)
    return result[::-1]


if __name__ == "__main__":
    studio()
    pieces = sheet.fighter('knight_study', paint)
    bpy.context.view_layer.update()
    floor = min(corner[1] for piece in pieces for corner in piece.bound_box)
    for piece in pieces:
        piece.location.y = -.01 - floor
    front = panel('front', 680, 1480, .91, 2.01, 23)
    back = panel('back', 680, 1480, .91, 2.01, 153)
    helm = panel('helm', 780, 740, 1.603, .533, 36)
    chest = panel('chest', 780, 740, 1.17, .804, -19)
    write_png(sheet.OUT / 'knight_study.png', np.hstack((front, back, np.vstack((helm, chest)))))
