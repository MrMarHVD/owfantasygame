extends TreeGenerator
## A reusable upper bole's tier of redwood boughs. Old snags below the
## crown give way to hanging sprays and finally short upright shoots.

# Use the same random stream for both passes. Samples near unoccupied
# branch tips survive even in the coarser shadow grid.
var _occupied := {}
var _shadow := false


func grow(variant: int, shadow := false) -> Dictionary:
	_shadow = shadow
	_occupied.clear()
	_rng.seed = 90765 + variant * 173
	_params = TreeSpecies.SPRUCE
	_height = 100.0
	_lod = Lod.FAR
	_crown_center = Vector3.UP * 69
	_crown_radii = Vector3(11, 34, 11)
	var limbs := SurfaceArrays.new()
	var fans := SurfaceArrays.new()
	var base := _rng.randf_range(25, 44)
	for i in 98:
		var ratio := (i + _rng.randf()) / 98.0
		var heading := GOLDEN_ANGLE * i + _rng.randf_range(-.4, .4)
		var axis := Vector3.RIGHT.rotated(Vector3.UP, heading)
		var y := lerpf(base, 99.0, ratio)
		var spread := sqrt(1.0 - ratio) * _rng.randf_range(8.0, 14.0)
		var live := _rng.randf() < .45 + ratio * 1.2
		_bough(limbs, fans, y, axis, spread if live else spread * .45, live)
	for i in 11:
		var axis := Vector3.RIGHT.rotated(Vector3.UP, i * GOLDEN_ANGLE)
		_bough(limbs, fans, _rng.randf_range(9., base), axis, _rng.randf_range(4.2, 8.3), false)
	return {"bark": limbs.to_mesh_arrays(), "leaves": fans.to_mesh_arrays()}


func _bough(limbs: SurfaceArrays, fans: SurfaceArrays, y: float, axis: Vector3, spread: float, live: bool) -> void:
	if not live:
		_snag(limbs, Vector3.UP * y, axis, spread)
		return
	# Short twigs taper with the treetop. Their smaller cell size must
	# never collide with an unrelated cell in the main crown grid.
	var spacing := minf(1., spread / 8.) * (2.8 if _shadow else 1.15)
	var occupied := _occupied if spread >= 8. else {}
	var bough := Branch.new()
	bough.depth = 1
	bough.phase = _rng.randf()
	bough.length = spread
	var side := axis.cross(Vector3.UP)
	var droop := _rng.randf_range(-.28, .15) + .4 * smoothstep(66., 100., y)
	var girth := _rng.randf_range(.14, .39) * minf(1., spread / 5.)
	var bend := _rng.randf_range(-.23, .23)
	for j in 5:
		var t := j * .25
		var stem := axis * t + side * bend * t * t
		var height := droop * t + .16 * t * cos(TAU * t)
		var p := Vector3.UP * y + (stem + Vector3.UP * height) * spread
		bough.points.append(p)
		bough.radii.append(girth * (1. - .88 * t))
		bough.sway.append(.16 * t)
		if j < 2:
			continue
		for k in 6:
			var tangent := axis.rotated(Vector3.UP, (k - 2.5) * .47)
			tangent.y = droop + _rng.randf_range(-.36, .5)
			var size := _rng.randf_range(.35, .75) * minf(8., spread)
			_emit_leaf_card(fans, {"position": p, "tangent": tangent, "sway": .19,
					"phase": bough.phase, "size": size * (1.19 if _shadow else 1.)}, occupied, spacing)
	_emit_tube(limbs, bough, girth, false)


## Broken limbs end in short, blunt tears. A surviving fork kicks up or
## hangs downward at the break, leaving daylight between the two tips.
func _snag(limbs: SurfaceArrays, origin: Vector3, axis: Vector3, span: float) -> void:
	var width := _rng.randf_range(.19, .38)
	var up := Vector3.UP * _rng.randf_range(-.35, .43)
	var elbow := origin + (axis + up) * span * .62
	var arm := axis.rotated(Vector3.UP, _rng.randf_range(-.7, .7))
	arm.y = _rng.randf_range(-.66, .62)
	var bend := elbow + arm * span * .27
	var tip := bend + (arm + Vector3.UP * .48) * span * .11
	_broken(limbs, [origin, elbow, bend, tip], width)
	if _rng.randf() < .76:
		var axis2 := arm.rotated(Vector3.UP, _rng.randf_range(.75, 1.7))
		axis2.y = _rng.randf_range(.3, .86) * (-1. if arm.y > 0. else 1.)
		var offshoot := elbow + axis2 * span * .24
		_broken(limbs, [elbow, offshoot, offshoot + (axis2 - arm * .37) * span * .12], width * .42)


func _broken(limbs: SurfaceArrays, path: PackedVector3Array, girth: float) -> void:
	var stem := Branch.new()
	stem.depth = 1
	stem.phase = _rng.randf()
	stem.length = path[0].distance_to(path[-1])
	stem.points = path
	for i in path.size():
		stem.radii.append(girth * lerpf(1., .38, float(i) / (path.size() - 1)))
		stem.sway.append(0.)
	stem.points.append(path[-1] + path[-2].direction_to(path[-1]) * girth * .19)
	stem.radii.append(0.)
	stem.sway.append(0.)
	_lod = Lod.NEAR
	_emit_tube(limbs, stem, girth, false)
	_lod = Lod.FAR
