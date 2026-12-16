# TODO

## Performance (reported 2026-12-16: game felt slow)

Profile before optimising; do it after the foliage/grass rework lands (it changes the same costs).

- [ ] Profiling pass: measure frame time split (CPU vs GPU), draw calls, primitives, and streaming hitches in the real game window.
- [ ] Check Retina/HiDPI rendering resolution; add resolution scaling (e.g. FSR/scale 3D) if rendering at native 4× pixels.
- [ ] Reduce vegetation cost (~3.3M primitives, mostly leaf cards + shadows): fewer/cheaper shadow casters, impostors/billboards for distant trees.
- [ ] Tune expensive effects: 8K shadow map / 4 cascades, SSAO, fog, TAA.
- [ ] Only if profiling shows GDScript generation causing hitches: port hot paths (terrain meshing, grass/scatter generation, tree generation) to C++ via GDExtension. Not a full rewrite.
