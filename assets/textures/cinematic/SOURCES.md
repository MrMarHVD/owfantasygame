# Inventory and spell portraits

Each PNG uses its item ID from `scripts/inventory/item_catalog.gd`. Except for the Tiamat adaptation below, the portraits are original project artwork released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/). The human figures use [CC0 MakeHuman textures](../player/SOURCES.md). The mage’s embroidery uses [the project’s celestial chart](../clothing/SOURCES.md).

## Render recipes

The model portraits use Blender 5.3 Cycles with transparent film and AgX. Frame the visible silhouette in the image and leave clear pixels at the edges. The lighting and material approximations are specific to the inventory.

| PNG stems | Source and composition |
|---|---|
| `battleaxe` | `assets/models/weapons/battleaxe.glb` with the [shrike inlay](../weapons/battleaxe/SOURCES.md). Render the full haft and blade face on, then rotate 58° clockwise. |
| `shortsword` | `assets/models/weapons/{shield,shortsword}.glb`. Point the camera from (−0.19, −2.1, 0.38) at the heater shield. Angle the sword 0.92 radians across the leather field. |
| `knight_*`, `spawn_knight`, `spawn_knight_archer` | Export the idle armour with `tools/player/knight_study.gd` and the longsword and bow poses with `tools/player/weapon_sheet.gd`. See [knight portraits](../../../tools/blender/cinematic_gear/knight.py) for the commands and studio. |
| `rust_*`, `mage_*`, `soldier_*` | The corresponding four pieces from each set in `assets/models/clothing/`. Export with the mesh writer in `tools/player/fighter_sheet.gd`, then isolate one piece at a time with the materials and field lighting from `tools/blender/player/weapon_sheet.py`. Use rest poses for the mage and rust sets, idle for the soldier. |
| `spawn_soldier`, `spawn_skeleton`, `spawn_skeleton_archer` | Poses from `tools/player/weapon_sheet.gd`. Render soldier_armed, battleaxe and skeleton_archer with the field studio, floor hidden, at yaw −28°, −57° and 68° respectively. |
| `spawn_mage` | `tools/player/fighter_sheet.gd -- --mage 0.57`. Use the field studio at −22° with the palm flame from `tools/blender/player/fighter_sheet.py`. |
| `spawn_aptyne` | Assemble the vestments over `assets/models/characters/aptyne_game.glb` as in `tools/blender/aptyne/robe.py`. Hide the studio cove and render from (1.15, −5.35, 1.42). |
| `spawn_ocopton` | Render the [Ocopton study](../../../tools/blender/ocopton/README.md) with [its inventory studio](../../../tools/blender/cinematic_gear/ocopton.py) for the three-quarter view. |
| `spawn_tiamat` | In-engine [portrait renderer](../../../tools/tiamat_portrait.gd) using the [five-headed model](../../../tools/blender/tiamat/README.md) adapted from the supplied illustration. The CC0 statement above excludes this character. |
| `spawn_dragon` | `assets/models/characters/red_dragon.glb` at the midpoint of the air_breath clip. Use the dragon studio’s sunset lights and a three-quarter view along (1, −0.94, 0.29) from the subject. |
| `spawn_villager`, `villager_tunic` | Export the seeded human and equipped work tunic with `tools/player/human_study.gd -- villagers`. Render the clothed figure and the isolated garment with [the villager portrait script](../../../tools/blender/cinematic_gear/villager.py). |
| `longsword`, `bow`, `axe`, `helm`, `cuirass`, `greaves`, `boots`, `apple`, `tonic`, `hide`, `wood`, `oatcake`, `bandage`, `flower`, `oreic_keys` | The game’s weapon models and original studio props in [cinematic gear](../../../tools/blender/cinematic_gear/render.py). |
| `fireball`, `ice_storm`, `brace`, `mend`, `spark_lance`, `lightning_bolt`, `explosion`, `rally`, `hush`, `second_sight` | Procedural Canvas artwork. Open the [spell renderer](../../../tools/cinematic/spell_portraits.html), select a spell and choose **Save PNG**. Keep the full transparent square to preserve the size and position of the aura. |
