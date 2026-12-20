extends "res://scripts/ui/map/map_atlas.gd"
## Local survey of the glacier, the outwash and the surrounding divide.
## All builders finish before the tile workers see the survey arrays.

const Land := preload("res://scripts/world/frostfall/land.gd")
const Ice := preload("res://scripts/world/frostfall/ice.gd")
const Peaks := preload("res://scripts/world/frostfall/peaks.gd")
const ICE := Color("a5c6c5")
const KEY := {"Ice": ICE, "Shingle": MEADOW, "Meltwater": LAKE, "Rock": HIGHLAND}
const STUDY := 165.0

var land: Land
var _front := PackedFloat32Array()
var _features: Array[Survey.Site] = []
var _extent := PackedFloat32Array()


func install(player: CharacterBody3D, terrain: Land) -> void:
	land = terrain
	has_ruins = false
	has_caves = false
	_survey()
	player.get_node("Inventory/Map").configure(self, "Frostfall", KEY, [.125, .25, .5, 1.0, 2.0], .45)


func opening_center(_player: Vector2) -> Vector2:
	return Vector2(0, 9)


func _mark(kind: StringName, point: Vector2, radius: float, title := "") -> void:
	_features.append(Survey.Site.new(kind, point, title))
	_extent.append(radius)


func _survey() -> void:
	if not land.ice_sheet.is_empty():
		# Rasterize the lip once at the finest map resolution. In places
		# where the wall folds back on itself, keep the outermost fold.
		_front.resize(roundi(184.0 / FINEST) + 1)
		_front.fill(-INF)
		for i in range(1, land.ice_sheet.size()):
			var a := land.ice_sheet[i - 1]
			var b := land.ice_sheet[i]
			var start := roundi((a.x + 92) / FINEST)
			var end := roundi((b.x + 92) / FINEST)
			for j in range(mini(start, end), maxi(start, end) + 1):
				var t := inverse_lerp(start, end, j) if start != end else 0.0
				_front[j] = maxf(_front[j], lerpf(a.z, b.z, t))
		_mark(&"ice_cave", Vector2(Ice.PORTAL, Ice.LIP), 12, "Ice Gate")
		_mark(&"glacier", Vector2(23, -54), 55, "Frostfall Glacier")
	# Put the channel symbol on the thalweg of the western braid.
	var west := -22.0
	for i in 88:
		var x := -22.0 + i * .25
		if land.channel(x, 18) < land.channel(west, 18):
			west = x
	_mark(&"braid", Vector2(west, 18), 8, "Meltwater")
	# The highest vertex of each spur is often offset from its seed.
	var xs := land.range_x
	var zs := land.range_z
	for spur: Vector4 in Peaks.DIVIDE + Peaks.SPURS:
		var peak := Vector3.ZERO
		for row in range(zs.bsearch(spur.y - 40), zs.bsearch(spur.y + 40)):
			for col in range(xs.bsearch(spur.x - 40), xs.bsearch(spur.x + 40)):
				var point := land.range_vertices[row * xs.size() + col]
				if point.y > peak.y:
					peak = point
		if peak.y > 0.0:
			_mark(&"peak", Vector2(peak.x, peak.z), peak.y * .1)
	for kind: StringName in [&"glacier", &"boulder"]:
		var sorted: Array = Array(land.seracs if kind == &"glacier" else land.erratics)
		sorted.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.z > b.z)
		for item: Vector3 in sorted:
			_mark(kind, Vector2(item.x, item.y), item.z)
	for bloom in land.blooms:
		_mark(&"flower", bloom, .4)


## Preserve exact positions. As the view widens, yield to larger formations.
func request(center: Vector2, span: Vector2, metres_per_pixel: float) -> void:
	super(center, span, metres_per_pixel)
	landmarks.clear()
	var gap := 110.0 * view_units if span.x > 200 * view_units else 34.0 * view_units
	for i in _features.size():
		var site := _features[i]
		if site.kind == &"glacier" and site.label.is_empty() and view_units > .16:
			continue
		if _extent[i] < view_units * 10.0 or not view_bounds.has_point(site.position):
			continue
		var clear := true
		for other in landmarks:
			if site.position.distance_squared_to(other.position) < gap * gap:
				clear = false
				break
		if clear:
			landmarks.append(site)


func _new_tile() -> SurveyedTile:
	var tile := Relief.new()
	tile.land = land
	tile.front = _front
	return tile


