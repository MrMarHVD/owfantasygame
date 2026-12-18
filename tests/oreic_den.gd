extends SceneTree
## godot --headless --fixed-fps 30 -s res://tests/oreic_den.gd
## Real chairs, sentries, doors and terrain. Follow the watch out and back.

var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failed = true


func _run() -> void:
	change_scene_to_file("res://scenes/dev/oreic_den.tscn")
	await scene_changed
	var sky := current_scene.get_node("World/DayNight")
	var player := current_scene.get_node("Player")
	var stream := current_scene.get_node("World/Caves")
	for i in 30:
		await physics_frame
	var origin := CavePlan.origin(current_scene.site)
	var den := stream.caves[WorldGen.chunk_coord_for(origin)] as OreicDen
	_check(den.get_node("Interior/Lab").has_node("OreicLab"), "Missing lab")
	_check(den.find_children("OreicGate", "", true, false).size() == 2, "Door count")
	_check(absf(player.global_position.y - origin.y + 10) < 0.12, "Observer fell through the lab")
	_check(sky._shelter > 0.95, "Lab is exposed to daylight")
	_check(absf((19.0 - sky.hour) * sky.day_seconds / 24.0 - 119.5) < 0.25, "Wrong preview start time")
	var visit := den.visit
	_check(visit and visit.prisoners.size() == 2, "Preview needs two occupied cells")
	var observed := {}
	var watch := den.routine
	var caster := den.residents.get_node("Aptyne1") as AptyneCaster
	var jobs := {}
	var outdoors := false
	var scout := false
	var step := Engine.physics_ticks_per_second
	for second in 180:
		await _second(step)
		if caster.activity:
			jobs[caster.activity] = true
		if not observed.has(visit.phase):
			print("At ", second, " s, prison phase ", PrisonVisit.Phase.keys()[visit.phase])
			observed[visit.phase] = true
			if visit.phase == PrisonVisit.Phase.APPROACH:
				current_scene._view(KEY_F4)
			if visit.phase == PrisonVisit.Phase.DRAIN:
				_check(visit.visitor.cast_spell == &"siphon" and visit._fx.visible, "Missing channel pose or tether")
				_check(visit._fx.global_position.distance_to(visit.prisoners[visit.cell].heart()) < 0.1, "Wrong tether origin")
		if second == 118:
			_check(observed.has(PrisonVisit.Phase.DRAIN), "Aptyne did not feed")
			_check(visit.prisoners[0].collapsed and not visit.prisoners[1].collapsed, "Expected one fallen prisoner")
			_check(visit.visitor == null, "Prison visit did not finish before patrol")
			_check(not watch._leader and not sky.is_night(), "The watch went out early")
		if second == 120:
			_check(watch._leader != null and sky.is_night(), "The watch did not start at nightfall")
		if not watch._leader:
			continue
		var party := [watch._leader] + watch._escorts
		outdoors = party.size() == 3
		for member in party:
			if den.to_local(member.body.global_position).z < 2.0:
				outdoors = false
		for resident in watch._residents.values():
			if resident.duty == DenRoutine.Duty.SCOUT and den.to_local(resident.body.global_position).z > 3:
				scout = true
		if outdoors and scout:
			print("Escorted party and separate patrol outside at ", second)
			break
	_check(jobs.size() == 3, "Missing seated activities " + str(jobs))
	_check(scout and outdoors, "Incomplete patrol")
	if not outdoors:
		for resident in watch._residents.values():
			print(resident.body.name, " ", resident.duty, " ", den.to_local(resident.body.global_position), " -> ", resident.path)
	current_scene._view(KEY_F7)
	var dawn := InputEventKey.new()
	dawn.pressed = true
	dawn.keycode = KEY_N
	current_scene._unhandled_key_input(dawn)
	var returning := watch._leader.body as AptyneCaster if watch._leader else caster
	for i in 2 * step:
		await physics_frame
	_check(sky._shelter < 0.01, "Daylight did not return outside")
	_check(not watch._leader, "Dawn failed to recall patrol")
	for i in 55:
		await _second(step)
		if returning.activity != &"":
			break
	_check(returning.activity != &"", "Aptyne never returned to the laboratory")
	quit(int(failed))


func _second(step: int) -> void:
	for frame in step:
		await physics_frame
