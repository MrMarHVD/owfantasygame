# Project overview — handoff for orchestrators

State as of 2026-12-18. This is the entry point for a new orchestrator. The detail lives in the linked files: `CLAUDE.md` for tooling and contracts, `notes/` for design decisions, and `docs/` for system documentation. Where they disagree, the newer dated entry in `notes/` wins.

## 1. Vision

- A 3D third-person, open-world fantasy RPG in Godot 4.8. It is GDScript only, uses the Forward+ renderer and Jolt physics.
- Exploration should feel like Skyrim/Oblivion; the procedural biome world should be Valheim-like, but realistic rather than blocky.
- Visual target: it should look very good and realistic, but not hyperrealistic.
- **Characters must be lifelike, at Skyrim/Valheim level or better.** No stiff toy-like figures. The default player character sets the standard for every later character (`notes/character-standard.md`).
- **Consistency principle:** once a style is approved, later content must extend it rather than reinvent it. New biomes reuse the biome pipeline, and every model shares one art style (`notes/consistency.md`).

## 2. How the designer wants work done

- **Notes:** record every important decision or idea that won't be implemented immediately in `notes/` (one file per topic) and commit it. Mark superseded decisions instead of deleting them.
- **Commits:** small, logical commits with one concern each. End each message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never push unless asked.
- **Parallel agents:** run each agent in its own git worktree (`isolation: worktree`) on its own branch. The orchestrator reviews the screenshots and report, then merges with `--no-ff`, re-runs the headless import and the tests, and records status in `notes/`.
- **Agent model choice:**
  - Opus for novel or hard work: 3D modelling, rigging and animation, new core systems, visual-quality iteration, tricky debugging.
  - Sonnet for routine extensions of established frameworks (a new debuff, item or biome).
  - Haiku for trivial lookups.
- **Quality bar:** agents must self-review against reference images or photos, write an honest critique, and fix blockers before delivering. They must report remaining weaknesses honestly.
- **No disturbance to the user:**
  - Windowed Godot runs use `--position -20000,-20000` plus a local, gitignored `override.cfg` (no_focus, borderless). Batch screenshots to keep windowed launches rare.
  - Blender always runs headless with `-b`.
- **Screenshots:** go in `screenshots/<domain>/`, which is gitignored and never only in `/tmp`.
- **Communication:** be very concise. Lead with the result, then risks and trade-offs.
- **Assets:** CC0 or public domain only (CC-BY only with attribution recorded). Every external file gets a `SOURCES.md` entry. Downloads are untrusted, so they go into an empty temp directory and nothing in them is ever executed.

## 3. Tooling

Full details are in `CLAUDE.md`.

| Tool | Use |
|---|---|
| Godot 4.8 (`godot`) | Engine. Headless import doubles as the parse check. Screenshots via `scenes/dev/capture.tscn`. |
| Sculta (`~/git/clones/sculta/.../sculta`) | Our modelling tool for hard-surface parts and props, plus assembling garments and characters. Sources live in `tools/sculta/`. |
| Blender 5.3 (headless, Python) | Detail work: baking, UVs, cloth draping, texture generation. Scripts live in `tools/blender/`. |
| MakeHuman data (CC0) | Base mesh, morphs, expressions, hair/eye/skin assets for humans. |
| Tests | `godot --headless --path . -s res://tests/run_tests.gd` (46 tests, all passing). |
| Godot MCP server | Configured in `.mcp.json` (optional). |

Options to weigh for future models are listed in `notes/modeling-tools.md`. BoneDry (rigging) was blocked by auto mode and would need approval to install. `blender-mcp` is deliberately not used, because it opens windows.

## 4. Implemented systems

| System | State | Key files / docs |
|---|---|---|
| **Terrain** | Infinite deterministic heightmap (`WorldGen`) with hills and rocky ridges. Quadtree LOD meshes to about 1.4 km, built on threads. Collision near the player. Splat shader blending grass, dirt and triplanar rock from Poly Haven CC0 textures. Approved by the designer. | `scripts/world/world_gen.gd`, `terrain_*.gd`, `world.gd` |
| **Sky and lighting** | Custom cloud sky shader, sun with 4 shadow cascades, AgX tonemapping, SSAO, glow and fog. | `scenes/world/world.tscn` |
| **Grass** | Clumped thin-blade patches modelled on Ghost of Tsushima, with mixed grass types, a natural palette, dry tips, wind and a push-away around the player. Drawn to about 60 m. | `grass_*.gd`, `notes/research-foliage-grass.md` |
| **Vegetation** | Procedural trees (oak, ash, birch, 2 spruce variants), 3 bushes, 6 flower species and 6 Sculta rocks. Scattered per 64 m chunk deterministically using MultiMeshes. Per-tree LOD cross-fade. Shared wind. The inside-out bark bug is fixed and covered by a test. | `tree_generator.gd`, `vegetation*.gd`, `assets/shaders/foliage*`/`bark*` |
| **Player controller** | Camera-relative movement with walk, run (default), sprint (Shift), sneak toggle (Ctrl/C), Caps Lock walk toggle and jump. Spring-arm orbit camera with zoom. AnimationTree. | `scripts/player/player.gd`, `player_animator.gd` |
| **Player model** | CC0 MakeHuman base body refined in Sculta, with continuous skin, humanoid skeleton (Godot `SkeletonProfileHumanoid` names) and baked skin weights and LODs. Strand-card hair, textured skin with pores and SSS, detailed eyes, relaxed expression. | `tools/sculta/player/`, `tools/player/bake_player.gd`, `scripts/player/README.md` |
| **Animations** | Procedural (IK-planned) clips: idle, walk, run, sprint, sneak idle and walk, turn left and right, jump, fall, land. Stride matches ground speed. To be replaced by mocap. | `tools/player/bake_animations.gd` |
| **Equipment and clothing** | Slots HELMET/CHEST/LEGS/FEET. A filled slot hides the body region beneath it. `GarmentDef` pipeline: garments generated around the base body, weights transferred, LODs built. Spring-bone cape and skirt simulation with colliders, driven by the shared wind. The default outfit is a leather tunic plus a wool cape. | `docs/clothing-pipeline.md`, `scripts/player/player_appearance.gd` |
| **Magic / class / stat / level framework** | Data-driven backend with no content yet:<br>• Stats and modifiers that can be removed by source.<br>• Effects (instant, duration, infinite; stacking; tags).<br>• Seven chakra definitions.<br>• Elements, spell tiers, spells and classes.<br>• XP levelling with a chakra slot every 10 levels and player-chosen opening that costs XP.<br>• Access rules that return reasons.<br>• Save/load.<br>One `CharacterSheet` node attaches it to any character, but it is **not attached to the player yet**. | `docs/magic-and-classes.md`, `scripts/systems/`, `data/` |
| **Dev tools** | Screenshot capture, world benchmark and shot scenes, player test and pose-capture scenes, measurement scripts. | `scenes/dev/`, `scripts/dev/`, `tools/` |

