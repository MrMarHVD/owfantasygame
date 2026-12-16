# Player character

| File | Purpose |
|---|---|
| `player.gd` / `scenes/player/player.tscn` | `CharacterBody3D` controller + orbit camera (layer 3, mask 1+2, origin at feet). |
| `player_animator.gd` | Builds/drives the `AnimationTree` (blend spaces, sneak/air blends, jump/land one-shots). |
| `player_appearance.gd` | Root script of the baked model; per-slot equipment visibility. |
| `player_rig.gd` | Humanoid skeleton definition (`SkeletonProfileHumanoid` bone names). |

## Pipeline (regenerate, never hand-edit outputs)

1. `sh tools/sculta/player/build.sh` — `gen_player.py` writes `player_male.sculta`, Sculta exports `assets/models/player/player_male.glb`.
2. `godot --headless --path . --script res://tools/player/bake_player.gd` — skeleton, skin weights, per-region meshes (with LODs) and materials → `assets/models/player/baked/`, `scenes/player/player_model.tscn`.
3. `godot --headless --path . --script res://tools/player/bake_animations.gd` — procedural clips → `assets/models/player/player_animations.res`.

Review poses with `scenes/dev/player_pose_capture.tscn`; drive the controller with `scenes/dev/player_test.tscn -- --autotest`.

## Body parts and equipment slots

The model is split into separate `MeshInstance3D` regions, all children of the one
`Skeleton3D` and all using the same `Skin` (bind poses keyed by bone name):

| Region node | Contents | Hidden when slot is filled |
|---|---|---|
| `Head` | face, ears, eyelids, eyes, beard, brows | — |
| `Hair` | hair cap | HELMET |
| `Torso` | bare torso + arms | CHEST |
| `Hands` | hands | — (future: gloves slot) |
| `Legs` | bare legs + underwear | LEGS |
| `Feet` | bare feet | FEET |
| `ChestCloth` | default linen tunic (CHEST item) | — |
| `LegsCloth` | default wool trousers + belt (LEGS item) | — |
| `FeetCloth` | default leather boots (FEET item) | — |

In Sculta the parts are named `<region>__<piece>` (e.g. `chest_cloth__sleeve_l`); the
bake groups them by prefix. `PlayerAppearance.equip(slot, mesh_instance)` swaps an item
in (it is parented to the skeleton and given the body skin) and hides the body region
underneath; `unequip(slot)` reveals the bare body. Any item mesh skinned against the
`PlayerRig` bone names works on any character using this skeleton, which is what lets
"any character wear any item". Items for new slots only need a new entry in
`BODY_HIDDEN_BY_SLOT`.

## Animation conventions

Locomotion clips (`walk`, `run`, `sprint`, `sneak_walk`) are 1 s long and contain exactly
one gait cycle (left heel strike at 0, right at 0.5); metadata `stride_length` is metres per
cycle. `PlayerAnimator` plays them at `ground_speed / stride_length`, so feet don't slide
and the synced blend space keeps clips phase-aligned. Other clips: `idle`, `sneak_idle`
(6 s loops), `turn_left`/`turn_right` (stepping in place, used when turning while slow),
`jump_start`, `fall` (loop), `land`.
