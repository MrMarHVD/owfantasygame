"""Inventory portraits from the actual equipped knight and its weapon poses.

godot --headless --fixed-fps 60 -s tools/player/knight_study.gd
godot --headless --fixed-fps 60 -s tools/player/weapon_sheet.gd -- longsword ready 24 knight
godot --headless --fixed-fps 60 -s tools/player/weapon_sheet.gd -- bow draw 38 knight
blender -b --factory-startup --python tools/blender/cinematic_gear/knight.py
Append -- draft to preview at half resolution in screenshots/creative/portraits/.
"""
import sys
from math import radians
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parents[1] / 'player'))
import knight_study
import weapon_sheet as field

scene = field.scene


def paint(mesh, info, colors):
    if info['node'].startswith('Knight') or info['node'] == 'Hands':
        knight_study.paint(mesh, info, colors)
    else:
        field.paint(mesh, info, colors)
        if info.get('shader') == 'longsword.gdshader':
            inputs = mesh.materials[0].node_tree.nodes['Principled BSDF'].inputs
            inputs['Base Color'].default_value = (.48, .54, .61, 1)
            inputs['Metallic'].default_value = .87
            inputs['Roughness'].default_value = .295


def portrait(name, pieces, yaw, elevation):
    """Fit an orthographic crop to the projected silhouette with a clear margin."""
    if not pieces:
        raise ValueError(f'No visible meshes for {name}')
    camera = scene.camera
    camera.rotation_euler = (-radians(elevation), 0, 0)
    view = camera.rotation_euler.to_matrix().transposed()
    points = []
    for part in pieces:
        part.hide_render = False
        part.rotation_euler.y = radians(yaw)
        vertices = part.data.vertices
        coords = np.empty((len(vertices), 3), dtype='f')
        vertices.foreach_get('co', coords.ravel())
        points.append(coords @ np.array(view @ part.rotation_euler.to_matrix()).T)
    projected = np.concatenate(points)
    width, height, _ = np.ptp(projected, axis=0)
    center = (projected.max(0) + projected.min(0)) * .5
    center[2] += 5
    camera.location = view.transposed() @ Vector(center)
    camera.data.ortho_scale = 1.045 * max(width, height)
    scene.render.resolution_x = round(960 * width / max(width, height))
    scene.render.resolution_y = round(960 * height / max(width, height))
    output = field.OUT / 'portraits' if field.DRAFT else Path.cwd() / 'assets/textures/cinematic'
    scene.render.filepath = str(output / f'{name}.png')
    bpy.ops.render.render(write_still=True)
    for part in pieces:
        part.hide_render = True


field.studio()
field.field_studio()
# Narrow reflections keep the flutes readable in the small inventory panel.
scene.view_settings.exposure = -1.95
for lamp in scene.objects:
    if lamp.type == 'LIGHT' and lamp.data.type == 'AREA' and lamp.location.z > 0:
        lamp.data.shape = 'RECTANGLE'
        lamp.data.size_y = 1.5 * lamp.data.size
        lamp.data.size *= .30
scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.078, .083, .10, 1)
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
for obj in scene.objects:
    if obj.type == 'MESH':
        obj.hide_render = True

idle = field.fighter('knight_study', paint)
for part in idle:
    part.hide_render = True
for name, meshes, yaw, elevation in [
        ('knight_helm', ('KnightSallet',), 32, 6),
        ('knight_cuirass', ('KnightHarness', 'Hands'), -18, 7),
        ('knight_greaves', ('KnightCuisses',), 23, 5),
        ('knight_boots', ('KnightSabatons',), 42, 20)]:
    portrait(name, [p for p in idle if p.name in meshes], yaw, elevation)
portrait('spawn_knight', field.fighter('longsword', paint), 25, 2)
portrait('spawn_knight_archer', field.fighter('bow', paint), 54, 2)
