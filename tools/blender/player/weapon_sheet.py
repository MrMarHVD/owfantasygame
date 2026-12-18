"""Cycles proofs of the live character rigs. Surfaces approximate the Godot shaders.

From project root:
godot --headless -s tools/player/weapon_sheet.gd
blender -b --factory-startup --python tools/blender/player/weapon_sheet.py [-- draft]

For another action, export with e.g. -- battleaxe cut_left 22 knight
and run Blender with -- battleaxe. The optional draft argument halves the resolution.
"""
import sys
from math import radians
from pathlib import Path

import bpy
from mathutils import Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from fighter_sheet import OUT, fighter, material, scene, studio


def weapon_texture(name):
    """Composite Godot-rasterised inlay masks in linear colour."""
    mask = bpy.data.images.load(str(OUT / f'{name}_mask.png'))
    mask.colorspace_settings.name = 'Non-Color'
    mask.scale(mask.size[0] // 2, mask.size[1] // 2)
    w, h = mask.size
    rgba = np.empty((h, w, 4), dtype='f')
    mask.pixels.foreach_get(rgba.ravel())
    red, green, blue = [rgba[:, :, i:i+1] for i in range(3)]
    u = np.linspace(0, 1, w)[None, :, None]
    v = np.linspace(1, 0, h)[:, None, None]
    gold = [.87, .48, .118]
    if name == 'shield':
        paint = np.where(u < .5, [.010, .054, .080], [.013, .113, .133])
        paint = paint * (1 - red) + gold * red
        paint = paint * (1 - green) + [.84, .79, .60] * green
        paint = paint * (1 - blue) + [.007, .014, .022] * blue
        rgba[:, :, 3] = .67 * red[:, :, 0]
    else:
        if name == 'battleaxe':
            t = (150 - v * 300) / 150
            depth = 200*u - 6 - 25*t*t + 14*t
            iron = np.where(depth < 26, [.47, .55, .62], [.122, .175, .227])
            edge = depth < 6
        else:
            y = 96 + v * 512
            x = abs(u - .5)*64 / np.interp(y, [116, 152, 300, 500, 580, 640], [35, 31, 28, 33, 28, 13.5])
            iron = np.where(y < 125, [.09, .15, .18], [.40, .49, .53])
            iron = np.where((abs(x-.26) < .08) & (y < 540), [.07, .13, .16], iron)
            edge = x > .76
        paint = np.where(edge, [.86, .91, .94], iron)
        paint = paint * (1 - green) + [.018, .024, .034] * green
        paint = paint * (1 - red) + gold * red
        rgba[:, :, 3] = .84 - .33 * green[:, :, 0]
    rgba[:, :, :3] = paint
    return texture_image(name, rgba)


def bow_texture():
    """Paint fittings at their stations along the resting bow, before flex."""
    y, x = np.mgrid[.8:0:1536j, -.03:.03:128j]
    x = abs(x)
    width = .022 - .011 * np.clip((y-.24)/.41, 0, 1)
    brass = ((abs(y-.198) < .006) | (abs(y-.210) < .002) | (abs(y-.706) < .004)
             | (abs(y-.676) < .0025) | (abs(y-.212+x*1.4) < .0016)
             | ((abs(x-.010+(y-.21)*.031) < .0013) & (y > .21) & (y < .53)))
    rgba = np.empty((*x.shape, 4), dtype='f')
    rgba[:, :, :3] = np.where((x > width*.83)[:, :, None], [.65, .38, .15], [.30, .10, .022])
    rgba[y > .69, :3] = [.022, .025, .030]
    rgba[brass, :3] = [.78, .40, .087]
    rgba[:, :, 3] = brass * .74
    return texture_image('Stave', rgba)


def texture_image(name, rgba):
    h, w, _ = rgba.shape
    image = bpy.data.images.new(name, w, h, alpha=True, float_buffer=True)
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(rgba.ravel())
    return image


def paint(mesh, info, colors):
    material(mesh, info, colors)
    shader = Path(info.get('shader', '')).stem
    tree = mesh.materials[0].node_tree
    inputs = tree.nodes['Principled BSDF'].inputs
    if shader in ('shield', 'battleaxe', 'shortsword', 'bow_stave'):
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.extension = 'EXTEND'
        tex.image = bow_texture() if shader == 'bow_stave' else weapon_texture(shader)
        tree.links.new(tex.outputs['Color'], inputs['Base Color'])
        tree.links.new(tex.outputs['Alpha'], inputs['Metallic'])
        inputs['Roughness'].default_value = .46 if shader == 'shield' else .29
    elif shader == 'battleaxe_haft':
        inputs['Base Color'].default_value = (.32, .108, .023, 1)
        inputs['Roughness'].default_value = .39


def render(name, yaw):
    parts = fighter('bow' if name == 'bow_back' else name, paint)
    for part in parts:
        part.rotation_euler.y = radians(yaw)
    bpy.context.view_layer.update()
    # Stand the lowest boot on the shared studio floor at y = -0.01.
    floor = min(corner[1] for part in parts for corner in part.bound_box)
    for part in parts:
        part.location.y = -.01 - floor
    cam = scene.camera
    cam.rotation_euler.x = -.045
    view = cam.rotation_euler.to_matrix().transposed()
    points = []
    for part in parts:
        vertices = part.data.vertices
        coords = np.empty(3 * len(vertices), dtype='f')
        vertices.foreach_get('co', coords)
        points.append(coords.reshape(-1, 3) @ np.array(view @ part.rotation_euler.to_matrix()).T
                      + np.array(view @ part.location))
    points = np.concatenate(points)
    width, height, _ = np.ptp(points, axis=0)
    cx, cy, _ = (points.max(0) + points.min(0)) * .5
    cam.location = cam.rotation_euler.to_matrix() @ Vector((cx, cy, 5))
    aspect = max(.72, width / height)
    cam.data.ortho_scale = 1.12 * max(height, width)
    scene.render.resolution_x = int(1600 * aspect)
    scene.render.resolution_y = 1600
    scene.render.filepath = str(OUT / f'{name}.png')
    bpy.ops.render.render(write_still=True)
    for part in parts:
        bpy.data.objects.remove(part, do_unlink=True)


studio()
angles = {'shortsword': -30, 'battleaxe': -57, 'bow': 53, 'skeleton_archer': 68, 'bow_back': -128}
chosen = [name for name in angles if name in sys.argv]
for name in chosen or angles:
    render(name, angles[name])
