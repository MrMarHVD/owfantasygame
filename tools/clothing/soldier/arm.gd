extends "res://tools/clothing/soldier/forge.gd"
## Floating winged pauldrons over quilted gambeson sleeves and cross-wrapped leather.


func build() -> void:
	for side: String in ["Left", "Right"]:
		var hand := 1.0 if side == "Left" else -1.0
		var upper := side + "UpperArm"
		var lower := side + "LowerArm"
		_sleeve(upper, lower, hand)
		_vambrace(lower, hand)
		_pauldron(upper, side + "Shoulder", hand)


func _sleeve(upper: String, lower: String, hand: float) -> void:
	var base := _limb(upper)
	_bind(upper, lower, func(p: Vector3) -> float:
		return smoothstep(216.0, 319.0, -(base.affine_inverse() * p).y))
	frame = base
	# Sew the diamonds into a continuous sleeve. Local dimples and the broad
	# folds bunched at the elbow follow the same two bones as the body.
	var rows := []
	for i in 37:
		var h := -372.0 + 9.0 * i
		var girth := 52.0 + 6.0 * smoothstep(-212, -130, h) + 7.0 * smoothstep(-123, -56, h)
		var shade := lerpf(0.55, 0.92, smoothstep(-380, -330, h)) - 0.29 * smoothstep(-150, -62, h)
		rows.append([h, girth, girth + 4.5, 0, shade])
	var quilt := func(p: Vector3, t: float, _i: int) -> Vector3:
		var bulge := absf(cos(t * 4.0) - cos((p.y + 372) * TAU / 72))
		var elbow := exp(-pow((p.y + 285) / 62.0, 2.0))
		var fold := p.y * 0.18 + hand * sin(2.0 * t + p.y * 0.061)
		var puff := 6.8 * sqrt(bulge) + elbow * (5.0 + 5.2 * sin(fold))
		p.y += 3.7 * sin(t * 3.0 + p.y * 0.035) * elbow
		return p + Vector3(sin(t), 0, cos(t)) * puff
	var start := colors.size()
	_shell(CLOTH, rows, 32, 0, -PI, PI, quilt)
	for i in rows.size():
		for j in 33:
			var k := start + 33 * i + j
			# Match the shader's diagonal stitch pitch through the gathered elbow.
			coords[k] = Vector2(360.0 * j / 32.0, rows[i][0])
			if (j + i) % 8 == 0 or (j - i) % 8 == 0:
				colors[k].g *= .63
	_bind(upper)
	frame = base
	_shell(HIDE, [[-88, 67, 71, 0, .48], [-78, 76, 80, 0, .86], [-14, 78, 82, 0],
			[26, 72, 70, 0, .78], [55, 54, 52, 0, .46], [65, 1, 1, 0, .32]])
	_roll(-77, 76, 80, 0, 2.0, HIDE)


func _vambrace(lower: String, hand: float) -> void:
	_bind(lower)
	frame = _limb(lower)
	_shell(HIDE, [[-277, 31, 33, 0, .4], [-270, 38, 41, 0, .8], [-239, 35, 38, 0, .66],
			[-195, 39, 42, 0, .75], [-144, 46, 49, 0, .78], [-92, 54, 57, 0, .88],
			[-76, 57, 60, 0, .57], [-68, 51, 54, 0, .44]], 24)
	# Two opposed helices. The upper layer passes over both the first strap
	# and its return. The bindings at the wrist and elbow cover the cut ends.
	for layer in 2:
		var pitch := (1.0 if layer == 0 else -1.0) * hand
		var ribbon := func(p: Vector3, t: float, _i: int) -> Vector3:
			var h := -166.0 + p.y + t * pitch * 8.8
			var radius := _wrap_radius(h) + layer * 3.0 + p.x * sin(t) + p.z * cos(t)
			return Vector3(radius * sin(t), h, (radius + 3.0) * cos(t))
		_shell(HIDE, [[-10, .1, .1, 0, .34], [-9, 3, 3, 0, .93], [-7, 3.3, 3.3, 0, 1.15],
				[6, 3.6, 3.6, 0, 1.0], [9, 3.1, 3.1, 0, 1.24], [10, .1, .1, 0, .5]],
				72, 0, -TAU * 1.5, TAU * 1.5, ribbon)
	for h in [-250.0, -84.0]:
		var r := _wrap_radius(h) + 7
		_shell(HIDE, [[h-14, r-5, r-2, 0, .3], [h-12, r+1, r+4, 0, .97],
				[h+9, r+3, r+6, 0, 1.05], [h+12, r-5, r-2, 0, .47]])
		_roll(h-10, r+1, r+4, 0, 1.3, HIDE)
		_roll(h+8, r+3, r+6, 0, 1.3, HIDE)
		_stud(Vector3(hand * .69 * (r + 3), h, .724 * (r + 6)), 3.5, GUNMETAL)


