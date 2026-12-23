extends RefCounted
## Sizes are in metres. The origin is the contact point on the dish or board.


static func apple(m: CityMesh, p: Vector3, radius: float, color: StringName, index: int) -> void:
	var r := radius * (0.92 + 0.07 * sin(index * 2.4))
	var h := radius * (1.78 + 0.15 * cos(index * 3.4))
	m.lathe(p, [Vector2(0, h * .06), Vector2(r * .45, 0), Vector2(r * .74, h * .12),
			Vector2(r, h * .52), Vector2(r * .95, h * .79), Vector2(r * .67, h * .98),
			Vector2(r * .38, h), Vector2(0, h * .84)], color, 12)
	var radial := Vector3.RIGHT.rotated(Vector3.UP, 2.4 * index + 0.3)
	var across := radial.cross(Vector3.UP)
	var top := p + Vector3.UP * (h + r * .23) + radial * r * .15
	m.cylinder(p + Vector3.UP * h * .82, top, .058 * r, .041 * r, &"walnut", 5)
	if index % 3 == 1:
		return
	var tip := top + radial * (r * .86) - Vector3.UP * r * .13
	var mid := top.lerp(tip, .45) + Vector3.UP * r * .18
	for side: float in [-1.0, 1.0]:
		var edge := mid + across * side * r * .24 - Vector3.UP * r * .07
		m.tri(top, mid, edge, &"leaf")
		m.tri(mid, tip, edge, &"leaf_dark")


## Offset scores follow the curved crust, leaving a narrow sliver of crumb.
static func loaf(m: CityMesh, base: Vector3, radii: Vector3) -> void:
	var old := m.frame
	m.frame = old.translated_local(base).scaled_local(radii)
	m.lathe(Vector3.ZERO, [Vector2(.71, 0), Vector2(.96, .26), Vector2(1, .72),
			Vector2(.91, 1.23), Vector2(.72, 1.60), Vector2(.39, 1.88), Vector2(0, 2)],
			&"cedar", 16, {0: &"oak"})
	for score in range(-1, 2):
		var prev := Vector3.ZERO
		var span := Vector3.ZERO
		for i in 7:
			var z := (i - 3) * .17
			var x := score * .32 + z * .24
			var crown := Vector3(x, 2.02 - .82 * (z * z + x * x), z)
			var edge := Vector3(.053, -.087 * x, 0) * sin(PI * i / 6.0)
			if i == 1:
				m.tri(prev, crown - edge, crown + edge, &"sand")
			elif i == 6:
				m.tri(prev - span, crown, prev + span, &"sand")
			else:
				m.quad(prev - span, crown - edge, crown + edge, prev + span, &"sand")
			prev = crown
			span = edge
	m.frame = old
