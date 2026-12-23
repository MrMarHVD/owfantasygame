# Wildlife coats

Each animal carries a second skinned mesh called Groom. Each triangle is a tapered lock of fibres. The generator samples roots by surface area, interpolates the underlying skin weights, normal, coat pigment and marking coordinates at the root and gives all three corners the same bone weights. UV2 selects a bundle of strands in the appropriate lock atlas. The directional flow changes around the shoulders, limbs and head.

Short coats use additional directional shading on the underlying skin. Sheep have crimped wool and shorter dark hair on the face and legs. Wolves have longer guard hairs on the ruff and brush. The base geometry remains visible at all ranges.

## Render budget

The added mesh uses a single surface per animal with shadows disabled. Sheep and wolf fur fades from 7 to 13 metres and is culled beyond 14 metres. Horse and cattle coats fade from 13 to 17 metres and are culled at 18 metres. Their wider, overlapping locks use a separate fine-strand atlas with independent lengths, a mip bias of −0.75 and a softer opacity threshold. The overlay renders before wounds and does not write depth. The existing wound projection explicitly ignores Groom. There is no per-frame groom script.

| Species | Additional lock triangles |
|---|---:|
| Horse | 23,155 |
| Cattle | 21,885 |
| Sheep | 20,377 |
| Wolf | 12,923 |

## Regeneration

From the repository root, regenerate both atlases with `python3 tools/blender/coat_atlas.py`. Run `blender -b --factory-startup --python tools/blender/horse/build.py -- portrait closeup` for the horse. Replace horse with cattle, sheep or wolf for the others. Omit the arguments after the filename for mesh export only. Portraits use the base coats and Blender lighting. The game applies its own shader and randomized markings.

Run `godot --headless --path . --import` then `godot --headless --path . -s res://tests/animal_groom.gd` for the imported rig, UV, weight, triangle and seeded pigment checks. Use the herd preview scenes to check transparency, distant fading, blade wounds and frame time on the target GPU.

## Coverage regression

Run `godot --headless --path . -s res://tests/coat_coverage.gd`. The test rasterizes the imported rest mesh broadside at a 720p, 65-degree equivalent scale. It depth-tests groom triangles against the base coat and accumulates sampled atlas opacity over the projected coat area. It approximates filtering with the nearest mip and texel. It excludes other material surfaces, camera angle, lighting, postprocessing and automatic LOD. It cannot establish GPU frame time or final image quality.

| Distance | Horse before | Horse after | Cattle before | Cattle after |
|---|---:|---:|---:|---:|
| 4 m | 14.7% | 66.4% | 23.9% | 72.1% |
| 8 m | 11.5% | 63.4% | 20.7% | 69.6% |
| 10 m | 5.9% | 61.9% | 10.8% | 68.4% |
| 12 m | 0.9% | 63.9% | 1.6% | 68.0% |

The previous falloff, mip sampling and alpha thresholds were measured on d3b4b67. The new fade preserves cover at the default preview distances. Additional overdraw comes from wider locks and the longer visible range.
