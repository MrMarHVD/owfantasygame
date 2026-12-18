extends SceneTree
## Inspect the real animal rigs through a lethal hit, without a renderer.
## godot --headless -s res://tools/animal_fall_sheet.gd -- cattle walk [slope] [reverse]
## Species: cattle, horse, sheep, wolf. Starting poses: idle, walk, graze.
## Profile viewed from the attacker. Orange marks >1 cm below terrain.
## Samples the skinned mesh excluding the separate groom and wound overlays.
## Ground clearance is vertical, relative to WorldGen at each deformed vertex.

const TICKS := [0, 8, 16, 24, 28, 33, 42, 54, 84, 132]
const COLUMNS := 5
const TILE := Vector2i(418, 525)
const OUT := "res://screenshots/wildlife"
const TEXT := Color("e6edf2")
const MUTED := Color("93a9b5")
const BELOW := Color("ff7254")
const LEFT := Color("7ed4c1")
const RIGHT := Color("8ba1e1")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var species := args[0] if not args.is_empty() else "cattle"
	if species not in ["cattle", "horse", "sheep", "wolf"]:
		push_error("Expected cattle, horse, sheep or wolf")
		quit(1)
		return
	var pose: StringName = &"idle"
	if "walk" in args:
		pose = &"walk"
	elif "graze" in args:
		pose = &"sniff" if species == "wolf" else &"graze"
	var animal := load("res://scenes/characters/wild_%s.tscn" % species).instantiate() as HerdAnimal
	root.add_child(animal)
	animal.position = Vector3(-33, 0, -200) if "slope" in args else Vector3(2, 0, -227)
	animal.start(animal.position, 15, animal)
	animal.rotation.y = 0.0
	animal._ground()
	animal.state = pose
	animal._speed = animal.walk_speed if pose == &"walk" else 0.0
	for tick in 78:
		animal.model.update_pose(pose, 1.0 / 60, animal._speed)

	var rig := animal.model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var body: MeshInstance3D
	for child in rig.get_children():
		if child is MeshInstance3D and child.name != &"Groom":
			body = child
	var start := animal.global_position
	var strike := Combatant.MOVES[0].duplicate() as MoveDef
	strike.damage = animal.combatant.sheet.get_stat(&"hp")
	var attacker := Combatant.new()
	var offset := Vector3.LEFT if "reverse" in args else Vector3.RIGHT
	animal.combatant.has_blood = false
	animal.combatant.receive_strike(attacker, strike, offset, start + Vector3.UP * animal.strike_height, -offset)
	attacker.free()
	assert(animal.state == &"death")

	var sheet := Image.create_empty(TILE.x * COLUMNS, TILE.y * 2 + 70, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("111a24"))
	var slope := WorldGen.get_slope_degrees(start.x, start.z)
	var heading := "%s    /    %s    /    %.1f°    /    hit from %sX" % [
			species.capitalize(), pose, slope, "-" if "reverse" in args else "+"]
	_label(sheet, heading, Vector2i(24, 42), 24, TEXT)
	_label(sheet, "Profile and overhead     /     Lowest vertex relative to ground", Vector2i(770, 40), 17, MUTED)
	_label(sheet, "Left limbs", Vector2i(1600, 40), 17, LEFT)
	_label(sheet, "Right limbs", Vector2i(1720, 40), 17, RIGHT)
	_label(sheet, "Below ground", Vector2i(1860, 40), 17, BELOW)
	var scale := 83.0 if species in ["cattle", "horse"] else 137.0
	var settled := PackedVector3Array()
	var drift := 0.0
	for tick in 181:
		if tick and animal.is_physics_processing():
			animal._physics_process(1.0 / 60)
		if tick >= TICKS.back():
			for i in rig.get_bone_count():
				var joint := rig.global_transform * rig.get_bone_global_pose(i).origin
				if tick == TICKS.back():
					settled.append(joint)
				else:
					drift = maxf(drift, joint.distance_to(settled[i]))
		var frame := TICKS.find(tick)
		if frame < 0:
			continue
		var tile := Vector2i(frame % COLUMNS, frame / COLUMNS) * TILE + Vector2i(0, 70)
		sheet.fill_rect(Rect2i(tile, TILE - Vector2i.ONE), Color("1a2734"))
		_label(sheet, "%d ms" % roundi(tick * 1000.0 / 60), tile + Vector2i(18, 30), 19, TEXT)
		_draw(sheet, tile, scale, rig, body, start, offset.x, tick)
	print("Peak change in joint position 2.2–3 s: %.2f cm" % (100 * drift))
	animal.free()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var suffix := "_slope" if "slope" in args else ""
	var path := "%s/%s%s_fall.png" % [OUT, species, suffix]
	print(path)
	quit(sheet.save_png(path))


