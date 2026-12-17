# Modeling toolchain options (noted 2026-12-17)

Next time we work on a model, consider each of these on whether it actually helps that model:

- Blender headless via Python (+ blender-mcp): modelling from scratch, sculpt-like detail, UVs, high→low normal/AO baking, auto-rigging/weights, export. Installed: Blender 5.3.1 at /Applications/Blender.app; use headless (`-b`), no MCP needed.
- Sculta: hard-surface parts and props (buckles, bows, weapons, armour plates).
- MakeHuman data (CC0): realistic human bodies, morphs, clothes, hair, eyes.
- Anatomical meshes: BodyParts3D / Z-Anatomy (share-alike licences), Smithsonian Open Access 3D (CC0) — check licence per asset.
- Textures: Poly Haven, ambientCG (CC0) + baking/procedural.
- Animation: Godot humanoid retargeting + CMU mocap + CC0 animation libraries; reuse the player's animations on any humanoid rig.
- Cloth/hair motion: SpringBoneSimulator3D / SoftBody3D (see clothing pipeline).
- BoneDry: rigging/procedural animation (install previously blocked; needs approval).
- AI text/image-to-3D (Meshy, Tripo, Hyper3D Rodin — paid APIs; Hunyuan3D-2 local): background props/creatures only, not hero quality.

Example recipe — skeletal archer: anatomical bone meshes cleaned and baked in Blender → rigid-skinned to our humanoid skeleton (reuses player animations) → weathered bone material → garments via clothing pipeline → bow/quiver in Sculta with a string bone.
