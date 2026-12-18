"""Render the city exported by Godot, from the project root.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/city/render.py
Append -- draft for smaller proofs, -- street or -- aerial for one exterior,
or -- interior to photograph the furnished ground floor.
"""

import json
import sys
from math import radians
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

OUT = Path.cwd() / 'screenshots/city'
TERRAIN = Path.cwd() / 'assets/textures/terrain'
VEGETATION = Path.cwd() / 'assets/textures/vegetation'
CLUSTERS = {'canopy': 'hazel', 'cypress': 'conifer', 'sprig': 'ash'}
# Pixel regions in forest_flora.png, measured from its upper left in Godot.
HERBS = {
    'fern': (2, 0, 252, 1024), 'sorrel': (258, 0, 252, 256),
    'plantain': (514, 0, 252, 512), 'bramble': (514, 512, 508, 512),
}
ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
DRAFT = 'draft' in ARGS


def position(point):
    x, y, z = point
    return Vector((x, -z, y))


def chunk(record, materials):
    """Recover the original indexed triangles and their per-face swatches."""
    count, indices = record['count'], record['indices']
    with (OUT / record['file']).open('rb') as source:
        xyz = np.fromfile(source, '<f4', count * 3).reshape((-1, 3))
        rgba = np.fromfile(source, np.uint8, count * 4).reshape((-1, 4))
        faces = np.fromfile(source, '<i4', indices).reshape((-1, 3))
    coords = np.empty_like(xyz)
    coords[:, 0], coords[:, 1], coords[:, 2] = xyz[:, 0], -xyz[:, 2], xyz[:, 1]
    mesh = bpy.data.meshes.new(record['file'])
    mesh.vertices.add(count)
    mesh.vertices.foreach_set('co', coords.ravel())
    mesh.loops.add(indices)
    # Godot uses clockwise faces.
    mesh.loops.foreach_set('vertex_index', faces[:, ::-1].ravel())
    mesh.polygons.add(len(faces))
    mesh.polygons.foreach_set('use_smooth', np.zeros(len(faces), dtype=np.bool_))
    mesh.polygons.foreach_set('loop_start', np.arange(0, indices, 3, dtype=np.int32))
    for mat in materials:
        mesh.materials.append(mat)
    mesh.polygons.foreach_set('material_index', rgba[faces[:, 0], 3].astype(np.int32))
    if record.get('cards'):
        # Each four-vertex card starts at lower left. Repeat the exact loop
        # permutation used above so a cutout stays attached to both triangles.
        uv = np.array(((0, 0), (1, 0), (1, 1), (0, 1)), dtype=np.float32)
        layer = mesh.uv_layers.new()
        layer.uv.foreach_set('vector', uv[faces[:, ::-1] % 4].ravel())
    mesh.update(calc_edges=True)
    bpy.context.collection.objects.link(bpy.data.objects.new(mesh.name, mesh))


def node(tree, kind, inputs=None, **attrs):
    n = tree.nodes.new('ShaderNode' + kind)
    for key, value in attrs.items():
        setattr(n, key, value)
    for key, value in (inputs or {}).items():
        if isinstance(value, bpy.types.NodeSocket):
            tree.links.new(value, n.inputs[key])
        else:
            n.inputs[key].default_value = value
    return n.outputs


def ramp(tree, value, *knots):
    n = tree.nodes.new('ShaderNodeValToRGB')
    tree.links.new(value, n.inputs[0])
    elements = n.color_ramp.elements
    elements.remove(elements[1])
    for index, (stop, color) in enumerate(knots):
        item = elements.new(stop) if index else elements[0]
        item.position = stop
        item.color = (*color, 1)
    return n.outputs[0]


def foliage(t, bsdf, name):
    uv = node(t, 'TexCoord')['UV']
    if name in HERBS:
        x, y, w, h = HERBS[name]
        uv = node(t, 'VectorMath', {0: uv, 1: (w / 1024, h / 1024, 1),
                                    2: (x / 1024, 1 - (y + h) / 1024, 0)},
                  operation='MULTIPLY_ADD')[0]
        image = 'forest_flora.png'
    else:
        stem = 'leaf_cluster_' + CLUSTERS[name]
        image = stem + '.png'
        grain = bpy.data.images.load(str(VEGETATION / (stem + '_normal.png')), check_existing=True)
        grain.colorspace_settings.name = 'Non-Color'
        normals = node(t, 'TexImage', {0: uv}, image=grain, extension='EXTEND')
        normal = node(t, 'NormalMap', {'Color': normals['Color'], 'Strength': .56})[0]
        t.links.new(normal, bsdf.inputs['Normal'])
    texture = bpy.data.images.load(str(VEGETATION / image), check_existing=True)
    leaf = node(t, 'TexImage', {0: uv}, image=texture, extension='EXTEND')
    mask = node(t, 'Math', {0: leaf['Alpha'], 1: .43}, operation='GREATER_THAN')[0]
    # Thin leaves pass sunlight through to their shaded side.
    bsdf.inputs['Roughness'].default_value = .66
    t.links.new(leaf['Color'], bsdf.inputs['Base Color'])
    transmitted = node(t, 'BsdfTranslucent', {'Color': leaf['Color']})[0]
    surface = node(t, 'MixShader', {0: .27, 1: bsdf.outputs[0], 2: transmitted})[0]
    cutout = node(t, 'MixShader', {0: mask, 1: node(t, 'BsdfTransparent')[0], 2: surface})[0]
    t.links.new(cutout, t.nodes['Material Output'].inputs['Surface'])


