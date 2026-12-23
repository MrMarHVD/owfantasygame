# Clothing textures — sources and licences

All photo-scanned maps come from [Poly Haven](https://polyhaven.com) (CC0, public domain;
https://polyhaven.com/license), downloaded at 1K. Albedo and roughness are the original
JPGs; normal maps are the OpenGL-convention (`nor_gl`) PNGs converted from 16 to 8 bits
per channel. Garment shaders use only their relative detail (colour comes from the
material), see `docs/clothing-pipeline.md`.

| File | Origin | Licence |
|---|---|---|
| `leather_albedo.jpg`, `leather_normal.png`, `leather_roughness.jpg` | Poly Haven "Brown Leather" (`brown_leather`), https://polyhaven.com/a/brown_leather | CC0 |
| `linen_albedo.jpg`, `linen_normal.png`, `linen_roughness.jpg` | Poly Haven "Rough Linen" (`rough_linen`), https://polyhaven.com/a/rough_linen | CC0 |
| `wool_albedo.jpg`, `wool_normal.png`, `wool_roughness.jpg` | Poly Haven "Poly Wool Herringbone" (`poly_wool_herringbone`), https://polyhaven.com/a/poly_wool_herringbone | CC0 |

`rough_linen` and `poly_wool_herringbone` come from Poly Haven's "fabric" vault; they were
publicly released on 2025-09-05 (public API download, same CC0 licence as every Poly Haven asset).

Stitching, edge binding, wear, dye variation and seams are procedural
(`assets/shaders/garment.gdshaderinc`).

`mage_chart.svg` is an original vector stitch mask drawn for the skeletal mage's stole.
One SVG unit corresponds to one millimetre on the garment.

`tunic_weave.png` is original CC0 work. Generate it with `tools/blender/clothing/tunic_weave.py` in headless Blender. It covers 768 by 192 mm of blue wool and gold embroidery.

`villager_weave.png` is original CC0 work. Generate it with `tools/blender/clothing/villager_weave.py` in headless Blender. It covers 768 by 192 mm of olive-brown diamond twill with hand-sewn flax stitches.
