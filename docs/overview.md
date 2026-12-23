# Project overview — handoff for orchestrators

**2026-12-18 · Local `dev`.** Creative mode adds flight, a catalogue and two opposing factions with interchangeable armour. Both cameras now have a crosshair. Start from this checkout. The latest changes have not been pushed. See [tooling and contracts](../CLAUDE.md), [design decisions](../notes/README.md) and the system guides linked below. Where design notes disagree, use the newer dated entry.

## Quick playtest

These commands open the game for the designer. Agents follow the background capture rules in CLAUDE.md.

| From project root | What to try |
|---|---|
| `./run` or `./run --journey` | Walk from Amenge in the [10 km world](../scenes/world/journey.tscn). **M** opens the map. Scroll or pinch to zoom, **Home** centres on the player, **0** restores the whole view. Right-click to visit the nearest named stop. At a ferry sign use the displayed **J**, **K** or **L** destination. |
| `./run --wilds` | Explore the original infinite terrain. Press **G** to pick the pink flowers just ahead of spawn and **I** to inspect the pack. |
| `./run --den` | Observe an [Oreic Den](oreic-dens.md) from inside the alchemy lab. The patrol assembles after two minutes. F4 shows the jail, G takes keys or opens a cell, F5 returns to the lab, F6 overlooks the hall, F7 looks into the cave from outside, N skips to nightfall or dawn and R resets. |
| `./run --cave` | Start outside an unoccupied forest cave. Both previews accept `-- --site 2` to select another generated site. |
| `./run --tiamat` | Fight [Tiamat](../notes/tiamat.md) with an enchanted bow and four knights. Press **R** to restart. In Journey, visit **Mt. Davimishi** and cast **Rally** to enchant your weapons. |
| `./run --dragon` | Watch a full red dragon flight cycle. Drag to orbit and scroll to zoom. Space resumes automatic framing. H toggles controls and R restarts. In creative mode use **P**, **Left**, **Left**, **7**, **P**, **7** for a red dragon. |
| `./run --aptyne` | Watch the hovering caster fight five knights. Space skips the opening orbit and R restarts the encounter. |
| `./run --ruins` | Enter the nearest generated forest ruin. Follow the flagstones and press G at the chest. Try `./run --ruins -- --ruin 3` or `./run --ruins -- --ruin 7` for different sites on the same map. |
| `./run --realism` | Visit the fixed [Sunwell study](../tools/blender/realism/README.md). Its gate, walls, columns and relic now also appear in streamed forest ruins. |
| `./run --atlas` | Fly over the [10 km survey](../scenes/dev/atlas.tscn). Press **M** and right-click a destination. **F1** goes to the northern pass, **F2–F6** to the planned towns, and **F7** to the islets. Flight and Journey share the same streamed habitats. The separate study scenes retain their authored trails and viewpoints. |
| `./run --magic-forest`, `./run --elderwood`, `./run --frostfall` | Walk the wisteria trail, the old-growth grove or the glacier forefield. **F1–F6** select viewpoints. **R** resets, **H** toggles the HUD, and double **Space** enables flight. Each study has its own survey under **M**. |
| `./run --alpine` | Explore the [alpine valley](../scenes/dev/alpine.tscn) in creative mode. **I** opens the pack, **P** the catalogue, **B** the spellbook and **M** the local map. Double-tap **Space** to fly. **F1–F7** visit the overlook, river, wildflowers, arch, rapids, pass and bear grove. Explore past the original valley in any direction. **F9** flies to the next generated valley and **F10** visits its cascade. Try **F7** at the start and watch quietly as a brown bear approaches the currants. **G** gathers wildflowers and **R** returns to the overlook. |
| `./run --arena` | Explore [Crown Isle](../notes/crown-isle.md) in creative mode. **F1–F7** visit the pier, south entrance, arena floor, stands, North Bluff, West Wood and Crescent Beach. **F9** visits East Meadow. **M** opens the chart, **H** toggles the HUD and **R** returns to the pier. |
| `./run --highroad` | Follow the forest road over the pass to town. **F1–F6** jump to the trailhead, shrine, mountain view, overlook, gate and street. **F7** shows the crags, **F9** the old oak **F10** the wet ruts, **F11** the western meadow and **F12** the rock face. **H** toggles the HUD. **R** returns to the trailhead. **M** opens the local map. Double-tap **Space** to fly. |
| `./run --town` | Walk into any house, climb the stairs and inspect the furnishings. Run `./run --town -- --city-seed 42` to change the layout. See [town generation and controls](city.md). |
| `./run --creative` | Press **P**, **7**, **Right**, **8**, **Right**, **9**, **P**. Aim at clear ground. Press **7** for a knight, **8** for a skeleton warrior or **9** for a skeletal mage. Aim at a fighter and press **T** to change armour. Double-tap Space to fly. [Creative guide](../notes/creative.md). |
| `./run --lake`, `./run --sea` | Walk forward from the bank into deep water. Use Shift to swim faster. Turn back to recover equipment. R resets the preview. |
| `./run --forest` | Start in a rocky forest clearing. Walk forward into dense oak, ash and birch. Press **R** to return. |
| `./run --duel` | Fight an armed sparring partner. Try a running cut, a turning sweep and a parry. Cast at the partner with **5** and **6** equipped. |
| `./run --wolves` | Start armed against two hostile wolves. |
| `./run --horses`, `./run --sheep`, `./run --cattle` | Inspect four different coats per scene. Try a fatal hit from either side or a lethal burn. Watch the knees, head and tail as the animal settles. |
| `./run --axe` | Chop the starting birch four times. Once it settles, stand a metre beside it and face across the log. Three chops split a long section. Two chops turn a short section into firewood. Collect with **G**. |

