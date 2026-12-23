"""Creative catalogue portraits from the posed villager and its equipped tunic.

godot --headless --path . --fixed-fps 60 -s tools/player/human_study.gd -- villagers
blender -b --factory-startup --python tools/blender/cinematic_gear/villager.py
Append -- draft to preview under screenshots/humans/.
"""
import json
import sys
from functools import partial
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).parents[1] / 'player'))
from human_study import paint, scene, sheet, studio


def portrait(name, objects, offset, width):
    heights = [p[1] for obj in objects for p in obj.bound_box]
    low, high = min(heights), max(heights)
    camera = scene.camera
    camera.location = Vector((0, (low + high) / 2, 0)) + Vector(offset)
    camera.rotation_euler = Vector((0, 0, -1)).rotation_difference(-Vector(offset)).to_euler()
    camera.data.ortho_scale = (high - low) * 1.055
    scene.render.resolution_x = width
    scene.render.resolution_y = 960
    output = sheet.OUT if sheet.DRAFT else Path.cwd() / 'assets/textures/cinematic'
    scene.render.filepath = str(output / (name + '.png'))
    bpy.ops.render.render(write_still=True)


studio()
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
for obj in scene.objects:
    if obj.type == 'MESH':
        obj.hide_render = True

profile = json.loads((sheet.OUT / 'villagers.json').read_text())[0]
pieces = sheet.fighter('villager0', partial(paint, profile=profile), include_beard=True)
portrait('spawn_villager', pieces, (-1.6, .16, 4), 416)

cloth = []
for piece in pieces:
    if piece.name.startswith('VillagerTunic') and not piece.data.materials[0].name.startswith('skin'):
        cloth.append(piece)
    else:
        piece.hide_render = True
portrait('villager_tunic', cloth, (.8, .36, 4), 720)
