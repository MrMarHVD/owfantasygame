"""Render the Ocopton spawn portrait in the study's Cycles studio."""
from pathlib import Path
import sys

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from ocopton.build import MODEL, ROOT, aim, stage

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(MODEL))
scene = bpy.context.scene
stage(scene)
bpy.data.objects["Slate"].hide_render = True
scene.render.film_transparent = True
scene.render.image_settings.color_mode = 'RGBA'
scene.render.resolution_x = scene.render.resolution_y = 960
scene.render.resolution_percentage = 100
scene.cycles.samples = 14
scene.camera.location = (2.14, -5.18, 1.35)
scene.camera.data.type = 'ORTHO'
scene.camera.data.ortho_scale = 2.66
aim(scene.camera, (0, 0, 1.075))
scene.render.filepath = str(ROOT / 'assets/textures/cinematic/spawn_ocopton.png')
bpy.ops.render.render(write_still=True)