- **Camera and movement.** V toggles first person and orbit. Look down to see the body. Scroll or hold +/= and − to zoom in orbit. WASD or arrows move, Shift sprints, Caps Lock toggles walking, Ctrl/C toggles sneaking and Space jumps.
- **Frame rate.** Read FPS at the top right. **F8** switches between balanced and native 3D resolution. Native also uses full-resolution ambient occlusion and indirect lighting with higher-quality sun and lamp shadow filters. The HUD stays at window resolution. At 1920 × 1080, balanced renders the world at 1632 × 918. Below 2,073,600 output pixels both modes use native resolution. Start at native resolution with `./run --forest -- --native`.
- **Combat.** E toggles the sword and Q the axe in exploration. Left click attacks, right click guards, F parries and Alt dodges. Middle click locks on in encounters. R restarts test scenes.
- **Weapon kits.** In **I**, bind the shortsword and shield, battleaxe or bow to a number. Draw with that number. With a bow, hold left click until the crosshair turns gold for full power, release to shoot or right click to cancel. The quiver supplies unlimited arrows.
- **Third-person melee.** Press **X** for an overhead. Press **X** during contact or recovery from a light or running cut for a turning sweep. Attack while sprinting forward for the running cut or in the air for a plunge. Queue a left click or **X** in the second half of a dodge for a thrust or sweep.
- **Map.** Press M or click the minimap with the cursor released. Drag, WASD or arrows pan. Scroll or pinch over any location to zoom there. The **+** and **−** buttons zoom around the centre. **0** restores the initial view and **Home** centres the player. M or Esc closes.
- **Spellbook.** B opens six tabs. Select a spell and click a belt slot or press 1–9 or 0. Right-click a purple slot in the book or press Delete on the selected spell to clear its binding. Only then can an item take that slot. Crown is reserved for special cases.
- **Magic.** **5** equips Fireball on the left and **6** equips Ice Storm on the right. In the pack, left click or **J** and right click or **K** assign or clear either hand. During play the same mouse buttons cast. Ice Storm lands within 12 m. **E** or **1** returns to the sword.
- **Inventory.** I pauses and opens the pack. Drag to move, equip or bind items. Press 1–9 or 0 to assign the selected item while open or activate that shortcut during play. Right click or Enter uses an item. I or Esc closes the pack. G collects within 2.5 m.

## 1. Vision

