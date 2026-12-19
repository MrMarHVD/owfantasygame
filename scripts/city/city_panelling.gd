extends RefCounted
## The room side of the enclosed staircase. Keep all fittings inside the
## partition length and use the same trade and wool as the upper rooms.

const Joinery := preload("res://scripts/city/city_joinery.gd")
const Pottery := preload("res://scripts/city/city_pottery.gd")
const WIDTH := 3.54


static func build(m: CityMesh, lot: Dictionary, trade: CityStudio.Trade) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(lot.seed) ^ 0xB471
	var old := m.frame
	var wall := Vector3(lot.width * .5 - .25 - CityStair.WIDTH, 0, (CityStair.BACK + CityStair.FRONT) * .5)
	m.frame = old * Transform3D(Basis(Vector3.UP, -PI * .5), wall)
	var wood: StringName = [&"oak", &"wood", &"walnut"][rng.randi_range(0, 2)]
	var cloth: StringName = CityPaint.WOOL[lot.seed % CityPaint.WOOL.size()]
	_panels(m, wood, rng)
	var offset := rng.randf_range(-.25, .25)
	var shelf := Vector3(offset, rng.randf_range(2.24, 2.32), 0)
	var base := m.frame
	m.frame = base.translated_local(shelf)
	_shelf(m, wood, rng, trade, cloth)
	m.frame = base.translated_local(Vector3(-offset * .48, 1.485, 0))
	match trade:
		CityStudio.Trade.SCRIBE:
			_landscape(m, rng)
		CityStudio.Trade.HERBALIST:
			_specimens(m, rng)
		CityStudio.Trade.WEAVER:
			_kilim(m, cloth)
	m.frame = old


static func _panels(m: CityMesh, wood: StringName, rng: RandomNumberGenerator) -> void:
	var count := rng.randi_range(5, 8)
	var width := WIDTH / count
	var h := rng.randf_range(.75, .89)
	m.box(Vector3(0, h * .5, .009), Vector3(WIDTH, h - .016, .022), &"walnut")
	for i in count:
		var x := (i + .5) * width - WIDTH * .5
		var size := Vector3(width - .078, .023, h - .214)
		Joinery.board(m, Vector3(x, h * .5 + .023, .029), size, wood, .009, Basis(Vector3.RIGHT, PI * .5))
	for i in count + 1:
		var x := i * width - WIDTH * .5
		m.box(Vector3(x, h * .5 + .024, .035), Vector3(.053, h - .132, .041), wood)
		for y: float in [.137, h - .089]:
			var pin := Vector3(x, y, .055)
			m.cylinder(pin, pin + Vector3.BACK * .002, .01, .009, &"walnut", 7)
	m.box(Vector3(0, .059, .033), Vector3(WIDTH + .07, .104, .069), &"walnut")
	m.box(Vector3(0, h - .025, .031), Vector3(WIDTH + .068, .069, .062), wood)
	Joinery.board(m, Vector3(0, h + .028, .044), Vector3(WIDTH + .11, .048, .088), &"walnut")


## A high display ledge on two pegged brackets. Hand-bound volumes, stoppered
## jars and wound bobbins use the same narrow strip above head height.
static func _shelf(m: CityMesh, wood: StringName, rng: RandomNumberGenerator,
		trade: CityStudio.Trade, dye: StringName) -> void:
	Joinery.board(m, Vector3(0, -.032, .132), Vector3(1.94, .064, .264), wood)
	for side: float in [-1, 1]:
		var heel := Vector3(.764 * side, -.226, .024)
		m.box(heel + Vector3.UP * .043, Vector3(.086, .244, .052), &"walnut")
		m.beam(heel, heel + Vector3(0, .18, .185), .053, .052, wood)
		m.cylinder(heel, heel + Vector3.BACK * .045, .014, .014, &"iron", 8)
	var pitch := rng.randf_range(.222, .252)
	var count := rng.randi_range(5, 7)
	for i in count:
		var x := (i - (count - 1) * .5) * pitch + rng.randf_range(-.012, .012)
		var p := Vector3(x, 0, rng.randf_range(.113, .148))
		var h := rng.randf_range(.16, .255)
		match trade:
			CityStudio.Trade.SCRIBE:
				if i == 1 or i == count - 1:
					for j in 3:
						var a := p + Vector3((j - 1) * .053, 0, 0)
						var length := h * rng.randf_range(.92, 1.26)
						m.box(a + Vector3.UP * length * .5, Vector3(.05, length, .154), &"umber" if j else dye)
						for y: float in [.025, length - .035, length - .055]:
							m.box(a + Vector3(0, y, .078), Vector3(.049, .006, .004), &"ochre")
					continue
				for j in rng.randi_range(2, 5):
					var tilt := Basis(Vector3.UP, rng.randf_range(-.11, .11))
					var cover := dye if (i + j) % 3 == 0 else &"umber"
					p.x += rng.randf_range(-.005, .005)
					m.box(p + Vector3.UP * .025, Vector3(.16, .038, .174), &"linen", tilt)
					for y: float in [.003, .047]:
						m.box(p + Vector3.UP * y, Vector3(.178, .006, .183), cover, tilt)
					m.box(p + tilt * Vector3(0, .025, .088), Vector3(.178, .044, .009), cover, tilt)
					p += Vector3.UP * .05
			CityStudio.Trade.HERBALIST:
				if i == 1 or i == 4:
					Pottery.vase(m, p, h, &"cream", i % 4)
					for j in 5:
						var a := p + Vector3.UP * (h - .012)
						var b := a + Vector3((j - 2) * .048, rng.randf_range(.129, .238), .035)
						m.cylinder(a, b, .004, .002, &"sage", 5)
						m.cylinder(b.lerp(a, .34), b, .016, .008, &"heather", 7)
				else:
					Pottery.jar(m, p, h, &"leaf_dark" if i % 2 else &"terracotta", false)
			CityStudio.Trade.WEAVER:
				m.cylinder(p, p + Vector3.UP * h, .033, .033, &"oak", 8)
				m.lathe(p, [Vector2(.029, .015), Vector2(.073, .029), Vector2(.079, h * .59),
						Vector2(.065, h - .031), Vector2(.032, h - .019)], dye if i % 2 else &"linen", 12)


