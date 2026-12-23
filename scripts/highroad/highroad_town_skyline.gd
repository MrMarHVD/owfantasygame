extends CityMesh
## At the mountain overlook the district is visible in its entirety.
## Let CityRoof place the same hips, chimneys, gables and finials, retaining
## only the underlying roof planes in place of individual shingles.

const CHANGEOVER := 104.0
const BLEND := 7.0


func build(city: City, index: int, finish: Material) -> void:
	var lot: Dictionary = city.plan.houses[index]
	frame = lot.frame
	var depth: float = lot.depth
	var width: float = lot.width
	var height: float = lot.floors * CityHouse.STOREY
	var center := Vector3(0, height * 0.5, -depth * 0.5)
	box(center, Vector3(width, height, depth), &"limestone")
	for side in 4:
		var rotation := Basis(Vector3.UP, side * PI * 0.5)
		var extent := depth if side % 2 == 0 else width
		var bays := 3 if side == 0 else (2 if side == 2 else 1)
		var size := Vector3(1.18, 1.45, 0.074)
		var facade := Vector3(0, 1.63, -depth * 0.5) + rotation.z * extent * 0.5
		for level in lot.floors:
			for i in bays:
				var x := width * (i - (bays - 1) * 0.5) * (0.31 if side == 0 else 0.46)
				box(facade + rotation.x * x, size, &"glass", rotation)
			facade.y += CityHouse.STOREY
	CityRoof.build(self, lot)
	solids.clear() # Keep all collision on the full-resolution building.
	var distant := instantiate(city, "Skyline%02d" % index, finish)
	distant.add_to_group(&"blast_managed")
	distant.visibility_range_begin = CHANGEOVER
	distant.visibility_range_begin_margin = BLEND
	distant.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DEPENDENCIES
	var house := city.get_node("House%02d" % index) as MeshInstance3D
	house.visibility_parent = house.get_path_to(distant)
	var leaves := house.get_node_or_null("Foliage") as MeshInstance3D
	if leaves:
		# Keep the climbing foliage on the simplified facade as well.
		leaves.visibility_range_end = 2.0 * (CHANGEOVER + BLEND)


func tri(a: Vector3, b: Vector3, c: Vector3, mat: StringName) -> void:
	if mat == &"walnut":
		super.tri(a, b, c, &"slate_blue")
	elif mat == &"mortar":
		super.tri(a, b, c, &"limestone")
	elif mat == &"sand":
		super.tri(a, b, c, mat)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, mat: StringName) -> void:
	if mat == &"walnut":
		super.quad(a, b, c, d, &"slate_blue")


func cylinder(a: Vector3, b: Vector3, r0: float, r1: float, mat: StringName, sides := 10) -> void:
	if mat in [&"gold", &"iron"] or maxf(r0, r1) > 0.15:
		super.cylinder(a, b, r0, r1, mat, mini(sides, 6))
