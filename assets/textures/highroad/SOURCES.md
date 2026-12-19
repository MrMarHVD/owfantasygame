# Highroad material data

`fracture.png` is a tileable procedural relief map generated entirely by
[`tools/bake_highroad_fracture.gd`](../../../tools/bake_highroad_fracture.gd).
Original project data, with no external image sources. Channels RG encode
signed slopes in texture coordinates, B ambient visibility and A mineral
variation. Import as linear data with mipmaps and no alpha processing.

The surface scans blended under it use the [terrain CC0 textures](../terrain/SOURCES.md).