static func _frame(m: CityMesh, w: float, h: float) -> void:
	m.box(Vector3(0, 0, .016), Vector3(w, h, .029), &"linen")
	for side: float in [-1, 1]:
		m.box(Vector3(0, side * h * .5, .037), Vector3(w + .064, .042, .065), &"walnut")
		m.box(Vector3(side * w * .5, 0, .037), Vector3(.042, h - .043, .065), &"walnut")
		m.box(Vector3(0, side * (h * .5 - .026), .048), Vector3(w - .042, .011, .018), &"gold")
		m.box(Vector3(side * (w * .5 - .026), 0, .048), Vector3(.011, h - .064, .018), &"gold")


## Cut-paper ridges, a low sun and a dark line of firs.
static func _landscape(m: CityMesh, rng: RandomNumberGenerator) -> void:
	_frame(m, 1.47, .788)
	var sun := Vector3(rng.randf_range(-.474, .474), .193, .033)
	m.cylinder(sun, sun + Vector3.BACK * .002, .097, .097, &"ochre", 24)
	for layer in 3:
		var color: StringName = [&"woad", &"indigo", &"ink"][layer]
		var phase := rng.randf() * TAU
		var prev := Vector3.ZERO
		var floor_y := -.324
		for i in 57:
			var x := (i - 28) * .024
			var y := .084 - .124 * layer + .066 * sin(7 * x + phase) + .037 * sin(17 * x - phase)
			var p := Vector3(x, maxf(-.274, y + rng.randf_range(-.02, .02)), .037 + layer * .002)
			if i > 0:
				m.quad(Vector3(prev.x, floor_y, p.z), Vector3(x, floor_y, p.z), p, prev, color)
			if layer == 2 and i > 0 and i < 56:
				var peak := p + Vector3.UP * rng.randf_range(.025, .138)
				m.tri(p + Vector3(-.018, -.035, .001), p + Vector3(.018, -.035, .001),
						peak + Vector3.BACK * .001, color)
			prev = p


static func _specimens(m: CityMesh, rng: RandomNumberGenerator) -> void:
	var old := m.frame
	for i in 3:
		m.frame = old.translated_local(Vector3((i - 1) * .56, rng.randf_range(-.04, .04), 0))
		m.frame = m.frame.rotated_local(Vector3.BACK, rng.randf_range(-.032, .032))
		_frame(m, .436, .663)
		var prev := Vector3(0, -.246, .034)
		for j in 10:
			var p := Vector3(.042 * sin(.46 * j + i), -.194 + j * .048, .034)
			m.beam(prev, p, .006, .003, &"umber")
			var side := 1 if j % 2 else -1
			var tip := p + Vector3(side * rng.randf_range(.061, .109), .047, .004)
			var r := Vector3(-side * .008, .013 + i * .005, 0) * side
			var left := p
			var right := p
			for k in range(1, 7):
				var t := k / 6.0
				var middle := p.lerp(tip, t) + Vector3.UP * (.012 * sin(PI * t))
				var wing := r * pow(sin(PI * t), .73)
				if k == 1:
					m.tri(p, middle - wing, middle + wing, &"sage")
				elif k == 6:
					m.tri(left, tip, right, &"sage")
				else:
					m.quad(left, middle - wing, middle + wing, right, &"sage")
				left = middle - wing
				right = middle + wing
			if j >= 7:
				m.ball(p + Vector3.BACK * .008, Vector3(.015, .012, .004), &"madder" if i else &"ochre", 8, 3)
			prev = p
	m.frame = old


static func _kilim(m: CityMesh, cloth: StringName) -> void:
	m.cylinder(Vector3(-.72, .477, .058), Vector3(.72, .477, .058), .021, .021, &"oak", 9)
	for x: float in [-.64, .64]:
		m.box(Vector3(x, .48, .027), Vector3(.036, .081, .064), &"iron")
	var last := PackedVector3Array()
	for i in 33:
		var x := (i - 16) * .036
		var rise := .041 * cos(PI * i * .25)
		var points := PackedVector3Array()
		for y: float in [-.423, -.36, -.335, -.302, -.177 + rise, -.135 + rise,
				-.036 - rise, .036 - rise, .135 + rise, .177 + rise, .302, .335, .36, .462]:
			points.append(Vector3(x, y, .057 + .012 * cos(i * 1.15 + y)))
		if i > 0:
			for j in points.size() - 1:
				var dye := cloth
				if j in [1, 4, 8, 11]:
					dye = &"linen"
				elif j in [2, 6, 10]:
					dye = &"madder" if cloth != &"madder" else &"indigo"
				m.quad(last[j], points[j], points[j+1], last[j+1], dye)
			var mid := last[0].lerp(points[0], .5)
			m.tri(last[0], mid - Vector3.UP * (.051 + .009 * sin(i * 4.3)), points[0], &"linen")
		last = points
