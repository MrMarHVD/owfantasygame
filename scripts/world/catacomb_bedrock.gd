class_name CatacombBedrock
extends RefCounted
## Leave the seam between worked stone and natural rock exposed. A single
## dipping bed continues through the corners, spalling off over the lintels.

class Fault extends CaveMouth:
	static var _bed_material: ShaderMaterial

	func expose(room: Node3D, key: int, kind: StringName, doors: int) -> void:
		_rng.seed = key ^ 0xBED
		_tilt = _rng.randf_range(-.21, .19)
		var split := _rng.randf_range(0, TAU)
		if kind in [&"vestibule", &"gallery"]:
			split = PI * .5
		var vault := CatacombVault.crown_height(key, kind)
		var rise := vault + .24 - CatacombVault.SPRING
		_scree.begin(Mesh.PRIMITIVE_TRIANGLES)
		_scree.set_color(Color(.76, 0, 0))
		for side in 4:
			var turn := Basis(Vector3.UP, -side * PI * .5)
			var opening := doors & (1 << side)
			# A buried corner and a few isolated teeth of the old fault.
			var seam := _rng.randf_range(.32, .95)
			var y := -.08
			while y < 4.8:
				var h := _rng.randf_range(.28, .74)
				var r := seam + _rng.randf_range(.06, .36)
				_slab(_scree, turn * Vector3(5.96, y, -5.99), Vector3(r, h, r))
				y += h * 1.25
			for j in 10:
				var x := (j - 4.5) * 1.18
				var h := _rng.randf_range(.46, 1.04)
				var base := 4.18 + .25 * sin(x + split)
				if opening and absf(x) < 3.0:
					base += 1.14 - .17 * absf(x)
				_slab(_scree, turn * Vector3(x, base + h * .46, -5.84),
						Vector3(1.34, h, 1.28))
			for j in 7:
				var x := _rng.randf_range(-5.4, 5.4)
				if opening and absf(x) < 2.16:
					continue
				var radius := _rng.randf_range(.15, .61)
				_slab(_scree, turn * Vector3(x, .03, -5.8), Vector3(radius, radius*.72, radius))
			# Some bays have broken through to a rough wall beside the door.
			if opening and _rng.randf() < .78:
				var flank := -1 if _rng.randi() & 1 else 1
				for j in 8:
					var p := Vector3(flank * _rng.randf_range(3.1, 4.8), .38 + .48 * j, -6.08)
					var radii := Vector3(1.24, _rng.randf_range(.4, .97), .75)
					_slab(_scree, turn * p, radii if side % 2 == 0 else Vector3(radii.z, radii.y, radii.x))
		# Follow a fracture overhead instead of tracing the squared room.
		for j in 13:
			var p := Vector3((j-6)*.88, 0, sin(j*.83) * .62).rotated(Vector3.UP, split)
			var span := maxf(absf(p.x), absf(p.z))
			p.y = CatacombVault.SPRING + rise * sqrt(1.0 - span * span / 36.0)
			_slab(_scree, p, Vector3(1.24, _rng.randf_range(.46, 1.03), 1.14))
		# Low fans of grit spreading over sunken flags. The tall material
		# stays at the edges so the capsule can cross on the main floor.
		for j in 7:
			var axis := Vector3.BACK.rotated(Vector3.UP, _rng.randf_range(0, TAU))
			var center := axis * _rng.randf_range(2.6, 5.1)
			for stone in 14:
				var p := center + axis * _rng.randf_range(-.62,.63) + axis.cross(Vector3.UP) * _rng.randf_range(-1.12, 1.12)
				var r := _rng.randf_range(.06,.33)
				_slab(_scree, p - Vector3.UP * .017, Vector3(r, r * .22, r * .7))
		if not _bed_material:
			_bed_material = _rock(false)
		_attach(room, "Bedrock", _scree, _bed_material, 0)


static func build(room: Node3D, site_seed: int, kind: StringName, doors: int) -> void:
	Fault.new().expose(room, site_seed, kind, doors)
