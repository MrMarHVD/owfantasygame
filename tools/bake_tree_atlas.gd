extends SceneTree
## godot --headless --path . -s res://tools/bake_tree_atlas.gd
## Orthographic impostors from the actual high-detail branches and leaf cards.
## A 24 m square per variant with the tree rooted 2 m above its bottom.

const CELL := 512
const SAMPLES := CELL * 2
const LIGHT := Vector3(-0.49, 0.81, 0.32)
const DIR := VegetationLibrary.TEXTURE_DIR


func _initialize() -> void:
	var atlas := Image.create_empty(CELL * 4, CELL * 2, false, Image.FORMAT_RGBA8)
	for i in TreeSpecies.TREE_VARIANTS.size():
		var variant: Dictionary = TreeSpecies.TREE_VARIANTS[i]
		var species: Dictionary = variant.species
		var data := TreeGenerator.new().generate(species, variant.seed, TreeGenerator.Lod.NEAR)
		var image := Image.create_empty(SAMPLES, SAMPLES, false, Image.FORMAT_RGBA8)
		var depth := PackedFloat32Array()
		depth.resize(SAMPLES * SAMPLES)
		depth.fill(-INF)
		var bark_name: String = VegetationLibrary.BARK_TEXTURES[species.bark]
		var bark := Image.load_from_file(ProjectSettings.globalize_path(DIR + bark_name + "_Color.jpg"))
		var leaf := Image.load_from_file(ProjectSettings.globalize_path(DIR + "leaf_cluster_" + species.leaf + ".png"))
		_draw(image, depth, data.bark, bark, VegetationLibrary.BARK_TINTS[species.bark], false, species.bark == "birch")
		_draw(image, depth, data.leaves, leaf, VegetationLibrary.LEAF_TINTS[species.leaf], true, false)
		# Expand before averaging so the transparent samples don't paint a black rim.
		# Spruce boughs can grow below the soil. Keep a gutter between
		# neighbouring cells so distant mips never sample the next crown.
		image.fill_rect(Rect2i(0, SAMPLES - 32, SAMPLES, 32), Color.TRANSPARENT)
		image.fix_alpha_edges()
		image.resize(CELL, CELL, Image.INTERPOLATE_BILINEAR)
		atlas.blit_rect(image, Rect2i(0, 0, CELL, CELL), Vector2i(i % 4, floori(i / 4.0)) * CELL)
		var bounds := image.get_used_rect().grow(16)
		print("Vector4(%d, %d, %d, %d) / %d.0,  # %s" % [bounds.position.x, bounds.position.y,
				bounds.end.x, bounds.end.y, CELL, variant.name])
	quit(atlas.save_png(DIR + "tree_atlas.png"))


## Project down -Z. Depth testing and the same cutout as foliage.gdshader
## retain the fine gaps between leaves and the real branching pattern.
func _draw(image: Image, depth: PackedFloat32Array, mesh: Array, texture: Image, tint: Color,
		leaves: bool, birch: bool) -> void:
	var points: PackedVector3Array = mesh[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = mesh[Mesh.ARRAY_INDEX]
	var uvs: PackedVector2Array = mesh[Mesh.ARRAY_TEX_UV]
	var normals: PackedVector3Array = mesh[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = mesh[Mesh.ARRAY_COLOR]
	var tex_size := texture.get_size()
	var screen := PackedVector2Array()
	var shade := PackedFloat32Array()
	for i in points.size():
		var p := points[i]
		screen.append(Vector2(12.0 + p.x, 22.0 - p.y) * (SAMPLES / 24.0))
		var sun := maxf(normals[i].dot(LIGHT), 0.0)
		var ao := colors[i].a
		if leaves:
			# The inner crown receives less skylight, but some transmitted sun.
			shade.append((0.87 + 0.49 * sun) * (0.73 + 0.27 * ao) * (0.87 + 0.24 * colors[i].b))
		else:
			shade.append((0.82 + 0.42 * sun) * (0.65 + 0.35 * ao))
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		var circumference := 0.0
		if birch:
			var bark_scale: PackedFloat32Array = mesh[Mesh.ARRAY_CUSTOM0]
			circumference = bark_scale[2 * a] * bark_scale[2 * a + 1]
		var ab := screen[b] - screen[a]
		var ac := screen[c] - screen[a]
		var area := ab.cross(ac)
		if absf(area) < 0.00001:
			continue
		var low := screen[a].min(screen[b]).min(screen[c]).floor().max(Vector2.ZERO)
		var high := screen[a].max(screen[b]).max(screen[c]).ceil().min(Vector2.ONE * SAMPLES)
		for y in range(int(low.y), int(high.y)):
			for x in range(int(low.x), int(high.x)):
				var offset := Vector2(x + 0.5, y + 0.5) - screen[a]
				var v := offset.cross(ac) / area
				var w := ab.cross(offset) / area
				var u := 1.0 - v - w
				if u < 0 or v < 0 or w < 0:
					continue
				var z := u * points[a].z + v * points[b].z + w * points[c].z
				var pixel := x + y * SAMPLES
				if z <= depth[pixel]:
					continue
				var uv := u * uvs[a] + v * uvs[b] + w * uvs[c]
				var sample := texture.get_pixel(posmod(int(uv.x * tex_size.x), tex_size.x),
						posmod(int(uv.y * tex_size.y), tex_size.y))
				if sample.a < 0.45:
					continue
				var albedo := sample * tint
				if leaves:
					albedo = albedo.lerp(Color.WHITE * albedo.get_luminance(), 0.08)
				if birch:
					albedo = _birch_bark(uv, 22.0 - 24.0 * y / SAMPLES, sample.get_luminance(), circumference)
				var light := u * shade[a] + v * shade[b] + w * shade[c]
				image.set_pixel(x, y, Color(albedo * light, 1.0))
				depth[pixel] = z


## Match bark.gdshader's dark twigs, horizontal lenticels and broken black base.
func _birch_bark(uv: Vector2, height: float, luma: float, circumference: float) -> Color:
	var base := 1.0 - smoothstep(0.3, 1.35, height - luma * 0.35)
	var band := sin(uv.y * 48.0 + sin(uv.x * 2.0))
	var lenticels := smoothstep(0.76, 0.96, band) * (1.0 - smoothstep(0.43, 0.7, luma))
	var paper := Color(0.81, 0.79, 0.73) * (0.84 + luma * 0.27)
	var dark := Color(0.14, 0.12, 0.11) * (0.68 + luma)
	var bark := paper.lerp(dark, maxf(base, lenticels))
	return Color(0.3, 0.2, 0.15).lerp(bark, smoothstep(0.1, 0.3, circumference))
