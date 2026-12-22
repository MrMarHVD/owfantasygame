# Crown Isle

Map proposal for a standalone arena island. The centre of the sand is the world origin in X and Z. North is −Z. The plan uses metres, with sea level at Y = 0 and the arena floor at Y = 20.

## Arrival and routes

The main island covers 2.00 km² and spans roughly 1,809 m east to west and 1,516 m north to south. The south pier meets Crescent Beach about 633 m south of centre. Leave the southern meadow open so the full height of the upper arcades is visible from the landing. A gently curved avenue rises about 270 m inland to the promenade.

- **West Wood** offers a shaded route through mixed woodland. A fork climbs to North Bluff at about (−415, −491). From nearly 197 m above the sea, the player can look down over the near stands to the sand. Preserve the sightline to the southeast.
- **Crown Forest** follows the high northern ridge. Pines thin to exposed rock above the gullies. The ridge route joins the east and west trails above the north gate.
- **East Meadow** opens into grassland and small copses. The coastal path curves around the dunes to the east service entrance. Keep most of the southern arc of the beach walkable at water level.
- A continuous stone promenade links the eight entrances. The southern entrance is the main arrival. The two long-axis tunnels at the east and west ends give opposing sides a clear view across the floor.

## The Great Arena

The outer oval measures 768 × 640 m. The arena occupies 19.3% of the island before the promenade. The sand is a single 512 × 384 m oval, about 15.44 hectares. Crossing the long axis at 3.8 m/s takes about 135 seconds. Keep the sightline clear of permanent props. Use compacted ochre sand, partial rake rings, scuffed gate approaches and overlapping tracks at different ages.

| Radial section from the sand | Depth | Height above sand at outer edge |
|---|---:|---:|
| Retaining wall and podium | 8 m | 6 m |
| Lower stand, 32 rows | 28 m | 21 m |
| Lower walkway | 8 m | 21 m |
| Middle stand, 32 rows | 28 m | 36 m |
| Upper walkway | 8 m | 36 m |
| Upper stand, 32 rows | 28 m | 51 m |
| Double arcade and parapet | 20 m | 72 m |

Divide each stand into 48 wedges with radial stairs. Every sixth aisle aligns with an arched floor gate below. Keep the eight floor tunnels separate from public stair access through the vaults. The section shows a typical seating bay between tunnels.

Use warm limestone, recessed arches, gold canvas shades and long crimson standards. Vary sun bleaching, cloth tension, chipped stair edges and the density of spectators by bay. Preserve the long band of moving arcade shadows near the edge of the floor. Test the first reveal from the pier, the threshold of the south tunnel and the full bowl from the bluff.

## Drawing source

With `@napi-rs/canvas` 1.2.1 installed, run `node tools/cinematic/arena_plan.cjs` from the project root. It draws the [island](../screenshots/arena/island.png), [arena](../screenshots/arena/arena.png) and [section](../screenshots/arena/section.png) locally. The coastline and path coordinates are in the [drawing source](../tools/cinematic/arena_plan.cjs). Terrain relief, trees and spectator marks illustrate the design. The drawings are separate from the playable maps.
