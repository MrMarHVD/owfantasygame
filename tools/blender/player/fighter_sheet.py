"""Studio fit check of live Godot pose data. Materials approximate the game shaders.

From project root:
godot --headless -s tools/player/fighter_sheet.gd
blender -b --factory-startup --python tools/blender/player/fighter_sheet.py [-- draft]

Skeletal mage (optional charge phase from 0 to 1, idle -1):
godot --headless -s tools/player/fighter_sheet.gd -- --mage 0.85
blender -b --factory-startup --python tools/blender/player/fighter_sheet.py -- --mage [draft]
"""
import json
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector


OUT = Path.cwd() / 'screenshots/creative'
DRAFT = 'draft' in sys.argv
MAGE = '--mage' in sys.argv
scene = bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()


def surfaces(path):
    """Five packed Godot arrays per surface, prefixed with the byte count."""
    with path.open('rb') as f:
        def block():
            return f.read(int.from_bytes(f.read(4), 'little'))

        if path.stem == 'mage':
            palm = np.fromfile(f, '<f4', 4)
            fireball(palm[:3], palm[3])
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
        # Match the game's 6% feather at the tile edge. Alpha carries roughness.
        center = tree.nodes.new('ShaderNodeVectorMath')
        center.operation = 'SUBTRACT'
        center.inputs[1].default_value = (.5, .5, 0)
        tree.links.new(scale.outputs[0], center.inputs[0])
        distance = tree.nodes.new('ShaderNodeVectorMath')
        distance.operation = 'ABSOLUTE'
        tree.links.new(center.outputs[0], distance.inputs[0])
        xy = tree.nodes.new('ShaderNodeSeparateXYZ')
        tree.links.new(distance.outputs[0], xy.inputs[0])
        edge = tree.nodes.new('ShaderNodeMath')
        edge.operation = 'MAXIMUM'
        tree.links.new(xy.outputs[0], edge.inputs[0])
        tree.links.new(xy.outputs[1], edge.inputs[1])
        coverage = tree.nodes.new('ShaderNodeMapRange')
        coverage.interpolation_type = 'SMOOTHSTEP'
        coverage.inputs['From Min'].default_value = .44
        coverage.inputs['From Max'].default_value = .50
        coverage.inputs['To Min'].default_value = 1
        coverage.inputs['To Max'].default_value = 0
        tree.links.new(edge.outputs[0], coverage.inputs[0])
        tree.links.new(coverage.outputs[0], mix.inputs[0])
        dry = tree.nodes.new('ShaderNodeMath')
        dry.operation = 'MULTIPLY_ADD'
        dry.inputs[1].default_value = .35
        dry.inputs[2].default_value = .325
        tree.links.new(portrait.outputs['Alpha'], dry.inputs[0])
        roughness = tree.nodes.new('ShaderNodeMixRGB')
        tree.links.new(coverage.outputs[0], roughness.inputs[0])
        roughness.inputs[1].default_value = (.5, .5, .5, 1)
        tree.links.new(dry.outputs[0], roughness.inputs[2])
        tree.links.new(roughness.outputs[0], inputs['Roughness'])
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
        palette = [[.525, .515, .493], [.734, .494, .247], [.014, .011, .01], [.17, .016, .013],
                   [.144, .138, .124], [.086, .042, .021], [.111, .100, .088], [.405, .338, .244]]
        dye = np.array(palette)[idx] * colors[:, 1:2]
        metal = np.array([.84, .84, .03, 0, .79, .02, .8, .83])[idx]
        rough = np.array([.305, .29, .77, .86, .46, .54, .38, .34])[idx]
    elif shader == 'rust_armor.gdshader':
        palette = [[.132, .046, .022], [.32, .15, .055], [.04, .019, .013],
                   [.17, .016, .015], [.026, .024, .023]]
        idx = (colors[:, 0] * 4).round().astype(int)
        dye = np.array(palette)[idx] * colors[:, 2:3] + colors[:, 1:2] * .1
        metal = np.array([.42, .77, .01, 0, 0])[idx]
        rough = np.array([.58, .44, .66, .9, .9])[idx]
    elif shader == 'mage.gdshader':
        palette = [[.020, .020, .022], [.032, .032, .035], [.24, .164, .098], [.022, .017, .014],
                   [.009, .008, .009], [.47, .362, .239], [.024, .023, .024], [.014, .014, .017]]
        idx = (colors[:, 0] * 10).round().astype(int)
        dye = np.array(palette)[idx] * colors[:, 1:2]
        edge = (1 - np.clip(info['edge_distance'] / 25, 0, 1)) ** 2
        dye += np.array([.030, .027, .024]) * edge * (~np.isin(idx, [2, 5]))[:, None]
        metal = np.isin(idx, [2, 5]) * .66
        rough = np.array([.85, .84, .48, .64, .9, .5, .82, .86])[idx]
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

    emission = colors[:, 2:3] * np.array([2.6, .37, .04])
    if info.get('violet'):
        spark = colors[:, 2:3]
        emission = colors[:, 3:4] * np.array([.42, .035, 1.5]) * (1 - spark)
        emission += spark * np.array([2, .30, 5.5])
        dye *= (1 - spark)
    paint = channel('Dye', dye, metal)
    finish = channel('Finish', emission, rough)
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
    if shader == 'mage.gdshader':
        embroidery(tree, paint, inputs, coord.outputs['Object'], noise.outputs['Fac'], bump)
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


