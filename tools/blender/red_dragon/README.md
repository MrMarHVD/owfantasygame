# Red dragon

The [animated model](../../../assets/models/characters/red_dragon.glb) uses five skinned meshes, 120 bones and embedded textures. The sculpt retains the scales, scars, fractured horn and individual talons of the original [flight](../../../screenshots/red_dragon/flight.png), [head](../../../screenshots/red_dragon/head.png), [profile](../../../screenshots/red_dragon/profile.png) and [rear](../../../screenshots/red_dragon/reverse.png) studies. Its wings span about 47 m at full extension.

## Rebuild

Run from the project root with Blender 5.3 and its bundled NumPy.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/blender/red_dragon/build.py
godot --headless --import
```

Append `-- render` to the Blender command to reload the GLB and replace the four studio studies with the current aerial breath pose. Append `-- render draft` to preview at lower resolution without exporting the GLB.

## Motion

Blender uses −Y forward and Z up. The exported model faces +Z in Godot. Rig modules define their bind points and skin weights in the unscaled coordinates of the procedural sculpt. The baker samples at 24 fps and converts every pose to parent-relative tracks at the final scale. Game movement controls translation, pitch and bank.

| Clip | Duration | Timing |
| --- | --- | --- |
| idle | 4 s loop | Grounded with folded wings |
| walk | 2 s loop | 5.58 m stride at 2.79 m/s |
| takeoff | 3 s | Launch at 0.95 s |
| flight | 4 s loop | Two strokes with an extended glide on the second |
| landing | 3 s | Touch down at 1.95 s |
| breath | 4 s | Grounded, flame from 1 to 3 s |
| air_breath | 4 s | Airborne, flame from 1 to 3 s |

The flame begins at the **Muzzle** bone and follows the vector from that socket to **MuzzleAim**. The game supplies the fire plume, light and damage. The model supplies the glowing throat and jaw motion.
