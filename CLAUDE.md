# Fantasy World — Godot 4.8 project

Third-person open-world fantasy game. GDScript only (no C#). Forward+ renderer, Jolt physics.
Goal for visuals: good-looking and realistic (Valheim-like), not hyperrealistic.

**Essential visual requirement.** Match the realism and detail of the best Highroad terrain throughout every scene, environment and asset. Apply the [visual standard](notes/consistency.md) from the start.

Start with `docs/overview.md` (handoff overview of decisions, implemented systems, status and next steps).

## Tooling

- Godot: `godot` (4.8, `/Applications/Godot.app`). Run all commands from the project root.
- Re-import after adding assets: `perl -e 'alarm 120; exec @ARGV' godot --headless --path . --import`
- Script/parse check: same import command, then grep the output for `ERROR`/`SCRIPT ERROR`.
- Use `--headless` for imports and routine tests. Agents have standing permission to run hidden, offscreen Godot windows for visual checks, screenshots and rendered performance measurements without asking again. Keep them in the background, close them after capture and leave user sessions running. On this Mac, offscreen windows can briefly take focus. Store captures under `screenshots/<domain>/`.
- Sculta (3D modeling, our model source): `/Users/havardvd/git/clones/sculta/sculta/target/release/sculta`.
  Read `/Users/havardvd/git/clones/sculta/sculta/SKILL.md` first. Sculta is Z-up; GLB export converts to Y-up.
  Keep every `.sculta` source in `tools/sculta/` and export to `assets/models/`. Regenerate models from source, never hand-edit GLBs.
- Blender 5.3 (headless, scripted): `/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python <script.py> -- <args>`. Never launch it without `-b` (no windows). Keep scripts in `tools/blender/` and outputs in `assets/models/`; models must be reproducible from scripts.

## Layout and ownership

| Path | Owner / purpose |
|---|---|
| `scripts/core/`, `scenes/main.tscn` | Shared glue (input actions, main scene). |
| `scripts/world/world_gen.gd` | `WorldGen` — deterministic height/normal/slope/moisture/biome queries. Shared contract; change signatures only deliberately. |
| `scripts/world/world.gd`, `scenes/world/world.tscn` | Terrain chunk streaming, terrain material, grass, sky, lighting, environment/post-processing. |
| `scripts/world/vegetation*.gd`, `scenes/world/vegetation.tscn` | Trees, bushes, flowers, rocks: generation and per-chunk scattering. |
| `scripts/player/`, `scenes/player/` | Player character: model, skeleton, animations, controller, camera. |
| `assets/textures/<domain>/` | Textures per domain (`terrain`, `vegetation`, `player`). Each folder has a `SOURCES.md` listing origin + licence of every file (CC0 only). |
| `scenes/dev/`, `scripts/dev/` | Dev tools (screenshot capture). |
| `scripts/systems/`, `data/` | RPG framework (stats, effects, levelling, chakras, spells, classes, `CharacterSheet`) and its definitions. See `docs/magic-and-classes.md`. |
| `tests/` | Headless tests: `godot --headless --path . -s res://tests/run_tests.gd`. |

## Contracts between systems

- World streams chunks (`WorldGen.CHUNK_SIZE` = 64 m) around the first node in group `player`.
- World emits `chunk_loaded(coord: Vector2i, chunk_root: Node3D)` and `chunk_unloaded(coord: Vector2i)`. `chunk_root` is positioned at `WorldGen.chunk_origin(coord)`; other systems add their per-chunk content as children of it so it is freed with the chunk.
- Vegetation lives in `scenes/world/vegetation.tscn` (sibling of World in `main.tscn`) and connects to World via its `world_path`.
- All placement must be deterministic: use `WorldGen.chunk_seed(coord, salt)` for RNG.
- Physics layers: 1 terrain, 2 static_props, 3 player, 4 characters.
- Input actions (registered in `scripts/core/input_setup.gd`): `move_forward/back/left/right`, `sprint` (Shift), `sneak` (Ctrl/C, toggle), `walk_toggle` (Caps Lock), `jump` (Space), `toggle_mouse_capture` (Esc).
- Player root is a `CharacterBody3D` in group `player`, origin at the feet. `main.gd` places it at spawn.

## Conventions

- Readable code: clear names, explicit conditions, typed GDScript, `##` doc comments on classes and non-obvious functions.
- Units are metres; Y up. A human is ~1.8 m.
- Commit in small, logical commits with descriptive messages (one concern per commit).
