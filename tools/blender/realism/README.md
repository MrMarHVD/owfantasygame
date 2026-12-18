# The Sunwell

Run `./run --realism` to enter the woodland shrine in first person. Walk through the gate towards the blue crystal, press **V** to change camera, double-tap **Space** to fly, or press **R** to restart.

The study uses a fixed layout and seeded detail. The grove has 360,586 triangles in 27 material surfaces. The terrain collision follows the soil triangles. Boxes approximate larger rocks, trunks and masonry. The plants and stonework are static. This scene has no distance-based geometry reduction or chunk streaming.

## Regenerate

From the repository root with Blender 5.3 and Godot 4.8 installed, run the following commands.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 --python tools/blender/realism/build.py -- bake
godot --headless --path . --import
godot --headless --path . -s res://tools/bake_realism.gd
./run --realism --headless --quit-after 45
```

Blender writes the collision boxes to `assets/models/realism/collision.json`, a mesh manifest and binary buffers to `screenshots/realism/`, and a Cycles render to `screenshots/realism/study.png`. The Godot baker uses the same triangles, UVs, textures and colour tints to produce `assets/models/realism/grove.res`. Keep the mesh and collision file together after changes. The intermediate buffers and render are ignored by Git.

Use `-- draft` in place of `-- bake` for a faster preview without replacing the game assets. The Blender view uses offline lighting, volume scattering and denoising. Godot uses real-time shadows, ambient occlusion, volumetric fog and moving pollen. Compare the two from the starting position. The offline image cannot establish runtime frame rate or exact lighting.

## Sources

The geometry is generated locally. Texture sources and CC0 attribution are recorded in the [terrain catalogue](../../../assets/textures/terrain/SOURCES.md) and [vegetation catalogue](../../../assets/textures/vegetation/SOURCES.md).

## Streamed forest ruins

The forest uses the same carved arch, spiral plant trails, buttresses, fractured wall and crystal shrine as movable sections. Rebuild these assets separately from the complete grove.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 --python tools/blender/realism/kit.py
godot --headless --path . --import
godot --headless --path . -s res://tools/bake_ruin_kit.gd
godot --headless --path . -s res://tests/ruin_kit.gd
```

Blender writes temporary buffers into `screenshots/realism/kit/`. The Godot baker packs the meshes, layer 2 collision and local lights into four shared scenes in `assets/models/realism/kit/`. Each local origin is at ground height in the centre of the footprint, with +Z toward the carved front. The stone foundations extend at least 1.25 m below grade. Stone surfaces have baked distance detail levels. The three shadowless lights in each gate and relic pair fade between 18 m and 30 m.
