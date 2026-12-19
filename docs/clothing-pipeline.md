# Clothing pipeline

Garments are generated from source, baked into a `GarmentDef` resource and equipped on any
character that uses the `PlayerRig` skeleton. Never hand-edit the outputs in
`assets/models/clothing/`; change the generator or `garment.json` and rebuild.

```
sh tools/clothing/build.sh <id>          # e.g. leather_tunic, wool_cape
```

| Step | Tool | Output |
|---|---|---|
| 1. Fit and model | `tools/sculta/clothing/<id>/gen_<id>.py` (Python, uses `garmentlib.py`) | `build/*.obj`, `build/attributes.json`, `build/rig.json`, `<id>.sculta` |
| 1b. Drape (optional) | `tools/blender/clothing/drape.py`, Blender headless | `build/<name>_drape_out.obj` |
| 2. Assemble | Sculta (`<id>.sculta`: loads the OBJs, smooths, models hardware) | `build/<id>.glb` |
| 3. Bake | `tools/clothing/bake_garment.gd` | `assets/models/clothing/<id>/{<id>.tres, <id>_mesh.res, <id>_skin.tres, mat_*.tres}` |
| 4. Equip | `PlayerAppearance.equip_garment()` / `GarmentEquipper` | mesh, extra bones and spring physics on the skeleton |

The bake reads the baked player body (`assets/models/player/baked/`), so rebuild garments
after `tools/player/bake_player.gd` changes the body or its weights.

## 1. Generator (`gen_<id>.py`)

Garments are fitted to the same CC0 MakeHuman body as the player (`gl.Body()` wraps
`gen_player.build_base()`; Sculta space: metres, Z up, facing -Y, character left = +X).

- **Shells** come from skin patches: `clothing.select_patch` + `clothing.grow` (offset and
  relax), then cut with fields (neckline, armhole, hem) and given seams.
- **`gl.Piece`** holds positions, faces, a material and per-vertex data: `edge` (distance to
  the open border, for binding and edge stitching), `seam` (distance to sewn seams),
  `color` (AO, wear, dye tint) and `rig` (explicit bone weights). `gl.compute_edges`,
  `gl.compute_seams` and `gl.compute_shading` fill them; `gl.add_hem` turns the border
  under so edges have thickness.
- **Hardware** (buckles, rivets, clasps, chain links) is written as Sculta primitives;
  `gl.frame_rotation(normal, tangent)` converts a surface frame into Sculta's extrinsic
  XYZ `rot()`.
- **`gl.Garment`** collects pieces, extra bones (`add_bone`), spring `chains`, body
  `colliders` and `layer_colliders`, then `write()`s the OBJs, `attributes.json` and
  `rig.json` and `export()`s through Sculta (with a preview render in
  `screenshots/player/sculta_<id>.png`).

Sculta drops OBJ UVs, so per-vertex data travels in `attributes.json`, keyed by quantised
position (5000 per metre). Keep attributed vertices unique in position.

## 1b. Blender drape

For cloth whose rest shape matters (the cape), `gl.drape(name, folder, positions, faces,
pins, collider, settings)` writes the grid, pin list, collider mesh and settings to `build/`,
then runs

```
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
    --python tools/blender/clothing/drape.py -- <cloth.obj> <pins.txt> <collider.obj> <out.obj> <settings.json>
```

`drape.py` runs a cloth simulation (pinned vertex group, self collision, collider grown
from `grow_scale` to full size over `grow_frames` so the cloth starts outside it), and
writes the final frame with vertex order preserved; it prints `GARMENT_OK`. Settings
(mass, tension, bending, air damping, collision distance, frames) are passed per garment.
Blender is only used headless and only on files the generator wrote.

## 2. `garment.json`

```json
{
  "id": "wool_cape", "slot": "CLOAK", "hidden_regions": [], "layer": 3, "wind_response": 1.0,
  "materials": {
    "wool": {"shader": "cloth", "textures": "wool", "params": {"albedo": [0.3, 0.09, 0.07], ...}},
    "bronze": {"shader": "solid", "params": {...}}
  }
}
```

