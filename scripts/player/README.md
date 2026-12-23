# Player character

| File | Purpose |
|---|---|
| `player.gd` / `scenes/player/player.tscn` | `CharacterBody3D` controller with eye and orbit cameras (layer 3, mask 1+2, origin at feet). |
| `player_animator.gd` | Builds/drives the `AnimationTree` (blend spaces, sneak/air blends, jump/land one-shots). |
| `player_appearance.gd` | Root script of the baked model; per-slot equipment visibility. |
| `player_rig.gd` | Humanoid skeleton definition (`SkeletonProfileHumanoid` bone names). |

## First-person view

Press **V** during gameplay to switch cameras. The eye camera sits inside the player capsule and looks down to 89 degrees. It excludes render layer 20 for the head, hair, helmet and cloak. The torso, legs and idle hands fade into view from 70 to 82 degrees down. Active grips and casting hands remain visible with matching sleeves drawn from the same skinned garment. Render layers 19, 18 and 17 separate the body, hands and eye-only sleeves. The original model casts shadows. In orbit mode the previous zoom is restored. Death returns the camera to orbit.

Turning steers the body while strafing. Pitch controls the view, while existing contextual targeting still selects attack height. The physical grip moves to the right of the sight line at rest and returns to the shared attack path before contact. A committed swing limits free look.

Check projection, movement, inventory pause and a locked sword hit with `godot --headless --fixed-fps 60 -s res://tests/first_person.gd`. Check felling and overhead crosscuts with `godot --headless --fixed-fps 60 -s res://tests/timber.gd -- --first-person`.

## Pipeline (regenerate, never hand-edit outputs)

0. Textures (only when their generators change; Blender runs headless, numpy only):
   `/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/player/gen_hair_textures.py`
   (hair strand atlas, skin detail normal), `... --python tools/blender/player/stubble.py`
   (projected stubble, regenerate after sculpt or beard changes) and
   `... --python tools/blender/player/pad_skin_texture.py`
   (edge-padded CC0 MakeHuman skin texture and a 1536 px portrait tile with procedural pigmentation, pores, creases and roughness in alpha). Sources: `assets/textures/player/SOURCES.md`.
1. `sh tools/sculta/player/build.sh` — `gen_player.py` loads the CC0 MakeHuman base mesh
   (`tools/sculta/player/base/`, see its `SOURCES.md`), applies morph targets (including the
   default facial expression), straightens the arms into the A-pose, relaxes the fingers,
   scales to 1.80 m and grows clothing from the skin; it writes OBJs to
   `tools/sculta/player/build/` (gitignored), `player_male.sculta`,
   `assets/models/player/player_joints.json` (joint centres for `PlayerRig`) and
   `player_skin_paint.txt` (skin paint). Sculta lofts the boots, adds the belt and exports the
   clothing to `assets/models/player/player_male.glb`. Everything that needs UVs bypasses
   Sculta (it drops UVs): `head_detail.py` and `hair_cards.py` write
   `assets/models/player/player_male_detail.glb` — the once-subdivided skin with its MakeHuman
   UVs, fitted MakeHuman eyes/eyebrow/eyelash proxies, a cornea shell, the hair cards and the
   beard (fur shells + cards).
   `python3 tools/sculta/player/measure.py` compares the body with the reference
   measurements in `tools/sculta/player/reference/MEASUREMENTS.md`.
2. `godot --headless --path . --script res://tools/player/bake_player.gd` — skeleton, skin
   weights, per-region meshes (with LODs) and materials → `assets/models/player/baked/`,
   `scenes/player/player_model.tscn`.
3. `godot --headless --path . --script res://tools/player/bake_animations.gd` — procedural
   clips → `assets/models/player/player_animations.res` (rerun whenever the rig changes).

Review poses with `scenes/dev/player_pose_capture.tscn` (`--unequip=chest,legs,feet` shows
the bare body, `--zoom=face` a facial close-up); in-world close-ups:
`res://scenes/dev/capture.tscn -- --player_cam=angle,distance,height`; drive the controller
with `scenes/dev/player_test.tscn -- --autotest`.

