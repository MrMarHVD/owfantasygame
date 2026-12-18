"""Blender -b --factory-startup --python tools/blender/skeleton_study.py
Run after sculpt_skeleton.py to review topology, cavities and proportions.
Approximate materials. No armor in this bind-space inspection.
"""

from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.samples = 6
scene.cycles.use_denoising = True
scene.render.resolution_percentage = 100
scene.world = bpy.data.worlds.new("Study")
scene.world.color = (0.07, 0.09, 0.14)
Path("screenshots/creative").mkdir(parents=True, exist_ok=True)
with open(".godot/bones.bin", "rb") as raw:
    n, m = np.fromfile(raw, np.int32, 2)
    v = np.fromfile(raw, np.float32, 6 * n).reshape(n, 6)
    f = np.fromfile(raw, np.int32, 3 * m).reshape(m, 3)
mesh = bpy.data.meshes.new("Skeleton")
mesh.from_pydata(v[:, :3].tolist(), [], f.tolist())
mesh.polygons.foreach_set("use_smooth", [True] * m)
body = bpy.data.objects.new("Bones", mesh)
scene.collection.objects.link(body)
attr = mesh.color_attributes.new(name="Bone", type="FLOAT_COLOR", domain="POINT")
albedo = np.array([[0.63, 0.5, 0.33], [0.8, 0.73, 0.55], [1.0, 0.1, 0.02], [0.63, 0.5, 0.33]])[
    v[:, 5].astype(int)
]
albedo *= np.clip(v[:, 4, None] ** 2 * 1.35, 0.01, 1)
attr.data.foreach_set("color", np.column_stack([albedo, np.ones(n)]).astype(np.float32).ravel())
mat = bpy.data.materials.new("Ivory")
mat.use_nodes = True
nodes = mat.node_tree.nodes
col = nodes.new(type="ShaderNodeVertexColor")
col.layer_name = "Bone"
mat.node_tree.links.new(col.outputs[0], nodes.get("Principled BSDF").inputs["Base Color"])
body.data.materials.append(mat)
bpy.ops.object.camera_add(location=(0, 1, 3))
camera = bpy.context.active_object
scene.camera = camera
camera.data.type = "ORTHO"
for location, energy, colour in [
    ((-2, 3.8, 2.5), 190, (1, 0.9, 0.8)),
    ((2, 3, -2), 250, (0.67, 0.83, 1)),
    ((1, 0.5, 2), 35, (0.89, 0.93, 1)),
]:
    bpy.ops.object.light_add(type="AREA", location=location)
    light = bpy.context.active_object
    light.rotation_euler = (Vector((0, 1, 0)) - light.location).to_track_quat("-Z", "Y").to_euler()
    light.data.energy = energy
    light.data.color = colour
    light.data.shape = "DISK"
    light.data.size = 1.4
for name, y, size, yaw in [
    ("skull", 1.68, 0.3, 0.5),
    ("bones", 0.9, 1.92, 0.23),
    ("skull_front", 1.68, 0.3, 0),
]:
    camera.location = (np.sin(yaw) * 3, y + 0.12, np.cos(yaw) * 3 + 0.05)
    camera.rotation_euler = (-0.04, yaw, 0)
    camera.data.ortho_scale = size
    scene.render.resolution_x, scene.render.resolution_y = (850, 1280) if size > 1 else (680, 680)
    scene.render.filepath = str(Path("screenshots/creative", name + ".png").absolute())
    bpy.ops.render.render(write_still=True)
