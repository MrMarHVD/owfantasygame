"""Render posed Godot geometry from tools/player/human_study.gd with Cycles.
Run headless with -- draft for previews. Materials approximate the Godot shaders.
"""
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import fighter_sheet as sheet

scene = sheet.scene
sheet.OUT = Path.cwd() / "screenshots/humans"
FABRIC = dict(leather=(.105, .04, .018), linen=(.31, .245, .17), belt=(.039, .019, .011),
              wool=(.058, .042, .035), sole=(.019, .014, .011), iron=(.22, .215, .20),
              bronze=(.34, .14, .041), brass=(.52, .27, .076))


def paint(mesh, info, colors):
    sheet.material(mesh, info, colors)
    name = info['material']
    tree = mesh.materials[0].node_tree
    inputs = tree.nodes['Principled BSDF'].inputs
    link = tree.links.new
    node = tree.nodes.new
    coord = node('ShaderNodeTexCoord')
    if len(colors):
        attr = mesh.color_attributes.new(name='Paint', type='FLOAT_COLOR', domain='POINT')
        if name == 'hair':
            colors = colors.copy()
            colors[:, 3] = np.fromfile(sheet.OUT / 'hair.bin', '<f4').reshape(-1, 2)[:, 1]
        attr.data.foreach_set('color', colors.ravel())
        vc = node('ShaderNodeVertexColor')
        vc.layer_name = attr.name
    if name in ('skin', 'eye'):
        mix = node('ShaderNodeMixRGB')
        mix.blend_type = 'MULTIPLY'
        mix.inputs[0].default_value = .92 if name == 'skin' else .45
        link(inputs['Base Color'].links[0].from_socket, mix.inputs[1])
        link(vc.outputs[0], mix.inputs[2])
        link(mix.outputs[0], inputs['Base Color'])
        if name == 'eye':
            inputs['Roughness'].default_value = .125
            inputs['Coat Weight'].default_value = .46
            inputs['Coat Roughness'].default_value = .06
            return
        if info['node'] == 'Head':
            mask = node('ShaderNodeTexImage')
            mask.extension = 'CLIP'
            mask.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/player/stubble.png'),
                                              check_existing=True)
            mask.image.colorspace_settings.name = 'Non-Color'
            portrait_uv = next(n for n in tree.nodes if n.type == 'VECT_MATH' and n.operation == 'MULTIPLY_ADD')
            link(portrait_uv.outputs[0], mask.inputs[0])
            roots = node('ShaderNodeMixRGB')
            link(mask.outputs[0], roots.inputs[0])
            link(mix.outputs[0], roots.inputs[1])
            roots.inputs[2].default_value = (.014, .009, .006, 1)
            link(roots.outputs[0], inputs['Base Color'])
        inputs['Subsurface Weight'].default_value = .16
        inputs['Subsurface Scale'].default_value = .0024
        inputs['Roughness'].default_value = .51
        tex = node('ShaderNodeTexImage')
        tex.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/player/skin_detail_normal.png'), check_existing=True)
        tex.image.colorspace_settings.name = 'Non-Color'
        scale = node('ShaderNodeVectorMath')
        scale.operation = 'SCALE'
        scale.inputs['Scale'].default_value = 45
        link(coord.outputs['UV'], scale.inputs[0])
        link(scale.outputs[0], tex.inputs[0])
        normal = node('ShaderNodeNormalMap')
        normal.inputs[0].default_value = .72
        detail = tex.outputs[0]
        if info['node'] == 'Head':
            folds = node('ShaderNodeTexImage')
            folds.extension = 'CLIP'
            folds.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/player/face_normal.png'),
                                               check_existing=True)
            folds.image.colorspace_settings.name = 'Non-Color'
            link(portrait_uv.outputs[0], folds.inputs[0])
            blend = node('ShaderNodeMixRGB')
            blend.blend_type = 'LINEAR_LIGHT'
            blend.use_clamp = True
            blend.use_alpha = True
            blend.inputs[0].default_value = .65
            link(detail, blend.inputs[1])
            link(folds.outputs[0], blend.inputs[2])
            detail = blend.outputs[0]
        link(detail, normal.inputs['Color'])
        link(normal.outputs[0], inputs['Normal'])
        return
    if name in ('lash', 'brow', 'hair', 'beard', 'beard_shell'):
        inputs['Roughness'].default_value = .59
        inputs['Specular IOR Level'].default_value = .13
        if name == 'lash':
            attenuate = node('ShaderNodeMath')
            attenuate.operation = 'MULTIPLY'
            attenuate.inputs[1].default_value = .57
            link(inputs['Alpha'].links[0].from_socket, attenuate.inputs[0])
            link(attenuate.outputs[0], inputs['Alpha'])
        if name == 'beard_shell':
            # Filter the game's discrete follicles into an average per-shell coverage.
            density = node('ShaderNodeSeparateColor')
            link(vc.outputs[0], density.inputs[0])
            alpha = node('ShaderNodeMath')
            alpha.operation = 'MULTIPLY'
            alpha.inputs[1].default_value = .13
            link(density.outputs[1], alpha.inputs[0])
            link(alpha.outputs[0], inputs['Alpha'])
        elif name in ('hair', 'beard'):
            texture = inputs['Alpha'].links[0].from_node
            texture.image.colorspace_settings.name = 'Non-Color'
            texture.image.alpha_mode = 'CHANNEL_PACKED'
            fade = node('ShaderNodeMapRange')
            fade.interpolation_type = 'SMOOTHSTEP'
            fade.inputs['From Min'].default_value = .07
            fade.inputs['From Max'].default_value = .37 if name == 'hair' else .31
            if name == 'hair':
                link(vc.outputs['Alpha'], fade.inputs[0])
            else:
                separate = node('ShaderNodeSeparateXYZ')
                link(coord.outputs['UV'], separate.inputs[0])
                fade.inputs['To Min'].default_value = 1
                fade.inputs['To Max'].default_value = 0
                fade.inputs['From Min'].default_value = .69
                fade.inputs['From Max'].default_value = .93
                link(separate.outputs['Y'], fade.inputs[0])
            alpha = node('ShaderNodeMath')
            alpha.operation = 'MULTIPLY'
            link(texture.outputs['Alpha'], alpha.inputs[0])
            link(fade.outputs[0], alpha.inputs[1])
            link(alpha.outputs[0], inputs['Alpha'])
            strands = node('ShaderNodeSeparateColor')
            link(texture.outputs[0], strands.inputs[0])
            color = node('ShaderNodeVectorMath')
            color.operation = 'SCALE'
            color.inputs[0].default_value = [c * 2 for c in info['hair_color']]
            link(strands.outputs[0], color.inputs['Scale'])
            link(color.outputs[0], inputs['Base Color'])
        return
    if info['node'] == 'LeatherTunic' and name in ('belt', 'twill'):
        # Approximate rest-space triplanar grain on the posed study.
        fabric = 'wool' if name == 'twill' else 'leather'
        grain = node('ShaderNodeTexImage')
        grain.image = bpy.data.images.load(str(Path.cwd() / f'assets/textures/clothing/{fabric}_albedo.jpg'),
                                           check_existing=True)
        grain.projection = 'BOX'
        grain.projection_blend = .37
        size = node('ShaderNodeVectorMath')
        size.operation = 'SCALE'
        size.inputs['Scale'].default_value = 3.5 if name == 'twill' else 3
        link(coord.outputs['Object'], size.inputs[0])
        link(size.outputs[0], grain.inputs[0])
        luminance = node('ShaderNodeRGBToBW')
        link(grain.outputs[0], luminance.inputs[0])
        shade = node('ShaderNodeVectorMath')
        shade.operation = 'SCALE'
        link(luminance.outputs[0], shade.inputs['Scale'])
        link(shade.outputs[0], inputs['Base Color'])
        if name == 'belt':
            shade.inputs[0].default_value = (1.66, .65, .28)
            # The leather stores edge distance and arc length in metres.
            uv = node('ShaderNodeSeparateXYZ')
            link(coord.outputs['UV'], uv.inputs[0])
            stitch = node('ShaderNodeMath')
            stitch.operation = 'COMPARE'
            link(uv.outputs[0], stitch.inputs[0])
            stitch.inputs[1].default_value = .0045
            stitch.inputs[2].default_value = .00055
            dash = node('ShaderNodeMath')
            dash.operation = 'MODULO'
            link(uv.outputs[1], dash.inputs[0])
            dash.inputs[1].default_value = .0056
            gap = node('ShaderNodeMath')
            gap.operation = 'LESS_THAN'
            link(dash.outputs[0], gap.inputs[0])
            gap.inputs[1].default_value = .004
            row = node('ShaderNodeMath')
            row.operation = 'MULTIPLY'
            link(stitch.outputs[0], row.inputs[0])
            link(gap.outputs[0], row.inputs[1])
            thread = node('ShaderNodeMixRGB')
            link(row.outputs[0], thread.inputs[0])
            link(shade.outputs[0], thread.inputs[1])
            thread.inputs[2].default_value = (.26, .19, .10, 1)
            link(thread.outputs[0], inputs['Base Color'])
            inputs['Roughness'].default_value = .53
            bump = node('ShaderNodeBump')
            bump.inputs['Distance'].default_value = .004
            bump.inputs['Strength'].default_value = .7
            link(luminance.outputs[0], bump.inputs['Height'])
            link(bump.outputs[0], inputs['Normal'])
            return
        # The game's chart is in metres. Undo the importer's V flip before scaling it.
        chart = node('ShaderNodeVectorMath')
        chart.operation = 'MULTIPLY_ADD'
        chart.inputs[1].default_value = (1/.768, 1/.192, 1)
        chart.inputs[2].default_value = (0, 1-1/.192, 0)
        link(coord.outputs['UV'], chart.inputs[0])
        weave = node('ShaderNodeTexImage')
        weave.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/clothing/tunic_weave.png'),
                                           check_existing=True)
        link(chart.outputs[0], weave.inputs[0])
        yarn = node('ShaderNodeVectorMath')
        yarn.operation = 'SCALE'
        yarn.inputs['Scale'].default_value = 1/.18157
        link(weave.outputs[0], yarn.inputs[0])
        link(yarn.outputs[0], shade.inputs[0])
        inputs['Sheen Weight'].default_value = .12
        inputs['Roughness'].default_value = .89
        bump = node('ShaderNodeBump')
        bump.inputs['Distance'].default_value = .0013
        bump.inputs['Strength'].default_value = .62
        link(shade.outputs[0], bump.inputs['Height'])
        link(bump.outputs[0], inputs['Normal'])
        return
    rgb = FABRIC.get(name, (.14, .078, .036))
    if name == 'wool' and info['node'] == 'WoolCape':
        rgb = (.16, .017, .011)
    if name in ('brass', 'iron', 'bronze'):
        inputs['Metallic'].default_value = .78
        inputs['Roughness'].default_value = .31
    if name in ('linen', 'wool'):
        inputs['Sheen Weight'].default_value = .18
        inputs['Roughness'].default_value = .82
    noise = node('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 105
    noise.inputs['Detail'].default_value = 6
    link(coord.outputs['Object'], noise.inputs[0])
    mix = node('ShaderNodeMixRGB')
    mix.inputs[1].default_value = (*[.42*c for c in rgb], 1)
    mix.inputs[2].default_value = (*[1.6*c for c in rgb], 1)
    link(noise.outputs[0], mix.inputs[0])
    link(mix.outputs[0], inputs['Base Color'])
    bump = node('ShaderNodeBump')
    bump.inputs['Distance'].default_value = .00072
    bump.inputs['Strength'].default_value = .43
    link(noise.outputs[0], bump.inputs['Height'])
    link(bump.outputs[0], inputs['Normal'])


def render(label, center, span, yaw, width, height):
    camera = scene.camera
    camera.location = Vector(center) + Vector((yaw, .22 if span > 1 else -.08, 4))
    camera.rotation_euler = Vector((0, 0, -1)).rotation_difference(Vector(center) - camera.location).to_euler()
    camera.data.ortho_scale = span
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(sheet.OUT / (label + '.png'))
    bpy.ops.render.render(write_still=True)


sheet.studio()
scene.cycles.transparent_max_bounces = 16
scene.cycles.samples = 10 if sheet.DRAFT else 26
scene.view_settings.exposure = -.78
scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.32, .34, .37, 1)
for obj in scene.objects:
    if obj.type == 'LIGHT' and obj.location.z < 0:
        obj.data.energy *= .18
    if obj.name.startswith("Plane"):
        obj.data.materials[0].node_tree.nodes['Principled BSDF'].inputs[0].default_value = (.22, .19, .17, 1)
