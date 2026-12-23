extends RefCounted
## Wheel-thrown pottery. All dimensions are measured from the resting surface.
## Keep glaze changes in the existing opaque batch.

const GLAZE := {
	&"blue": &"azure", &"navy": &"cobalt", &"leaf_dark": &"celadon", &"terracotta": &"bisque",
	&"walnut": &"umber", &"wood": &"umber", &"iron": &"ink",
}


## Vary both the shoulder height and the proportions of the mouth and foot.
## The market's two rows leave 18 cm and 10 cm of radial clearance.
static func vase(m: CityMesh, p: Vector3, h: float, glaze: StringName, style: int) -> void:
	var width: float = [.297, .267, .319, .289][style]
	var neck: float = [.103, .128, .161, .089][style]
	var belly: float = [.36, .53, .47, .31][style]
	var foot := width * .59
	var drop := .855 - belly
	var profile: Array[Vector2] = [
		Vector2(foot, 0), Vector2(foot + .013, .018), Vector2(foot + .013, .041),
		Vector2(foot, .061), Vector2(width * .80, belly * .42),
		Vector2(width * .94, belly * .68), Vector2(width * .99, belly * .86),
		Vector2(width, belly), Vector2(width * .995, belly + .032),
		Vector2(width * .956, belly + drop * .26), Vector2(width * .85, belly + drop * .46),
		Vector2(lerpf(width, neck, .75), belly + drop * .73), Vector2(neck + .014, .796),
		Vector2(neck, .852), Vector2(neck, .91), Vector2(neck + .016, .942),
		Vector2(neck + .042, .967), Vector2(neck + .046, .987), Vector2(neck + .036, 1),
		Vector2(neck + .017, 1), Vector2(neck - .021, .939), Vector2(neck - .024, .846),
		Vector2(neck, .792), Vector2(width * .82, belly + drop * .42),
		Vector2(width * .91, belly), Vector2(width * .79, belly * .55),
		Vector2(foot * .9, .091), Vector2(0, .091)]
	var bands := {1: &"gold", 7: &"gold", 16: &"gold", 17: &"gold", 18: &"gold"}
	if style % 2 == 1:
		bands[14] = &"gold"
	elif style == 2:
		bands[6] = &"cobalt" if glaze == &"marble" else &"porcelain"
	_turn(m, p, h, profile, glaze, 36 if h > .3 else 28, bands)


## Two pulled handles for pantry amphorae. The apothecary's smaller bottles
## use the same section with a narrower body to fit the wall racks.
static func jar(m: CityMesh, p: Vector3, h: float, glaze: StringName, pantry := true) -> void:
	var width := .404 if pantry else .35
	var neck := .19 if pantry else .145
	var profile: Array[Vector2] = [
		Vector2(.217, 0), Vector2(.238, .018), Vector2(.238, .052),
		Vector2(width * .88, .226), Vector2(width * .976, .349), Vector2(width, .448),
		Vector2(width, .49), Vector2(width * .967, .579), Vector2(width * .86, .654),
		Vector2(neck + .042, .754), Vector2(neck, .811), Vector2(neck, .867),
		Vector2(neck + .04, .889), Vector2(neck + .04, .926), Vector2(neck + .026, .94),
		Vector2(neck - .026, .94), Vector2(neck - .036, .87)]
	var trim := &"cobalt" if glaze == &"cream" else &"porcelain"
	var sides := 24 if pantry else (14 if h < .2 else 18)
	_turn(m, p, h, profile, glaze, sides, {5: trim, 12: trim})
	m.lathe(p, [Vector2(neck - .02, .89) * h, Vector2(neck, .981) * h,
			Vector2(neck - .018, 1) * h, Vector2(0, 1) * h], &"oak", 16)
	if pantry and h > .30:
		for side: float in [-1.0, 1.0]:
			_handle(m, p, h, side, width, neck, glaze)


static func pitcher(m: CityMesh, p: Vector3, h: float, glaze: StringName) -> void:
	var profile: Array[Vector2] = [
		Vector2(.202, 0), Vector2(.22, .009), Vector2(.225, .036), Vector2(.214, .062),
		Vector2(.29, .161), Vector2(.344, .285), Vector2(.362, .392),
		Vector2(.358, .47), Vector2(.354, .49), Vector2(.345, .523), Vector2(.339, .544),
		Vector2(.307, .604), Vector2(.247, .681), Vector2(.184, .736),
		Vector2(.148, .79), Vector2(.138, .84), Vector2(.145, .889),
		Vector2(.187, .951), Vector2(.188, .981), Vector2(.174, 1),
		Vector2(.152, 1), Vector2(.115, .914), Vector2(.106, .831),
		Vector2(.128, .768), Vector2(.262, .623), Vector2(.321, .483),
		Vector2(.304, .284), Vector2(.183, .101), Vector2(0, .101)]
	_turn(m, p, h, profile, glaze, 32, {1: &"gold", 7: &"gold", 8: &"porcelain",
			9: &"gold", 17: &"gold", 18: &"gold"})
	_handle(m, p, h, -1.0, .355, .138, glaze)


