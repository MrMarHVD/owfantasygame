# Procedural town

Start with `./run --town` or `./run --city`. Both open [the city scene](../scenes/dev/city.tscn) with creative controls. Try `./run --town -- --city-seed 42` for a different layout. V switches cameras, M expands the map, P opens the item and summon catalogue, double Space toggles flight and R restarts the same seed.

The default seed 7301 has 40 homes. Seed 42 has 41. [CityPlan](../scripts/city/city_plan.gd) generates winding street centre lines, fits rectangular plots to their edges, rejects overlaps and plants the remaining pockets. The approach to the market and bell tower has six reserved frontages. A lot records dimensions, floor count, facade style, orientation and a seed reused by its builders. Layouts share a street pattern and change with the seed.

## Entering a home

Walk up to the door from either side. The leaf opens automatically and closes after everyone leaves the threshold. On each floor, the front hall connects the two stair flights and gives access to a furnished room. The plan mirrors with the entrance. Ground floors have a kitchen and dining area. Upstairs there is a bedroom, and three-storey homes also have a study, weaving room or herbalist workshop. Each furnishing generator owns a footprint and keeps circulation paths clear.

Each house seed selects the wall dye, worn botanical print and wool colour. Both the shell and partitions use the same `wall_seed` shader parameter. Downstairs shelves and wall art reflect the household trade. The timber shader reads the grain axis and cut number from UV2 so bent rails, turned legs and individual floorboards keep their grain when the house is rotated or mirrored.

The district is a standalone scene. Its hills are scenery. The bell tower is a landmark with no interior. Windows are decorative, the stair treads use smooth ramp collision, and the furniture and cupboard doors are static. No households or shop interactions are simulated.

## Testing and previewing

From the project root run the following checks.

```sh
godot --headless --path . --import
godot --headless --path . -s res://tests/city_timber.gd
godot --headless --path . -s res://tests/city_layout.gd
godot --headless --path . -s res://tests/city_walk.gd -- 7301
godot --headless --path . -s res://tests/city_walk.gd -- 42
godot --headless --path . --fixed-fps 60 -s res://tests/city_player.gd
```

The offline renderer reads the actual indexed triangles and swatches from the game generator. Cycles supplies its own lighting, shading and camera. Use the game scene for performance and live shader review.

```sh
godot --headless --path . -s res://scripts/dev/export_city.gd -- 7301
blender -b --factory-startup --python-exit-code 1 --python tools/blender/city/render.py
blender -b --factory-startup --python-exit-code 1 --python tools/blender/city/render.py -- interior
```

Images and intermediate batches go in `screenshots/city/`. Append `-- draft` to the first Blender command for smaller previews.
