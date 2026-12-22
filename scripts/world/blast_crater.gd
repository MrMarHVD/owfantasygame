extends RefCounted
## Shared blast profile in metres. Combine overlapping cuts with maxf so a
## barrage cannot dig a vertical shaft. The rim and floor both meet flat.
static func depth(offset: Vector2, radius: float) -> float:
	if radius <= 0.0 or offset.length_squared() >= radius * radius:
		return 0.0
	var t := offset.length() / radius
	# Irregular shoulders taper into the undisturbed ground at the perimeter.
	var p := offset * (4.0 / radius)
	var fracture := sin(2.1 * p.x + 0.9 * p.y) * cos(1.7 * p.y - 0.4 * p.x)
	t += 0.23 * fracture * t * (1.0 - t)
	return 0.33 * radius * (1.0 - smoothstep(0.05, 1.0, t))