def embroidery(tree, paint, inputs, coords, noise, bump):
    """Use the game's celestial chart and fade the raised gold under scuffing."""
    broad = tree.nodes.new('ShaderNodeTexNoise')
    broad.inputs['Scale'].default_value = 20
    broad.inputs['Detail'].default_value = 5
    tree.links.new(coords, broad.inputs['Vector'])
    wear = tree.nodes.new('ShaderNodeMixRGB')
    wear.inputs[0].default_value = .65
    tree.links.new(broad.outputs['Fac'], wear.inputs[1])
    tree.links.new(noise, wear.inputs[2])
    dust = tree.nodes.new('ShaderNodeValToRGB')
    dark, light = dust.color_ramp.elements
    dark.position, dark.color = .35, (.56, .55, .54, 1)
    dust.color_ramp.elements.new(.5).color = (.89, .88, .87, 1)
    light.position, light.color = .675, (2.74, 2.61, 2.50, 1)
    tree.links.new(wear.outputs[0], dust.inputs[0])
    faded = tree.nodes.new('ShaderNodeMixRGB')
    faded.blend_type = 'MULTIPLY'
    faded.inputs[0].default_value = 1
    tree.links.new(paint['Color'], faded.inputs[1])
    tree.links.new(dust.outputs[0], faded.inputs[2])

    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.extension = 'CLIP'
    tex.image = bpy.data.images.load(str(OUT / 'mage_chart.png'), check_existing=True)
    tex.image.colorspace_settings.name = 'Non-Color'
    patina = tree.nodes.new('ShaderNodeMapRange')
    patina.inputs['From Min'].default_value = .40
    patina.inputs['From Max'].default_value = .64
    patina.inputs['To Min'].default_value = .94
    patina.inputs['To Max'].default_value = .32
    tree.links.new(noise, patina.inputs['Value'])
    thread = tree.nodes.new('ShaderNodeMath')
    thread.operation = 'MULTIPLY'
    tree.links.new(patina.outputs[0], thread.inputs[0])
    tree.links.new(tex.outputs['Color'], thread.inputs[1])
    mix = tree.nodes.new('ShaderNodeMixRGB')
    tree.links.new(thread.outputs[0], mix.inputs[0])
    tree.links.new(faded.outputs[0], mix.inputs[1])
    mix.inputs[2].default_value = (.47, .362, .239, 1)
    tree.links.new(mix.outputs[0], inputs['Base Color'])
    metal = tree.nodes.new('ShaderNodeMath')
    metal.operation = 'MAXIMUM'
    tree.links.new(paint['Alpha'], metal.inputs[0])
    tree.links.new(thread.outputs[0], metal.inputs[1])
    tree.links.new(metal.outputs[0], inputs['Metallic'])
    relief = tree.nodes.new('ShaderNodeMath')
    relief.operation = 'ADD'
    tree.links.new(thread.outputs[0], relief.inputs[0])
    tree.links.new(noise, relief.inputs[1])
    tree.links.new(relief.outputs[0], bump.inputs['Height'])
    bump.inputs['Distance'].default_value = .0012
    bump.inputs['Strength'].default_value = .52


def fighter(side, paint=material, include_beard=False):
    pieces = []
    for info, pos, normals, tri, colors, uv in surfaces(OUT / f'{side}.bin'):
        if info['material'] == 'cornea' or (info['material'] == 'beard_shell' and not include_beard):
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
            if info.get('shader') == 'mage.gdshader':
                info['edge_distance'] = uv[:, 1:2]
                coords /= (128, 768)
                coords[:, 0] += .5
                # Only stole panels use the chart. Clip the other pieces.
                coords[np.rint(colors[tri.ravel(), 0] * 10) != 6] = -1
            coords[:, 1] = 1 - coords[:, 1]
            uvs.data.foreach_set('uv', coords.ravel())
        paint(mesh, info, colors)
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


