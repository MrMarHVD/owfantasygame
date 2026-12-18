class_name CavePlan
extends RefCounted
## Metres relative to the lip of the cave. The 24 m descent arrives from
## +Z. The same room transforms place furniture, doors and patrol routes.

const HALL := Vector3(0, -10, -36)
const CHAMBERS := [&"mess", &"armory", &"quarters", &"archive"]

var footprint: Array[Rect2] = [Rect2(-2.5, -30, 5, 6)]
var rooms: Array[Transform3D] = []
var kinds: Array[StringName] = []
var doors: Array[bool] = []
var skeleton_count := 0
var aptyne_count := 0
var jail_index := -1
var prisoner_count := 0


func _init(site_seed: int, den: bool, showcase := false) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = site_seed
	if not den:
		_grotto(rng)
		return

	footprint.append(Rect2(-6, -42, 12, 12))
	var wings := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD]
	var uses := CHAMBERS.duplicate()
	# The lab can be in any wing. One side room stays open to the hall.
	var open_room := rng.randi_range(1, 2)
	for i in 3:
		var axis: Vector3 = wings.pop_at(rng.randi_range(0, wings.size() - 1))
		var distance := rng.randi_range(16, 18)
		var center := HALL + axis * distance
		var yaw := atan2(-axis.x, -axis.z)
		rooms.append(Transform3D(Basis(Vector3.UP, yaw), center))
		kinds.append(&"lab" if i == 0 else uses.pop_at(rng.randi_range(0, uses.size() - 1)))
		doors.append(i != open_room)
		footprint.append(Rect2(center.x - 5, center.z - 5, 10, 10))
		var junction := HALL + axis * 6
		var doorway := center - axis * 5
		if axis.x:
			footprint.append(Rect2(minf(junction.x, doorway.x), center.z - 2, distance - 11, 4))
		else:
			footprint.append(Rect2(-2, doorway.z, 4, distance - 11))
		# Uneven carved alcoves along the way to the wings.
		if rng.randf() < 0.65:
			var shelf := junction.lerp(doorway, 0.5) + axis.cross(Vector3.UP) * rng.randf_range(1.5, 2.5)
			footprint.append(Rect2(roundf(shelf.x) - 1.5, roundf(shelf.z) - 1.5, 3, 3))
	skeleton_count = rng.randi_range(5, 7)
	aptyne_count = 2 if rng.randi_range(0, 9) == 0 else 1
	# Some excavations broke through into an older gallery. This connects
	# two of the passages, leaving a pillar of uncut rock between them.
	for side: float in [-1.0, 1.0]:
		if rng.randf() < 0.52:
			var elbow := rng.randi_range(8, 9)
			var width := 3.0
			footprint.append(Rect2(side * elbow - width * 0.5, -36 - elbow - 1.5, width, elbow + 1.5))
			footprint.append(Rect2(minf(0, side * elbow), -36 - elbow - 1.5, elbow, width))
			if rng.randf() < 0.5:
				footprint.append(Rect2(side * 11 - 2.5, -49, 5, 5))

	# Roll after the excavation so the same den keeps its floor plan.
	if showcase or posmod(site_seed, 5) < 2:
		jail_index = rng.randi_range(1, 2)
		kinds[jail_index] = &"jail"
		prisoner_count = 2 if showcase else rng.randi_range(1, 2)


## Carve overlapping pockets around an offset gallery. Every new pocket
## shares at least a human-width passage with the previous one.
func _grotto(rng: RandomNumberGenerator) -> void:
	var x := 0
	var z := -32
	var length := rng.randi_range(3, 5)
	for i in length:
		var radius := rng.randi_range(4, 6)
		footprint.append(Rect2(x - radius, z - 4, 2 * radius, 8))
		var side := 1 if rng.randf() > 0.5 else -1
		var reach := rng.randi_range(4, 9)
		var shift := rng.randi_range(-2, 2)
		footprint.append(Rect2(x if side > 0 else x - reach, z - 2 + shift, reach, 4))
		footprint.append(Rect2(x + side * reach - 3, z - 3 + shift, 6, rng.randi_range(5, 8)))
		x = clampi(x + rng.randi_range(-4, 4), -9, 9)
		z -= rng.randi_range(4, 6)


static func origin(site: Dictionary) -> Vector3:
	var p: Vector2 = site.center
	return Vector3(p.x, WorldGen.get_height(p.x, p.y), p.y)
