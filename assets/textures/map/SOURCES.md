# Map artwork

`highroad.webp` is original project artwork (CC0). The plate spans −456 to
456 m east and −608 to 608 m south. It uses the approved Highroad concept's
seeded pen strokes on a 2 m survey of `HighroadPlan.height` and
`HighroadPlan.canopy`. Individual pines and hachures are illustrative.
The road, gate, district and map labels are drawn separately from gameplay data.

`ink.png` is original project artwork (CC0). Run `node tools/cinematic/map_ink.cjs`
with `@napi-rs/canvas` 1.2.1 installed to bake the firs and shaded peaks.
The atlas places these illustrations using the world's canopy and elevation.

`landmarks.png` is original project artwork (CC0). Eight 128 px illustrations
cover ruins, caves, Oreic dens, towns, shrines, towers, gates and fountains.

`survey.svg` is original project artwork (CC0). The first five engravings
are the proposed town crests from the world map draft. The remaining twenty
depict landscape features across Elderwood, Magic Forest, Frostfall, Alpine
and Mount Davimishi, plus trees, ferries and wayposts.
Each named group occupies a 64-unit square, imported at 128 px.

`world.webp` is the original completed WorldMap survey plate (CC0), generated
with the project's seeded pen strokes. The 1,254-unit reference drawing spans
the central 3,762 pixels of the 4,096-pixel sheet. The surrounding 167 pixels
on each side contain only ocean. North is negative Z. Place names, crests,
roads, crossings and the position needle are drawn separately at runtime.
