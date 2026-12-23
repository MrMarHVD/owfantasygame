"""Rebuild Aptyne from the repository root in headless Blender 5.3.

blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/build.py
Append -- draft for fast previews without writing the production asset.
"""
from math import cos, pi, sin
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
ROOT = Path.cwd()
OUT = ROOT / 'screenshots/aptyne'
MODEL = ROOT / 'assets/models/characters/aptyne.glb'
ARGS = sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
DRAFT = 'draft' in ARGS
sys.path.insert(0, str(HERE))

import body
import face
import hair
import hide
import iris
import mantle


def assemble():
    skin = hide.material()
    for part in (body, face, iris, mantle, hair):
        print('Building', part.__name__, flush=True)
        before = set(bpy.data.objects)
        part.build(skin)
        collection = bpy.data.collections.new(part.__name__.title())
        bpy.context.scene.collection.children.link(collection)
        for ob in set(bpy.data.objects) - before:
            for current in list(ob.users_collection):
                current.objects.unlink(ob)
            collection.objects.link(ob)
    bpy.context.view_layer.update()
    hide.finish(skin)
    bpy.context.view_layer.update()
    meshes = [ob for ob in bpy.context.scene.objects if ob.type == 'MESH']
    print('Mesh count', len(meshes), 'vertices', sum(len(ob.data.vertices) for ob in meshes), flush=True)
    if not DRAFT:
        MODEL.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=str(MODEL), export_format='GLB',
                                  export_animations=False, export_apply=True,
                                  export_yup=True, export_vertex_color='MATERIAL',
                                  export_image_format='AUTO', export_cameras=False,
                                  export_lights=False, export_extras=False)


def aim(obj, target):
    obj.rotation_euler = (Vector(target) - obj.location).to_track_quat('-Z', 'Y').to_euler()


def softbox(name, pos, target, size, energy, tint):
    light = bpy.data.lights.new(name, 'AREA')
    light.shape = 'DISK'
    light.energy, light.size, light.color = energy, size, tint
    ob = bpy.data.objects.new(name, light)
    bpy.context.collection.objects.link(ob)
    ob.location = pos
    aim(ob, target)


def studio(scene):
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 4 if DRAFT else 12
    scene.cycles.max_bounces = 4
    scene.cycles.use_denoising = True
    scene.cycles.sample_clamp_indirect = 3.5
    scene.world = bpy.data.worlds.new('Dusk')
    scene.world.color = (.014, .020, .033)
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'
    # Wrap a continuous cove behind the figure in every camera direction.
    profile = [(5 + sin(a), 1 - cos(a)) for a in (i * pi / 24 for i in range(13))]
    profile.append((6, 12))
    n = 96
    points = [(r*cos(2*pi*i/n), r*sin(2*pi*i/n), z-.003) for r,z in profile for i in range(n)]
    faces = [tuple(range(n))]
    for j in range(1, len(profile)):
        for i in range(n):
            a, b = j*n + i, j*n + (i+1)%n
            faces.append((b-n, a-n, a, b))
    mesh = bpy.data.meshes.new('Cove')
    mesh.from_pydata(points, [], faces)
    for poly in mesh.polygons:
        poly.use_smooth = True
    floor = bpy.data.objects.new('Slate', mesh)
    bpy.context.collection.objects.link(floor)
    slate = bpy.data.materials.new('Slate')
    slate.use_nodes = True
    surface = slate.node_tree.nodes.get('Principled BSDF')
    surface.inputs['Base Color'].default_value = (.011, .015, .023, 1)
    surface.inputs['Roughness'].default_value = .74
    surface.inputs['Specular IOR Level'].default_value = .14
    floor.data.materials.append(slate)
    softbox('Amber key', (-.89, -1.57, 3.39), (0, 0, 1.45), .85, 120, (1, .83, .65))
    softbox('Silver fill', (1.55, -1.95, 1.92), (0, 0, 1.17), 1.75, 25, (.58, .74, 1))
    softbox('Moon rim', (1.05, .74, 2.4), (0, 0, 1.5), .75, 80, (.52, .75, 1))
    softbox('Left rim', (-1.34, .64, 1.56), (0, 0, 1.05), .78, 49, (1, .64, .41))
    softbox('Footlight', (-.3, -1.3, .63), (0, 0, .65), 1, 20, (.73, .81, 1))
    softbox('Hands', (.1, -1.4, .97), (0, 0, .86), 1.45, 19, (1, .82, .68))
    softbox('Edge on legs', (.85, .35, .61), (0, 0, .37), .78, 29, (.69, .83, 1))
    for x in (-.039, .039):
        data = bpy.data.lights.new('Iris aura', 'POINT')
        data.energy, data.shadow_soft_size, data.color = .028, .013, (.035, .16, 1)
        ob = bpy.data.objects.new('Iris aura', data)
        bpy.context.collection.objects.link(ob)
        ob.location = (x, -.191, 1.914)
    group = bpy.data.node_groups.new('Eye bloom', 'CompositorNodeTree')
    scene.compositing_node_group = group
    group.interface.new_socket(name='Image', in_out='OUTPUT', socket_type='NodeSocketColor')
    layers = group.nodes.new('CompositorNodeRLayers')
    glow = group.nodes.new('CompositorNodeGlare')
    glow.inputs['Type'].default_value = 'Fog Glow'
    glow.inputs['Threshold'].default_value = 1.7
    glow.inputs['Strength'].default_value = .65
    glow.inputs['Size'].default_value = .37
    group.links.new(layers.outputs['Image'], glow.inputs['Image'])
    group.links.new(glow.outputs['Image'], group.nodes.new('NodeGroupOutput').inputs['Image'])
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.sensor_fit = 'VERTICAL'