## A curved strap with flared attachment pads. The centreline starts and
## ends inside the thickness of the pot, leaving a clear opening for fingers.
static func _handle(m: CityMesh, p: Vector3, h: float, side: float, width: float, neck: float, glaze: StringName) -> void:
	const SIDES := 8
	var a := Vector3(side * (width - .022), .47, 0)
	var b := Vector3(side * (width + .18), .69, 0)
	var c := Vector3(side * (width + .156), .961, 0)
	var d := Vector3(side * (neck - .014), .84, 0)
	var color: Color = CityMesh._swatches[GLAZE.get(glaze, &"porcelain")]
	var transform := m.frame.basis.inverse().transposed() * signf(m.frame.basis.determinant())
	for i in 13:
		var t := i / 12.0
		var center := a.bezier_interpolate(b, c, d, t)
		var out := Vector3.FORWARD.cross(a.bezier_derivative(b, c, d, t)).normalized()
		var radius := .029 + .021 * pow(absf(t * 2.0 - 1.0), 5)
		var start := m.vertices.size()
		for j in SIDES:
			var angle := TAU * j / SIDES
			var offset := out * cos(angle) + Vector3.BACK * sin(angle) * 1.32
			var normal := out * cos(angle) + Vector3.BACK * sin(angle) / 1.32
			m.vertices.append(m.frame * (p + (center + radius * offset) * h))
			m.normals.append((transform * normal).normalized())
			m.colors.append(color)
		if i > 0:
			m.join_rings(start - SIDES, start, SIDES)


## A low foot and a raised bead around a recessed well. Centre colour is
## either slip on serving ware, wine in a cup, or the contents of a bowl.
static func dish(m: CityMesh, p: Vector3, foot: float, rim: float, height: float, well: float,
		glaze: StringName, inside: StringName) -> void:
	var body: StringName = GLAZE.get(glaze, &"porcelain")
	var lip := &"cobalt" if body == &"porcelain" else &"porcelain"
	var radius := minf(.004, height * .13)
	# The deep pantry bowls narrow towards the base. Keep their wells
	# inside the outer wall even when the opening is twice the foot width.
	var inset := minf(rim - radius * 3.35, lerpf(foot, rim, well / height * .85) - radius)
	var profile: Array[Vector2] = [
		Vector2(foot, 0), Vector2(foot + radius, radius), Vector2(foot + radius, height * .22),
		Vector2(lerpf(foot, rim, .56), height * .47), Vector2(rim - radius, height * .77),
		Vector2(rim, height - radius), Vector2(rim - radius, height),
		Vector2(rim - radius * 2.0, height - radius), Vector2(inset, well + radius * .65),
		Vector2(inset - radius, well), Vector2(inset - radius * 2.0, well), Vector2(0, well)]
	var lining: StringName = &"porcelain" if inside == &"linen" else inside
	if inside == &"walnut":
		lining = &"umber"
	m.lathe(p, profile, body, 20 if rim < .08 else 28, {5: lip, 6: lip, 10: lining})


static func planter(m: CityMesh, p: Vector3, h: float, glazed: bool) -> void:
	var neck := .343 if glazed else .42
	var profile: Array[Vector2] = [
		Vector2(.301, 0), Vector2(.335, .016), Vector2(.338, .066), Vector2(.315, .09),
		Vector2(.404, .192), Vector2(.481, .338), Vector2(.506, .457),
		Vector2(.506, .506), Vector2(.488, .637), Vector2(neck + .03, .77),
		Vector2(neck, .838), Vector2(neck + .003, .883), Vector2(neck + .045, .895),
		Vector2(neck + .06, .94), Vector2(neck + .048, .98), Vector2(neck + .021, 1),
		Vector2(neck - .019, .989), Vector2(neck - .037, .92), Vector2(0, .92)]
	var trim := &"gold" if glazed else &"porcelain"
	_turn(m, p, h, profile, &"navy" if glazed else &"terracotta", 28 if h > .35 else 20,
			{6: trim, 14: trim, 17: &"soil"})


static func _turn(m: CityMesh, p: Vector3, h: float, profile: Array[Vector2], glaze: StringName,
		sides: int, bands: Dictionary) -> void:
	for i in profile.size():
		profile[i] *= h
	m.lathe(p, profile, GLAZE.get(glaze, &"porcelain"), sides, bands)
