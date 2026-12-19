# World performance, 2026-12-18

Godot 4.8 stable 6b1d9928d on Apple silicon, seed 1337. Compared the same harness on `fb0290a` (game code from `4a05295`) and `e5a3970`. [Headless Godot disables rendering](https://docs.godotengine.org/en/4.8/classes/class_renderingserver.html). GPU time, rendered FPS and visual parity remain unverified. The measurements do not show a 10× whole-game speedup.

| Median across paired runs | Before | After |
|---|---:|---:|
| Main scene idle loop p50 / p95 | 1.653 / 1.940 ms | 1.532 / 1.760 ms |
| Main scene sprint loop p50 / p95 | 1.403 / 2.251 ms | 1.319 / 2.095 ms |
| World and vegetation stationary update p50 | 68 µs | 2 µs |
| World and vegetation moving update p50 / p95 / p99 | 264 / 726 / 1361 µs | 129 / 485 / 1059 µs |
| World startup to loaded terrain and plants | 1.352 s | 1.217 s |
| Godot static memory at world startup | 219.2 MiB | 226.7 MiB |

Three paired main-scene runs used 600 idle and 600 sprint steps with physics and player animation. All ended at the same feet position. Five paired world runs measured the two process callbacks alone, with 600 stationary samples then 1,200 moving samples from (0, 0) to (160, 96) m. Worker scheduling varied. Moving p50 ranged from 205–305 µs before and 109–247 µs after. Startup excludes project and resource loading.

## Measuring full iterations

Run these commands from an imported checkout. Use the same Godot build, seed and benchmark scripts for both revisions.

```sh
godot --headless --path . --fixed-fps 60 res://scenes/dev/world_benchmark.tscn -- --forest
godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd -- --forest
godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd -- --den
```

- The camera route reports `moving_tick_us` for World and Vegetation callbacks and `moving_headless_loop_us` for the same 1,200 steps including child systems, physics and cleanup. Geometry diagnostics and checkpoint holds are outside those samples.
- The game route measures `loop_us` between consecutive process frames with the player, animation, wildlife and minimap active. Omit `-- --forest` to sprint from the main spawn. The den route flies from 225 m away across the nearest occupied cave and checks that its patrol is active. Compare the ending positions and confirm 600 physics steps in each phase. Check `max` and the one-based `worst_step` for occasional hitches that p99 can miss.
- Headless times are elapsed microseconds with rendering disabled. For GPU time, use the manual render check below. F8 and `--native` also change shadow filters, ambient occlusion and indirect lighting, so the difference cannot isolate resolution cost.

## What changed

- Settled streaming skips redundant scans. Terrain replacement and billboard readiness share missing bounds. Serial generation of 25 samples per workload took 139→111 ms for terrain, 53→49 ms for collision, 95→73 ms for grass and 40→32 ms for vegetation. SHA-256 matched across revisions for all four outputs, excluding the new culling metadata.
- [MultiMeshes are culled as a unit](https://docs.godotengine.org/en/4.8/tutorials/performance/using_multimesh.html). Each tree or shrub batch now widens the fade interval by the furthest root from its [bounding box centre](https://github.com/godotengine/godot/blob/4.8-stable/servers/rendering/renderer_scene_cull.cpp#L1382). Colour and shadow passes use the [current main camera](https://docs.godotengine.org/en/4.8/tutorials/shaders/shader_reference/spatial_shader.html#vertex-built-ins), removing a possible one-frame lag. Distance-eligible triangles at x = 0, 64 and 160 m fell from 2.19/2.77/3.26 million to 1.54/1.66/1.98 million. These estimates precede frustum and shadow passes. Every contributing root remained in range.
- Grass keeps resident tile buffers to avoid [Godot's synchronous buffer readback when changing a populated MultiMesh's mesh](https://github.com/godotengine/godot/blob/4.8-stable/servers/rendering/renderer_rd/storage_rd/mesh_storage.cpp#L1560-L1591). This trades memory for fewer potential [CPU/GPU stalls](https://developer.apple.com/documentation/metal/synchronizing-cpu-and-gpu-work). Fully collapsed blades skip wind and shading calculations. Density, LOD thresholds, lighting, draw distances and physics settings are unchanged.

## Reproduction

Run from each imported checkout. For the baseline, use absolute paths to this revision's two `-s` scripts. [Fixed simulation steps disable real-time synchronisation](https://docs.godotengine.org/en/4.8/tutorials/editor/command_line_tutorial.html).

```sh
godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd
godot --headless --path . res://scenes/dev/world_benchmark.tscn
godot --headless --path . -s res://scripts/dev/world_generation.gd
godot --headless --path . -s res://tests/world_streaming.gd
```

Manual render check only, opens a window. Run `godot --path . --resolution 1920x1080 --delta-smoothing disable res://scenes/dev/world_benchmark.tscn` on both revisions. Check the printed viewport and scale, compare frame percentiles, GPU and viewport CPU times, draw calls and primitives. Review wind, shadows and the tree transitions at 92–108 and 164–180 m. Leaf overdraw, shadow cascades and grass vertex cost remain candidates for GPU profiling.

## Forest route · 2026-12-18

Seed 1337, Godot 4.8. The camera travels at 8 m/s from the glade into the forest. The stream settles for each checkpoint. This first comparison uses the same benchmark script on the original woodland at `01f3df4` and the denser ground cover at `0957592`.

| Distance along route | Colour triangles before → after | Shadow triangles before → after | Eligible surfaces before → after |
|---|---:|---:|---:|
| 0 m | 5,389,413 → 3,328,294 | 3,901,302 → 1,247,644 | 537 → 635 |
| 64 m | 5,038,255 → 2,597,138 | 4,258,986 → 926,279 | 608 → 716 |
| 160 m | 5,288,157 → 3,373,414 | 3,808,120 → 1,303,419 | 533 → 646 |

These headless counts include trees, shrubs, distant trees, grass and forest floor plants. They exclude rocks and flowers with renderer-selected index LODs. They precede frustum culling and shader discard. Each potential shadow caster counts once regardless of cascade overlap. Actual draw calls, GPU time and FPS require a rendered run.

The first pass kept tree positions and collision shapes. It trimmed transparent parts of foliage, simplified hidden branches and used one wind-animated mesh to cast a plant's shadow through colour transitions. Projected deciduous billboard area fell to 34% of the original. Shaded ground gained low sedges, plantain, brambles and more ferns. World startup memory rose from 239.5 to 263.0 MiB. The added layers and separate shadow batches increased surface counts. The designer still experienced a significant slowdown in woodland.

```sh
godot --headless --path . --fixed-fps 60 res://scenes/dev/world_benchmark.tscn -- --forest
godot --headless --path . --fixed-fps 60 -s res://scripts/dev/game_benchmark.gd -- --forest
```

### Second pass · FPS display and rendering cost

Comparing `d9b728f` with `de200de` on the same route gave identical geometry counts in three repeats of each revision. The percentages below measure the additional reduction from the denser woodland in the first table.

| Route | Colour triangles | Shadow triangles | Eligible surfaces |
|---|---:|---:|---:|
| 0 m | 2,399,176 (−27.9%) | 284,621 (−77.2%) | 575 (−9.4%) |
| 64 m | 2,006,827 (−22.7%) | 319,535 (−65.5%) | 635 (−11.3%) |
| 160 m | 1,984,836 (−41.2%) | 223,114 (−82.9%) | 553 (−14.4%) |

- Each tree or shrub variant combines wood and leaf cutouts on one shadow surface. Groves now use the same culling and shadow scheme as dense woods. Meadow trees blend between meshes over 64–80 m and shrubs over 33–43 m. Distant tree images still take over at 164–180 m in meadows and 82–94 m in woodland.
- Grass keeps the close mesh for tiles within 6 m, simplifies curvature up to 11 m, then uses broader, cheaper blades. Both layers skip invisible clumps using their stored ranks. The shader still fades each blade continuously. The middle mesh retained all blade tips and came within 2.1% of the original blade area.
- A 4096² sun atlas replaces 8192². Four blended cascades reach 96 m, down from 180 m. The first three retain comparable world distance per texel. Filtered shadows have firmer edges and fade between 76.8 and 96 m. The visible sun remains half a degree wide.
- Three runs of the moving world callbacks gave median p50 / p95 / p99 times of 349 / 1102 / 2222 µs before and 472 / 1087 / 1867 µs after. Typical moving update time increased while the slowest percentile improved. Stationary p50 stayed at 2 µs. World startup memory grew from 263.0 to 265.5 MiB. These timings include streaming while the camera moves faster than real time. Isolated visibility updates improved by reusing the existing order and swapping only displaced instances.
- At 1080p, balanced mode renders the world at 1632 × 918, saving 27.75% of 3D pixels before upscaling. It uses TAA and spatial FSR. It keeps the HUD at window resolution, limits shading to about 1080p on larger displays and keeps at least 60% of each dimension. Native mode restores full 3D resolution.

One paired full player run including physics and animation measured 1.315 → 1.302 ms median during the sprint and 1.434 → 1.423 ms standing in deep woodland. Sprint p95 went from 2.959 to 2.685 ms. Both runs finished at the same coordinates. Median differences are small enough to treat as noise.

For manual review, launch `./run --forest`, read the top-right FPS counter and press F8 to compare resolution modes from a stationary camera. For uncapped measurements with repeatable camera movement, run `godot --path . --resolution 1920x1080 --delta-smoothing disable res://scenes/dev/world_benchmark.tscn -- --forest` and repeat with `--native` after `--forest`. Compare window size, scale, GPU time, frame percentiles, draw calls and primitives. Check for shimmer and transitions in motion.

### Water and map integration · 2026-12-18

A headless forest run on `4e34c5e` measured 269.5 MiB world startup memory and 2.69 s to settle. Player loop p50 was 1.50 ms in the glade, 1.35 ms while sprinting and 1.50 ms under the canopy. Sprint p95 was 3.31 ms. A single run is sensitive to background activity. Water and map GPU costs remain unmeasured.

Sampling 490,000 nearby terrain heights took about 0.33 s with the new worker cache versus 0.22 s before water. Use a separate `WorldGen.HeightSampler` per worker scanning a region. The minimap uses one worker, the expanded map uses up to four while the game is paused. Map texture storage is bounded. The ocean mesh falls back to a two-triangle horizon inland. Each lake shares its mesh with other lakes of the same detail level.

### Streamed grass updates

Each tile now reuses the last mesh level and exact density cutoff across all its grass layers. If either changes, each layer still selects its own mesh and counts its own sorted clumps. This avoids repeating hundreds of rank searches in the constant-density outer ring.

Run `godot --headless --path . --fixed-fps 60 res://scenes/dev/world_benchmark.tscn -- --forest` on `bcd9a0b` and this revision. Six runs per version on Godot 4.8 measured 1,200 moving world and vegetation updates per run. Median results across runs follow.

| CPU callback time | Before | After |
|---|---:|---:|
| Mean | 1.410 ms | 0.749 ms |
| p50 | 0.071 ms | 0.088 ms |
| p95 | 6.022 ms | 3.064 ms |
| p99 | 11.707 ms | 7.534 ms |

Worker timing varied substantially. Individual p95 values ranged from 4.73–8.43 ms before and 1.81–4.60 ms after. Even on the original revision, grass counts at a stop varied between runs. Refreshing LOD at identical camera positions gave matching grass counts of 68,782, 64,959 and 79,713 clumps at 0, 64 and 160 m. An isolated comparison also matched all 684 layer buffers and their mesh choices and counts across 720 snapshots. The streaming test checks mixed layers, density and mesh transitions and re-entry from zero density. Rendered FPS, GPU time and visual review in motion remain outstanding.
