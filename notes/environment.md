# Environment feedback (2026-12-16)

- Terrain (shape and material) is approved — keep it.
- Wind on grass and leaves is liked — keep its feel.
- Grass and tree/bush leaves need more realistic design; research + rework in progress (see `notes/research-foliage-grass.md` once written).
- Known, not yet scheduled: trees only load within ~200 m (bare distant hills), blotchy dirt patches, slab-like rock faces, occasional frame spikes.

## Tree bugs reported (2026-12-18)

- Bark pattern moves/swims when the camera rotates.
- Branches sometimes visible through the tree (sorting/clipping artifact).
- Requirement: trees must look fully realistic and consistent at all distances and angles. Fix pass in progress.

## 2026-12-18 visual pass

- Near and far tree meshes share their branch layout. Oak and ash have smaller close leaf cards, spruce has denser foliage, and undergrowth is brighter.
- Beyond 164–180 m, trees cross-fade into upright billboards using the same placement and scale. The billboards fade out from 620 to 700 m. They wait for the ground to load and cast no shadows.
- The atlas predates the final foliage edits. Refresh it during a future user-run rendering session and check the transition in motion. The existing capture shows why terrain readiness is necessary. A headless run confirmed all 49 tiles loaded after moving across the origin.
- Terrain material and wind remain as approved. Dirt patches, rock faces and frame time still need review.
