"""Render posed Godot geometry from tools/player/human_study.gd with Cycles.
Run headless with -- draft for previews. Materials approximate the Godot shaders.
Pass -- npcs to both scripts for six fighters or -- women for the female study.
Use -- villagers for two villagers wearing the work tunic, with tailoring details.
Use -- cower to check the hands and garment fit in the defensive crouch.
After the women export, use -- women_fit for the three full-length views.
"""
import json
import sys
from functools import partial
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parent))
import fighter_sheet as sheet
from pngio import write_png

scene = sheet.scene
sheet.OUT = Path.cwd() / "screenshots/humans"
FABRIC = dict(leather=(.105, .04, .018), linen=(.31, .245, .17), belt=(.039, .019, .011),
              wool=(.058, .042, .035), sole=(.019, .014, .011), iron=(.22, .215, .20),
              bronze=(.34, .14, .041), brass=(.52, .27, .076))


def iris_color(tree, uv, base, iris):
    # Mirror character_eye.gdshader's two iris islands after the importer's V flip.
    node, link = tree.nodes.new, tree.links.new
    nearest = node('ShaderNodeMath')
    nearest.operation = 'MINIMUM'
    for i, center in enumerate((.297, .703)):
        radius = node('ShaderNodeVectorMath')
        radius.operation = 'DISTANCE'
        radius.inputs[1].default_value = (center, center, 0)
        link(uv, radius.inputs[0])
        link(radius.outputs['Value'], nearest.inputs[i])
    mask = node('ShaderNodeMapRange')
    mask.interpolation_type = 'SMOOTHSTEP'
    mask.inputs['From Min'].default_value = .105
    mask.inputs['From Max'].default_value = .116
    link(nearest.outputs[0], mask.inputs[0])
    value = node('ShaderNodeRGBToBW')
    link(base, value.inputs[0])
    dye = node('ShaderNodeVectorMath')
    dye.operation = 'SCALE'
    dye.inputs[0].default_value = [5*c for c in iris]
    link(value.outputs[0], dye.inputs['Scale'])
    mix = node('ShaderNodeMixRGB')
    link(mask.outputs[0], mix.inputs[0])
    link(dye.outputs[0], mix.inputs[1])
    link(base, mix.inputs[2])
    return mix.outputs[0]


def face_detail(tree, uv, base, profile):
    # Use the same two signed pigmentation masks as character_skin.gdshader.
    node, link = tree.nodes.new, tree.links.new
    marks = node('ShaderNodeTexImage')
    marks.extension = 'CLIP'
    marks.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/player/face_detail.png'),
                                       check_existing=True)
    marks.image.colorspace_settings.name = 'Non-Color'
    link(uv, marks.inputs[0])
    shift = node('ShaderNodeVectorMath')
    shift.operation = 'DOT_PRODUCT'
    link(marks.outputs[0], shift.inputs[0])
    shift.inputs[1].default_value = (profile['freckles'], .84 * profile['wrinkles'], 0)
    # exp2(-channel * shift) = exp2(-channel) ** shift.
    pigment = node('ShaderNodeCombineXYZ')
    for i, channel in enumerate((.8, 1.6, 1.95)):
        contrast = node('ShaderNodeMath')
        contrast.operation = 'POWER'
        contrast.inputs[0].default_value = 2**-channel
        link(shift.outputs['Value'], contrast.inputs[1])
        link(contrast.outputs[0], pigment.inputs[i])
    result = node('ShaderNodeVectorMath')
    result.operation = 'MULTIPLY'
    link(base, result.inputs[0])
    link(pigment.outputs[0], result.inputs[1])
    return result.outputs[0]


def stitches(tree, coords, base, seam=False):
    # UV.x is distance to the free edge or signed distance to a seam. UV.y is arc length.
    node, link = tree.nodes.new, tree.links.new
    uv = node('ShaderNodeSeparateXYZ')
    if seam:
        distance = node('ShaderNodeVectorMath')
        distance.operation = 'ABSOLUTE'
        link(coords, distance.inputs[0])
        coords = distance.outputs[0]
    link(coords, uv.inputs[0])
    stitch = node('ShaderNodeMath')
    stitch.operation = 'COMPARE'
    link(uv.outputs[0], stitch.inputs[0])
    stitch.inputs[1].default_value = .005 if seam else .0045
    stitch.inputs[2].default_value = .0008 if seam else .00055
    dash = node('ShaderNodeMath')
    dash.operation = 'MODULO'
    link(uv.outputs[1], dash.inputs[0])
    dash.inputs[1].default_value = .011 if seam else .0056
    gap = node('ShaderNodeMath')
    gap.operation = 'LESS_THAN'
    link(dash.outputs[0], gap.inputs[0])
    gap.inputs[1].default_value = .007 if seam else .004
    row = node('ShaderNodeMath')
    row.operation = 'MULTIPLY'
    link(stitch.outputs[0], row.inputs[0])
    link(gap.outputs[0], row.inputs[1])
    thread = node('ShaderNodeMixRGB')
    link(row.outputs[0], thread.inputs[0])
    link(base, thread.inputs[1])
    thread.inputs[2].default_value = (.57, .37, .14, 1) if seam else (.26, .19, .10, 1)
    return thread.outputs[0]