func _wrap_radius(h: float) -> float:
	return 35.0 + 22 * pow(clampf((h+240) / 164.0, 0.0, 1.0), 1.3)


func _pauldron(upper: String, shoulder: String, hand: float) -> void:
	var base := _limb(upper)
	_bind(upper, shoulder, func(p: Vector3) -> float:
		return smoothstep(-155, 75, (base.affine_inverse() * p).y) * .73)
	frame = base
	var outside := PI * .5 * hand
	# Each overlapping lame turns down at a forged point and flares back
	# up towards the armpit. The paired ridges sweep towards the chest.
	for i in 3:
		var h := -142 + i * 40
		var x := 78 + i * 10
		var z := 85 + i * 11
		var arc := 1.87 + i * .11
		var edge := func(p: Vector3, t: float, _j: int) -> Vector3:
			var a := absf(t - outside)
			var lip := 1.0 - smoothstep(h+6, h+61, p.y)
			var tooth := maxf(0, 1.0 - absf(a - [0.47, 0.08, 0.92][i]) / .51)
			p.y += (8.0 * a * a - 38.0 * tooth - i * 4.0) * lip
			var flare := (19.0 * tooth + 3.0) * lip
			return p + Vector3(sin(t), 0, cos(t)) * flare
		_shell(STEEL, [[h, x-6, z-6, 0, .33], [h+6, x, z, 0], [h+13, x-3, z-2, 0, .98],
				[h+32, x-7, z-5, 0, .72], [h+61, x-8, z-6, 0, .42]], 32, 0, outside-arc, outside+arc, edge)
		_roll(h+4, x, z, 0, 3.1, GOLD, outside-arc, outside+arc, edge)
	# Raised crown. Draw the apex inwards to a swept spear point and
	# hammer a central arris into both sides of the curved cap.
	var crown := func(p: Vector3, t: float, _j: int) -> Vector3:
		var peak := smoothstep(45, 122, p.y)
		var ridge := pow(maxf(0, 1.0 - absf(cos(t)) * 4), 1.6)
		var facet := maxf(0, 1.0 - absf(sin(t)*hand - .383) * 5.0)
		var root := 1.0 - smoothstep(-13, 68, p.y)
		p.y += root * (-30 * sin(t) * hand + 12 * absf(cos(t)))
		p.x += hand * (19 * peak + 9 * ridge * (1.0 - peak))
		p.z *= 1 + .055 * ridge + .077 * facet * (1.0 - peak)
		return p
	_shell(STEEL, [[-27, 92, 96, 0, .4], [-19, 109, 116, 0], [0, 106, 112, 0],
			[25, 94, 100, 0], [49, 78, 83, 0], [78, 43, 46, 0], [95, 21, 23, 0],
			[109, 8, 8, 0], [123, .8, .8, 0]], 32, 0, -PI, PI, crown)
	_roll(-20, 109, 116, 0, 3.6, GOLD, -PI, PI, crown)
