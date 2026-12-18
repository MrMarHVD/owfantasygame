# Aptyne

The detailed sculpt is a standalone, posed character study. The GLB embeds its meshes and textures. It has no armature or animations. At 1.53 million triangles it is intended for close inspection. Keep it out of crowd scenes until a lower resolution rig is available.

From the project root, run this in Blender 5.3.

```sh
blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/build.py
```

The build exports `assets/models/characters/aptyne.glb` before adding the studio, then saves the editable scene and four views under `screenshots/aptyne/`. Append `-- draft` for smaller previews only.

The body starts from the project's [CC0 MakeHuman base](../../sculta/player/base/SOURCES.md) through `player_male_detail.glb` and the corresponding joint data. The head, eyes, hair, nails, clothing and procedural materials are generated in this directory from the supplied design. Measurements use metres in Blender and millimetres in the facial profiles.

## Spawnable version

Run these two builds in order. They preserve the high-resolution study.

```sh
blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/game.py
blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/robe.py -- proof
godot --headless --path . --import
```

The game loads `aptyne_game.glb` and `aptyne_robe.glb` on the first summon. Meshes with the `Base_` prefix are covered by the vestments and removed at spawn. The caster floats above a grounded capsule. At spawn, each arm receives a seven-joint rig with a palm socket for spell effects. Skin weights are cached by mesh. Gown, embroidery and tassels trail the caster through turns. The boots share the foot motion shader with the toes. Keep the boot mask in the second UV channel when rebuilding. A shared shader takes per-instance facial proportions, skin pigment and hair tint from the spawn seed.

Use `./run --aptyne` for a live preview. See [creative controls](../../../notes/creative.md) for summoning. Use the headless tests `aptyne_arms.gd`, `aptyne_motion.gd`, `aptyne_squad.gd`, `aptyne_variants.gd`, `aptyne_combat.gd` and `aptyne_siphon.gd` in `tests/` with `--fixed-fps 60`.
