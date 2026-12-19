"""Build the twelve Highroad meshes and their three-axis distance views in Blender."""

from pathlib import Path
import sys
import bpy
from mathutils import Matrix, Vector
import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
import shade, meadow, stone, wet

# Height of a typical mature colony in metres. Order also defines atlas rows.
PLANTS = [
    (shade, "anemone", 0.23),
    (shade, "maidenhair", 0.42),
    (shade, "ginger", 0.19),
    (meadow, "poppy", 0.64),
    (meadow, "wild_carrot", 0.78),
    (meadow, "quaking_grass", 0.63),
    (stone, "pennywort", 0.25),
    (stone, "houseleek", 0.061),
    (stone, "harebell", 0.32),
    (wet, "marigold", 0.39),
    (wet, "horsetail", 0.48),
    (wet, "meadowsweet", 0.95),
]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
plants = []
for i, (source, name, height) in enumerate(PLANTS):
    points, faces, colors = source.build(i % 3 + 1)
    xyz = np.asarray(points, dtype="f")
    xyz *= height / xyz[:, 2].max()
    # Extend root ends through the soil, preserving the upper silhouette.
    xyz[:, 2] -= 0.012 * np.clip(1 - xyz[:, 2] / (0.13 * height), 0, 1)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(xyz.tolist(), [], faces)
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", np.ones(len(faces), dtype=bool))
    tint = mesh.color_attributes.new(name="pigment", type="FLOAT_COLOR", domain="POINT")
    rgba = np.ones((len(points), 4), dtype="f")
    rgba[:, :3] = np.asarray(colors)[:, :3].clip(0, 1)
    tint.data.foreach_set("color", rgba.ravel())
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    plants.append(obj)
    print(name, len(mesh.loop_triangles), "triangles", obj.dimensions[:], flush=True)

bpy.ops.export_scene.gltf(
    filepath=str(ROOT / "assets/models/vegetation/highroad_flora.glb"),
    export_format="GLB",
    export_animations=False,
    export_vertex_color="ACTIVE",
    export_active_vertex_color_when_no_material=True,
    export_materials="NONE",
)

# Orthographic pigment views, no studio light or background baked into the leaves.
pigment = bpy.data.materials.new("pigment")
pigment.use_nodes = True
nodes = pigment.node_tree.nodes
links = pigment.node_tree.links
attr = nodes.new("ShaderNodeVertexColor")
attr.layer_name = "pigment"
emission = nodes.new("ShaderNodeEmission")
links.new(attr.outputs[0], emission.inputs[0])
links.new(emission.outputs[0], nodes.get("Material Output").inputs[0])
views = (
    Matrix(((1, 0, 0), (0, 0, 1), (0, -1, 0))),
    Matrix(((0, 1, 0), (0, 0, 1), (1, 0, 0))),
    Matrix.Identity(3),
)
for i, plant in enumerate(plants):
    plant.data.materials.append(pigment)
    corners = [Vector(v) for v in plant.bound_box]
    center = sum(corners, Vector()) / 8
    extent = max(plant.dimensions) * 1.06
    for j, rotation in enumerate(views):
        copy = plant.copy()
        scene.collection.objects.link(copy)
        copy.rotation_euler = rotation.to_euler()
        copy.scale = Vector((1, 1, 1)) / extent
        copy.location = Vector(((i % 2) * 3 + j - 2.5, 2.5 - i // 2, 0)) - rotation @ center / extent
    bpy.data.objects.remove(plant, do_unlink=True)
bpy.ops.object.camera_add(location=(0, 0, 6))
scene.camera = bpy.context.object
scene.camera.data.type = "ORTHO"
scene.camera.data.ortho_scale = 6
scene.render.engine = "CYCLES"
scene.cycles.samples = 12
scene.cycles.max_bounces = 0
scene.cycles.use_denoising = False
scene.render.resolution_x = scene.render.resolution_y = 1536
scene.render.resolution_percentage = 100
scene.render.film_transparent = True
scene.view_settings.view_transform = "Standard"
scene.render.image_settings.color_mode = "RGBA"
scene.render.filepath = str(ROOT / "assets/textures/vegetation/highroad_flora.png")
bpy.ops.render.render(write_still=True)