def shot(scene, name, position, target, height, width, pixels):
    cam = scene.camera
    cam.location = position
    cam.data.lens = cam.data.sensor_height * (Vector(position) - Vector(target)).length / height
    aim(cam, target)
    scene.render.resolution_x, scene.render.resolution_y = width, pixels
    scene.render.resolution_percentage = 40 if DRAFT else 100
    scene.render.filepath = str(OUT / (name + '.png'))
    bpy.ops.render.render(write_still=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / ".gdignore").touch()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    assemble()
    studio(scene)
    # Match the reference crop, with the eyes 41% down the frame and the
    # chin at 76%. Suppress rim spill for the front portrait.
    softboxes = {ob: ob.energy for ob in bpy.data.lights}
    for lamp in softboxes:
        if lamp.name in ['Left rim', 'Moon rim', 'Silver fill', 'Hands', 'Footlight']:
            lamp.energy *= .34
    scene.view_settings.exposure = -.34
    shot(scene, 'portrait', (0, -1.55, 1.902), (0, -.11, 1.872), .434, 1536, 1920)
    scene.view_settings.exposure = 0.0
    for lamp, energy in softboxes.items():
        lamp.energy = energy
    shot(scene, 'profile', (-.75, -.81, 1.935), (0, -.025, 1.8), .68, 1400, 1680)
    shot(scene, 'aptyne', (1.36, -4.65, 1.42), (0, 0, 1.04), 2.32, 1440, 2160)
    if not DRAFT:
        bpy.ops.object.select_all(action='DESELECT')
        for area in bpy.context.screen.areas:
            if area.type == 'VIEW_3D':
                area.spaces.active.region_3d.view_perspective = 'CAMERA'
                area.spaces.active.overlay.show_overlays = False
                area.spaces.active.shading.color_type = 'MATERIAL'
        bpy.context.preferences.filepaths.save_version = 0
        bpy.ops.wm.save_as_mainfile(filepath=str(OUT / 'Aptyne.blend'), compress=True)
    shot(scene, 'reverse', (-2.38, 4.48, 1.53), (0, 0, 1.04), 2.32, 1200, 1800)


if __name__ == '__main__':
    main()