def fireball(socket, scale):
    """Preview the palm effect at the solved hand socket, facing the camera.
    Sample the rising shear and colour ramp from magic/fireball.gdshader.
    """
    def smooth(x):
        x = np.clip(x, 0, 1)
        return x * x * (3 - 2 * x)

    rng = np.random.default_rng(30)
    noise = rng.random((128, 128))

    def field(x, y, freq):
        u, v = (x + 1) * freq, (y + 1) * freq
        i, j = np.floor(u).astype(int) % 128, np.floor(v).astype(int) % 128
        a, b = smooth(u % 1), smooth(v % 1)
        return sum(noise[(i + dx) % 128, (j + dy) % 128] * wx * wy
                   for dx, wx in enumerate([1 - a, a])
                   for dy, wy in enumerate([1 - b, b])) - .5

    res = 384
    y, x = np.mgrid[1:-1:res*1j, -1:1:res*1j]
    y = 1.5 * y - .5
    x = x * 1.15
    curl = sum(field(x, y * .6, f) * w for f, w in [(4, .65), (12, .36), (30, .15), (64, .1)])
    radius = np.hypot((x + (.28 - .24 * y) * curl) * (1 - .34 * y), (y - .08) * (1 + .23 * y))
    fuel = .66 - radius + .68 * curl
    heat = ((fuel + .21) * 1.08).clip(0, 1)[..., None]
    rgba = np.zeros((res, res, 4), 'f')
    rgba[:, :, :3] = ([.84, .033, .002] + smooth((heat - .18) / .46) * [3.56, .537, .023]
                       + smooth((heat - .52) / .48) * [4, 3.8, .91])
    rgba[:, :, 3] = smooth((fuel + .12) / .29) * smooth((1 - abs(x)) / .2) * smooth((1 - y) / .24)
    image = bpy.data.images.new('Palm flame', res, res, alpha=True, float_buffer=True)
    image.alpha_mode = 'CHANNEL_PACKED'
    image.pixels.foreach_set(rgba.ravel())
    mat = bpy.data.materials.new('Palm flame')
    tree = mat.node_tree
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image = image
    bsdf = tree.nodes['Principled BSDF'].inputs
    bsdf['Base Color'].default_value = (0, 0, 0, 1)
    bsdf['Emission Strength'].default_value = 1.14
    tree.links.new(tex.outputs['Color'], bsdf['Emission Color'])
    tree.links.new(tex.outputs['Alpha'], bsdf['Alpha'])
    bpy.ops.mesh.primitive_plane_add(size=.21 * scale, location=socket)
    card = bpy.context.object
    card.scale.y = 1.5
    card.location.y += .0525 * scale
    card.data.materials.append(mat)
    card.visible_shadow = False
    card.rotation_euler = scene.camera.rotation_euler
    bpy.ops.object.light_add(type='POINT', location=socket)
    data = bpy.context.object.data
    data.energy = 8.5 * scale
    data.shadow_soft_size = .045 * scale
    data.color = (1, .17, .017)
    spark = bpy.data.materials.new('Cinders')
    embers = spark.node_tree.nodes['Principled BSDF'].inputs
    embers['Emission Color'].default_value = (1, .19, .012, 1)
    embers['Emission Strength'].default_value = 6
    for x, y, z in rng.normal(size=(8, 3)):
        point = socket + np.array([.058*x, .118 + .063*y, .02*z]) * scale
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=.00165*scale, location=point)
        bpy.context.object.scale.y = 1.9
        bpy.context.object.data.materials.append(spark)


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
    if MAGE:
        light((-1.0, 2.1, -1.0), (0, 1.3, 0), .8, 135, (.54, .32, 1))
    floor_y = .0 if MAGE else -.01
    for location, rotation in [((0, floor_y, 0), (-1.5708, 0, 0)), ((0, 0, -3), (0, 0, 0))]:
        bpy.ops.mesh.primitive_plane_add(size=20, location=location, rotation=rotation)
        mat = bpy.data.materials.new('Studio')
        mat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (.018, .026, .041, 1)
        bpy.context.object.data.materials.append(mat)
    bpy.ops.object.camera_add()
    camera = bpy.context.object
    camera.data.type = 'ORTHO'
    scene.camera = camera


def render(name, width, height, center, span, offset, spacing=0, yaw=0):
    camera = scene.camera
    camera.location = Vector(center) + Vector(offset)
    camera.rotation_euler = Vector((0, 0, -1)).rotation_difference(-Vector(offset)).to_euler()
    camera.data.ortho_scale = span
    if MAGE:
        fighter('mage')
    else:
        for pieces, side in [(knight, -1), (skeleton, 1)]:
            for obj in pieces:
                obj.location.x = side * spacing
                obj.rotation_euler.y = side * yaw
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(OUT / f'{name}.png')
    bpy.ops.render.render(write_still=True)


if __name__ == '__main__':
    studio()
    if MAGE:
        render('mage', 1320, 1800, (.085, .955, 0), 2.04, (-1.49, .14, 4))
    else:
        knight, skeleton = fighter('knight'), fighter('skeleton')
        render('fighters', 1600, 1500, (0, .94, 0), 2.22, (0, .38, 4), .46, .37)
        render('portraits', 1728, 950, (0, 1.64, 0), 1.08, (0, -.04, 4), .26, .31)
        render('profiles', 2048, 1500, (0, .99, 0), 3.04, (0, .28, 4), .49, 2.16)