pieces = sheet.fighter('C', paint, include_beard=True)
if 'tunic' in sys.argv:
    render('tunic', (0, 1.174, .03), 1.42, .86, 1024, 1550)
render('portrait', (.015, 1.657, .066), .386, 3.9, 900, 972)
render('figure', (0, .92, .03), 1.98, .12, 610, 1250)
if 'angles' in sys.argv:
    # Rotate around each head centre rather than the model origin.
    copies = []
    for i, yaw in enumerate((0, 1.39, 2.65)):
        group = pieces if i == 0 else [obj.copy() for obj in pieces]
        for obj in group:
            if i:
                scene.collection.objects.link(obj)
                copies.append(obj)
            obj.rotation_euler.y = yaw
            obj.location = Vector(((i-1)*.345, 0, 0)) - obj.rotation_euler.to_matrix() @ Vector((.01, 0, .045))
    render('angles', (0, 1.679, .04), 1.04, 0, 1780, 600)
    for obj in copies:
        bpy.data.objects.remove(obj, do_unlink=True)
if 'lineup' in sys.argv:
    for obj in pieces:
        obj.rotation_euler.y = 0
        obj.location = (.68, 0, 0)
    for name, x in [('A', -.68), ('B', 0)]:
        for obj in sheet.fighter(name, paint, include_beard=True):
            obj.location.x = x
    render('lineup', (0, .92, .03), 2.16, 0, 1350, 1215)
