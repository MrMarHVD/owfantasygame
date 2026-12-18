# Aptyne

The detailed sculpt is a standalone, posed character study. The GLB embeds its meshes and textures. It has no armature or animations. At 1.53 million triangles it is intended for close inspection. Keep it out of crowd scenes until a lower resolution rig is available.

From the project root, run this in Blender 5.3.

```sh
blender -b --factory-startup --python-exit-code 1 --python tools/blender/aptyne/build.py
```

The build exports `assets/models/characters/aptyne.glb` before adding the studio, then saves the editable scene and four views under `screenshots/aptyne/`. Append `-- draft` for smaller previews only.

The body starts from the project's [CC0 MakeHuman base](../../sculta/player/base/SOURCES.md) through `player_male_detail.glb` and the corresponding joint data. The head, eyes, hair, nails, clothing and procedural materials are generated in this directory from the supplied design. Measurements use metres in Blender and millimetres in the facial profiles.
