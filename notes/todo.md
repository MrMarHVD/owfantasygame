# TODO

## Performance (reported 2026-12-16: game felt slow)

Profile before optimising. Foliage/grass rework has landed (2026-12-16); measured at 1080p, vsync off, M5: ~47–49 fps in meadow/tree views, ~39 fps at a bush close-up (was ~51–54 / 42 before the rework). Target: 60+ fps.

- [ ] Profiling pass: measure frame time split (CPU vs GPU), draw calls, primitives, and streaming hitches in the real game window.
- [x] Add balanced 3D resolution scaling for high-resolution displays and keep the HUD native.
- [x] Reduce vegetation geometry and shadow duplication, crop the rebaked distant tree atlas and tune the sun cascades.
- [ ] Use F8 to compare balanced and native rendering on the same forest route. Inspect grass transitions, leaf shimmer and shadow fades. See [performance measurements](performance.md#forest-route--2026-12-18).
- [ ] Only if profiling shows GDScript generation causing hitches: port hot paths (terrain meshing, grass/scatter generation, tree generation) to C++ via GDExtension. Not a full rewrite.

## Visual follow-up (2026-12-18)

- The paused clothing work is merged. Check waistband intersections and the front panel lifting above the knee during sneak walking. See `character-standard.md`.
- Review the distant transition with the new tree atlas. See `environment.md`.
- Check final facial shading in motion. Independent eye bones and facial texture detail are integrated.
- **Combat:** playtest the duel described in `combat.md` and tune its timing and costs.