def material(name, swatch):
    """Match CityPaint's world-space texture scale and finishes in Cycles."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    t = mat.node_tree
    bsdf = t.nodes['Principled BSDF']
    if name in CLUSTERS or name in HERBS:
        foliage(t, bsdf, name)
        return mat
    rgb = np.array(list(bytes.fromhex(swatch[:6]))) / 255.0
    color = np.where(rgb <= .04045, rgb / 12.92, ((rgb + .055) / 1.055) ** 2.4)
    bsdf.inputs['Base Color'].default_value = (*color, 1)
    p = node(t, 'NewGeometry')['Position']
    rough, metal = .7, 0
    height, depth = None, .005
    if name in ('limestone', 'cream', 'sand', 'trim', 'marble', 'mortar', 'curb') or name.startswith('cobble'):
        paving = name.startswith('cobble') or name == 'curb'
        scale = 1.1 if paving else 1.7
        coords = node(t, 'VectorMath', {0: p, 'Scale': 1 / scale}, operation='SCALE')[0]
        stone = bpy.data.images.load(str(TERRAIN / 'mossy_rock_diff_2k.jpg'), check_existing=True)
        height = node(t, 'TexImage', {0: coords}, image=stone, projection='BOX', projection_blend=.12)[0]
        value = node(t, 'Math', {0: height, 1: 1.4, 2: .76}, operation='MULTIPLY_ADD')[0]
        # Rain staining near the foot of the walls.
        if not paving:
            z = node(t, 'SeparateXYZ', {0: p})['Z']
            waterline = node(t, 'MapRange', {0: z, 2: .84, 3: .52})[0]
            value = node(t, 'Math', {0: value, 1: waterline}, operation='MULTIPLY')[0]
        albedo = node(t, 'VectorMath', {0: color, 'Scale': value}, operation='SCALE')[0]
        t.links.new(albedo, bsdf.inputs['Base Color'])
        depth = .014 if paving else .008
        if not DRAFT:
            # Round highlights only. Do not alter the exported geometry.
            bevel = node(t, 'Bevel', {'Radius': .008 if paving else .005}, samples=3)[0]
            t.links.new(bevel, bsdf.inputs['Normal'])
    elif name == 'bark':
        coords = node(t, 'VectorMath', {0: p, 1: (1.75, 1.75, 1.3)}, operation='MULTIPLY')[0]
        image = bpy.data.images.load(str(VEGETATION / 'Bark001_1K-JPG_Color.jpg'), check_existing=True)
        height = node(t, 'TexImage', {0: coords}, image=image, projection='BOX', projection_blend=.1)[0]
        tone = node(t, 'VectorMath', {0: height, 1: (.79, .63, .47)}, operation='MULTIPLY')[0]
        t.links.new(tone, bsdf.inputs['Base Color'])
        rough, depth = .84, .028
    elif name in ('oak', 'cedar', 'wood', 'walnut', 'blue') or name.startswith('slate'):
        roof = name.startswith('slate')
        coords = node(t, 'VectorMath', {0: p, 1: (1, 1, .9 if roof else .07)}, operation='MULTIPLY')[0]
        height = node(t, 'TexNoise', {0: coords, 'Scale': 7 if roof else 48, 'Detail': 4, 'Distortion': .25})[0]
        tint = ramp(t, height, (.2, color * .44), (.8, color * 1.65))
        t.links.new(tint, bsdf.inputs['Base Color'])
        rough = .54
    elif name in ('gold', 'iron'):
        metal, rough = .83, .29 if name == 'gold' else .48
    elif name in ('water', 'glass'):
        metal, rough = .38, .16
        height = node(t, 'TexNoise', {0: p, 'Scale': 9, 'Detail': 3})[0]
        depth = .013 if name == 'water' else .001
    elif name in ('grass', 'hill', 'mountain', 'soil'):
        height = node(t, 'TexNoise', {0: p, 'Scale': .35, 'Detail': 6})[0]
        tint = ramp(t, height, (.24, color * .32), (.78, color * 1.55))
        t.links.new(tint, bsdf.inputs['Base Color'])
        depth = .12
    if height is not None:
        inputs = {'Height': height, 'Distance': depth, 'Strength': .72}
        if bsdf.inputs['Normal'].is_linked:
            inputs['Normal'] = bsdf.inputs['Normal'].links[0].from_socket
        normal = node(t, 'Bump', inputs)[0]
        t.links.new(normal, bsdf.inputs['Normal'])
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metal
    return mat


def daylight(scene):
    sun = bpy.data.lights.new('Late morning', 'SUN')
    sun.energy = 6
    sun.angle = radians(1.8)
    sun.color = (1, .83, .61)
    light = bpy.data.objects.new(sun.name, sun)
    light.rotation_euler = Vector((1.0, -.71, 1.64)).to_track_quat('Z', 'Y').to_euler()
    scene.collection.objects.link(light)

    scene.world = bpy.data.worlds.new('Summer sky')
    scene.world.use_nodes = True
    t = scene.world.node_tree
    direction = node(t, 'TexCoord')['Generated']
    z = node(t, 'SeparateXYZ', {0: direction})['Z']
    sky = ramp(t, z, (0, (1.4, 1.65, 1.95)), (.26, (.128, .57, 1.85)), (.73, (.035, .22, .94)))
    cloud = node(t, 'TexNoise', {0: direction, 'Scale': 4.8, 'Detail': 7, 'Roughness': .59})[0]
    density = node(t, 'MapRange', {0: cloud, 1: .537, 2: .625})[0]
    backdrop = node(t, 'MixRGB', {0: density, 1: sky, 2: (3.4, 3.34, 3.25, 1)})[0]
    ray = node(t, 'LightPath')['Is Camera Ray']
    lighting = node(t, 'MixRGB', {0: ray, 1: (.39, .51, .69, 1), 2: backdrop})[0]
    t.links.new(lighting, t.nodes['Background'].inputs['Color'])


def shot(scene, name, eye, target, lens, shift=0):
    camera = scene.camera
    camera.location = eye
    camera.rotation_euler = (target - eye).to_track_quat('-Z', 'Y').to_euler()
    camera.data.lens = lens
    camera.data.shift_y = shift
    scene.render.filepath = str(OUT / (name + '.png'))
    bpy.ops.render.render(write_still=True)


def interior(scene, room):
    eye, target = position(room['eye']), position(room['target'])
    # Put each pool of light just below the suspended lantern. The daylight
    # bounce at the entrance keeps the joinery visible against the warm walls.
    for point in room['lights']:
        bulb = bpy.data.lights.new('Lantern', 'POINT')
        bulb.color = (1, .62, .32)
        bulb.energy = 190
        bulb.shadow_soft_size = .24
        lamp = bpy.data.objects.new(bulb.name, bulb)
        lamp.location = position(point) - Vector((0, 0, .29))
        scene.collection.objects.link(lamp)
    fill = bpy.data.lights.new('Reflected daylight', 'AREA')
    fill.color = (.67, .8, 1)
    fill.energy = 95
    fill.size = 1.6
    window = bpy.data.objects.new(fill.name, fill)
    window.location = eye + Vector((0, 0, .59))
    window.rotation_euler = (target - window.location).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(window)
    scene.cycles.samples = 4 if DRAFT else 24
    scene.cycles.max_bounces = 5
    shot(scene, 'interior', eye, target, 17)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 2 if DRAFT else 12
    scene.cycles.max_bounces = 3
    scene.cycles.transparent_max_bounces = 28
    scene.cycles.use_denoising = True
    scene.cycles.sample_clamp_indirect = 4
    scene.render.resolution_x, scene.render.resolution_y = 1800, 1200
    scene.render.resolution_percentage = 40 if DRAFT else 100
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    daylight(scene)
    data = json.loads((OUT / 'scene.json').read_text())
    materials = [material(name, rgb) for name, rgb in data['palette'].items()]
    for record in data['chunks']:
        chunk(record, materials)
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.clip_end = 800
    if 'interior' in ARGS:
        interior(scene, data['interior'])
        return
    plaza, spawn, look = (position(data[key]) for key in ('plaza', 'spawn', 'look'))
    up = Vector((0, 0, 1))
    if 'aerial' not in ARGS:
        shot(scene, 'street', spawn + up * 1.63, look + up * 2.25, 20, .112)
    if 'street' not in ARGS:
        shot(scene, 'aerial', plaza + Vector((16, -122, 132)), plaza + Vector((0, -16, 2)), 36)


if __name__ == '__main__':
    main()
