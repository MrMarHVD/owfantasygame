# Player character

| File | Purpose |
|---|---|
| `player.gd` / `scenes/player/player.tscn` | `CharacterBody3D` controller + orbit camera (layer 3, mask 1+2, origin at feet). |
| `player_animator.gd` | Builds/drives the `AnimationTree` (blend spaces, sneak/air blends, jump/land one-shots). |
| `player_appearance.gd` | Root script of the baked model; per-slot equipment visibility. |
| `player_rig.gd` | Humanoid skeleton definition (`SkeletonProfileHumanoid` bone names). |

## Pipeline (regenerate, never hand-edit outputs)

1. `sh tools/sculta/player/build.sh` — `gen_player.py` loads the CC0 MakeHuman base mesh
   (`tools/sculta/player/base/`, see its `SOURCES.md`), applies morph targets, straightens
   the arms into the A-pose, relaxes the fingers, scales to 1.80 m and grows clothing, hair
   and beard from the skin; it writes OBJs to `tools/sculta/player/build/` (gitignored),
   `player_male.sculta`, `assets/models/player/player_joints.json` (joint centres for
   `PlayerRig`) and `player_skin_paint.txt` (skin colour). Sculta subdivides the skin,
   lofts the boots, adds belt and eyes and exports `assets/models/player/player_male.glb`.
   `python3 tools/sculta/player/measure.py` compares the body with the reference
   measurements in `tools/sculta/player/reference/MEASUREMENTS.md`.
2. `godot --headless --path . --script res://tools/player/bake_player.gd` — skeleton, skin
   weights, per-region meshes (with LODs) and materials → `assets/models/player/baked/`,
   `scenes/player/player_model.tscn`.
3. `godot --headless --path . --script res://tools/player/bake_animations.gd` — procedural
   clips → `assets/models/player/player_animations.res` (rerun whenever the rig changes).

Review poses with `scenes/dev/player_pose_capture.tscn` (`--unequip=chest,legs,feet` shows
the bare body); drive the controller with `scenes/dev/player_test.tscn -- --autotest`.

## Skin and seams

The skin is one continuous surface from scalp to fingertips. The bake weights it by
bone-segment distance normalised by limb thickness, then splits it by triangle into the
`Head`, `Torso`, `Hands`, `Legs` and `Feet` regions; border vertices are duplicated with
identical position, normal, weights and colour, and Godot's LOD simplifier keeps region
borders locked, so region seams never open. Region borders sit under the clothing (collar,
sleeve cuff, belt, boot shaft). Clothing, hair and beard copy the nearest skin weights;
the tunic skirt and belt split smoothly between the thighs.

## Body parts and equipment slots

The model is split into separate `MeshInstance3D` regions, all children of the one
`Skeleton3D` and all using the same `Skin` (bind poses keyed by bone name):

| Region node | Contents | Hidden when slot is filled |
|---|---|---|
| `Head` | head and neck skin, eyes, beard, brows | — |
| `Hair` | hair cap | HELMET |
| `Torso` | bare torso + arms to the forearm | CHEST |
| `Hands` | hands from under the sleeve cuff | — (future: gloves slot) |
| `Legs` | bare legs + underwear | LEGS |
| `Feet` | bare feet | FEET |
| `ChestCloth` | default linen tunic + skirt (CHEST item) | — |
| `LegsCloth` | default wool trousers + belt (LEGS item) | — |
| `FeetCloth` | default leather boots (FEET item) | — |

In Sculta the parts are named `<region>__<piece>` (e.g. `chest_cloth__tunic`); the bake
groups them by prefix, except `skin__body`, which it splits as described above. `PlayerAppearance.equip(slot, mesh_instance)` swaps an item
in (it is parented to the skeleton and given the body skin) and hides the body region
underneath; `unequip(slot)` reveals the bare body. Any item mesh skinned against the
`PlayerRig` bone names works on any character using this skeleton, which is what lets
"any character wear any item". Items for new slots only need a new entry in
`BODY_HIDDEN_BY_SLOT`.

Garments (`GarmentDef`, e.g. the default leather tunic on CHEST and wool cape on CLOAK) are
equipped with `equip_garment(def)`; they add their own bones and spring-bone physics. The
defaults are listed in `DEFAULT_GARMENTS`. See `docs/clothing-pipeline.md`.

## Animation conventions

Locomotion clips (`walk`, `run`, `sprint`, `sneak_walk`) are 1 s long and contain exactly
one gait cycle (left heel strike at 0, right at 0.5); metadata `stride_length` is metres per
cycle. `PlayerAnimator` plays them at `ground_speed / stride_length`, so feet don't slide
and the synced blend space keeps clips phase-aligned. Other clips: `idle`, `sneak_idle`
(6 s loops), `turn_left`/`turn_right` (stepping in place, used when turning while slow),
`jump_start`, `fall` (loop), `land`.
