# Ocopton

A static, posed boss study for close inspection. The model has 1.52 million triangles. The hair, cloak and ten curled shadow tendrils are geometry in the pose. There is no rig, AI, collision or attack logic.

The eyes, hands and proportions come from [Aptyne](../aptyne/README.md) and its CC0 MakeHuman base. The face uses the full Aptyne sculpt and its original ridge and cavity patterns. The grey hide, figured silk, metalwork and smoke are generated locally. The GLB embeds its material maps.

Run from the project root with Blender 5.3.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 --python tools/blender/ocopton/build.py
perl -e 'alarm 120; exec @ARGV' godot --headless --path . --import
```

The build reads `assets/models/characters/aptyne_game.glb` and exports `assets/models/characters/ocopton.glb`. It saves the editable studio scene and Cycles views to `screenshots/ocopton/`. Append `-- draft` for smaller renders without exporting, `-- export` for the GLB alone, or `-- proof draft side` to reimport the GLB and render profile and three-quarter views.
