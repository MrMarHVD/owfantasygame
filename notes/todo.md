# TODO

## Performance (reported 2026-12-16: game felt slow)

Profile before optimising. Foliage/grass rework has landed (2026-12-16); measured at 1080p, vsync off, M5: ~47–49 fps in meadow/tree views, ~39 fps at a bush close-up (was ~51–54 / 42 before the rework). Target: 60+ fps.

- [ ] Profiling pass: measure frame time split (CPU vs GPU), draw calls, primitives, and streaming hitches in the real game window.
- [ ] Check Retina/HiDPI rendering resolution; add resolution scaling (e.g. FSR/scale 3D) if rendering at native 4× pixels.
- [ ] Reduce vegetation cost (~3.3M primitives, mostly leaf cards + shadows): fewer/cheaper shadow casters, impostors/billboards for distant trees.
- [ ] Tune expensive effects: 8K shadow map / 4 cascades, SSAO, fog, TAA.
- [ ] Only if profiling shows GDScript generation causing hitches: port hot paths (terrain meshing, grass/scatter generation, tree generation) to C++ via GDExtension. Not a full rewrite.

## Visual follow-up (2026-12-18)

- The paused clothing work is merged. Check waistband intersections and the front panel lifting above the knee during sneak walking. See `character-standard.md`.
- Tree and shrub refinements are merged. Review the distant transition and refresh the tree atlas in a future manual render session. See `environment.md`.
- Check final facial shading in motion. Independent eye bones and facial texture detail are integrated.
- **Combat:** playtest the duel described in `combat.md` and tune its timing and costs.
