extends SceneTree
## End-to-end spell contacts, live collision, and a blast without a caster.
## godot --headless --path . --fixed-fps 60 -s res://tests/world_impact.gd

const Ground := preload("res://scripts/world/crown_ground.gd")
const Plan := preload("res://scripts/world/crown_plan.gd")
const FIRE := preload("res://data/spells/fireball.tres")
const BLAST := preload("res://data/spells/explosion.tres")
const ICE := preload("res://data/spells/ice_storm.tres")

var _failed := false
var _stage := Node3D.new()
var _caster := CharacterBody3D.new()


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		_failed = true


func _wait(count: int) -> void:
	for i in count:
		await physics_frame


func _floor(point: Vector3) -> float:
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2, point - Vector3.UP * 4, 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(ray)
	return hit.position.y if hit else INF


func _run() -> void:
	root.add_child(_stage)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	_caster.add_child(sheet)
	_caster.collision_layer = 4
	_stage.add_child(_caster)
	Plan.prepare()
	Ground.build(_stage)
	var target := Vector3(0, 20, 0)
	_caster.position = target + Vector3.BACK * 9
	var hand := _caster.position + Vector3(0, 1.45, -.4)
	await _wait(2)
	SpellDelivery.launch(_caster, FIRE, hand, target)
	await _wait(40)
	var patch := get_first_node_in_group(BurningGround.GROUP) as BurningGround
	_check(is_equal_approx(_floor(target), 20.0), "Fireball excavated sand")
	_check(get_node_count_in_group(&"blast_surface_debris") == 0, "Fireball threw physical fragments")
	_check(patch and patch._remaining > 6 and absf(_floor(patch.position) - patch.position.y) < .01,
			"Fire missed the ground")
	SpellDelivery.launch(_caster, ICE, hand, target)
	await _wait(2)
	_check(patch and patch._remaining <= 0, "Ice failed to put out ground fire")
	SpellDelivery.launch(_caster, BLAST, hand, target)
	await _wait(38)
	_check(_floor(target) < 19.0, "Explosion left the original sand collision")
	_check(get_node_count_in_group(&"blast_surface_debris") > 0, "No ejected sand")
	var fires := get_node_count_in_group(BurningGround.GROUP)
	var nearby := target + Vector3.RIGHT * 12
	WorldImpact.explode(_stage, nearby)
	_check(_floor(nearby) < 19.0, "Scripted blast did not update collision immediately")
	_check(get_node_count_in_group(BurningGround.GROUP) == fires, "Cold explosion lit a second fire")
	var far := nearby + Vector3.RIGHT * 12
	WorldImpact.explode(_stage, far + Vector3.UP * 8, 4.0, true)
	_check(is_equal_approx(_floor(far), 20.0), "High airburst displaced the floor")
	_check(get_node_count_in_group(BurningGround.GROUP) == fires, "High airburst lit the floor")
	var shore := Vector3(351, Plan.get_height(351, 695), 695)
	WorldImpact.explode(_stage, shore, 4.0, true)
	_check(_floor(shore) < 0 and get_node_count_in_group(BurningGround.GROUP) == fires,
			"A flooded beach crater must not support fire")
	await _wait(310)
	_check(get_node_count_in_group(&"blast_debris") == 0, "Surface debris outlived its budget")
	_stage.get_node("Survey").free()
	var city := City.new()
	_stage.add_child(city)
	var plan := CityPlan.generate(City.DEFAULT_SEED)
	plan.houses.resize(2)
	plan.trees.clear()
	city.generate_plan(plan)
	var frame: Transform3D = plan.houses[0].frame
	_caster.position = frame * Vector3(0, 0, 6)
	await _wait(2)
	var wall := frame * Vector3(1.35, 1.5, .01)
	var aim := frame * Vector3(1.35, 1.5, -.3)
	var start := frame * Vector3(1.35, 1.5, 5.5)
	var probe := PhysicsRayQueryParameters3D.create(wall + frame.basis.z, aim, 2)
	var space := root.world_3d.direct_space_state
	var shell := city.house(0)
	var intact := shell.mesh
	var neighbour := city.house(1).mesh
	_check(not space.intersect_ray(probe).is_empty(), "Missing test wall")
	SpellDelivery.launch(_caster, FIRE, start, aim)
	await _wait(28)
	_check(shell.mesh == intact and not space.intersect_ray(probe).is_empty(), "Fireball breached house")
	SpellDelivery.launch(_caster, BLAST, start, aim)
	await _wait(28)
	_check(city.house(0) == shell and shell.mesh != intact and not shell.has_meta("collapsing"),
			"Projectile must breach the wall and leave the house standing")
	_check(space.intersect_ray(probe).is_empty(), "Solid collision in breach")
	_check(city.house(1).mesh == neighbour, "Neighbour changed outside blast radius")
	_check(get_node_count_in_group(&"blast_house_debris") > 0, "No physical house debris")
	await _wait(375)
	_check(get_node_count_in_group(&"blast_debris") == 0, "House debris outlived its budget")
	_stage.free()
	print("World impacts ", "FAILED" if _failed else "passed")
	quit(1 if _failed else 0)