def paint(mesh, info, colors, profile=None):
    sheet.material(mesh, info, colors)
    if info.get('shader') == 'knight.gdshader':
        return
    name = info['material']
    tree = mesh.materials[0].node_tree
    inputs = tree.nodes['Principled BSDF'].inputs
    link = tree.links.new
    node = tree.nodes.new
    coord = node('ShaderNodeTexCoord')
    if info.get('shader') == 'soldier.gdshader':
        # TINT and LUSTRE in soldier.gdshader, indexed by the finish on each vertex.
        palette = np.array([[.57,.51,.46], [.78,.43,.148], [.035,.014,.007], [.076,.105,.14],
                            [.196,.152,.112], [.105,.047,.022], [.125,.097,.074], [.82,.449,.142],
                            [.13,.06,.029], [.051,.037,.033], [.139,.062,.027]])
        metal = np.array([.82, .78, .02, .53, .72, .03, .78, .29, 0, 0, 0])
        idx = (colors[:, 0] * 10).round().astype(int)
        colors = np.column_stack((palette[idx] * colors[:, 1:2], metal[idx])).astype('f')
    if len(colors):
        attr = mesh.color_attributes.new(name='Paint', type='FLOAT_COLOR', domain='POINT')
        if name == 'hair':
            hair_file = (profile or {}).get('hair_file', 'hair.bin')
            colors = colors.copy()
            colors[:, 3] = np.fromfile(sheet.OUT / hair_file, '<f4').reshape(-1, 2)[:, 1]
        attr.data.foreach_set('color', colors.ravel())
        vc = node('ShaderNodeVertexColor')
        vc.layer_name = attr.name
    if info.get('shader') == 'soldier.gdshader':
        base = vc.outputs[0]
        link(vc.outputs['Alpha'], inputs['Metallic'])
        inputs['Roughness'].default_value = .39
        if info['node'] in ('FeetCloth', 'LegsCloth'):
            # The civilian trousers and shoes use soldier.gdshader's non-metal finishes.
            rough = np.array([.33, .28, .73, .43, .46, .54, .36, .44, .78, .90, .76], 'f')
            finish = mesh.attributes.new(name='Rough', type='FLOAT', domain='POINT')
            finish.data.foreach_set('value', rough[idx])
            texture = node('ShaderNodeAttribute')
            texture.attribute_name = finish.name
            link(texture.outputs['Fac'], inputs['Roughness'])
            noise = node('ShaderNodeTexNoise')
            noise.inputs['Scale'].default_value = .05  # the shader's UVs are in mm
            noise.inputs['Detail'].default_value = 6
            link(coord.outputs['UV'], noise.inputs[0])
            grain = node('ShaderNodeMixRGB')
            grain.blend_type = 'OVERLAY'
            grain.inputs[0].default_value = .4
            link(base, grain.inputs[1])
            link(noise.outputs[0], grain.inputs[2])
            base = grain.outputs[0]
            bump = node('ShaderNodeBump')
            bump.inputs['Distance'].default_value = .00037
            link(noise.outputs[0], bump.inputs['Height'])
            link(bump.outputs[0], inputs['Normal'])
        link(base, inputs['Base Color'])
        return
    if name in ('skin', 'eye'):
        mix = node('ShaderNodeMixRGB')
        mix.blend_type = 'MULTIPLY'
        mix.inputs[0].default_value = .92 if name == 'skin' else .45
        link(inputs['Base Color'].links[0].from_socket, mix.inputs[1])
        link(vc.outputs[0], mix.inputs[2])
        link(mix.outputs[0], inputs['Base Color'])
        if name == 'eye':
            if profile:
                link(iris_color(tree, coord.outputs['UV'], mix.outputs[0], profile['iris']), inputs['Base Color'])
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
            base = mix.outputs[0]
            if profile and (profile['freckles'] or profile['wrinkles']):
                base = face_detail(tree, portrait_uv.outputs[0], base, profile)
            strength = node('ShaderNodeMath')
            strength.operation = 'MULTIPLY'
            strength.inputs[1].default_value = .78 * profile['stubble_strength'] if profile else 1
            link(mask.outputs[0], strength.inputs[0])
            roots = node('ShaderNodeMixRGB')
            link(strength.outputs[0], roots.inputs[0])
            link(base, roots.inputs[1])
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
            # Use the same portrait coverage as the albedo. The neck lives
            # outside that tile and a clipped black normal darkens it.
            coverage = next(n for n in tree.nodes if n.type == 'MAP_RANGE')
            amount = node('ShaderNodeMath')
            amount.operation = 'MULTIPLY'
            amount.inputs[1].default_value = .65
            link(coverage.outputs[0], amount.inputs[0])
            link(amount.outputs[0], blend.inputs[0])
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
    villager = info['node'] == 'VillagerTunic'
    dyes = (profile or {}).get('dyes', {}) if villager else {}
    if (info['node'] == 'LeatherTunic' and name in ('belt', 'twill')) or (
            villager and name in ('belt', 'wool', 'patch')):
        # Approximate rest-space triplanar grain on the posed study.
        fabric = 'leather' if name == 'belt' else 'wool'
        grain = node('ShaderNodeTexImage')
        grain.image = bpy.data.images.load(str(Path.cwd() / f'assets/textures/clothing/{fabric}_albedo.jpg'),
                                           check_existing=True)
        grain.projection = 'BOX'
        grain.projection_blend = .37
        size = node('ShaderNodeVectorMath')
        size.operation = 'SCALE'
        size.inputs['Scale'].default_value = 3 if name == 'belt' else (3.8 if villager else 3.5)
        link(coord.outputs['Object'], size.inputs[0])
        link(size.outputs[0], grain.inputs[0])
        luminance = node('ShaderNodeRGBToBW')
        link(grain.outputs[0], luminance.inputs[0])
        shade = node('ShaderNodeVectorMath')
        shade.operation = 'SCALE'
        link(luminance.outputs[0], shade.inputs['Scale'])
        link(shade.outputs[0], inputs['Base Color'])
        if name == 'belt':
            shade.inputs[0].default_value = [c/.03968 for c in dyes[name]] if name in dyes else (1.66, .65, .28)
            leather = stitches(tree, coord.outputs['UV'], shade.outputs[0])
            link(leather, inputs['Base Color'])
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
        atlas = 'villager_weave.png' if villager else 'tunic_weave.png'
        weave.image = bpy.data.images.load(str(Path.cwd() / 'assets/textures/clothing' / atlas),
                                           check_existing=True)
        link(chart.outputs[0], weave.inputs[0])
        yarn = node('ShaderNodeVectorMath')
        yarn.operation = 'MULTIPLY'
        yarn.inputs[1].default_value = [c/.18157 for c in dyes.get(name, (1, 1, 1))]
        link(weave.outputs[0], yarn.inputs[0])
        link(yarn.outputs[0], shade.inputs[0])
        if villager and name == 'wool' and profile and profile.get('seam_file'):
            uv2 = np.fromfile(sheet.OUT / profile['seam_file'], '<f4').reshape(-1, 2)
            seam = mesh.attributes.new(name='Seam', type='FLOAT_VECTOR', domain='POINT')
            seam.data.foreach_set('vector', np.pad(uv2, ((0, 0), (0, 1))).ravel())
            seam_attr = node('ShaderNodeAttribute')
            seam_attr.attribute_name = seam.name
            flax = stitches(tree, seam_attr.outputs['Vector'], shade.outputs[0], seam=True)
            link(flax, inputs['Base Color'])
        inputs['Sheen Weight'].default_value = .12
        inputs['Roughness'].default_value = .89
        bump = node('ShaderNodeBump')
        bump.inputs['Distance'].default_value = .0013
        bump.inputs['Strength'].default_value = .62
        link(shade.outputs[0], bump.inputs['Height'])
        link(bump.outputs[0], inputs['Normal'])
        return
    rgb = dyes.get(name, FABRIC.get(name, (.14, .078, .036)))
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


