extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/catacomb_workshop.gd
## Use real actor collision and seating poses at both orientations.

class Chambers extends Node3D:
	var plan := CatacombPlan.new(9024)


var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, reason: String) -> void:
	if not condition:
		push_error(reason)
		_failed = true


func _run() -> void:
	await _exercise(&"lab", 431)
	await _exercise(&"archive", 602)
	quit(int(_failed))


func _exercise(kind: StringName, site_seed: int) -> void:
	var chambers := Chambers.new()
	chambers.rotation.y = -PI/2
	chambers.position = Vector3(40, 7, 166)
	root.add_child(chambers)
	var room := Node3D.new()
	room.position = CatacombPlan.ENTRY
	chambers.add_child(room)
	var garrison := Node3D.new()
	root.add_child(garrison)
	CatacombWorkshop.build(room, garrison, site_seed, kind)
	var study: Node3D = room.get_node("Study")
	for path in ["OreicLab/Apothecary", "Relics"]:
		var part := study.get_node(path) as MeshInstance3D
		var palette: PackedColorArray = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		_check(not palette.has(CityMesh._swatches[&"gold"]), "Fresh gilding on aged metal")
		var tarnish: Color = CatacombWorkshop.PATINA[&"gold"]
		tarnish.a = CityMesh._swatches[&"gold"].a
		_check(palette.has(tarnish), "Missing patina")
	for shape in study.find_children("*", "CollisionShape3D", true, false):
		var center := study.to_local(shape.global_position)
		var size: Vector3 = (study.global_basis.inverse() * shape.global_basis * shape.shape.size).abs()
		_check(absf(center.x) - size.x/2 >= 1.75 and absf(center.z) - size.z/2 >= 1.75,
				"Furniture overlaps a cross aisle")
	var entry := chambers.plan.rooms[Vector2i.ZERO]
	CatacombVault.build(room, site_seed, kind, entry.doors)
	var neighbour := Node3D.new()
	chambers.add_child(neighbour)
	for i in [0, 1, 3]:
		if entry.doors & (1 << i):
			var other := chambers.plan.rooms[CatacombPlan.DIRECTIONS[i]]
			neighbour.position = other.center
			CatacombVault.build(neighbour, other.seed_value, other.kind, other.doors)
			break
	var caster := garrison.get_child(0) as AptyneCaster
	caster._summon._rng.seed = site_seed
	var routine := caster.routine
	var member := routine._residents[caster]
	var first := 0 if kind == &"lab" else 1
	var clock := Engine.physics_ticks_per_second
	for i in 4:
		var task := (first + i) % 3
		var job: StringName = DenRoutine.JOBS[task]
		for tick in 14 * clock:
			await physics_frame
			if caster.activity == job:
				break
		_check(caster.activity == job, "%s missed %s at %s" % [kind, job, study.to_local(caster.global_position)])
		_check(member.wait >= 47.9 and member.wait <= 87.0, "Short sitting")
		# Guarantee a pending idle summon. A working scholar should stay seated.
		caster._summon._pending = true
		for tick in 2 * clock:
			await physics_frame
		var here := study.to_local(caster.global_position)
		_check(caster.activity == job and caster._work.weight > .99, "Interrupted %s" % job)
		_check(here.distance_to(routine._seats[task]) < .035, "Misaligned %s chair" % job)
		var facing := Vector3.LEFT if task == 2 else Vector3.FORWARD
		_check(caster.global_basis.z.dot(study.global_basis * facing) > .999, "Wrong orientation for %s" % job)
		caster._summon._pending = false
		# Skip the rest of each sitting, preserving the full walk between stations.
		member.wait = .02
	# Simulate displacement into the central aisle just as the scholar leaves.
	for tick in clock:
		await physics_frame
	if kind == &"archive":
		caster.global_position = study.to_global(Vector3(0, .03, -4.0))
	else:
		# A chase through an actual doorway must come back via the centre.
		caster.global_position = neighbour.global_position + Vector3.UP * .03
		await physics_frame
		await physics_frame
		_check(member.path.has(room.global_position), "Missing return through the passage")
	for tick in 23 * clock:
		await physics_frame
		if caster.activity:
			break
	_check(caster.activity == DenRoutine.JOBS[(first+1)%3], "Failed to return after combat")
	print(kind, " recovered at ", study.to_local(caster.global_position), " ", caster.activity)
	garrison.free()
	chambers.free()