- A 3D open-world fantasy RPG in Godot 4.8 with third-person and full-body first-person views. It is GDScript only, uses the Forward+ renderer and Jolt physics.
- Exploration should feel like Skyrim/Oblivion; the procedural biome world should be Valheim-like, but realistic rather than blocky.
- Visual target: it should look very good and realistic, but not hyperrealistic.
- **Characters must be lifelike, at Skyrim/Valheim level or better.** No stiff toy-like figures. The default player character sets the standard for every later character (`notes/character-standard.md`).
- **Consistency principle:** once a style is approved, later content must extend it rather than reinvent it. New biomes reuse the biome pipeline, and every model shares one art style (`notes/consistency.md`).

## 2. How the designer wants work done

- **Notes:** record every important decision or idea that won't be implemented immediately in `notes/` (one file per topic) and commit it. Mark superseded decisions instead of deleting them.
- **Commits:** small, logical commits with one concern each. End each message with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. Never push unless asked.
- **Orchestration:** delegate implementation and testing to subagents. Return corrections to the responsible subagent or a replacement. Give complete instructions and let agents work independently. The main agent coordinates, reviews and integrates the work.
- **Parallel agents:** run each agent in its own git worktree (`isolation: worktree`) on its own branch. Use `dev` as the base and merge target. The orchestrator reviews the report and available captures, merges with `--no-ff`, runs the headless import and tests, then removes completed worktrees after preserving any essential material.
- **Concurrency.** The user set `agents.max_concurrent_threads_per_session = 100` under `$CODEX_HOME/config.toml`. The local CLI accepted it. The latest session exposed 100 subagent slots plus the orchestrator. Check the effective limit in a new session before planning parallel work.
- **Claude agent model choice:**
  - Opus for novel or hard work: 3D modelling, rigging and animation, new core systems, visual-quality iteration, tricky debugging.
  - Sonnet for routine extensions of established frameworks (a new debuff, item or biome).
  - Haiku for trivial lookups.
- **Quality bar:** agents must self-review against reference images or photos, write an honest critique, and fix blockers before delivering. They must report remaining weaknesses honestly.
- **No disturbance to the user:**
  - Use headless Godot for routine tests. Hidden offscreen renders and benchmarks are pre-approved under [CLAUDE.md](../CLAUDE.md).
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
| Tests | `godot --headless --path . -s res://tests/run_tests.gd` (91 tests). |
| Godot MCP server | Configured in `.mcp.json` (optional). |

Options to weigh for future models are listed in `notes/modeling-tools.md`. BoneDry (rigging) was blocked by auto mode and would need approval to install. `blender-mcp` is deliberately not used, because it opens windows.

### Verification at handoff

The integrated feature runs passed 91 unit tests and 76 standalone checks, including timber in both camera modes. A clean checkout of `bde4da7` passed a headless import, the unit suite, swimming, water, map and spellbook checks. The final hydrology pass also ran on three seeds. Run individual checks with `godot --headless --path . --fixed-fps 60 -s res://tests/first_person.gd`, substituting the script name.

**Known warning.** The axe and timber tests each reported one leaked object at shutdown in otherwise passing runs. A verbose timber run identified a detached `Node3D`. Investigate cleanup in the grove scene and tests. The cause remains unconfirmed.

## 4. Implemented systems