class Relief extends SurveyedTile:
	var land: Land
	var front: PackedFloat32Array

	## Interpolate on the same diagonal as the triangular collision mesh.
	func _mountain(x: float, z: float) -> float:
		var xs := land.range_x
		var zs := land.range_z
		var i := xs.bsearch(x)
		var j := zs.bsearch(z)
		if i <= 0 or i >= xs.size() or j <= 0 or j >= zs.size():
			return -INF
		var u := inverse_lerp(xs[i - 1], xs[i], x)
		var v := inverse_lerp(zs[j - 1], zs[j], z)
		var k := j * xs.size() + i
		var points := land.range_vertices
		var east := points[k - xs.size()].y
		var south := points[k - 1].y
		if u + v < 1:
			return points[k - xs.size() - 1].y * (1 - u - v) + east * u + south * v
		return points[k].y * (u + v - 1) + east * (1 - v) + south * (1 - u)


	## Resample the crevassed top in the regular coordinates of its grid.
	func _ice(x: float, z: float) -> float:
		var col := clampf((x + 90) * 2.0, 0, Ice.COLUMNS - 1.001)
		var row := clampf((Ice.LIP - 6.0 - z) / Ice.STEP, 0, Ice.ROWS - Ice.FACE - .001)
		var k := int(row) * Ice.COLUMNS + int(col)
		var points := land.ice_top
		var a := lerpf(points[k].y, points[k + 1].y, col - int(col))
		k += Ice.COLUMNS
		var b := lerpf(points[k].y, points[k + 1].y, col - int(col))
		return lerpf(a, b, row - int(row))


	func paint(key: Vector3i) -> void:
		var step := sample_step(key.z)
		var start := (Vector2(key.x, key.y) * SIZE - Vector2.ONE * .5) * step
		image = Image.create_empty(EDGE, EDGE, false, Image.FORMAT_RGB8)
		var north := PackedFloat32Array()
		north.resize(EDGE)
		for row in EDGE:
			var z := start.y + row * step
			var west := 0.0
			for col in EDGE:
				var x := start.x + col * step
				var distance := maxf(absf(x), absf(z))
				var h := -INF if absf(x) < 65 and absf(z) < 126 else _mountain(x, z)
				var color := HIGHLAND.lerp(RIDGE, smoothstep(35, 140, h))
				var edge := roundi((x + 92) / FINEST)
				if edge >= 0 and edge < front.size() and z >= -STUDY and z <= front[edge]:
					var top := _ice(x, z)
					if top >= h:
						h = top
						color = ICE
				elif distance <= STUDY:
					var p := land.surface(x, z)
					if p.x >= h:
						h = p.x
						if p.y < 0.0:
							color = SHOAL.lerp(LAKE, smoothstep(0, 1.4, -p.y))
						else:
							color = BEACH.lerp(MEADOW, smoothstep(0, 2, p.y))
							color = color.lerp(HIGHLAND, smoothstep(6, 20, p.y))
				elif not is_finite(h):
					image.set_pixel(col, row, Color("524b40"))
					continue
				else:
					color *= .61
				if distance <= STUDY and STUDY - distance < step * 1.5:
					color = RIDGE
				if row and col:
					var rise := (h - west + h - north[col]) * .16 / step
					color *= 1.0 + rise / (1.0 + absf(rise) * 3.1)
				image.set_pixel(col, row, color)
				north[col] = h
				west = h
		if step <= 1.0:
			_deposits(land.erratics, HIGHLAND.darkened(.22), start, step)
			_deposits(land.seracs, ICE, start, step)


	## A soft ink wash marks each block even where the larger glyphs
	## have been suppressed to keep its neighbours legible.
	func _deposits(rocks: PackedVector3Array, tint: Color, start: Vector2, step: float) -> void:
		for p in rocks:
			if p.z < step or absf(p.y) > STUDY:
				continue
			var center := (Vector2(p.x, p.y) - start) / step
			var r := p.z / step
			var skew := .23 * sin(p.x * 5.72 + p.y * 3.1)
			if center.x < -r or center.y < -r or center.x >= EDGE + r or center.y >= EDGE + r:
				continue
			for y in range(maxi(0, ceili(center.y - r)), mini(EDGE, ceili(center.y + r))):
				for x in range(maxi(0, ceili(center.x - r)), mini(EDGE, ceili(center.x + r))):
					var d := (Vector2(x, y) - center) / r
					d.x += d.y * skew
					var cut := maxf(absf(d.x + .08 * d.y), absf(d.y - d.x * skew * 2.0))
					cut = maxf(cut, (absf(d.x) + absf(d.y)) * .68)
					var intensity := 1.0 - smoothstep(.48, .75, cut)
					var face := .9 if d.x > .34 - d.y * skew else 1.0
					var pigment := tint * face * (1.0 - .18 * (d.x + d.y))
					image.set_pixel(x, y, image.get_pixel(x, y).lerp(pigment, intensity * .83))
