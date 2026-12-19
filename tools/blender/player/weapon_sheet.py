"""Cycles proofs of the live character rigs. Surfaces approximate the Godot shaders.

From project root:
godot --headless -s tools/player/weapon_sheet.gd
blender -b --factory-startup --python tools/blender/player/weapon_sheet.py [-- draft]

For another action, export with e.g. -- battleaxe cut_left 22 knight
and run Blender with -- battleaxe. The optional draft argument halves the resolution.
Pass -- soldier to both tools to capture the field harness in idle and ready poses.
"""
import sys
from math import radians, cos, sin
from pathlib import Path

import bpy
from mathutils import Vector
import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from fighter_sheet import OUT, DRAFT, fighter, material, scene, studio, light


def weapon_texture(name):
    """Composite Godot-rasterised inlay masks in linear colour."""
    mask = bpy.data.images.load(str(OUT / f'{name}_mask.png'))
    mask.colorspace_settings.name = 'Non-Color'
    mask.scale(mask.size[0] // 2, mask.size[1] // 2)
    w, h = mask.size
    rgba = np.empty((h, w, 4), dtype='f')
    mask.pixels.foreach_get(rgba.ravel())
    red, green = rgba[:, :, :1], rgba[:, :, 1:2]
    u = np.linspace(0, 1, w)[None, :, None]
    v = np.linspace(1, 0, h)[:, None, None]
    gold = [.87, .48, .118]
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


def shield_texture():
    """Left half is taut hide, right half is the oak backing."""
    y, x = np.mgrid[-.49:.35:840j, -.32:.32:640j]
    rng = np.random.default_rng(390)
    grain = np.zeros_like(x)
    for scale in (1, 8, 32):
        grid = rng.standard_normal((840//scale + 2, 640//scale + 2))
        yy, xx = np.arange(840) / scale, np.arange(640) / scale
        i, j = yy.astype(int), xx.astype(int)
        rows = grid[:, j] + np.diff(grid, axis=1)[:, j] * (xx-j)
        grain += .085 * (rows[i] + (rows[i+1] - rows[i]) * (yy-i)[:, None])
    u = abs(x)
    bottom = -.434 + .75*u + 1.44*u*u + .18*(u/.285)**9
    margin = np.minimum(.285-u, np.minimum(.319-.24*u-y, y-bottom))
    shade = 1 - .46*np.clip(1-margin/.032, 0, 1) - .52*np.clip((.117-np.hypot(x, y))/.024, 0, 1)
    hide = np.array([.258, .086, .031]) * (shade*(1+grain))[:, :, None]
    seam = abs((x*12 + 4) % 1 - .5) < .008
    oak = np.array([.215, .083, .037]) * (1 + grain - .7*seam)[:, :, None]
    rgba = np.zeros((840, 1280, 4), dtype='f')
    rgba[:, :, :3] = np.concatenate((hide, oak), axis=1)
    return texture_image('Rawhide', rgba)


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
    if shader == 'soldier':
        field_harness(mesh, tree, inputs, colors)
    elif info['material'] == 'beard_shell':
        density = mesh.color_attributes.new(name='Density', type='FLOAT_COLOR', domain='POINT')
        density.data.foreach_set('color', colors.ravel())
        node = tree.nodes.new('ShaderNodeVertexColor')
        node.layer_name = density.name
        strength = tree.nodes.new('ShaderNodeMath')
        strength.operation = 'MULTIPLY'
        strength.inputs[1].default_value = .27
        tree.links.new(node.outputs['Color'], strength.inputs[0])
        tree.links.new(strength.outputs[0], inputs['Alpha'])
    elif shader in ('shield', 'battleaxe', 'shortsword', 'bow_stave'):
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.extension = 'EXTEND'
        if shader == 'shield':
            tex.image = shield_texture()
        elif shader == 'bow_stave':
            tex.image = bow_texture()
        else:
            tex.image = weapon_texture(shader)
        tree.links.new(tex.outputs['Color'], inputs['Base Color'])
        tree.links.new(tex.outputs['Alpha'], inputs['Metallic'])
        inputs['Roughness'].default_value = .62 if shader == 'shield' else .29
    elif shader == 'battleaxe_haft':
        inputs['Base Color'].default_value = (.32, .108, .023, 1)
        inputs['Roughness'].default_value = .39


def field_harness(mesh, tree, inputs, colors):
    # The forge packs a finish index and baked shade into each vertex.
    palette = np.array([
        [.57, .51, .46, .82, .33], [.78, .43, .148, .78, .28],
        [.035, .014, .007, .02, .73], [.076, .105, .14, .53, .43],
        [.196, .152, .112, .72, .46], [.105, .047, .022, .03, .54],
        [.125, .097, .074, .78, .36], [.82, .449, .142, .29, .44],
        [.13, .06, .029, 0, .78], [.051, .037, .033, 0, .9],
        [.139, .062, .027, 0, .76],
    ])
    codes = (colors[:, 0] * 10).round().astype(int)
    finish = palette[codes]
    finish[:, :3] *= colors[:, 1:2]
    for name, rgba, output in [('Dye', finish[:, :4], 'Metallic'),
                               ('Finish', finish[:, [0,1,2,4]], 'Roughness')]:
        attr = mesh.color_attributes.new(name=name, type='FLOAT_COLOR', domain='POINT')
        attr.data.foreach_set('color', rgba.astype('f').ravel())
        node = tree.nodes.new('ShaderNodeVertexColor')
        node.layer_name = name
        if name == 'Dye':
            tree.links.new(node.outputs['Color'], inputs['Base Color'])
        tree.links.new(node.outputs['Alpha'], inputs[output])
    weave(mesh, tree, inputs, codes)
    grain = tree.nodes.new('ShaderNodeTexNoise')
    grain.inputs['Scale'].default_value = 105
    grain.inputs['Detail'].default_value = 5
    coords = tree.nodes.new('ShaderNodeTexCoord')
    tree.links.new(coords.outputs['Object'], grain.inputs['Vector'])
    bump = tree.nodes.new('ShaderNodeBump')
    bump.inputs['Distance'].default_value = .00045
    bump.inputs['Strength'].default_value = .36
    tree.links.new(grain.outputs['Fac'], bump.inputs['Height'])
    tree.links.new(bump.outputs['Normal'], inputs['Normal'])


def weave(mesh, tree, inputs, finish):
    """Repeat the same staggered mail rings and sleeve stitches as the game shader."""
    uvs = mesh.uv_layers.active
    if not uvs:
        return
    points = np.empty(len(mesh.loops), 'i')
    mesh.loops.foreach_get('vertex_index', points)
    coords = np.empty((len(points), 2), 'f')
    uvs.data.foreach_get('uv', coords.ravel())
    coords[:, 1] = 1 - coords[:, 1]
    y, x = np.mgrid[0:1:512j, 0:1:512j]
    for code, name, scale in [(4, 'Mail', (8.8, 11.4)), (8, 'Quilt', (90, 72))]:
        selected = (finish[points] == code)
        if not np.any(selected):
            continue
        if code == 4:
            r = np.hypot((x + .5 * np.floor(2*y)) % 1 - .5, (2*y % 1 - .5)*.72)
            value = .23 + np.clip((.13 - abs(r-.345)) / .083, 0, 1) * (.84 + .7 * (2*y % 1))
        else:
            seam = np.minimum(abs((x+y+.5) % 1 - .5), abs((x-y+.5) % 1 - .5))
            value = 1 - np.clip((.054-seam) / .046, 0, 1) * (.45 - .3 * (np.sin(32*np.pi*y) > .4))
        # Use a neutral anchor for unaffected faces.
        uv = np.full_like(coords, .5)
        value[252:260, 252:260] = 1
        uv[selected] = (coords[selected] + (0, 372 if code == 8 else 0)) / scale
        mesh.uv_layers.new(name=name).data.foreach_set('uv', uv.ravel())
        mapping = tree.nodes.new('ShaderNodeUVMap')
        mapping.uv_map = name
        tex = tree.nodes.new('ShaderNodeTexImage')
        tex.image = texture_image(name, np.repeat(value[..., None], 4, axis=2).astype('f'))
        tree.links.new(mapping.outputs['UV'], tex.inputs['Vector'])
        mix = tree.nodes.new('ShaderNodeMixRGB')
        mix.blend_type = 'MULTIPLY'
        mix.inputs[0].default_value = 1
        tree.links.new(inputs['Base Color'].links[0].from_socket, mix.inputs[1])
        tree.links.new(tex.outputs['Color'], mix.inputs[2])
        tree.links.new(mix.outputs[0], inputs['Base Color'])


def field_studio():
    """Warm cyclorama and strip lights for inspecting the silver plate."""
    for obj in list(scene.objects):
        if obj.type == 'MESH':
            bpy.data.objects.remove(obj, do_unlink=True)
    profile = [(-.01, 14)] + [(.99-cos(radians(i)), -1.1-sin(radians(i))) for i in range(0,91,5)]
    profile.append((6,-2.1))
    vertices = [(x, y, z) for y, z in profile for x in (-5, 5)]
    faces = [(i, i+1, i+3, i+2) for i in range(0, len(vertices)-2, 2)]
    mesh = bpy.data.meshes.new('Cyclorama')
    mesh.from_pydata(vertices, [], faces)
    mesh.shade_smooth()
    sweep = bpy.data.objects.new('Cyclorama', mesh)
    scene.collection.objects.link(sweep)
    mat = bpy.data.materials.new('Umber')
    inputs = mat.node_tree.nodes['Principled BSDF'].inputs
    inputs['Base Color'].default_value = (.224, .125, .083, 1)
    inputs['Roughness'].default_value = .89
    mesh.materials.append(mat)
    for ob in scene.objects:
        if ob.type == 'LIGHT' and ob.location.z < 0:
            ob.location.z = -1.18
            ob.data.energy *= .22
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.092, .079, .066, 1)
    scene.view_settings.exposure = -1.42
    scene.cycles.transparent_max_bounces = 36
    scene.cycles.samples = 4 if DRAFT else 12
    light((-1.2, 1.7, -1.0), (0, 1.1, 0), .64, 103, (1, .8, .69))
    light((.65, .62, 1.4), (0, .24, 0), .68, 35, (.8, .86, 1))
    light((1.1, 2.05, 2.1), (0, 1.6, 0), .25, 45, (1, .92, .88))
    light((0, 2.0, .2), (0, 1.1, -2.1), 2.8, 94, (1, .81, .74))


def render(name, yaw):
    parts = fighter('bow' if name == 'bow_back' else name, paint, include_beard=name.startswith('soldier'))
    for part in parts:
        part.rotation_euler.y = radians(yaw)
    bpy.context.view_layer.update()
    # Stand the lowest boot on the shared studio floor at y = -0.01.
    floor = min(corner[1] for part in parts for corner in part.bound_box)
    for part in parts:
        part.location.y = -.01 - floor
    cam = scene.camera
    cam.rotation_euler.x = -.03 if name == 'soldier' else -.045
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


if __name__ == '__main__':
    studio()
    angles = {'shortsword': -30, 'battleaxe': -57, 'bow': 53, 'skeleton_archer': 68, 'bow_back': -128}
    if 'soldier' in sys.argv:
        field_studio()
        angles = {'soldier': 19, 'soldier_armed': -28}
        chosen = []
    else:
        chosen = [name for name in angles if name in sys.argv]
    for name in chosen or angles:
        render(name, angles[name])