| System | State | Key files / docs |
|---|---|---|
| **Terrain** | Infinite deterministic heightmap (`WorldGen`) with hills and rocky ridges. Quadtree LOD meshes to about 1.4 km, built on threads. Collision near the player. Splat shader blending grass, dirt and triplanar rock from Poly Haven CC0 textures. Approved by the designer. | `scripts/world/world_gen.gd`, `terrain_*.gd`, `world.gd` |
| **Water and travel** | Ocean shelves, lake basins, wet banks, wakes, wading and surface swimming. Both minimap and world map use seeded terrain. | [Environment](../notes/environment.md), `scripts/world/water_surface.gd`, `scripts/player/swim_motion.gd`, `scripts/ui/map/` |
| **Sky and lighting** | Twenty-minute solar cycle, stars, moon, clouds, four shadow cascades, AgX tonemapping, SSAO, glow and fog. | `scenes/world/world.tscn` |
| **Grass** | Clumped thin-blade patches modelled on Ghost of Tsushima, with mixed grass types, a natural palette, dry tips, wind and a push-away around the player. Density starts thinning at 24 m. Grass fades out at 120 m on Highroad and 142 m in the streamed world. | `grass_*.gd`, `notes/research-foliage-grass.md` |
| **Vegetation** | Procedural trees (oak, ash, birch, 2 spruce variants), 3 bushes, 6 flower species and 6 Sculta rocks. Scattered per 64 m chunk deterministically using MultiMeshes. Per-tree LOD cross-fade and distant billboards out to 700 m. Shared wind. The inside-out bark bug is fixed and covered by a test. | `tree_generator.gd`, `vegetation*.gd`, `assets/shaders/foliage*`/`bark*` |
| **Deciduous forest** | Seeded broadleaf canopy, irregular glades, rock groups, hazel thickets, ferns, sedges, brambles, plantain, wood sorrel and leaf litter. Same terrain and felling pipeline. | [Environment](../notes/environment.md), `tools/forest_map.gd`, `tools/forest_cover.gd` |
| **Player controller** | Camera-relative movement with walk, run (default), sprint (Shift), sneak toggle (Ctrl/C), Caps Lock walk toggle and jump. V switches between full-body first person and orbit. Use the mouse wheel to zoom in orbit. Tap or hold `+` or `=` to move closer and `-` to move back. Numpad `+` and `-` also work. AnimationTree. | `scripts/player/player.gd`, `player_animator.gd` |
| **Player model** | CC0 MakeHuman base body refined in Sculta, with continuous skin, humanoid skeleton (Godot `SkeletonProfileHumanoid` names) and baked skin weights and LODs. Strand-card hair, textured skin with pores and SSS, detailed eyes, relaxed expression. | `tools/sculta/player/`, `tools/player/bake_player.gd`, `scripts/player/README.md` |
| **Animations** | Procedural (IK-planned) clips: idle, walk, run, sprint, sneak idle and walk, turn left and right, jump, fall, land. Stride matches ground speed. To be replaced by mocap. | `tools/player/bake_animations.gd` |
| **Camera** | The eye camera hides the head and cloak while retaining the body and real weapon poses. Pitch changes the view. Contextual targeting still sets attack height. Committed swings limit free look. | [Player guide](../scripts/player/README.md) |
| **Combat** | Base HP and stamina pools of 1,000 each. Swept weapon contacts, guard, parry, dodge, directional footwork and AI sparring. Orbit adds movement-specific attacks, a rising return cut, directional reactions, contact feedback and an opponent that can sidestep or close distance. | [Combat](../notes/combat.md) |
| **Axe and timber** | Chops progressively notch a tree until it hinges and settles on terrain. Nearby obstacles do not redirect falls. Crosscutting creates physical sections and then collectable wood. | [Felling](../notes/felling.md) |
| **Inventory and foraging** | 24 stack slots, four armour slots and ten shortcuts. Consumables restore HP or stamina. All six flower species stack as Wildflower. Full packs leave pickups in place. Knight and rusted armour change appearance on players and fighters. The original four starter pieces still track equipment only. | [Inventory](../notes/inventory.md), [Foraging](../notes/foraging.md) |
| **Shared UI** | One player HUD owns the inventory and encounter displays. Reuse the surface, slot and vitals components for palette, layout, icons and fractional bars. Keep drawing out of gameplay scripts. | [UI conventions](../scripts/ui/README.md) |
| **Clothing visuals** | Separate appearance slots HELMET/CHEST/LEGS/FEET. A filled slot hides the body region beneath it. `GarmentDef` pipeline: garments generated around the base body, weights transferred, LODs built. Wind-driven spring cape and kinematic tunic panels with collision deflection. The default outfit pairs a belted blue herringbone wool tunic with a red wool cape. | `docs/clothing-pipeline.md`, `scripts/player/player_appearance.gd` |
| **Magic / class / stat / level framework** | Seven learned spells and two reusable starter items share the belt, hands, mana and cast rules. See [spellbook and Tier I](../notes/magic-system.md).<br>• Stats and modifiers that can be removed by source.<br>• Effects (instant, duration, infinite; stacking; tags).<br>• Seven chakra definitions.<br>• Elements, spell tiers, spells and classes.<br>• XP levelling with a chakra slot every 10 levels and player-chosen opening that costs XP.<br>• Access rules that return reasons.<br>• Framework save/load.<br>The player and sparring partner each have a `CharacterSheet`. | `docs/magic-and-classes.md`, `scripts/systems/`, `data/` |
| **Aptyne** | A robed Oreum caster in creative mode, with seeded face and pigment variation. Uses Fireball, Lightning Bolt, Spark Lance, Ice Storm and the exclusive Siphon. The original high-resolution study stays separate. | [Model and rebuild](../tools/blender/aptyne/README.md) |
| **Creative fighters** | Knights and skeleton warriors roll a melee kit at spawn. The two factions have separate archers. Skeletal mages have 600 HP and cast Fireball. The soldier joins the knights with a fixed shortsword, shield and four removable armour pieces. Use **P** to select any of the seven roles. | [Creative mode](../notes/creative.md), `scripts/characters/faction_fighter.gd` |
| **Caves and Oreic Dens** | Forest rock outcrops open into underground galleries. Occupied sites have a garrison and an alchemy lab. | [Oreic Dens](oreic-dens.md) |
| **Wildlife** | Horses, sheep and cattle graze in herds of 3–5 and scatter when attacked. Wolves hunt the player in packs of 2–3. Press R after defeat to restart the session. Use E to draw or sheathe the longsword and left click to strike. Ground stains last until area unload, sword stains last ten gameplay minutes after the last damaging hit. | `notes/horses.md`, `scripts/world/wildlife.gd` |
| **NPC falls** | Terrain-based articulated animal falls and a jointed Jolt sparring partner with a dropped sword. | [Combat](../notes/combat.md), `tools/animal_fall_sheet.gd` |
| **Fur and wounds** | Seeded coats and skinned hair on all four species. Horse and cattle fur now fades at 13–17 m. Each damaging hit on a blood-bearing, unarmoured target projects a cut or puncture onto the nearest posed surface. Wounds move with the skin until unload and can end at material seams. | [Coats](../notes/animal_groom.md), [Wounds](../notes/wounds.md) |
| **Dev tools** | Screenshot capture, world benchmark and shot scenes, player test and pose-capture scenes, measurement scripts. | `scenes/dev/`, `scripts/dev/`, `tools/` |

