# Realistic grass and foliage: chosen techniques

Target: Valheim-like or better on Godot 4.8 Forward+ (TAA, no MSAA), 60 fps at 1080p on Apple M-series.

## Grass

Sources: Eric Wohllaib, "Procedural Grass in Ghost of Tsushima", GDC 2021 Advanced Graphics Summit (https://gdcvault.com/play/1027214); 2Retr0's Godot reimplementation (https://github.com/2Retr0/GodotGrass); Cain Rademan's Unity write-up (https://cainrademan.github.io/Unity-Grass/).

- **Many thin blades, not tufts.** A meadow reads as a carpet when blades are 0.8–1.6 cm wide, 15–50 cm tall, and dense enough to overlap. Each instance is a 0.28 m patch of about 32 curved blades. Patches overlap, so no tuft outline shows.
- **Clump attributes.** GoT groups blades into clumps and varies height, colour and facing per clump. Here, low-frequency noise per instance (on the CPU, so it costs no vertex-shader work) sets clump height (baked into the instance's Y scale) and dryness/hue. It also decides whether seed stalks or a weed rosette show in that patch.
- **Mixed species.** About 1 in 3 patches shows thin seed-head stalks, about 1 in 4 shows a low broadleaf weed rosette, and around 4 % of blades are dead straw (more where it is dry). All of this sits in one mesh; blade types that are switched off collapse to zero size.
- **Rounded normals.** A flat blade's edge normals are tilted outward (GoT, 2Retr0), then blended toward up (60 % near, 92 % far). Lighting stays soft and matches the terrain at distance.
- **Colour.** A desaturated palette: lush–dry base by clump dryness, a dark root (contact shadow and AO in the bottom 40 % of the blade), and sun-bleached tips. Far blades fade toward the terrain's `grass_field_color` so grass and terrain meet without a seam.
- **Translucency.** `BACKLIGHT` gives a warm green glow when the blade is between the sun and the camera.
- **Distance.** Instances thin by rank, and blades widen with distance (up to 3×) to keep coverage without sub-pixel shimmer, as GoT does with view-space widening. A cheaper low-detail patch is used beyond 11 m.

## Tree and bush foliage

Sources: SpeedTree Modeler docs, "Lighting leaves and fronds" and leaf-generator normal options (global smoothing, puffiness) (https://docs.unity3d.com/speedtree-modeler/manual/lighting-leaves-and-fronds.html, https://docs.unity3d.com/speedtree-modeler/manual/leaf-generator-properties.html); SpeedTree "Materials and maps" on AO and subsurface (https://docs.unity3d.com/speedtree-modeler/manual/materials-and-maps.html); Polycount and Unreal practice of giving both card faces the same normal.

- **Spherised (crown) normals.** Leaf-card normals are blended toward the vector from the crown centre (SpeedTree "global smoothing" / "puffiness"). The canopy then shades as one volume, and card planes stop showing. Back faces reuse the front normal.
- **Canopy AO.** Per-vertex AO from depth inside the crown ellipsoid, plus a sun-facing bias (the lower and inner crown is darker). SpeedTree: vertex AO times a mostly-white material AO.
- **Smaller, denser cards with photographic leaves.** Cards are built from CC0 ambientCG LeafSet scans with real alpha. Cards are smaller, oriented around twig tips, and use several random rolls per twig, so no straight card edge reads.
- **Translucency and sheen.** Backlight tinted toward yellow-green. Low specular (0.25–0.3) at roughness about 0.6 gives the waxy leaf sheen. Keep albedo in a realistic range (SpeedTree: an in-range colour map gives believable subsurface).
- **Natural palette.** Desaturated, darker greens per species, with per-tree hue variation (dry/yellow vs blue-green) and per-cluster brightness variation.
- **Alpha at distance.** No MSAA here (TAA only), so alpha-to-coverage is not available. Instead, mip-aware alpha sharpening keeps coverage stable in lower mips, and TAA smooths the scissor edge.

## Godot-specific notes

- `world_vertex_coords` grass: TANGENT is in world space, used as the widening axis.
- `cull_disabled` flips NORMAL on back faces. Undo it, so both faces get the bent normal.
- Grass does not cast shadows (too costly at this density). It receives the sun shadow, and the root darkening stands in for self-shadowing.
