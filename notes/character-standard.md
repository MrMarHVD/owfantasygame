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

## Status (2026-12-17, v3 head + clothing v1 merged)

- Head pass: hair cards, textured skin with pores/SSS, detailed eyes, relaxed expression. Gaps: beard reads as a uniform pelt/mask, hair slightly gelled, skin smooth/pinkish, no eye catchlights or eye bones, limited face texture resolution.
- Leather tunic + red wool cape are the default outfit; reusable clothing pipeline in `docs/clothing-pipeline.md` (GarmentDef, Sculta/Python garments, Blender drape, SpringBoneSimulator3D cape and skirt tabs, shared wind). Gaps: cape top edge boxy across the shoulders and hangs like a stiff sheet from behind; chest chain too straight; small dark blotch where skirt tabs overlap; no comparison against real reference photos yet.
- Dressed total ~147k triangles (budget ~150k).

## Clothing feedback (2026-12-18)

- Trousers/leggings and boots: approved.
- Cape must look fully realistic and visibly held up: drape over the shoulders, fastened at the front, not a flat strip on the back.
- Tunic: no strange construction (e.g. holes near the armpits); must resemble real garments.
- Clothing must animate with the body with no clipping in any pose — e.g. the tunic skirt must be pushed by the thighs when crouching instead of the legs passing through it. Applies to all future clothing.

## 2026-12-18 integrated review

- Updated beard coverage, hair sheen, skin tone and corneal reflections. The last close-ups predate the final shader tuning. Eye bones and higher-resolution face textures remain open.
- The tunic now has finished armholes and thigh-driven panels. The cape wraps over the shoulders and fastens at the front. The right belt pouch was raised and shortened after it intersected the thigh during sneak walking.
- The headless checker sampled 12 frames each of sneak idle and sneak walk. It found no outward trouser breakthrough or cape-to-tunic penetration. Leather still sank into the trousers by up to 14.4 mm and 32.8 mm respectively. The front panel can lift above the knee and the side splits expose trousers. The all-pose clearance goal remains open.

## Follow-up integrated on dev

Independent eye and cornea bindings and a 1536 px facial texture are in place. GPU shading remains unreviewed. Both 12-sample crouch checks now pass at 3 mm tolerance, with 0 mm outward trouser penetration. Reverse penetration measured 0 mm idle and 2.1 mm walking. Only five of 17 clothing scenarios passed. Review hand contact with side panels (20.4 mm), trouser contact (5.9 mm), panel flare and a 107.6 mm cape reading on landing that the preview did not confirm. Combat poses need separate visual review.

## Arm proportions, clothing and guard

- The revised bare upper arm measures 95 mm across and 119 mm deep at mid-biceps. The dressed arm measures 108 × 136 mm, down from 155 × 145 mm. Dressed forearm width and depth are 98 × 113 mm.
- Skin now has regional roughness and colour variation. Sleeves have tapered cuffs and folds, with revised leather grain and linen weave. Twelve samples per crouch scenario measured 0.3 mm idle and 2.7 mm walking at worst.
- The previous guard pulled the right forearm through the chest. The revised guard, block, parry and guard-break hilt trajectories passed the headless clearance test. Material response and garment motion still need a rendered review.

## Male character reference and variants (2026-12-19)

Use C as the default player. A (lean), B (stocky) and C (athletic) are builds
within the same visual style. The player retains the 1.80 m rig, tunic, cape
and existing equipment fit. A and B use the same haircut and vary facial
structure, beard, colouring and build. See the [preset and preview instructions](../scripts/player/README.md#individual-human-features).

The portrait sculpt, parted waves and stubble map are authored on the shared
CC0 base. Check the hairline, beard density, eyelid highlights and the nape
above the cape in Highroad daylight. Offline Cycles previews use the actual
posed meshes but approximate the hair, skin and garment shaders.
