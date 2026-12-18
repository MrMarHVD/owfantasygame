# Croncle

The [GLB](../../../assets/models/characters/croncle.glb) is a static 2.45 m character study. It has separate meshes for the body, hood and rags, longsword and shortsword. It includes the hide and cloth textures, normal maps, luminous eyes and two amethyst-set swords. It has no armature or game behaviour.

Rebuild from the project root with Blender 5.3 and its bundled NumPy.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup -P tools/blender/croncle/build.py -- render
godot --headless --import
```

Omit `render` for the GLB alone. The [Cycles preview](../../../screenshots/croncle/croncle.png) adds a misty backdrop, lighting and bloom after export. The GLB retains emissive eye materials. Godot uses its environment to control the halo.
