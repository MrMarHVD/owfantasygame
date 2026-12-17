# Character quality standard (decided 2026-12-16)

- Characters must be lifelike, realistic humans — at least Skyrim/Valheim level, ideally better. No stiff stick figures or toy/Roblox-like shapes (e.g. "beer-can" heads).
- Correct anatomy and proportions; hands, arms and neck visually continuous (no disconnected parts).
- Animations must be significantly realistic too, not stiff.
- The default player character sets the standard all later characters must match (see [consistency](consistency.md)).
- v1 Sculta character was rejected for these reasons; remodel in progress.

## Decisions (2026-12-16)

- Character models start from a CC0 human base mesh (e.g. MakeHuman), then are refined, clothed and processed in Sculta.
- Animations will use motion-capture data (e.g. CMU mocap, CC0 libraries) retargeted to our humanoid skeleton instead of hand-written procedural animation. Planned as a separate pass after the remodel.

## Status (2026-12-16, v2 merged)

v2 built on the CC0 MakeHuman base mesh: realistic anatomy, continuous skin, draped clothing. Roughly Valheim level, short of Skyrim close-ups. Remaining gaps:
- Hair/beard are painted solid shells — need alpha strand cards (biggest gap).
- No texture maps: skin lacks pores/colour detail; cloth folds geometry-only.
- Simple sphere eyes, no lashes/wet layer; slight squint from base lids.
- No finger bones; tunic skirt doesn't follow legs (thighs clip through) — needs skirt bones or cloth sim.
- Animations still procedural; mocap pass planned.

## Requested 2026-12-17 (in progress)

- Finer character detail: proper hair (Skyrim/Valheim-style hair cards), detailed skin, realistic default facial expression.
- First garment: detailed leather tunic with a cape that flows in the wind. It is the quality template for all future clothing, built on a reusable clothing pipeline.
- Agents must meet a high standard before delivering, with self-review against references.
