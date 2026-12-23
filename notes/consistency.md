# Consistency principle (decided 2026-12-16)

Once the first version's design and feel are fixed (world, biomes, 3D model style), later work must stay consistent with it and only change what must change.

- New biomes extend the existing biome design and pipeline; they are not built from scratch in a different style.
- 3D models share one art style (e.g. never mix blocky and realistic characters).

## Essential visual standard

Every game element must sustain the realism and detail of the best Highroad terrain. Apply this to new scenes from the start and to revisions of existing work. Include secondary rooms, transitions, repeated modules, small props and the surfaces visible at a player's feet.

- Shape believable silhouettes and contact points. Vary proportions, break exposed edges, and model wear that affects the profile. Avoid pristine primitives, uniform bevels and identical repeated damage.
- Layer broad colour variation, material-specific relief and fine surface detail at consistent physical scales. Break up repetition with seeded overlays that follow the environment. Vary roughness and shading with the wear.
- Show what happened at each site. In a damp tomb, strata split across blocks, minerals crust over ridges, soot rises above fires, grit settles in joints and water pools in low spots. Sparse vegetation follows light and moisture. Keep dry or sheltered surfaces distinct.
- Review close, walking-distance and wide views under the scene's lighting. Check representative procedural variants, transitions, performance and collision. Identify any visual checks still outstanding and distinguish offline previews from in-engine captures.

## Action feedback

Design feedback alongside the mechanics of every new attack, spell or other action. Decide what the player should see and hear at windup, contact, interruption and recovery. Make the outcome readable from the player's camera.

- Match the response to the hit location, material and force. A blade striking plate may glance off with sparks and a metallic ring. A wound may draw blood and cause a stagger. A block or miss should read differently.
- Show how magic affects the target and nearby surfaces. Lightning can throw shifting light across armour and walls, spark at contact and crawl over the victim. Fire can illuminate the room and leave the victim burning.
- Tie reactions to actual gameplay events. Keep persistent effects on the moving target for the full status duration, including refreshes. Clear them on expiry or removal. Reserve visible staggers for actual interruptions.
- Check hits, misses, cover and repeated use at gameplay distance. Keep the target and aim point readable when several effects overlap.

## Proposed mechanisms (pending approval)

- Style guide in `docs/style-guide.md`, written from the approved v1, with golden reference screenshots.
- Data-driven frameworks: biomes as `BiomeDef` resources on one terrain/vegetation pipeline; humanoids from one parametric Sculta base body + shared skeleton; shared shader/material library.
- Shared Sculta macro library in `tools/sculta/lib/`.
- Fixed-camera reference captures for visual regression, plus a style-review step before merging visual changes.
- Freeze point: tag `style-v1` once approved.
