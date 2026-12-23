extends SceneTree
## godot --headless --path . -s tools/sculta/clothing/villager_basics/bake.gd
## Civilian layers use the same skin, millimetre lofts and finish codes as the army.

const OUT := "res://assets/models/clothing/villager_basics/"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id in ["trousers", "shoes"]:
		var part := Tailor.new()
		for side in ["Left", "Right"]:
			var sign_x := 1.0 if side == "Left" else -1.0
			if id == "trousers":
				part.trousers(side, sign_x)
			else:
				part.shoe(side, sign_x)
		if id == "trousers":
			part.seat()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = part.positions
		arrays[Mesh.ARRAY_NORMAL] = part.normals
		arrays[Mesh.ARRAY_BONES] = part.bones
		arrays[Mesh.ARRAY_WEIGHTS] = part.weights
		arrays[Mesh.ARRAY_COLOR] = part.colors
		arrays[Mesh.ARRAY_TEX_UV] = part.coords
		arrays[Mesh.ARRAY_INDEX] = part.indices
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://assets/shaders/soldier.gdshader")
		var mesh := ImporterMesh.new()
		mesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, finish, id)
		mesh.generate_lods(25.0, 60.0, [])
		print(id, " ", part.indices.size() / 3, " triangles, ", mesh.get_surface_lod_count(0), " LODs")
		var error := ResourceSaver.save(mesh.get_mesh(), OUT + id + ".res", ResourceSaver.FLAG_COMPRESS)
		if error != OK:
			push_error(error_string(error))
			quit(error)
			return
	quit()


class Tailor extends "res://tools/clothing/soldier/legs.gd":
	func trousers(side: String, outward: float) -> void:
		var shin := side + "LowerLeg"
		var thigh := side + "UpperLeg"
		var ankle := PlayerRig.bone_head(side + "Foot") * 1000
		var knee := PlayerRig.bone_head(shin) * 1000
		var hip := PlayerRig.bone_head(thigh) * 1000
		var first := positions.size()
		_bind(shin, thigh, func(p: Vector3) -> float: return smoothstep(456, 600, p.y))
		# Bunched ankle, gentle stretch across the calf and diagonal folds behind the knee.
		_shell(TROUSERS, [[76, 39, 42, 0, .4], [112, 39, 46, 0, .47],
				[127, 51, 55, -1], [135, 51, 58, -2], [143, 43, 49, -3, .6],
				[152, 53, 58, -3], [166, 51, 59, -4], [174, 44, 51, -4, .59],
				[185, 51, 60, -4], [203, 54, 60, -7], [212, 50, 56, -7, .77],
				[226, 56, 65, -9], [253, 54, 64, -11], [290, 58, 72, -14],
				[347, 64, 79, -15], [387, 67, 81, -13], [425, 65, 77, -9],
				[448, 61, 71, -5, .84], [465, 68, 73, -2], [477, 68, 75, -2],
				[486, 61, 67, -2, .61], [496, 69, 75, -3], [515, 71, 78, 0],
				[526, 63, 71, 0, .64], [542, 73, 78, 0], [554, 72, 77, 1],
				[568, 66, 73, 2, .72], [581, 75, 82, 3], [599, 76, 83, 3],
				[633, 73, 81, 5], [690, 77, 85, 6], [746, 82, 91, 7],
				[808, 86, 96, 8], [890, 91, 102, 8], [947, 88, 96, 7, .7]],
				28, 0, -PI, PI, func(p: Vector3, t: float, _row: int) -> Vector3:
					var a := t * outward
					var h := p.y
					var bias := 11 * sin(a * 2 + outward * .7) + 5 * cos(h * .062 - a * 3)
					p.y += bias * smoothstep(115, 173, h)
					var center := ankle.lerp(knee, (p.y - ankle.y) / (knee.y - ankle.y)) if p.y < knee.y \
							else knee.lerp(hip, (p.y - knee.y) / (hip.y - knee.y))
					var gather := 2.7 * sin(6*a - .052*h) + 1.6 * cos(4*a + .026*h)
					return p + Vector3(center.x, 0, center.z) + Vector3(sin(t), 0, cos(t)) * gather)
		for i in range(first, positions.size()):
			if positions[i].y > .812:
				bones[4*i] = PlayerRig.BONE_ORDER.find("Hips")
				weights[4*i] = smoothstep(.812, .963, positions[i].y)
				weights[4*i+1] = 1.0 - weights[4*i]

	func seat() -> void:
		_bind("Hips")
		_shell(TROUSERS, [[838, 45, 39, -3, .5], [875, 146, 90, -7, .76],
				[925, 183, 111, -8], [988, 177, 105, -4], [1040, 159, 98, 2, .83]], 32)

	func shoe(side: String, outward: float) -> void:
		_bind(side + "Foot")
		frame.origin.x = PlayerRig.bone_head(side + "Foot").x * 1000
		# Follow the ball and narrow towards the heel. Lift the sole under the toes.
		var last := func(p: Vector3, t: float, _row: int) -> Vector3:
			p.x *= .93 + .17 * cos(t)
			p.x += outward * (3 - 8 * smoothstep(130, 234, p.z))
			p.y += 6 * smoothstep(163, 235, p.z)
			return p
		_shell(LINING, [[0, 1, 2, 80], [1, 62, 149, 80], [5, 64, 152, 80],
				[12, 65, 154, 80], [16, 62, 151, 80, .6]], 32, 0, -PI, PI, last)
		_roll(16, 64, 153, 80, 2, SASH, -PI, PI, last)
		var upper := [[13, 62, 149, 80, .52], [23, 62, 151, 80], [36, 61, 151, 80],
				[47, 58, 146, 78], [57, 55, 135, 72], [64, 54, 111, 57, .85],
				[75, 53, 91, 40], [88, 52, 78, 28], [104, 51, 68, 17],
				[116, 51, 60, 11, .7], [118, 46, 55, 11, .35]]
		_shell(HIDE, upper, 32, 0, -PI, PI, last)
		_roll(115, 51, 61, 11, 2.3, SASH, -PI, PI, last)
		for s in [-1, 1]:
			# Sew the quarters into the vamp along the actual curved upper.
			var seam: Array[Vector3] = []
			var angles := [1.48, 1.47, 1.41, 1.31, 1.12, .83, .4]
			for i in angles.size():
				var a: float = s * angles[i]
				var row: Array = upper[i]
				var point := Vector3(row[1] * sin(a), row[0], row[2] * cos(a) + row[3])
				seam.append(last.call(point, a, i))
			_cord(seam, 1.6, LINING)
			var lace := [Vector3(s*16,74,126), Vector3(-s*16,84,110),
					Vector3(s*16,95,93), Vector3(-s*16,106,78)]
			for i in 3:
				var a: Vector3 = lace[i]
				var b: Vector3 = lace[i+1]
				_cord([a, (a+b)*.5 + Vector3(0, 5 + s, 5 + s), b], 2.2, SASH)
			_cord([lace[3], Vector3(1,111,82), Vector3(s*7,114,86),
					Vector3(s*23,99,94), Vector3(s*33,87,99), Vector3(s*36,76+5*s,107)], 2.3, SASH)
		_stud(Vector3(1,112,83), 5.5, SASH)
