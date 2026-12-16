# Terrain textures — sources and licences

All files are from [Poly Haven](https://polyhaven.com), licensed **CC0 1.0** (public domain,
https://polyhaven.com/license). Downloaded 2026-12-16 as 2K JPG (diffuse, OpenGL normal, roughness)
from `https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/<id>/<file>`.

| File | Asset page | Author(s) | Licence |
|---|---|---|---|
| `leafy_grass_diff_2k.jpg`, `leafy_grass_nor_gl_2k.jpg`, `leafy_grass_rough_2k.jpg` | https://polyhaven.com/a/leafy_grass | Charlotte Baglioni | CC0 |
| `forest_ground_04_diff_2k.jpg`, `forest_ground_04_nor_gl_2k.jpg`, `forest_ground_04_rough_2k.jpg` | https://polyhaven.com/a/forest_ground_04 | Rob Tuytel, Rico Cilliers | CC0 |
| `mossy_rock_diff_2k.jpg`, `mossy_rock_nor_gl_2k.jpg`, `mossy_rock_rough_2k.jpg` | https://polyhaven.com/a/mossy_rock | Rob Tuytel | CC0 |

Use in `assets/shaders/terrain_material.tres`: leafy_grass = grass ground, forest_ground_04 = dirt/soil,
mossy_rock = triplanar slope rock. Normal maps are imported with `compress/normal_map=1`.
