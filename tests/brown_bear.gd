extends SceneTree
## godot --headless --path . --fixed-fps 60 -s res://tests/brown_bear.gd

const Valley := preload("res://scripts/world/alpine/valley.gd")
const Habitat := preload("res://scripts/world/alpine/bears.gd")

var _failed := false


class Observer extends Node3D:
	var is_sneaking := false


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _run() -> void:
	var layer := Node3D.new()
	root.add_child(layer)
	var player := Observer.new()
	root.add_child(player)
	player.position = Vector3(-35, 22, 66)
	player.add_to_group("player")
	var land := Valley.new()
	Habitat.new().build(layer, land)
	var territory := layer.get_node("Range0") as Habitat.Territory
	var bear := territory.resident
	var start := bear.global_position
	_check(land.tree_cover(start.x, start.z) > .48, "Bear spawned outside woodland")
	var fed := false
	var reached_fruit := false
	for frame in 1200:
		await physics_frame
		if bear.state == &"eat":
			fed = true
			var muzzle: Vector3 = bear.model.to_global(bear.model.muzzle_position())
			for bush in territory.bushes:
				if muzzle.distance_to(bush.global_position + Vector3.UP * .62) < .3:
					reached_fruit = true
		if territory.bushes.any(func(bush): return not bush.ripe()):
			break
	_check(fed and start.distance_to(bear.global_position) > 1.5, "Bear failed to approach fruit")
	_check(reached_fruit, "Animated muzzle did not reach the berries")
	_check(territory.bushes.any(func(bush): return not bush.ripe()), "No depleted fruit after feeding")
	player.is_sneaking = true
	player.position = bear.global_position + Vector3.BACK * 8
	for frame in 20:
		await physics_frame
	_check(bear.state != &"alert", "Quiet observer interrupted bear")
	player.is_sneaking = false
	for frame in 20:
		await physics_frame
	_check(bear.state == &"alert", "Bear ignored nearby observer")
	player.position = bear.global_position + Vector3.BACK * 3
	# Observe the escape as it happens. At accelerated game speeds the bear
	# can already be resting again by the end of the observation window.
	var retreated := false
	for frame in 150:
		await physics_frame
		if bear.state == &"flee" and bear.global_position.distance_to(player.position) > 7.0:
			retreated = true
			break
	_check(retreated, "Bear failed to retreat")
	bear.combatant.sheet.stats.add_to_base_value(&"hp", -1000.0)
	for frame in 180:
		await physics_frame
	_check(bear.state == &"death" and not bear.is_physics_processing(), "Fatal hit failed to settle")
	# Check regrowth independently of any subsequent visits to this territory.
	await create_timer(91).timeout
	_check(territory.bushes.all(func(bush): return bush.ripe()), "Currants failed to regrow")
	if not _failed:
		print("Brown bear foraging, alertness, escape, death and fruit regrowth passed.")
	quit(int(_failed))
