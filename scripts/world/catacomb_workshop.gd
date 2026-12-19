class_name CatacombWorkshop
extends RefCounted
## A stolen burial chamber. Either the embalming apparatus or the archive's
## armillary occupies a vacant bier. Rotate the entire study with its seats.

const Routine := preload("res://scripts/characters/catacomb_routine.gd")
const Bier := preload("res://scripts/world/catacomb_bier.gd")
const Tatters := preload("res://scripts/world/oreic_tatters.gd")
const SEATS := [Vector3(-3.54, 0, -2.65), Vector3(3.54, 0, -2.65), Vector3(3.84, 0, 2.85)]
const PATINA := {
	&"gold": Color("746453"), &"iron": Color("403d39"), &"navy": Color("525352"),
	&"sand": Color("a08d74"), &"wood": Color("624c3e"), &"oak": Color("705642"),
	&"lavender": Color("81776f"), &"linen": Color("b8aa91"),
}
const BINDINGS := [&"terracotta", &"navy", &"walnut", &"slate", &"leaf_dark"]
var _m := CityMesh.new()
var _rng := RandomNumberGenerator.new()


static func build(room: Node3D, garrison: Node3D, site_seed: int, kind: StringName) -> void:
	var study := Node3D.new()
	study.name = "Study"
	study.rotation.y = posmod(site_seed, 4) * PI / 2
	room.add_child(study)
	var archive := kind == &"archive"
	var seats := SEATS.duplicate()
	if archive:
		seats[0] = SEATS[1]
		seats[1] = SEATS[0]
	OreicLab.build(study, site_seed, seats, Vector3(seats[0].x, 0, -4.91), PATINA)
	var collection := CatacombWorkshop.new()
	collection._furnish(study, site_seed, archive, seats[1])

	# The garrison has identity transform, even when the vault faces east.
	# Keep the schedule under the room and its world axes aligned with the caster.
	var routine := Routine.new()
	routine.name = "Scholar"
	routine.top_level = true
	room.add_child(routine)
	routine.global_transform = Transform3D.IDENTITY
	var caster := AptyneCaster.new()
	caster.name = "Aptyne%d" % site_seed
	caster.appearance_seed = site_seed
	caster.routine = routine
	garrison.add_child(caster)
	routine.station(caster, study, seats, 1 if archive else 0, site_seed)


func _furnish(study: Node3D, site_seed: int, archive: bool, desk: Vector3) -> void:
	_rng.seed = site_seed ^ 0xBB051
	_m.frame = Transform3D(Basis.IDENTITY, Vector3(desk.x, 0, -4.91))
	_bookcase(archive)
	_m.frame = Transform3D(Basis(Vector3.UP, PI), Vector3(3.52, 0, 4.89))
	if archive:
		_bookcase(true)
	else:
		_memorial()
	_m.frame = Transform3D(Basis.IDENTITY, Vector3(3.54, 0, 3.07))
	OreicFurnishings._carpet(_m, 1.48, 1.1, _rng)
	var slab := Transform3D(Basis(Vector3.UP, PI), Vector3(-3.5, 0, 3.58))
	var bier := CityMesh.new()
	bier.frame = slab
	Bier.carve(bier, site_seed)
	bier.instantiate(study, "WorkBier", CatacombBurials.material())
	_m.frame = slab.translated_local(Vector3(0, .487, .05))
	if archive:
		_armillary()
	else:
		_extractor()
	OreicLab.age(_m, PATINA)
	_m.instantiate(study, "Relics", OreicFurnishings.material())


## Shallow archive shelves with rolled petitions or brass-bound folios.
func _bookcase(archive: bool) -> void:
	var rows := 5 if archive else 3
	var h := .44 * rows + .13
	_m.collider(Vector3.UP * h * .5, Vector3(2.5, h, .54))
	_m.box(Vector3(0, h * .5, -.21), Vector3(2.46, h, .069), &"shadow")
	for x: float in [-1.2, 0., 1.2]:
		_m.box(Vector3(x, h * .5, 0), Vector3(.082, h, .51), &"walnut")
		_m.box(Vector3(x, .07, 0), Vector3(.12, .14, .535), &"iron")
		_m.ball(Vector3(x, h + .042, 0), Vector3(.071, .094, .071), &"gold")
	for i in rows + 1:
		var y := .09 + i * .44
		_m.box(Vector3.UP * y, Vector3(2.59, .065, .52), &"wood")
		if i == rows:
			break
		for side: float in [-1., 1.]:
			if _rng.randf() < .26:
				for j in 8:
					var roll := Vector3(side * .6 + (j % 5 - 2) * .164 + (.084 if j >= 5 else 0.),
							y + (.253 if j >= 5 else .109), _rng.randf_range(.22,.31))
					_m.cylinder(roll + Vector3.FORWARD * .39, roll, .077, .076, &"sand", 12)
					_m.cylinder(roll + Vector3.FORWARD * .032, roll + Vector3.BACK * .002, .046, .042, &"shadow", 10)
				continue
			var x := .08
			var limit := _rng.randf_range(.76, 1.044)
			while x < limit:
				var w := _rng.randf_range(.063, .122)
				var length := _rng.randf_range(.214, .364)
				var spine := Vector3(side * (x + w * .5), y + .033 + length * .5, _rng.randf_range(.17, .264))
				var dye: StringName = BINDINGS[_rng.randi_range(0, BINDINGS.size() - 1)]
				_m.box(spine + Vector3.FORWARD * .159, Vector3(w, length, .318), dye)
				_m.box(spine + Vector3(0, length * .175, .002), Vector3(w*.7, .047, .006), &"sand")
				for level: float in [-.35, -.19, .35]:
					_m.box(spine + Vector3.UP * (level * length), Vector3(w, .009, .018), &"gold")
				x += w + .005