func _draw(sheet: Image, tile: Vector2i, scale: float, rig: Skeleton3D, body: MeshInstance3D,
		start: Vector3, side: float, tick: int) -> void:
	var skin := body.skin
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i in skin.get_bind_count():
		var bone := String(skin.get_bind_name(i))
		var pose := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone))
		transforms.append(pose * skin.get_bind_pose(i))
		colors.append(LEFT if bone.ends_with("L") else RIGHT if bone.ends_with("R") else Color("dfd2bd"))
	var depth := PackedFloat32Array()
	depth.resize(TILE.x * TILE.y)
	depth.fill(-INF)
	# Profile ground line runs under the starting spine. The colour check
	# uses each vertex's own X/Z even when the body rolls off this line.
	for x in range(12, TILE.x - 12):
		var z := start.z - side * (x - TILE.x * 0.5) / scale + 0.42
		var height := WorldGen.get_height(start.x, z) - start.y
		var y := roundi(254 - height * scale)
		if y > 0 and y < TILE.y:
			sheet.set_pixel(tile.x + x, tile.y + y, Color("587380"))
	var lowest := INF
	var worst := ""
	var offset := Vector3.ZERO
	var buried := 0
	var count := 0
	for surface in body.mesh.get_surface_count():
		var arrays := body.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var tints := PackedColorArray()
		for i in vertices.size():
			var p := Vector3.ZERO
			var tint := Color.BLACK
			for j in range(4 * i, 4 * i + 4):
				var weight := weights[j]
				if weight == 0:
					continue
				p += transforms[bones[j]] * vertices[i] * weight
				tint += colors[bones[j]] * weight
			var clearance := p.y - WorldGen.get_height(p.x, p.z)
			if clearance < lowest:
				lowest = clearance
				var main := 4 * i
				for j in range(main + 1, main + 4):
					if weights[j] > weights[main]:
						main = j
				worst = skin.get_bind_name(bones[main])
				offset = (rig.global_transform * rig.get_bone_global_pose(rig.find_bone(worst))).affine_inverse() * p
			if clearance < 0:
				buried += 1
			count += 1
			vertices[i] = p - start
			tints.append(BELOW if clearance < -0.01 else tint)
		for overhead in [false, true]:
			var projected := PackedVector3Array()
			for p in vertices:
				var x := 0.5 * TILE.x - side * scale * (p.z - 0.42)
				var y := 394.0 - side * scale * p.x if overhead else 254.0 - scale * p.y
				projected.append(Vector3(x, y, p.y if overhead else side * p.x))
			for j in range(0, indices.size(), 3):
				var a := indices[j]
				var b := indices[j + 1]
				var c := indices[j + 2]
				var normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a]).normalized()
				var light := 0.63 + 0.35 * normal.dot(Vector3(-0.3 * side, -0.8, -0.5))
				var color := (tints[a] + tints[b] + tints[c]) * (light / 3.0)
				color.a = 1.0
				_triangle(sheet, tile, depth, projected[a], projected[b], projected[c], color)
	var knees := "Wrist" if rig.find_bone("KneeL") < 0 else "Knee"
	var flex := PackedStringArray()
	for joint in [knees + "L", knees + "R", "HockL", "HockR"]:
		flex.append("%d" % roundi(rad_to_deg(rig.get_bone_pose_rotation(rig.find_bone(joint)).get_euler().x)))
	var label := "%+.1f cm" % (100.0 * lowest)
	print("%d ms min %s near %s %s, %.1f%% buried, distal flex L,R front / rear: %s°" % [
			roundi(tick * 1000.0 / 60), label, worst, offset.snappedf(0.001), 100.0 * buried / count, " ".join(flex)])
	_label(sheet, label, tile + Vector2i(310, 30), 18, BELOW if lowest < -0.01 else MUTED)


## Orthographic depth test in tile coordinates. Godot's dummy renderer cannot
## bake deformed meshes, so the two views share a CPU-skinned vertex buffer.
func _triangle(sheet: Image, tile: Vector2i, depth: PackedFloat32Array,
		a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	var u := b - a
	var v := c - a
	var det := u.x * v.y - u.y * v.x
	if absf(det) < 0.00001:
		return
	var left := maxi(0, ceili(minf(a.x, minf(b.x, c.x))))
	var right := mini(TILE.x - 1, floori(maxf(a.x, maxf(b.x, c.x))))
	var top := maxi(0, ceili(minf(a.y, minf(b.y, c.y))))
	var bottom := mini(TILE.y - 1, floori(maxf(a.y, maxf(b.y, c.y))))
	for y in range(top, bottom + 1):
		for x in range(left, right + 1):
			var s := ((x - a.x) * v.y - (y - a.y) * v.x) / det
			var t := (u.x * (y - a.y) - u.y * (x - a.x)) / det
			if s < 0.0 or t < 0.0 or s + t > 1.0:
				continue
			var z := a.z + s * u.z + t * v.z
			var i := y * TILE.x + x
			if z > depth[i]:
				depth[i] = z
				sheet.set_pixel(tile.x + x, tile.y + y, color)


func _label(image: Image, caption: String, pos: Vector2i, size: int, color: Color) -> void:
	var ts := TextServerManager.get_primary_interface()
	var font := ThemeDB.fallback_font.get_rids()[0]
	var key := Vector2i(size, 0)
	for ch in caption:
		var glyph := ts.font_get_glyph_index(font, size, ch.unicode_at(0), 0)
		ts.font_render_glyph(font, key, glyph)
		var texture := ts.font_get_glyph_texture_idx(font, key, glyph)
		if texture >= 0:
			var atlas := ts.font_get_texture_image(font, key, texture)
			var uv := Rect2i(ts.font_get_glyph_uv_rect(font, key, glyph))
			var origin := pos + Vector2i(ts.font_get_glyph_offset(font, key, glyph))
			for y in uv.size.y:
				for x in uv.size.x:
					var alpha := atlas.get_pixel(uv.position.x + x, uv.position.y + y).a
					var dest := origin + Vector2i(x, y)
					image.set_pixelv(dest, image.get_pixelv(dest).lerp(color, alpha))
		pos.x += roundi(ts.font_get_glyph_advance(font, size, glyph).x)
