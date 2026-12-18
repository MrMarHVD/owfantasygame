extends SceneTree
## Estimate broadside groom coverage from Godot-imported geometry, UV2 and mipmaps.
## Projection is orthographic at each nominal camera distance, 720p and 65 deg vertical.
## No GPU or window required. This is a geometric proxy, not a rendered screenshot.

const SIZE := 512
var mips: Array[Image] = []
var depth := PackedFloat32Array()
var coverage := PackedFloat32Array()
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var image := AnimalGroom.SHORT_LOCKS.get_image()
	for level in range(image.get_mipmap_count() + 1):
		var width := maxi(image.get_width() >> level, 1)
		var height := maxi(image.get_height() >> level, 1)
		var offset := image.get_mipmap_offset(level)
		mips.append(Image.create_from_data(width, height, false, image.get_format(), image.get_data().slice(offset, offset + width*height*4)))
	depth.resize(SIZE * SIZE)
	coverage.resize(SIZE * SIZE)
	for species in ["horse", "cattle"]:
		var model: Node3D = load("res://scenes/characters/%s_model.tscn" % species).instantiate()
		root.add_child(model)
		var groom := model.find_child("Groom", true, false) as MeshInstance3D
		if groom.material_override.get_shader_parameter("locks") != AnimalGroom.SHORT_LOCKS or mips.size() < 8:
			failed = true
			push_error("Missing short-coat atlas or mip chain")
		var body := groom.get_node("../Horse" if species == "horse" else "../Cow") as MeshInstance3D
		for distance in [4.0, 8.0, 10.0, 12.0]:
			depth.fill(-INF)
			coverage.fill(0)
			var scale: float = 360.0 / tan(deg_to_rad(32.5)) / distance
			_raster(body.mesh.surface_get_arrays(body.mesh.surface_find_by_name("Coat")), scale, false, 1)
			_raster(groom.mesh.surface_get_arrays(0), scale, true, 1.0 - smoothstep(13., 17., distance))
			var area := 0
			var locks := 0.0
			var fringe := 0.0
			for i in coverage.size():
				if depth[i] > -INF:
					area += 1
					locks += coverage[i]
				else:
					fringe += coverage[i]
			if locks < .5 * area or fringe < .01 * area:
				push_error("Insufficient body or silhouette coverage at %sm" % distance)
				failed = true
			print("%s %dm | coat pixels %d, projected opacity %.2f%%, edge pixels %.1f" % [species, distance, area, 100*locks/area, fringe])
		model.free()
	quit(1 if failed else 0)


func _raster(data: Array, scale: float, hair: bool, fade: float) -> void:
	var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var uvs = data[Mesh.ARRAY_TEX_UV2]
	var points := PackedVector2Array()
	for p in v:
		points.append(Vector2(p.z, 1 - p.y) * scale + Vector2(256, 256))
	for i in range(0, indices.size(), 3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var origin := points[a]
		var s := points[b] - origin
		var t := points[c] - origin
		var det := s.cross(t)
		if absf(det) < .00001:
			continue
		var start := Vector2i(origin.min(points[b]).min(points[c]).ceil())
		var end := Vector2i(origin.max(points[b]).max(points[c]).floor())
		if start.x > end.x or start.y > end.y:
			continue
		var level := 0
		if hair:
			var ds: Vector2 = (uvs[b] - uvs[a]) * Vector2(512, 256)
			var dt: Vector2 = (uvs[c] - uvs[a]) * Vector2(512, 256)
			var footprint := maxf((ds*t.y-dt*s.y).length(), (dt*s.x-ds*t.x).length()) / absf(det)
			level = clampi(roundi(log(maxf(1, footprint)) / log(2.) - .75), 0, mips.size()-1)
		for y in range(start.y, end.y+1):
			for x in range(start.x, end.x+1):
				var d := Vector2(x, y) - origin
				var j := d.cross(t) / det
				var k := s.cross(d) / det
				if j < 0 or k < 0 or j+k > 1:
					continue
				var pixel := x + y*SIZE
				var z := v[a].x*(1-j-k) + v[b].x*j + v[c].x*k
				if z <= depth[pixel]:
					continue
				if not hair:
					depth[pixel] = z
					continue
				var uv: Vector2 = uvs[a]*(1-j-k) + uvs[b]*j + uvs[c]*k
				var tex := mips[level]
				var alpha := tex.get_pixelv(Vector2i(uv * Vector2(tex.get_size()))).a
				var weight := smoothstep(.035, .47, alpha) * fade
				coverage[pixel] += weight * (1.0 - coverage[pixel])
