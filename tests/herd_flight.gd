extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/herd_flight.gd
## Exercise melee, a fatal arrow and an area spell in real streamed herds.

const PASTURES := {
	&"horses": Vector2i(-1, 0),
	&"cattle": Vector2i(0, -1),
	&"sheep": Vector2i(1, 0),
}
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failed = true
		push_error(message)


func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var world := current_scene.get_node("World")
	var player := current_scene.get_node("Player") as CharacterBody3D
	var source := player.get_node("Combatant") as Combatant
	for i in 80:
		await physics_frame
	for group: StringName in PASTURES:
		var herd: Array[HerdAnimal] = []
		for animal in world.get_chunk_root(PASTURES[group]).get_children():
			if animal.is_in_group(group):
				herd.append(animal)
		if herd.size() < 3:
			push_error("No " + group)
			quit(1)
			return
		var victim := herd[0]
		player.global_position = victim._home + Vector3.FORWARD * 8.0
		player.global_position.y = WorldGen.get_height(player.position.x, player.position.z) + 0.08
		player.velocity = Vector3.ZERO
		for i in 15:
			await physics_frame
		var initial := {}
		for animal in herd:
			_check(animal.state != &"flee", "Proximity alone startled " + group)
			initial[animal] = animal.global_position.distance_to(player.global_position)
		var from_player := victim.global_position - player.global_position
		var point := victim.global_position + Vector3.UP * victim.strike_height
		match group:
			&"horses":
				victim.combatant.receive_strike(source, Combatant.MOVES[0], -from_player, point)
			&"cattle":
				victim.combatant.receive_arrow(source, point, from_player, 1200.0)
				_check(victim.state == &"death", "Fatal hit should drop the victim")
			&"sheep":
				SpellRules.hit(source.sheet, victim.combatant, source.sheet.database.get_spell(&"ice_storm"))
		for i in 120:
			await physics_frame
		for animal in herd:
			if group == &"cattle" and animal == victim:
				_check(animal.state == &"death", "Flight overrode death")
				continue
			var gained: float = animal.global_position.distance_to(player.global_position) - initial[animal]
			print(group, " gained ", snappedf(gained, 0.1), " m at ", snappedf(animal._speed, 0.1), " m/s")
			_check(animal.state == &"flee" and gained > 3.0, "Failed to escape " + group)
			_check(WorldGen.get_water_level(animal.global_position.x, animal.global_position.z) == -INF, "Ran into water")
		if group == &"sheep":
			_check(victim._speed < victim.run_speed * 0.55, "Ice should still slow a fleeing animal")
		for i in 210:
			await physics_frame
		for animal in herd:
			_check(animal.state != &"flee" or animal.global_position.distance_to(player.global_position) < 20.0,
					"Did not settle after escaping")
	quit(int(_failed))
