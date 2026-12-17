"""Blender cloth drape for garment generators (run headless, never with a window):

    Blender -b --factory-startup --python tools/blender/clothing/drape.py -- \
        <cloth.obj> <pins.txt> <collider.obj> <out.obj> [settings.json]

Loads the garment's initial cloth grid and a collision proxy (body + inner garment
layers), pins the vertices listed in pins.txt (one index per line, e.g. the rows sewn
to the shoulders), lets the cloth fall under gravity with self-collision until it
settles, and writes the draped vertex positions in the SAME vertex order as the input
(only `v` lines + the original faces), so per-vertex data computed by the generator
stays valid. Called by garmentlib.drape(); see docs/clothing-pipeline.md.
"""
import json
import sys

import bpy

SETTINGS = {
    "frames": 110,
    "fps": 24,
    "quality": 10,
    "mass": 0.35,              # kg per vertex-ish (Blender's cloth mass is per vertex)
    "tension": 25.0,
    "compression": 25.0,
    "shear": 12.0,
    "bending": 1.2,            # wool drapes in broad folds, not paper-like
    "air_damping": 4.0,        # settles quickly
    "collision_distance": 0.006,
    "self_collision_distance": 0.004,
    "friction": 6.0,
    "collider_thickness": 0.004,
    # The collider grows from grow_scale to full size about `pivot` over grow_frames, so
    # the initial cloth (built loosely around the shrunken proxy) never starts inside it.
    "grow_scale": 1.0,
    "grow_frames": 30,
    "pivot": [0.0, 0.0, 0.0],
}


def read_obj(path):
    vertices, faces = [], []
    with open(path) as f:
        for line in f:
            if line.startswith("v "):
                vertices.append(tuple(float(c) for c in line.split()[1:4]))
            elif line.startswith("f "):
                faces.append([int(t.split("/")[0]) - 1 for t in line.split()[1:]])
    return vertices, faces


def make_object(name, vertices, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    cloth_path, pins_path, collider_path, out_path = argv[:4]
    if len(argv) > 4:
        with open(argv[4]) as f:
            SETTINGS.update(json.load(f))

    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    scene = bpy.context.scene
    scene.render.fps = SETTINGS["fps"]
    scene.frame_start = 1
    scene.frame_end = SETTINGS["frames"]

    cloth_vertices, cloth_faces = read_obj(cloth_path)
    cloth = make_object("cloth", cloth_vertices, cloth_faces)
    collider_vertices, collider_faces = read_obj(collider_path)
    pivot = SETTINGS["pivot"]
    collider_vertices = [(v[0] - pivot[0], v[1] - pivot[1], v[2] - pivot[2]) for v in collider_vertices]
    collider = make_object("collider", collider_vertices, collider_faces)
    collider.location = pivot
    if SETTINGS["grow_scale"] != 1.0:
        start = SETTINGS["grow_scale"]
        collider.scale = (start, start, start)
        collider.keyframe_insert("scale", frame=1)
        collider.scale = (1.0, 1.0, 1.0)
        collider.keyframe_insert("scale", frame=SETTINGS["grow_frames"])

    with open(pins_path) as f:
        pins = [int(line) for line in f if line.strip()]
    group = cloth.vertex_groups.new(name="pin")
    group.add(pins, 1.0, "REPLACE")

    collider.modifiers.new("Collision", "COLLISION")
    collider.collision.thickness_outer = SETTINGS["collider_thickness"]
    collider.collision.cloth_friction = SETTINGS["friction"]
    collider.collision.damping = 1.0

    modifier = cloth.modifiers.new("Cloth", "CLOTH")
    s = modifier.settings
    s.quality = SETTINGS["quality"]
    s.mass = SETTINGS["mass"]
    s.tension_stiffness = SETTINGS["tension"]
    s.compression_stiffness = SETTINGS["compression"]
    s.shear_stiffness = SETTINGS["shear"]
    s.bending_stiffness = SETTINGS["bending"]
    s.air_damping = SETTINGS["air_damping"]
    s.vertex_group_mass = "pin"
    c = modifier.collision_settings
    c.collision_quality = 4
    c.distance_min = SETTINGS["collision_distance"]
    c.use_self_collision = True
    c.self_distance_min = SETTINGS["self_collision_distance"]
    c.self_friction = 5.0
    modifier.point_cache.frame_start = 1
    modifier.point_cache.frame_end = SETTINGS["frames"]

    for frame in range(1, SETTINGS["frames"] + 1):
        scene.frame_set(frame)

    depsgraph = bpy.context.evaluated_depsgraph_get()
    evaluated = cloth.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    if len(mesh.vertices) != len(cloth_vertices):
        raise RuntimeError("vertex count changed during the drape")
    with open(out_path, "w") as out:
        out.write("# draped by tools/blender/clothing/drape.py\n")
        for v in mesh.vertices:
            out.write("v %.6f %.6f %.6f\n" % tuple(v.co))
        for face in cloth_faces:
            out.write("f " + " ".join(str(i + 1) for i in face) + "\n")
    evaluated.to_mesh_clear()
    print("GARMENT_OK draped %d vertices over %d frames" % (len(cloth_vertices), SETTINGS["frames"]))


main()