def frame_pixels():
    # Read the saved PNG so each panel uses the same studio colour transform.
    frame = bpy.data.images.load(scene.render.filepath)
    width, height = frame.size
    pixels = np.empty((height, width, 4), 'f')
    frame.pixels.foreach_get(pixels.ravel())
    bpy.data.images.remove(frame)
    return pixels[::-1]


def render_women():
    profiles = json.loads((sheet.OUT / 'women.json').read_text())
    portraits = []
    for i, profile in enumerate(profiles):
        label = f'woman{i}'
        pieces = sheet.fighter(label, partial(paint, profile=profile))
        if i == 0:
            render('woman_figure', (0, .92, .03), 1.99, -.92, 610, 1320)
            figure = frame_pixels()
        # Turn the model about the head to hold the background and key light fixed.
        views = [(label, (0, .59, -.45)[i])]
        if i == 0:
            views.append(('woman_profile', -1.53))
        for panel, angle in views:
            for obj in pieces:
                obj.rotation_euler.y = angle
                obj.location = -(obj.rotation_euler.to_matrix() @ Vector((.01, 0, .034)))
            render(panel, (0, 1.654, 0), .391, 0, 660, 660)
            portraits.append(frame_pixels())
        for obj in pieces:
            bpy.data.objects.remove(obj, do_unlink=True)
    grid = np.vstack((np.hstack(portraits[:2]), np.hstack(portraits[2:])))
    write_png(sheet.OUT / 'women.png', np.hstack((figure, grid)))


