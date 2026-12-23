"""Cycles proofs of the game sword. Approximates the Godot blade material.
From project root with godot on PATH:
blender -b --factory-startup --python tools/blender/player/longsword_study.py [-- draft]
"""
import subprocess
import sys
import tempfile
from math import radians
from pathlib import Path

import bpy
import numpy as np
from mathutils import Euler, Vector


ROOT = Path.cwd()
OUT = ROOT / 'screenshots/creative'
DRAFT = 'draft' in sys.argv


def inlay():
    """Use Godot's own SVG rasterizer for both linear masks."""
    with tempfile.TemporaryDirectory() as work:
        script = Path(work) / 'mask.gd'
        script.write_text('''extends SceneTree
func _initialize():
    var paths := OS.get_cmdline_user_args()
    var mask := Image.new()
    if mask.load_svg_from_string(FileAccess.get_file_as_string(paths[0])) != OK:
        quit(1)
        return
    quit(mask.save_png(paths[1]))
''')
        png = Path(work) / 'mask.png'
        subprocess.run(['godot', '--headless', '--path', work, '-s', script, '--',
                        ROOT / 'assets/textures/weapons/sun_inlay.svg', png], check=True)
        image = bpy.data.images.load(str(png))
        image.colorspace_settings.name = 'Non-Color'
        masks = np.empty((4096, 256, 4), dtype='f')
        image.pixels.foreach_get(masks.ravel())
        return masks[::-1, :, :2]


def blade_material(mesh):
    # Bake an orthographic projection at 8 pixels per mm, matching the SVG.
    length = 8320
    y = (np.arange(length, dtype='f')[:, None] + .5) / 8
    x = np.abs(np.arange(512, dtype='f') - 255.5) / 8
    radius = np.interp(y, [67, 143, 155, 200, 600, 760, 900, 980, 1030],
                       [28, 28, 26, 25.5, 20.5, 18.5, 14, 8.5, .2])
    side = x / radius.astype('f')
    channel = np.clip(np.minimum((y - 145) / 35, (760 - y) / 110), 0, 1)
    rgba = np.empty((length, 512, 4), dtype='f')
    rgba[:] = (.48, .54, .61, .295)

    def tint(weight, color):
        rgba[:] += weight[:, :, None] * (np.array(color, dtype='f') - rgba)

    tint(np.clip((155 - y) / 13, 0, 1), (.2, .25, .32, .335))
    tint(channel * (side < .36), (.63, .69, .76, .215))
    tint(channel * (side < .24), (.115, .166, .219, .405))
    tint(side > .85, (.83, .87, .90, .18))
    # Subtle longitudinal polish under the inlay.
    rng = np.random.default_rng(32)
    def streaks(rows, cols, stride):
        values = rng.standard_normal(((rows - 1) // stride + 2, cols), dtype='f')
        step, weight = np.divmod(np.arange(rows), stride)
        blend = (weight[:, None] / stride).astype('f')
        return values[step] * (1 - blend) + values[step + 1] * blend

    brush = streaks(length, 512, 56)
    hone = streaks(512, length, 16).T
    grain = np.clip(np.where(side > .85, hone, brush), -2, 2)
    rgba[:, :, :3] *= 1 + .04 * grain[:, :, None]
    rgba[:, :, 3] += .021 * grain
    mask = np.zeros((length, 512, 2), dtype='f')
    mask[768:4864, 128:384] = inlay()
    tint(mask[:, :, 1], (.015, .021, .033, .58))
    tint(mask[:, :, 0], (.94, .54, .17, .23))

    uv = mesh.uv_layers.new()
    for loop in mesh.loops:
        co = mesh.vertices[loop.vertex_index].co
        uv.data[loop.index].uv = (.5 + co.x / .064, co.z / 1.04)
    uv.active_render = True
    tree = mesh.materials[0].node_tree
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image = bpy.data.images.new('Blade finish', 512, length, alpha=True, float_buffer=True)
    tex.image.alpha_mode = 'CHANNEL_PACKED'
    tex.image.pixels.foreach_set(rgba.ravel())
    inputs = tree.nodes['Principled BSDF'].inputs
    inputs['Metallic'].default_value = .87
    tree.links.new(tex.outputs['Color'], inputs['Base Color'])
    tree.links.new(tex.outputs['Alpha'], inputs['Roughness'])


def panel(position, center, color, energy, width, height):
    bpy.ops.object.light_add(type='AREA', location=position)
    light = bpy.context.object
    light.rotation_euler = (Vector(center) - light.location).to_track_quat('-Z', 'Y').to_euler()
    light.data.shape = 'RECTANGLE'
    light.data.size = width
    light.data.size_y = height
    light.data.energy = energy * .24
    light.data.color = color


def proof(name, focus, offset, roll, width, height, span):
    camera = scene.camera
    camera.location = Vector(focus) + Vector(offset)
    look = (-Vector(offset)).to_track_quat('-Z', 'Y')
    camera.rotation_euler = (look @ Euler((0, 0, radians(roll))).to_quaternion()).to_euler()
    camera.data.ortho_scale = span
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.filepath = str(OUT / (name + '.png'))
    bpy.ops.render.render(write_still=True)


scene = bpy.context.scene
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()
bpy.ops.import_scene.gltf(filepath=str(ROOT / 'assets/models/weapons/longsword.glb'))
blade_material(bpy.data.objects['blade'].data)
bpy.ops.mesh.primitive_plane_add(size=5, location=(0, .035, .3), rotation=(radians(90), 0, 0))
backdrop = bpy.data.materials.new('Slate')
slate = backdrop.node_tree.nodes['Principled BSDF'].inputs
slate['Base Color'].default_value = (.021, .026, .038, 1)
slate['Roughness'].default_value = .9
slate['Specular IOR Level'].default_value = .1
bpy.context.object.data.materials.append(backdrop)
scene.world.node_tree.nodes['Background'].inputs[0].default_value = (.12, .15, .21, 1)
panel((-.3, -.52, .23), (0, 0, .32), (.74, .85, 1), 14, .26, 1.1)
panel((.38, -.22, -.17), (0, 0, .03), (1, .69, .42), 9, .14, .55)
panel((.25, -.32, .9), (0, 0, .61), (.74, .86, 1), 12, .19, .53)
panel((-.12, -.055, -.1), (0, 0, .08), (1, .85, .66), 1, .04, .4)
panel((.01, -.28, -.37), (0, 0, -.16), (.86, .92, 1), 5, .28, .19)
panel((-.16, -.51, .62), (0, 0, .25), (1, .83, .61), 1.6, .04, .08)
bpy.ops.object.camera_add()
scene.camera = bpy.context.object
scene.camera.data.type = 'ORTHO'
scene.render.engine = 'CYCLES'
scene.cycles.samples = 2 if DRAFT else 10
scene.cycles.use_denoising = True
scene.render.resolution_percentage = 50 if DRAFT else 100
scene.view_settings.look = 'AgX - High Contrast'
OUT.mkdir(parents=True, exist_ok=True)
proof('longsword_full', (0, 0, .38), (.14, -1, 0), 85, 2400, 860, 1.4)
proof('longsword', (.04, 0, .19), (.23, -1, -.54), 70, 2100, 1200, .58)
