# Vegetation texture sources

All files are CC0 1.0 (public domain). Downloaded December 2026.

| File(s) | Origin | Licence |
|---|---|---|
| `Bark001_1K-JPG_{Color,NormalGL,Roughness}.jpg` | ambientCG Bark001 — https://ambientcg.com/a/Bark001 | CC0 |
| `Bark007_1K-JPG_{Color,NormalGL,Roughness}.jpg` | ambientCG Bark007 — https://ambientcg.com/a/Bark007 | CC0 |
| `Bark012_1K-JPG_{Color,NormalGL,Roughness}.jpg` | ambientCG Bark012 — https://ambientcg.com/a/Bark012 | CC0 |
| `Bark*_Relief.png` | Height, visibility and broad ridge normals derived by `tools/bake_bark_relief.py` from each corresponding NormalGL scan above | CC0 (derivative of CC0) |
| `mossy_rock_{diff,nor_gl,rough}_2k.jpg` | Poly Haven "Mossy Rock" — https://polyhaven.com/a/mossy_rock (re-encoded JPEG q3) | CC0 |
| `leaf_sources/LeafSet004_1K_{Color,Opacity}.jpg` | ambientCG LeafSet004 — https://ambientcg.com/a/LeafSet004 (downscaled 2K→1K) | CC0 |
| `leaf_sources/LeafSet016_1K_{Color,Opacity}.jpg` | ambientCG LeafSet016 — https://ambientcg.com/a/LeafSet016 (downscaled) | CC0 |
| `leaf_sources/LeafSet019_1K_{Color,Opacity}.jpg` | ambientCG LeafSet019 — https://ambientcg.com/a/LeafSet019 (downscaled; no longer used) | CC0 |
| `leaf_sources/LeafSet022_1K_{Color,Opacity}.jpg` | ambientCG LeafSet022 — https://ambientcg.com/a/LeafSet022 (downscaled) | CC0 |
| `leaf_sources/LeafSet024_1K_{Color,Opacity}.jpg` | ambientCG LeafSet024 — https://ambientcg.com/a/LeafSet024 (downscaled) | CC0 |
| `leaf_sources/LeafSet026_1K_{Color,Opacity}.jpg` | ambientCG LeafSet026 — https://ambientcg.com/a/LeafSet026 (downscaled) | CC0 |
| `leaf_cluster_{oak,ash,birch,shrub,hazel}.png` | Derived: composed by `scripts/world/flora_leaf_baker.gd` from the `leaf_sources/` scans above (016 oak, 022 ash, 024 birch, 004 shrub, 026 hazel) | CC0 (derivative of CC0) |
| `leaf_cluster_conifer.png` (+ `_normal`) | Original: spruce spray drawn procedurally needle by needle by `scripts/world/flora_leaf_baker.gd` (no source image) | CC0 |
| `leaf_cluster_*_normal.png` | Derived: per-leaf tangent-space normal maps written by the same baker (leaf tilt + edge curl over the scanned leaf silhouettes) | CC0 (derivative of CC0) |
| `forest_flora.png` | Original fern, wood sorrel, bramble, plantain, oak and birch litter procedurally drawn by `tools/bake_forest_flora.gd` | CC0 |
| `highroad_flora.png` | Three orthographic views of each original plant mesh from `tools/blender/highroad_flora/build.py` | CC0 |
| `tree_atlas.png` | Rendered from the eight procedural tree variants with `tools/bake_tree_atlas.gd` using the bark and leaf textures above | CC0 (derivative of CC0) |

`leaf_sources/` has a `.gdignore`; the files are only read by the baker.
