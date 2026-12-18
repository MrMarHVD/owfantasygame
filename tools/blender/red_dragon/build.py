"""Rebuild a standalone red dragon in flight. Run in Blender background mode."""

from pathlib import Path
import sys
import bpy
from mathutils import Matrix, Euler

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]
sys.path.insert(0, str(HERE))
import kit
import hides
import body
import wings
import limbs
import head

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
bpy.ops.wm.read_factory_settings(use_empty=True)


def enamel(name, rgb, roughness, emission=0.):
    m = bpy.data.materials.new("Dragon | " + name)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*rgb, 1)
    p.inputs["Roughness"].default_value = roughness
    if emission:
        p.inputs["Emission Color"].default_value = (*rgb, 1)
        p.inputs["Emission Strength"].default_value = emission
    return m


kit.MATS.update(hides.generate())
kit.MATS.update(
    tooth=enamel("Enamel", (.79, .58, .318), .34),
    black=enamel("Pupil", (.005, .0012, .001), .29),
    iris=enamel("Iris", (1., .41, .014), .20, 5.2),
    mouth=enamel("Palate", (.083, .004, .006), .33),
    tongue=enamel("Tongue", (.31, .013, .02), .28),
    fire=enamel("Embers", (1., .14, .007), .33, 9.0),
)
for part in [body, wings, limbs]:
    part.build()
skull = head.build()
# Pitch the snout down towards the target and turn towards the leading talon.
pivot = Matrix.Translation((1.14, -5.86, 5.13))
incline = Euler((.314, -.095, .413)).to_matrix().to_4x4()
skull.data.transform(pivot @ incline @ Matrix.Translation((0, 1.65, -5.55)))
for obj in bpy.context.scene.objects:
    obj.data.transform(Matrix.Scale(1.55, 4))
model = ROOT / "assets/models/characters/red_dragon.glb"
if "draft" not in args:
    bpy.ops.export_scene.gltf(
        filepath=str(model),
        export_format="GLB",
        export_yup=True,
        export_tangents=True,
    )
if "render" in args:
    # Verify the exported material graph and mesh normals in the actual asset.
    if "draft" not in args:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(model))
    import studio
    studio.render(ROOT, "draft" in args)
