extends RefCounted
## Furniture details go into the existing room batch. Use the same footprint
## and contact heights as the square stock so props and joinery still fit.


## Plane both edges around a board and ease its corners. Rotate the frame
## for doors and drawer fronts so their raised panels catch sidelight.
static func board(m: CityMesh, center: Vector3, size: Vector3, wood: StringName,
		bevel := 0.009, basis := Basis.IDENTITY) -> void:
	var first := m.vertices.size()
	var half := size * 0.5
	var cut := minf(bevel, half[half.min_axis_index()] * 0.8)
	var prev := PackedVector3Array()
	for j in 4:
		var cap := j == 0 or j == 3
		var inset := cut if cap else 0.0
		var x := half.x - inset
		var y := (half.y if cap else half.y - cut) * (-1.0 if j < 2 else 1.0)
		var z := half.z - inset
		var r := minf(cut * 1.45 - inset * 0.58, minf(x, z) * 0.7)
		var ring := PackedVector3Array([
			Vector3(x, y, z - r), Vector3(x - r, y, z), Vector3(-x + r, y, z),
			Vector3(-x, y, z - r), Vector3(-x, y, -z + r), Vector3(-x + r, y, -z),
			Vector3(x - r, y, -z), Vector3(x, y, -z + r)])
		for i in 8:
			ring[i] = center + basis * ring[i]
		if j > 0:
			for i in 8:
				var start := m.vertices.size()
				m.quad(prev[i - 1], ring[i - 1], ring[i], prev[i], wood)
				if j == 3 and wood in [&"oak", &"cedar", &"wood", &"walnut"]:
					rub(m, start, .09)
		if cap:
			var face := ring.duplicate()
			if j == 3:
				face.reverse()
			m.quad(face[0], face[1], face[2], face[3], wood)
			m.quad(face[0], face[3], face[4], face[7], wood)
			m.quad(face[4], face[5], face[6], face[7], wood)
		prev = ring
	m.finish_stock(first, center, size, wood, basis)


## A short foot, a tapering shaft, then the swell under the apron.
static func leg(m: CityMesh, base: Vector3, h: float, r: float, wood: StringName) -> void:
	m.lathe(base, [Vector2(r * .76, 0), Vector2(r * .84, h * .06),
			Vector2(r * .59, h * .11), Vector2(r * .83, h * .58), Vector2(r * .62, h * .65),
			Vector2(r, h * .72), Vector2(r, h * .77), Vector2(r * .76, h * .81),
			Vector2(r * .88, h)], wood, 8 if r < .05 else 12, {5: &"walnut"})


## High points lose stain first. Preserve the finish ID in vertex alpha.
static func rub(m: CityMesh, first: int, amount: float) -> void:
	for i in range(first, m.vertices.size()):
		var c := m.colors[i]
		var grain := .48 + .52 * sin(m.vertices[i].dot(Vector3(12.7, 31.1, 47.6)))
		m.colors[i] = c.lerp(Color(.87, .69, .46, c.a), amount * grain)
