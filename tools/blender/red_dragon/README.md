# Red dragon

The [static model](../../../assets/models/characters/red_dragon.glb) has a 22.64 m wingspan. Its five meshes share 13 materials with embedded texture maps. The model has no rig, animation, collision or game logic.

[Flight](../../../screenshots/red_dragon/flight.png) · [Head](../../../screenshots/red_dragon/head.png) · [Profile](../../../screenshots/red_dragon/profile.png) · [Back](../../../screenshots/red_dragon/reverse.png)

Rebuild from the project root with Blender 5.3 and its bundled NumPy. The texture generator uses the shared noise kernels in the Aptyne toolset.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/blender/red_dragon/build.py -- render
godot --headless --import
```

Omit `render` to build just the GLB. The preview script reloads the GLB before adding Cycles lights, cameras and a cloud backdrop. Use `-- render draft` to inspect the source meshes at low resolution without exporting.
