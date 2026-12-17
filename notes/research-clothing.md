# Research: clothing (leather tunic + wind cape)

## 1. CC0 clothing assets
- MakeHuman asset packs list a licence per pack ([index](https://static.makehumancommunity.org/assets/assetpacks.html)). CC0: Shirts 01, Pants 01, Skirts 01, Dress 01, Suits 01/02 (fantasy), Shoes 01, Gloves 01, Hats 01/02, plus the system assets. CC-BY (needs attribution, so avoid): Shirts 02/03 (tunics), Pants 02/03, Skirts 02, Suits 03, Shoes 02/03.
- MakeHuman itself bundles only CC0 assets. User-contributed repos mix CC0 and CC-BY ([FAQ](https://static.makehumancommunity.org/oldsite/faq/what_do_i_need_to_do_when_i_use_a_ccby_asset.html), [licence](https://static.makehumancommunity.org/about/license.html)). MPFB code is GPL, but its assets keep their own licences ([CG Channel](https://www.cgchannel.com/2025/03/check-out-open-source-blender-character-generation-plugin-mpfb-2)).
- MHCLO clothes are fitted to the base mesh through per-vertex reference triangles. That fitting method also suits procedural garments: generate against the MakeHuman base and store body-relative offsets.
- No good CC0 leather-tunic base mesh exists. CC0 Shirts 01 / Suits 02 are only useful as topology and fit references, so generate our own garment.

## 2. Marvelous Designer workflow, done procedurally
- [GarmentCode / pygarment](https://github.com/maria-korosteleva/GarmentCode) ([paper](https://arxiv.org/abs/2306.03642)) builds parametric sewing patterns in Python (panels, stitches, body-parameter fitting). Check its licence before using any code. Its ideas are enough: panels + seams + body measurements.
- Practical approximation without a cloth solver:
  - Shell: offset the body surface along its normals by layer thickness (linen 2 mm < tunic 4-6 mm < belt/cape). Cut panels out of the shell in body UV space.
  - Ease: inflate by a per-region amount (tight at shoulders and waist, loose below the belt).
  - Folds: gravity drape below the belt, plus sine/noise pleats aligned with gravity at the waist cinch. Add compression folds at the elbow and armpit, where the shell is shortened. Folds stay in geometry/normal maps; only the cape moves.
  - Hem and seams: thicken edges into a rolled binding. Put seam lines on UV borders so the shader can place stitching.
- Optional bake: drape once offline with Blender cloth on the MakeHuman body, then keep the result as the rest shape.

## 3. Godot cape approaches
- **SpringBoneSimulator3D** (4.4+): VRM-style chains with per-joint radius, stiffness, drag, gravity and `external_force` ("useful for wind"). Colliders are `SpringBoneCollisionCapsule3D`/`Sphere`/`Plane`, attached per chain or as all child collisions. The `inside` flag keeps joints inside a capsule ([class](https://docs.godotengine.org/en/latest/classes/class_springbonesimulator3d.html), [capsule](https://docs.godotengine.org/pt-br/4.x/classes/class_springbonecollisioncapsule3d.html)).
  - Limits: only bone-chain colliders, no world collision without workarounds ([forum](https://forum.godotengine.org/t/springbonecollision-and-its-limitations/139431)). Chains don't constrain each other sideways, so the cape can "comb" apart into strips.
  - Mitigation: 5-7 chains across the cape, larger joint radius, and skin weights blended across neighbouring chains.
- **VRM skirt practice** ([VirtualCast guide](https://wiki.virtualcast.jp/wiki/en/vrm/setting/spring)):
  - Colliders go on the hips and upper legs. Use large thigh capsules, since oversized colliders are the standard fix for skirt penetration (cf. the VRMSkirtTool and AutoVRMColliderGroup tools).
  - One chain per skirt tab.
- **SoftBody3D** ([4.8 docs](https://docs.godotengine.org/en/4.8/tutorials/physics/soft_body.html)): Jolt is recommended (default since 4.6). You pin vertices to a `BoneAttachment3D`. There is no physics interpolation (so it jitters at high fps unless you raise the tick rate), it needs precision >5, and it gets wind only from Area3D. That is too costly and unstable for a hero cape.
- Paid examples: [Bone Cloth (Godot store)](https://store.godotengine.org/asset/pulppixel/bone-cloth/). Bone-driven cloth is the common community answer.

## 4. Production takeaways
- Ubisoft (AC Unity / FC4), Vaisse: a performance postmortem, C++ to compute shaders, >10x faster ([GDC](https://www.gdcvault.com/play/1022350/contactUs)). Studios simulate only the big elements, like capes ([80.lv](https://80.lv/articles/cloth-simulation-for-games-difficulties-and-current-solutions)).
- Ghost of Tsushima wind: volume over accuracy, one global wind field shared by grass, trees and cloth ([GDC](https://gdcvault.com/play/1027350/Blowing-from-the-West-Simulating), [summary](https://gamedeveloper.com/design/using-vorticles-to-simulate-wind-in-i-ghost-of-tsushima-i-)). God of War also used wind motors and receivers shared across systems ([GDC](https://gdcvault.com/play/1025972/Wind-Simulation-in-God-of), [80.lv](https://80.lv/articles/santa-monica-studio-showed-how-interactive-wind-and-vegetation-were-made-for-god-of-war)).
- Uncharted 4 jackets used authored deformation (blendshapes), not real-time cloth ([Kotaku](https://kotaku.com/why-video-game-characters-almost-never-remove-their-clo-1828182196)). Fake what doesn't need simulating.
- PBD ([Müller et al. 2006](https://matthias-research.github.io/pages/publications/posBasedDyn.pdf)) and Long Range Attachments ([Kim, Chentanez, Müller 2012](https://matthias-research.github.io/pages/publications/sca2012cloth.pdf)): one-sided max-distance constraints from the pin points stop stretching without killing wrinkles. Spring-bone chain length gives this for free.
- Max distance per vertex from the skinned pose: Unity SkinnedCloth's `maxDistance` ([docs](https://docs.unity3d.com/462/Documentation/Manual/class-SkinnedCloth.html)). Paint 0 at the shoulders, rising toward the hem.
- Common patterns:
  - A low-res sim (bones/particles) drives a high-res render mesh.
  - Capsule colliders on the torso, upper arms and thighs.
  - Wind = base direction + low-frequency gust noise + per-chain phase offset.
  - Scale inertia from character velocity (cap it so sprinting doesn't whip the cape). Reset/teleport handling.
  - Distance LOD: freeze or skip sim ticks far away.

## 5. Leather tunic realism cues
- References: Skyrim leather armour ([UESP](https://en.uesp.net/wiki/Skyrim:Leather_Armor)), an overlapping strap-and-panel build. Witcher 3 and KCD layer a linen shirt, gambeson/jerkin, belt and pouches. Historical: [jerkin](https://en.wikipedia.org/wiki/Jerkin_(garment)), [doublet](https://en.wikipedia.org/wiki/Doublet_(clothing)), [gambeson](https://en.wikipedia.org/wiki/Gambeson).
- Details that sell it:
  - Visible thickness (3-5 mm) at every edge, with folded or bound edges.
  - Saddle stitching inset 3-5 mm from the edge, plus double rows on structural seams.
  - Rivets and burrs at stress points (strap ends, buckle tabs).
  - Layered panels: shoulder yoke over the chest panel. Split skirt tabs (4-6) overlapping slightly, each with a stitched border.
  - Lacing at the side or front. A belt that pinches the waist and creates folds above and below.
  - Wear: darkened, burnished edges and creases. Lighter scuffs on convex areas. Colour variation between panels from different hides.
  - A linen undershirt visible at the collar and cuffs, which grounds the layering.

## 6. CC0 textures
- Poly Haven (all CC0): [leather_red_03](https://polyhaven.com/a/leather_red_03), [leather_white](https://polyhaven.com/a/leather_white) (tint it brown). [Vaults](https://polyhaven.com/vaults) Rough Linen and Poly Wool Herringbone (fabric vault, publicly released 2025-09-05; used here).
- [ambientCG](https://ambientcg.com) (CC0, commercial use OK): the Leather0xx and Fabric0xx series. Pick a grainy brown leather and a coarse wool/fabric weave.
- Use 1K-2K detail maps tiled under procedural colour/wear masks. Don't use unique 4K bakes.

## Decisions for this project
- Cape: `SpringBoneSimulator3D`, 5-7 chains of 5-6 joints, blended skin weights. Capsule colliders on spine, chest, upper arms and thighs. `external_force` comes from the shared global wind (direction + gust noise + per-chain phase), and inertia is capped by velocity.
- Skirt tabs: one short spring chain per tab, with oversized thigh capsules plus a hip capsule. Shoulder and chest panels stay rigidly skinned.
- Geometry: procedural Python generation fitted to the MakeHuman base. Body-offset shells per layer, panel cuts, thick bound edges, baked gravity folds and belt-cinch folds. Seams sit on UV borders.
- Materials: CC0 Poly Haven/ambientCG leather, linen and wool detail maps. The shader generates stitching along seam UVs, edge wear and darkening from a curvature/edge mask, and per-panel hue variation.