**Persistence.** Harvested flowers, tree cuts, log sections and collected wood survive chunk streaming within a scene. Reloading the scene resets the pack and these world changes. Wildlife respawns with fresh health when its chunk reloads. The character framework does not provide a complete world save.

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
  | Crown | Reserved for special cases |

- Elements are a separate aspect of magic, not tied to chakras. Their combination rules are undecided.
- Spells come in tiers. A class caps which tiers it can ever use. A tier also requires a character level.
- Levelling is XP-based. Every 10th level grants a chakra opening: the player chooses which chakra and pays XP for it.
- Classes may favour chakras; the exact form of that favour is open.
- Progression order must be logical, e.g. no divination before any attack magic.

### Classes — `notes/classes.md`

- The fixed classes are Wizard, Cleric, Warrior and Rogue. Their tier caps and favoured chakras are working proposals.
- Classes also carry non-magic traits. For example, warriors have more HP and rogues have a higher stealth-detection threshold. Stealth detection itself comes later.

### Combat — `notes/combat.md`

- The longsword, shortsword with shield and battleaxe have separate light chains, guard costs, movement and reach. The felling axe remains a tool for chopping timber. Third person adds the branches above. Physical attacks and blocks use stamina.
- Fireball, Ice Storm, Lightning Bolt and Spark Lance are playable alongside five other Tier I spells. Bows launch ballistic arrows that lodge in targets. Damage types exist, but armour interactions are undecided. The design target remains mobile Elden Ring-style combat.
- Weapon classes (shortsword, greataxe, …) come later, each working differently.
- A poise/posture hybrid has been proposed but not decided. The playable duel is in `scenes/dev/longsword_duel.tscn`.