## Head, hair and skin materials

| Material | Shader | Notes |
|---|---|---|
| `skin` | `character_skin.gdshader` | MakeHuman photo skin (UVs), tint, paint (vertex colour; alpha = oiliness), tiling pore normal, SSS. |
| `eye` / `cornea` | `character_eye.gdshader` / `character_cornea.gdshader` | Iris texture + baked lid occlusion; additive reflection-only cornea. |
| `hair`, `beard`, `brow`, `lash` | `character_hair.gdshader` + `character_hair_fringe.gdshader` (next pass) | Alpha-tested cards plus a blended soft-edge pass; Kajiya-Kay style dual highlight along the strand tangent. |
| `beard_shell` | `character_beard.gdshader` | Fur shells; hairs cut from 3D cell noise at the rest-pose root. |

`LeftEye` and `RightEye` are children of `Head`. Each fitted globe and its cornea
are rigidly bound to the same pivot. Local +Y points along the neutral gaze.
Apply rotation relative to the bone rest basis. Locomotion clips leave both eyes
unkeyed. Regenerate the joint file with the head geometry when changing eye size.

Cards move rigidly with the skin weights at their root and are never decimated; their LODs
drop whole cards (strays first, the base layer never). A helmet hides the `Hair` region (scalp
cards); the beard, brows and lashes are part of `Head`.

## Skin and seams

The skin is one continuous surface from scalp to fingertips. The bake weights it by
bone-segment distance normalised by limb thickness, then splits it by triangle into the
`Head`, `Torso`, `Hands`, `Legs` and `Feet` regions; border vertices are duplicated with
identical position, normal, weights and colour, and Godot's LOD simplifier keeps region
borders locked, so region seams never open. Region borders sit under the clothing (collar,
sleeve cuff, belt, boot shaft). Clothing copies the nearest skin weights (hair, beard, brow and
lash cards copy the weights at their root);
the tunic skirt and belt split smoothly between the thighs.

## Body parts and equipment slots

The model is split into separate `MeshInstance3D` regions, all children of the one
`Skeleton3D` and all using the same `Skin` (bind poses keyed by bone name):

| Region node | Contents | Hidden when slot is filled |
|---|---|---|
| `Head` | head and neck skin, eyes, corneas, beard (shells + cards), brows, lashes | — |
| `Hair` | scalp hair cards | HELMET |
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

## Armed poses

For melee, set `Combatant.weapon_kind` and call `PlayerAnimator.equip_weapon(kind)` after setup.
The keys are `longsword`, `shortsword` (with shield) and `battleaxe`. Each uses
its own motion sampler and the matching timings under `data/combat/`.
Archers use `BowHands` and `BowPose` with a separate draw clock.

For melee physics, use
`update_combat(action, elapsed, local_velocity, grounded, delta, follow_up, opponent)` instead of
`update_state()`. Velocity is in model space (+Z forward). Sample
`blade_segment()` immediately afterwards for world-space blade base and tip.

`longsword_motion.gd` holds timed hilt and torso keys. `longsword_pose.gd`
interpolates them before solving the limbs, including during interruptions.
The physics clock drives armed poses directly. There is no second playback
clock or root translation. Regenerate the model and gripping hands with:

```sh
sculta eval --strict --scene --out assets/models/weapons/longsword.glb tools/sculta/weapons/longsword.sculta
godot --headless --path . --import
godot --headless --path . -s res://tools/player/bake_grip.gd
godot --headless --path . -s res://tests/longsword_motion.gd
godot --headless --path . -s res://tests/longsword_finish.gd
```

Keep the blade mesh named `Steel/blade` and its local transform at identity.
`longsword.gdshader` follows the Sculta profile in millimetres, with X across
the blade and Y towards the tip. Update `half_width` if the taper changes.
The inlay mask starts 96 mm above the right grip. Blood uses a separate overlay.

Rebake the grip after changing hand geometry. The standalone motion check
waits until the scene tree is live before exercising Skeleton3D.

## Individual human features