- `slot`: a `PlayerAppearance.Slot` name. `hidden_regions`: body regions hidden while worn
  (in addition to the slot's own).
- `layer`: stacking order (body 0, tunic 1, cape 3). Chains of a garment also collide with
  the `layer_colliders` of every worn garment on a lower layer.
- `wind_response`: scales the wind force on the garment's chains.
- `materials`: keyed by Sculta material name. `shader` is `cloth` (double-sided,
  `garment_cloth.gdshader`), `woven` (patterned cloth) or `solid` (`garment_solid.gdshader`); `textures` is a prefix in
  `assets/textures/clothing/` (`<prefix>_albedo.jpg`, `_normal.png`, `_roughness.jpg`);
  `params` are shader uniforms (`assets/shaders/garment.gdshaderinc`).

The default tunic retains its `leather_tunic` equipment ID. Its `woven` material uses
`weave` for the colour atlas in addition to the wool PBR maps. UV.x measures metres
inward from the embroidery edge and UV.y measures metres along it. The atlas
covers 768 × 192 mm. Regenerate it with headless Blender and
`tools/blender/clothing/tunic_weave.py` before reimporting and baking.

## 3. Bake (`bake_garment.gd`)

- **Weights**: explicit weights from `attributes.json` (garment bones, rigid hardware) are
  kept; the remainder is filled from the 8 nearest body skin vertices, blended by inverse
  squared distance, limited to 4 influences. Hardware pieces without attributes copy the
  weights of the nearest attributed vertex, so they move rigidly with the leather.
- **Skin**: bind poses by bone name, from the body skin plus the garment's added bones.
- **Vertex channels** (read by the garment shaders):
  UV = (edge distance, along edge), UV2 = (seam distance, along seam),
  COLOR = (AO, wear, dye tint, spare), CUSTOM0 = rest position, CUSTOM1 = rest normal.
- **Materials**: CC0 maps are applied triplanar in rest space (so they don't swim when the
  mesh deforms); binding, saddle stitching, seam creases, wear and grime are procedural.
- **LODs**: `ImporterMesh.generate_lods`.
- **Colliders** are authored in model space (`centre`, `axis`) and converted to the bone's
  rest space.

## 4. GarmentDef and equipping

`scripts/equipment/`:

| File | Purpose |
|---|---|
| `garment_def.gd` | Resource: slot, mesh, skin, hidden regions, layer, added bones (names, parents, rests), chains, colliders, layer colliders, wind response. |
| `garment_chain.gd` | Defines a spring or kinematic chain, its colliders and optional surface samples. |
| `garment_collider.gd` | Sphere (height 0) or capsule on a bone. |
| `garment_equipper.gd` | Adds the skinned mesh, bones and applicable simulation nodes. Refreshes layer colliders. |
| `garment_deflector.gd` | Swings sampled panels away from colliders after the spring step. Kinematic panels can follow thigh rotation. |
| `garment_physics.gd` | `SpringBoneSimulator3D` subclass: builds chains and collisions, feeds wind and the character's motion as `external_force`. |
| `garment_wind.gd` | World wind (`direction`, `strength`, `speed`), same gust formula as the foliage shader; `GarmentWind.set_wind()` changes both. |

`PlayerAppearance.DEFAULT_GARMENTS` lists the garments equipped on spawn;
`equip_garment(load("res://assets/models/clothing/<id>/<id>.tres"))` equips one at runtime.
Bone names and hierarchy of the body skeleton are never changed; garments only add bones.

### Why spring bones

Godot's `SpringBoneSimulator3D` (VRM-style chains) is cheap, frame-rate independent,
interpolated, and supports capsule/sphere colliders on bones. `SoftBody3D` (Jolt) was
rejected: no render interpolation, wind needs an `Area3D`, and it is unstable against
animated colliders. A GDScript cloth solver is too slow. Cloth detail comes from the
Blender drape (rest shape) and the shader; the chains add the large motion.

Joints collide, segments between joints do not: keep colliders generous, give the cape an
air gap over the tunic (`STAND_OFF` in `gen_wool_cape.py`), and add an envelope collider
for stiff parts of lower layers (the cape's `skirt` capsule around the tunic's tabs).

## Adding a garment

1. Create `tools/sculta/clothing/<id>/gen_<id>.py` (copy the closest existing one) and
   `garment.json`.
2. `sh tools/clothing/build.sh <id>`; check `screenshots/player/sculta_<id>.png`.
3. Equip it with `DEFAULT_GARMENTS` or `equip_garment`. Run the headless penetration check.

   ```sh
   godot --headless --path . --fixed-fps 60 -s res://tools/clothing/check_clipping.gd -- --scenarios=sneak_idle,sneak_walk
   ```

   Omit the scenario filter for the full set. Check the reported surface pairs and sample counts alongside maximum penetration. Sampled checks can miss gaps between panels and excessive lift.

   For manual visual review only, the following command opens a window and can take focus. Agents should use existing captures.

   ```
   perl -e 'alarm 300; exec @ARGV' godot --path . --position -20000,-20000 --fixed-fps 60 \
       res://scenes/dev/garment_review.tscn -- --shots --out=$PWD/screenshots/player/<dir>/<prefix>
   ```
   Options: `--only=idle,walk,run,sprint,sneak,stop,jump,turn,gameplay`, `--wind=<strength>`,
   `--unequip=chest,cloak`, `--nophysics`, `--nolod`, `--bench` (frame times with and without
   the garments). Test at `--fixed-fps 20` and `144` too. `tools/clothing/contact_sheet.gd`
   tiles shots into one image.
4. Record any new texture in `assets/textures/clothing/SOURCES.md` (CC0 only).
