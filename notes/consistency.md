# Consistency principle (decided 2026-12-16)

Once the first version's design and feel are fixed (world, biomes, 3D model style), later work must stay consistent with it and only change what must change.

- New biomes extend the existing biome design and pipeline; they are not built from scratch in a different style.
- 3D models share one art style (e.g. never mix blocky and realistic characters).

Proposed mechanisms (pending approval):
- Style guide in `docs/style-guide.md`, written from the approved v1, with golden reference screenshots.
- Data-driven frameworks: biomes as `BiomeDef` resources on one terrain/vegetation pipeline; humanoids from one parametric Sculta base body + shared skeleton; shared shader/material library.
- Shared Sculta macro library in `tools/sculta/lib/`.
- Fixed-camera reference captures for visual regression, plus a style-review step before merging visual changes.
- Freeze point: tag `style-v1` once approved.