The default male model is the athletic C design. The loose waves follow
`tools/sculta/player/waves.py`. The brow, cheek, jaw and lip adjustments run
before fitting the hair and lashes. The eye pivots use the original proxy fit.
For A or B, load `res://data/characters/lean.tres` or
`res://data/characters/stocky.tres` and call `fit(model)` after the model enters
the tree. Duplicate a preset before editing its properties.

To review the dressed idle pose, run these commands from the project root.

```sh
godot --headless --fixed-fps 60 -s tools/player/human_study.gd
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/player/human_study.py -- angles lineup
```

The Cycles previews in `screenshots/humans/` use the posed game meshes with
approximate materials. The lineup runs A, B, C from left to right.

Human fighters fit their profile on entering the scene. The fighter seed
determines appearance independently of weapons and armour. Fixed sparring
partners use their scene path. Prisoners use their appearance seed and
adjust the build and complexion. The inspection panel reuses the sculpted
head and materials and fits the eye and shoulder positions before posing its own rig.

`HumanFeatures.controls()` returns an ordered dictionary keyed by the saved
resource properties. Each entry provides a group, label, type and default.
Sliders include minimum, maximum and step, and beard options map IDs to
labels. The 18 shape sliders cover the jaw, chin, cheeks, brows, eye spacing
and height, nose and mouth. Wrinkles and freckles use a shared mask. Skin,
hair and iris colours and beard style complete the 24 facial controls.
The five build sliders adjust the arms, legs, chest, shoulders and waist.
The body selector switches between male and female bases. Female profiles
use the tied-back hairstyle and disable beard geometry and stubble.
`HumanFeatures.for_npc(seed_value)` gives each body type equal probability
from a separate roll. `from_seed(seed_value)` keeps the original male default.
Use `from_seed(seed_value, HumanFeatures.BodyType.FEMALE)` for a specific
female character or load `res://data/characters/female.tres` for the preset.

Use a new profile or duplicate the fitted profile for a designer preview.
Apply the edits when the model is ready. Save the resource with
`ResourceSaver` to preserve the exact settings.

```gdscript
var profile := HumanFeatures.from_seed(231)
profile.set_control("eye_spacing", 0.35)
profile.set_control("freckles", 0.6)
profile.set_control("beard", HumanFeatures.Beard.SHORT)
profile.fit(model)
```

Each fit starts from the baked head. Positions are computed in millimetres
relative to the 1.80 m human. Eyelids and lashes move with each eye pivot.
Shoulder sockets move inward and down on the female rig. Upper and lower
arm lengths, wrist and boot seams, and collision shapes stay fixed. Bone
skin scales carry the build through to skinned equipment. The model keeps its own editable
`model.features` so changing a preset on one actor leaves others untouched.

To compare two knights, soldiers and archers with their helmets removed,
export the fitted meshes and render the studio sheet in `screenshots/humans/npcs.png`.

```sh
godot --headless --fixed-fps 60 -s tools/player/human_study.gd -- npcs
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/player/human_study.py -- npcs
```

After rebaking the player or changing proportion ranges, run
`godot --headless -s res://tests/human_features.gd`. Check the nose, cheeks
and jaw against open helmets in a rendered build.

## Female model and garment fit

Rebuild after changes to the body, the tunic or the cape. The female bake
reuses the existing player materials, rig, hand and foot meshes and the
garment bindings. Rebuild those shared assets first if they have changed.

```sh
sh tools/sculta/player/build.sh --female
godot --headless --path . -s res://tools/player/bake_player.gd -- --female
godot --headless --fixed-fps 60 -s tools/player/human_study.gd -- women
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/player/human_study.py -- women women_fit
```

`female_base.py` registers the CC0 female morphs to the shared 1.80 m
skeleton. `female_hair.py` builds the swept hair and coiled bun.
`gen_female.py` creates the fitted linen layers and boots in Sculta and
writes the UV mesh through the same pipeline as the male model.
Intermediate files stay in `assets/models/player/.build/`.
`fit_female_garments.gd` reshapes the tunic, belt and cape once during the
bake. The meshes in `assets/models/player/baked/female/` use the existing
garment physics. The preview sheets are `screenshots/humans/women.png`
and `screenshots/humans/women_fit.png`.