def render_women_fit():
    profile = json.loads((sheet.OUT / 'women.json').read_text())[0]
    pieces = sheet.fighter('woman0', partial(paint, profile=profile))
    # Linked copies share the same pose and clothing. Turn each about the feet.
    for i, yaw in enumerate((0, -.7854, -1.5708)):
        for source in pieces:
            obj = source.copy() if i else source
            if i:
                scene.collection.objects.link(obj)
            obj.rotation_euler.y = yaw
            obj.location.x = (i - 1) * .79
    render('women_fit', (0, .91, 0), 2.37, 0, 1896, 1576)


def render_cower():
    profiles = json.loads((sheet.OUT / 'cower.json').read_text())
    for i, profile in enumerate(profiles):
        pieces = sheet.fighter(f'cower{i}', partial(paint, profile=profile), include_beard=True)
        for obj in pieces:
            obj.rotation_euler.y = (.18, -.98)[i]
            obj.location.x = (-.54, .62)[i]
    render('cower', (0, .70, .22), 2.02, 0, 1696, 1340)


def render_villagers():
    profiles = json.loads((sheet.OUT / 'villagers.json').read_text())
    details = []
    for i, profile in enumerate(profiles):
        pieces = sheet.fighter(f'villager{i}', partial(paint, profile=profile), include_beard=True)
        # Set each pair of soles on the studio floor before turning the figure.
        ground = min(corner[1] for obj in pieces for corner in obj.bound_box)
        for obj in pieces:
            obj.location.y = -.01 - ground
        if i == 0:
            render('villager_collar', (-.005, 1.54, .03), .685, -1.4, 864, 864)
            details.append(frame_pixels())
            render('villager_belt', (.019, .87, .12), .76, .85, 864, 864)
            details.append(frame_pixels())
        for obj in pieces:
            obj.rotation_euler.y = (.16, -.49)[i]
            obj.location.x = (-.39, .39)[i]
    render('villager_figures', (0, .92, 0), 2.01, 0, 1512, 1728)
    write_png(sheet.OUT / 'villagers.png', np.hstack((frame_pixels(), np.vstack(details))))


def render_npcs():
    profiles = json.loads((sheet.OUT / 'npcs.json').read_text())
    portraits = []
    for i, profile in enumerate(profiles):
        label = f'npc{i}'
        pieces = sheet.fighter(label, partial(paint, profile=profile), include_beard=True)
        render(label, (.012, 1.657, .066), .386, .9, 560, 610)
        portraits.append(frame_pixels())
        for obj in pieces:
            bpy.data.objects.remove(obj, do_unlink=True)
    rows = [np.hstack(portraits[i:i+3]) for i in range(0, len(portraits), 3)]
    write_png(sheet.OUT / 'npcs.png', np.vstack(rows))


def studio():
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


if __name__ == "__main__":
    studio()
    presets = not {'npcs', 'women', 'women_fit', 'villagers', 'cower'}.intersection(sys.argv)
    if 'npcs' in sys.argv:
        render_npcs()
    elif 'cower' in sys.argv:
        render_cower()
    elif 'villagers' in sys.argv:
        render_villagers()
    elif not presets:
        if 'women' in sys.argv:
            render_women()
        if 'women_fit' in sys.argv:
            render_women_fit()
    else:
        pieces = sheet.fighter('C', paint, include_beard=True)
        if 'tunic' in sys.argv:
            render('tunic', (0, 1.174, .03), 1.42, .86, 1024, 1550)
        render('portrait', (.015, 1.657, .066), .386, 3.9, 900, 972)
        render('figure', (0, .92, .03), 1.98, .12, 610, 1250)
    if 'angles' in sys.argv and presets:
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
    if 'lineup' in sys.argv and presets:
        for obj in pieces:
            obj.rotation_euler.y = 0
            obj.location = (.68, 0, 0)
        for name, x in [('A', -.68), ('B', 0)]:
            for obj in sheet.fighter(name, paint, include_beard=True):
                obj.location.x = x
        render('lineup', (0, .92, .03), 2.16, 0, 1350, 1215)
