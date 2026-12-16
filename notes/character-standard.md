# Character quality standard (decided 2026-12-16)

- Characters must be lifelike, realistic humans — at least Skyrim/Valheim level, ideally better. No stiff stick figures or toy/Roblox-like shapes (e.g. "beer-can" heads).
- Correct anatomy and proportions; hands, arms and neck visually continuous (no disconnected parts).
- Animations must be significantly realistic too, not stiff.
- The default player character sets the standard all later characters must match (see [consistency](consistency.md)).
- v1 Sculta character was rejected for these reasons; remodel in progress.

## Decisions (2026-12-16)

- Character models start from a CC0 human base mesh (e.g. MakeHuman), then are refined, clothed and processed in Sculta.
- Animations will use motion-capture data (e.g. CMU mocap, CC0 libraries) retargeted to our humanoid skeleton instead of hand-written procedural animation. Planned as a separate pass after the remodel.
