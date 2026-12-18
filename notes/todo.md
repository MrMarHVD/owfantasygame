# TODO

## Performance (reported 2026-12-16: game felt slow)

Profile before optimising. Foliage/grass rework has landed (2026-12-16); measured at 1080p, vsync off, M5: ~47–49 fps in meadow/tree views, ~39 fps at a bush close-up (was ~51–54 / 42 before the rework). Target: 60+ fps.

- [ ] Profiling pass: measure frame time split (CPU vs GPU), draw calls, primitives, and streaming hitches in the real game window.
- [ ] Check Retina/HiDPI rendering resolution; add resolution scaling (e.g. FSR/scale 3D) if rendering at native 4× pixels.
- [ ] Reduce vegetation cost (~3.3M primitives, mostly leaf cards + shadows): fewer/cheaper shadow casters, impostors/billboards for distant trees.
- [ ] Tune expensive effects: 8K shadow map / 4 cascades, SSAO, fog, TAA.
- [ ] Only if profiling shows GDScript generation causing hitches: port hot paths (terrain meshing, grass/scatter generation, tree generation) to C++ via GDExtension. Not a full rewrite.

## Paused work (2026-12-18) — resume later

- **Clothing fix** (cape over shoulders, tunic armholes, no-clipping skirt; see character-standard.md feedback). Branch `worktree-agent-a4e0e86073e768fe2`, worktree `.claude/worktrees/agent-a4e0e86073e768fe2`: no commits yet; 13 uncommitted modified files (was mid tunic-generator rewrite). Unreviewed.
- **Tree fix** (bark swimming, hollow-looking trunks, realism). Branch `worktree-agent-a122191ea8392f330`: 9 commits (inside-out bark winding fixed, LOD cross-fade, spruce tiers, birch markings, closed branch ends, leaf flaring, canopy AO). Was about to do the before/after review captures. Unreviewed, not merged.
- **Combat:** plan in combat.md; implementation not started.