func _memorial() -> void:
	_m.collider(Vector3.UP * 1.21, Vector3(2.1, 2.42, .44))
	for side: float in [-1., 1.]:
		var post := Vector3(side * .91, 0, 0)
		_m.lathe(post, [Vector2(.215,0), Vector2(.213,.14), Vector2(.139,.2), Vector2(.11,2.21),
				Vector2(.19,2.28), Vector2(.19,2.41), Vector2(0,2.41)], &"slate_light", 8, {1: &"gold", 3: &"gold"})
	_m.box(Vector3(0, 1.19, 0), Vector3(1.76, 2.38, .26), &"slate")
	_m.box(Vector3(0, 2.45, 0), Vector3(2.19, .16, .45), &"cobble_dark")
	for side: float in [-1., 1.]:
		_m.beam(Vector3(1.09*side, 2.53, 0), Vector3(0, 2.94, 0), .134, .32, &"slate_light")
	for i in 10:
		var p := Vector3(-.6 + .132*i, .58, .13)
		_m.beam(p, p + Vector3.UP * .25, .019, .02, &"sand")
		for j in 3:
			_m.beam(p, p + Vector3(.053, .054 * _rng.randi_range(-1,1), .002), .013, .017, &"sand")
			p.y += .084
	_m.frame = _m.frame.translated_local(Vector3(0,2.39,.17))
	Tatters.hanging(_m, .674, _rng)


## The archive tracks stars on three graduated brass hoops around a
## miniature world. Every fifth tick is a raised silver stud.
func _armillary() -> void:
	_m.lathe(Vector3.ZERO, [Vector2(.29,0), Vector2(.29,.046), Vector2(.18,.1),
			Vector2(.091,.15), Vector2(.077,.28), Vector2(.14,.33), Vector2(.105,.39)],
			&"iron", 16, {0: &"gold", 2: &"gold", 4: &"gold"})
	_m.collider(Vector3.UP * .72, Vector3(.94,1.44,1.06))
	var centre := Vector3.UP * .903
	_m.ball(centre, Vector3.ONE * .17, &"slate_blue", 24, 12)
	var axis := Vector3(.32, .69, 0)
	_m.cylinder(centre - axis, centre + axis, .018, .018, &"gold")
	for i in 3:
		var plane := Basis(Vector3.UP, [0., 1.29, .27][i]) * Basis(Vector3.RIGHT, [0., .38, 1.13][i])
		var radius := .562 - .079*i
		for j in 60:
			var a := plane * Vector3.RIGHT.rotated(Vector3.BACK, TAU * j / 60.)
			var b := plane * Vector3.RIGHT.rotated(Vector3.BACK, TAU * (j+1) / 60.)
			_m.beam(centre + a*radius, centre + b*radius, .025, .025, &"gold")
			if j % 5 == 0:
				_m.ball(centre + a*radius, Vector3.ONE * .037, &"slate_light", 6, 4)
			else:
				_m.beam(centre + a*radius, centre + a*(radius-.04), .008, .01, &"gold")
	for i in 5:
		var note := Vector3(.159, .043 + .078 * i, .764)
		_m.cylinder(note + Vector3.LEFT * .47, note, .041, .041, &"sand")
		_m.cylinder(note + Vector3.LEFT * .27, note + Vector3.LEFT * .24, .044, .044, &"terracotta")


## The old stone cradle now holds a copper pressure vessel. Two loops of
## cooling tube feed a pair of glazed receivers where the feet used to lie.
func _extractor() -> void:
	_m.collider(Vector3(0,.71,.116), Vector3(.87,1.42,1.51))
	var vessel := Vector3(0,0,-.119)
	_m.lathe(vessel, [Vector2(.294,0),Vector2(.34,.083),Vector2(.32,.17),Vector2(.286,.23),
			Vector2(.415,.46),Vector2(.436,.74),Vector2(.404,.9),Vector2(.269,1.04),
			Vector2(.198,1.12),Vector2(.184,1.33),Vector2(.212,1.35),Vector2(.212,1.41),
			Vector2(.124,1.45),Vector2(0,1.49)], &"iron", 24, {1:&"gold", 4:&"slate_blue", 7:&"gold", 10:&"gold"})
	for i in 12:
		var n := Vector3.BACK.rotated(Vector3.UP, i * TAU / 12.)
		var rivet := vessel + n*.41 + Vector3.UP*.906
		_m.beam(rivet, vessel + n*.2 + Vector3.UP * 1.104, .034, .033, &"gold")
		_m.ball(rivet, Vector3.ONE * .036, &"iron")
	for s: float in [-1.,1.]:
		var pot := Vector3(s*.232, 0, .786)
		_m.lathe(pot, [Vector2(.12,0),Vector2(.16,.048),Vector2(.19,.225),Vector2(.16,.32),
				Vector2(.058,.37),Vector2(.064,.496),Vector2(0,.496)], &"celadon", 16, {1:&"gold",5:&"gold"})
		var start := vessel + Vector3(.165*s,1.236,0)
		var previous := start
		for i in range(1, 25):
			var point := start.bezier_interpolate(Vector3(.724*s,1.81,.02),
					Vector3(.279*s,1.56,.786), pot + Vector3.UP*.478, i / 24.)
			_m.cylinder(previous, point, .025,.025, &"gold", 8)
			previous = point
