# Wildlife coats

Each animal carries a second skinned mesh called Groom. Each triangle is a tapered lock of fibres. The generator samples roots by surface area, interpolates the underlying skin weights, normal, coat pigment and marking coordinates at the root and gives all three corners the same bone weights. UV2 selects a bundle of strands in the shared atlas. The directional flow changes around the shoulders, limbs and head.

Short coats use additional directional shading on the underlying skin. Sheep have crimped wool and shorter dark hair on the face and legs. Wolves have longer guard hairs on the ruff and brush. The base geometry remains visible at all ranges.

## Render budget

The added mesh uses a single surface per animal with shadows disabled. It fades from 7 to 13 metres and is culled beyond 14 metres. The overlay renders before wounds and does not write depth. The existing wound projection explicitly ignores Groom. There is no per-frame groom script.

| Species | Additional lock triangles |
|---|---:|
| Horse | 23,162 |
| Cattle | 21,881 |
| Sheep | 20,377 |
| Wolf | 12,923 |

## Regeneration

From the repository root, regenerate the atlas with `python3 tools/blender/coat_atlas.py`. Run `blender -b --factory-startup --python tools/blender/horse/build.py -- portrait closeup` for the horse. Replace horse with cattle, sheep or wolf for the others. Omit the arguments after the filename for mesh export only. Portraits use the base coats and Blender lighting. The game applies its own shader and randomized markings.

Run `godot --headless --path . --import` then `godot --headless --path . -s res://tests/animal_groom.gd` for the imported rig, UV, weight, triangle and seeded pigment checks. Use the herd preview scenes to check transparency, distant fading, blade wounds and frame time on the target GPU.