## 5. Decided design (not yet implemented, or only partly)

### Magic — `notes/magic-system.md`

- Chakras are magic categories, and each chakra has its own stat:

  | Chakra | Category |
  |---|---|
  | Root | Wards and armour |
  | Sacral | Healing and transmutation |
  | Solar | Attack |
  | Heart | Buffs, allies and summons |
  | Throat | Control and debuffs |
  | Brow | Perception, illusion and divination |
  | Crown | Endgame |

- Elements are a separate aspect of magic, not tied to chakras. Their combination rules are undecided.
- Spells come in tiers. A class caps which tiers it can ever use. A tier also requires a character level.
- Levelling is XP-based. Every 10th level grants a chakra opening: the player chooses which chakra and pays XP for it.
- Classes may favour chakras; the exact form of that favour is open.
- Progression order must be logical, e.g. no divination before any attack magic.

### Classes — `notes/classes.md`

- The fixed classes are Wizard, Cleric, Warrior and Rogue. Their tier caps and favoured chakras are working proposals.
- Classes also carry non-magic traits. For example, warriors have more HP and rogues have a higher stealth-detection threshold. Stealth detection itself comes later.

### Combat — `notes/combat.md`

- Melee, ranged and magic. Stamina is spent on physical attacks and blocks.
- There are damage types.
- The style is Elden Ring-like: mobile, with jumping, dodging, parrying and various moves.
- Start with a single longsword. Attacks cycle round robin through left swing, right swing and thrust.
- Weapon classes (shortsword, greataxe, …) come later, each working differently.
- A poise/posture hybrid has been proposed but not decided. **Implementation has not started.**

### Characters — `notes/character-standard.md`

- Humans start from a CC0 base mesh. Animations will move to mocap retargeted onto our humanoid skeleton.
- Clothing must deform with the body with **no clipping in any pose**, and garments must look like real constructed clothing.
- The trousers and boots are approved.

### Environment — `notes/environment.md`

- Terrain and the wind feel are approved.
- Grass and leaves were reworked for realism.

## 6. In progress / paused

- **Clothing fix agent** (branch `worktree-agent-a4e0e86073e768fe2`) was asked to settle quickly on:
  - a cape that visibly drapes over the shoulders and fastens at the front;
  - a tunic with no armpit holes;
  - a skirt pushed aside by the thighs, with no clipping in sneak or other states.

  Review it and merge it when it reports.

## 7. Known issues and next steps (see `notes/todo.md`)

1. **Performance (high priority):**
   - The game feels slow: about 45–50 fps at 1080p on an M5 in vegetation-heavy views.
   - Profile first. Check Retina/HiDPI rendering resolution and add resolution scaling; cut leaf and shadow cost (about 6.5M primitives in grove views); tune shadows, SSAO and fog.
   - Use C++ GDExtension only for generation hot paths, and only if profiling shows it causes hitches.
2. **Character polish:**
   - The beard reads as a uniform pelt.
   - The hair is slightly gelled.
   - The skin is smooth and pinkish.
   - The eyes have no catchlights or bones.
   - The face texture resolution is low.
3. **Mocap animation pass:** retarget CMU or CC0 mocap onto the humanoid skeleton.
4. **Combat implementation:** longsword, stamina, parry, dodge/jump moves, damage types.
5. **Attach `CharacterSheet` to the player**, and drive movement speed from its `move_speed` stat.
6. **World:**
   - Trees load only within about 200 m, so distant hills are bare.
   - Dirt patches look blotchy.
   - Rock faces read as slabs.
   - The far tree LOD looks sparse.
   - Bushes are darkish.
7. **Consistency lock-in, once the designer approves the look:**
   - convert biomes to data (`BiomeDef`);
   - define a shared character base;
   - collect a Sculta library;
   - write a style guide with golden screenshots;
   - add a `style-v1` tag.
8. Open design questions are listed at the bottom of `notes/magic-system.md`.
