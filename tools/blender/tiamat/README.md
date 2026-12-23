# Tiamat

The rig adapts the supplied reference illustration using the project's [red dragon](../red_dragon/README.md) anatomy, textures and locomotion. The image serves as a sculpt reference only. Geometry and all embedded maps are generated locally.

## Rebuild

Run from the project root with Blender 5.3 and the checked-in Godot import settings. The import keeps the textures inside the model.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/blender/tiamat/build.py
perl -e 'alarm 120; exec @ARGV' godot --headless --path . --import
```

## Rig

The central red neck and its flared cheek fans use the original animation names. The green and blue necks rise from the upper shoulder. Black and white curve out below. Each chain starts at `Chest` and follows nine cervical joints to its own skull, jaw, tongue, eyes, frills and throat. In Godot the dragon faces +Z. Black and green lie on the negative X side.

Prefix the original names with `Black`, `Blue`, `Green` or `White` to find those joints. For example, aim the black head along the line from `BlackMuzzle` to `BlackMuzzleAim`. The four additional chains are authored in an open-mouthed rest pose. The game adds their independent movement, jaw closure and target tracking after sampling the shared locomotion clips. The tail barb blends over `Tail17` and `Tail18`.
