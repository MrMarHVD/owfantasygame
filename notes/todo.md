# TODO

## Performance (reported 2026-12-16: game felt slow)

Profile before optimising. Foliage/grass rework has landed (2026-12-16); measured at 1080p, vsync off, M5: ~47–49 fps in meadow/tree views, ~39 fps at a bush close-up (was ~51–54 / 42 before the rework). Target: 60+ fps.

- [ ] Profiling pass: measure frame time split (CPU vs GPU), draw calls, primitives, and streaming hitches in the real game window.
- [ ] Check Retina/HiDPI rendering resolution; add resolution scaling (e.g. FSR/scale 3D) if rendering at native 4× pixels.
- [ ] Reduce vegetation cost (~3.3M primitives, mostly leaf cards + shadows): fewer/cheaper shadow casters, impostors/billboards for distant trees.
- [ ] Tune expensive effects: 8K shadow map / 4 cascades, SSAO, fog, TAA.
- [ ] Only if profiling shows GDScript generation causing hitches: port hot paths (terrain meshing, grass/scatter generation, tree generation) to C++ via GDExtension. Not a full rewrite.

## Paused work (2026-12-18) — resume later

- **Clothing fix** (cape over shoulders, tunic armholes, no-clipping skirt; see character-standard.md feedback). Branch `worktree-agent-a4e0e86073e768fe2`, worktree `.claude/worktrees/agent-a4e0e86073e768fe2`: 3 commits plus uncommitted work; tunic rework done, was starting the cape generator when stopped by the user (2026-12-18). Unreviewed, not merged.
- ~~Tree fix~~ merged 2026-12-18 (inside-out bark winding, per-tree LOD cross-fade, spruce/birch rework). Remaining: spruce slightly see-through, oak/ash leaf cards large up close, far-LOD canopies sparse, bushes still darkish.
- **Combat:** plan in combat.md; implementation not started.