### Characters — `notes/character-standard.md`

- Humans start from a CC0 base mesh. Animations will move to mocap retargeted onto our humanoid skeleton.
- Clothing must deform with the body with **no clipping in any pose**, and garments must look like real constructed clothing.
- The trousers and boots are approved.

### Environment — `notes/environment.md`

- Terrain and the wind feel are approved.
- Grass and leaves were reworked for realism.

## 6. Character and environment review

The clothing, facial shading and vegetation branches are merged locally. See `notes/character-standard.md` and `notes/environment.md` for current limitations. The cape now wraps over the shoulders and fastens at the front. Tunic panels follow the thighs. Waist clearance and panel lift need further work.

## 7. Known issues and next steps (see `notes/todo.md`)

1. **Performance (high priority):**
   - Compare the [forest route](../notes/performance.md#forest-route--2026-12-18) in balanced and native modes. The user reported large frame drops under the canopy. The target is 60 FPS at 1080p on an M5. The latest measurements are headless.
   - Check shadow softness and fades, ground cover and moving leaf edges at both resolutions. Record GPU time, draw calls and frame percentiles before further tuning.
   - Use C++ GDExtension only for generation hot paths, and only if profiling shows it causes hitches.
2. **Character polish:**
   - Review the latest beard density, hair sheen, skin tone and eye highlights in a close-up.
   - Review independent eye bindings and new 1536 px face detail in motion.
3. **Mocap animation pass:** retarget CMU or CC0 mocap onto the humanoid skeleton.
4. **Graphical playtest by the designer.** Check first-person comfort and clipping, combat feel and audio, UI readability at different resolutions, falling trees, fur transparency and wound visibility. Headless checks cover logic and projections only.
5. Review the nine spells in motion, especially hand glow in first person, channel interruption, Second Sight tracks in grass and sound levels. Movement now uses the sheet’s `move_speed` stat.
6. **World:**
   - Inspect translucent shorelines, swimmer wakes, hand and head clearance in both swim cameras, lake rims in hill country and the map on ultrawide displays.
   - Review tree billboard transitions at 82–94 m in woodland and 164–180 m in meadows.
   - Dirt patches look blotchy.
   - Rock faces read as slabs.
   - Check updated canopies and shrub brightness in motion.
7. **Consistency lock-in, once the designer approves the look:**
   - convert biomes to data (`BiomeDef`);
   - define a shared character base;
   - collect a Sculta library;
   - write a style guide with golden screenshots;
   - add a `style-v1` tag.
8. Open design questions are listed at the bottom of `notes/magic-system.md`.


### Highroad visual checks

Run `./run --highroad -- --survey` from a graphical session for a repeatable tour of all eleven stations. It saves HUD-free PNGs and a `frames.csv` log in a dated folder under `screenshots/highroad/` and exits. Each station settles for 45 frames, then logs the next 60 frames before screenshot readback. Compare at the same window size, VSync setting and render scale. F8 toggles native resolution during interactive play. The survey skips image output on a headless display.

To inspect the wildflowers in `./run --highroad`, jump to a station and look down along both verges.

| Station | Habitat | Plants to look for |
| --- | --- | --- |
| F1 | Shaded woodland | Wood anemone, wild ginger, maidenhair fern |
| F2 | Shrine walls and rocky banks | Wall pennywort, houseleek, harebell |
| F3 | Open saddle | Poppy, wild carrot, quaking grass |
| F10 | Damp bend | Marsh marigold, woodland horsetail, meadowsweet |

To check the map without a window, run `godot --headless --fixed-fps 60 -s res://tests/highroad.gd`. This checks wildflower habitats, clearance, ground contacts and material bindings, visits the stations and walks the road through the gate into the square.
