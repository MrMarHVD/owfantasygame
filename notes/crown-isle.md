# Crown Isle

Run `./run --arena` or `./run --crown-isle` to enter the [standalone map](../scenes/dev/crown_isle.tscn) in creative mode. Press **M** for the island chart, **P** to spawn fighters or double-tap **Space** to fly. **R** returns to the pier.

**F1–F7** visit the pier, south gate, sand, stands, North Bluff, West Wood and Crescent Beach. **F8** switches render resolution. **F9** visits East Meadow.

The centre of the sand is the world origin in X and Z. North is −Z. The plan uses metres, with sea level at Y = 0 and the arena floor at Y = 20.

## Arrival and routes

The main island covers 2.00 km² and spans roughly 1,809 m east to west and 1,516 m north to south. The south pier meets Crescent Beach about 633 m south of centre. The southern meadow stays open so the full height of the upper arcades is visible from the landing. A gently curved avenue rises about 270 m inland to the promenade.

- **West Wood** offers a shaded route through mixed woodland. A fork climbs to North Bluff at about (−415, −491). From nearly 197 m above the sea, the player can look down over the near stands to the sand. The trail to the southeast passes below this sightline.
- **Crown Forest** follows the high northern ridge. Pines thin to exposed rock above the gullies. The ridge route joins the east and west trails above the north gate.
- **East Meadow** opens into grassland and small copses. The coastal path curves around the dunes to the east service entrance. Most of the southern beach is walkable at water level.
- A continuous stone promenade links the eight entrances. The southern entrance is the main arrival. The two long-axis tunnels at the east and west ends give opposing sides a clear view across the floor.

## The Great Arena

The outer oval measures 768 × 640 m. The arena occupies 19.3% of the island before the promenade. The sand is a single 512 × 384 m oval, about 15.44 hectares. Crossing the long axis at 3.8 m/s takes about 135 seconds. The ochre sand shows static rake marks, scuffed gate approaches and overlapping tracks. The floor stays clear for creative encounters.

| Radial section from the sand | Depth | Height above sand at outer edge |
|---|---:|---:|
| Retaining wall and podium | 8 m | 6 m |
| Lower stand, 32 rows | 28 m | 21 m |
| Lower walkway | 8 m | 21 m |
| Middle stand, 32 rows | 28 m | 36 m |
| Upper walkway | 8 m | 36 m |
| Upper stand, 32 rows | 28 m | 51 m |
| Double arcade and parapet | 20 m | 72 m |

Each stand has 48 wedges with radial stairs. Every sixth aisle aligns with a vaulted floor tunnel. The four cardinal tunnels have side stairs near the sand that lead to the podium. All 48 aisles reach the lower gallery. Fly to reach the upper arcade and roof. The distant mainland is scenery.

Spectators use animated silhouettes in the distance and posed meshes near the player. They share collisions by seating block. The three poses and atlas are rebuilt with `godot --headless --path . -s res://tools/player/bake_crown_crowd.gd`.

## Verification

Run `godot --headless --fixed-fps 60 -s res://tests/crown_isle.gd` to check the eight arrival points, tunnels, landings, swimming and the walk through the south gate. The scene accepts `-- --survey` for in-engine views under `screenshots/crown_isle/`.

## Drawing source

With `@napi-rs/canvas` 1.2.1 installed, run `node tools/cinematic/arena_plan.cjs` from the project root. It draws the [island](../screenshots/arena/island.png), [arena](../screenshots/arena/arena.png) and [section](../screenshots/arena/section.png) locally. The coastline and path coordinates are in the [drawing source](../tools/cinematic/arena_plan.cjs). Terrain relief, trees and spectator marks illustrate the design. Run `node tools/cinematic/bake_crown.cjs` with Godot available to rebuild the 2 m terrain and cover grids in `data/crown/` from the same survey. The bake needs no canvas package.
