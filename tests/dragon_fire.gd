extends SceneTree
## godot --headless --fixed-fps 60 -s res://tests/dragon_fire.gd
## World-space flame tests use Jolt character shapes, terrain and cover.

const Fire := preload("res://scripts/dragon/dragon_fire.gd")
const SHEEP := preload("res://scenes/characters/wild_sheep.tscn")

class Actor extends CharacterBody3D:
	var creative_mode := false


var _stage := Node3D.new()
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> void:
	if not ok:
		_failed = true
		push_error(detail)


func _box(point: Vector3, size: Vector3, layer := 2) -> StaticBody3D:
	var wall := StaticBody3D.new()
	wall.position = point
	wall.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	wall.add_child(shape)
	_stage.add_child(wall)
	return wall


func _actor(x: float, z: float, faction := &"knight") -> Actor:
	var actor := Actor.new()
	actor.collision_layer = 8
	actor.position = Vector3(x, 0, z)
	for height in [0.8, 1.4]:
		var part := CollisionShape3D.new()
		part.position.y = height
		var sphere := SphereShape3D.new()
		sphere.radius = 0.4
		part.shape = sphere
		actor.add_child(part)
	var sheet := CharacterSheet.new()
	sheet.name = "CharacterSheet"
	actor.add_child(sheet)
	var fighter := Combatant.new()
	fighter.name = "Combatant"
	fighter.faction = faction
	actor.add_child(fighter)
	_stage.add_child(actor)
	fighter.setup(sheet)
	return actor


func _hp(body: CharacterBody3D) -> float:
	return body.get_node("CharacterSheet").get_stat(&"hp")


func _run() -> void:
	root.add_child(_stage)
	_stage.position = Vector3(31, 0, 21)
	var dragon := _actor(0, 1, &"dragon")
	var rival := _actor(0, 3, &"dragon")
	var enemy := _actor(0, 6)
	var cover := _actor(-1.4, 11)
	var side := _actor(1.4, 11, &"skeleton")
	var wide := _actor(2.6, 11)
	var distant := _actor(0, 21)
	var far := _actor(0, 91.0)
	var flank := _actor(7.8, 90.0)
	var beyond := _actor(0, Fire.RANGE + .2)
	var outside := _actor(9.5, 90.0)
	var observer := _actor(0, 4, &"")
	observer.collision_layer = 4
	observer.creative_mode = true
	observer.add_to_group("player")
	var animal := SHEEP.instantiate() as HerdAnimal
	_stage.add_child(animal)
	animal.start(Vector3.ZERO, 444, observer)
	animal.set_physics_process(false)
	animal.position = Vector3(0, 0, 8)
	var before := _hp(animal)
	_box(Vector3(0, -0.5, 0), Vector3(60, 1, 60), 1)
	_box(Vector3(-0.7, 1, 5.5), Vector3(0.2, 2, 1))
	var gate := _box(Vector3(0, 1, 16), Vector3(8, 2, .2))
	var fire := Fire.new()
	dragon.add_child(fire)
	fire.setup(dragon)
	var mouth := _stage.to_global(Vector3.UP)
	await physics_frame
	await physics_frame
	_check(Fire.VOLUME.get_shader_uniform_list().size() >= 9, "Dragon volume shader must compile")
	_check(Fire.WAKE.get_shader_uniform_list().size() >= 1, "Dragon smoke shader must compile")
	fire.advance(.05, mouth, Vector3.BACK, 1.0)
	_check(_hp(enemy) == 1000 and fire._front < 6, "Breath takes time to reach victims")
	fire.advance(.2, mouth, Vector3.BACK, 1.0)
	_check(_hp(enemy) == 900 and _hp(side) == 900, "One hit per pulse on both factions")
	_check(_hp(cover) == 1000 and _hp(wide) == 1000, "Cover and cone edge")
	_check(_hp(animal) < before and animal.has_node("Burning"), "Ignite wildlife")
	_check(_hp(dragon) == 1000 and _hp(observer) == 1000, "Self and creative immunity")
	_check(_hp(rival) == 900 and rival.has_node("Burning"), "Other dragons are vulnerable")
	_check(fire._mid.visible and fire._wake.emitting and not fire._wake.local_coords,
			"Long jet lights the flight path and leaves a world-space wake")
	_check(fire._material.get_shader_parameter("contact") == 1.0, "Hot impact against wall")
	_check(_hp(distant) == 1000, "Wall stops centre jet")
	_check(absf(fire._material.get_shader_parameter("reach") - 15.9) < .01, "Flame ends at wall")
	await physics_frame
	await physics_frame
	var marks := _stage.find_children("*", "Decal", true, false)
	_check(marks.size() == 1 and marks[0].global_basis.y.dot(Vector3.FORWARD) > .99, "Scorch follows the wall")
	gate.queue_free()
	await process_frame
	await physics_frame
	observer.creative_mode = false
	fire.advance(.25, mouth, Vector3.BACK, 1.0)
	_check(_hp(observer) == 900, "Exposed explorer without faction")
	_check(fire._material.get_shader_parameter("contact") == 0.0, "Free jet ends in smoke")
	_check(_hp(distant) == 900 and _hp(far) == 1000, "Range after cover removed")
	_check(_hp(enemy) == 800 and enemy.has_node("Burning"), "Existing burn refreshed")
	fire.advance(.016, mouth + Vector3.RIGHT, Vector3.BACK, 1.0)
	var drift: Vector2 = fire._material.get_shader_parameter("drift")
	_check(drift.x < -.4 and drift.y < 0, "Hot gas trails the moving mouth and rises")
	fire.advance(.25, mouth, Vector3.DOWN, 1.0)
	_check(fire._jet.global_basis.is_finite() and fire._jet.global_basis.y.is_equal_approx(Vector3.DOWN), "Vertical dive")
	fire.advance(.2, mouth, Vector3.ZERO, 0.0)
	_check(not fire._throat.visible and not fire._wake.emitting and not fire._cinders.emitting, "Cease emission")
	_check(fire._jet.visible and fire._glow.visible and fire._material.get_shader_parameter("tail") > 0.0,
			"Last hot gas separates from the mouth")
	fire.advance(.6, mouth, Vector3.ZERO, 0.0)
	_check(not fire._jet.visible and not fire._glow.visible, "Coast ends after cutoff")
	await create_timer(4.3).timeout
	_check(_hp(enemy) == 520 and not enemy.has_node("Burning"), "One four-second burn continues after release")
	var barricade := _box(Vector3(0, 1, 70), Vector3(16, 4, .2))
	await physics_frame
	await physics_frame
	fire.advance(1.0, mouth, Vector3.BACK, 1.0)
	_check(absf(fire._reach - 69.9) < .01 and _hp(far) == 1000 and _hp(flank) == 1000,
			"Long-range fire must stop at cover")
	barricade.queue_free()
	await process_frame
	await physics_frame
	fire.advance(.25, mouth, Vector3.BACK, 1.0)
	_check(Fire.RANGE >= 92.0 and fire._front == Fire.RANGE and fire._reach == Fire.RANGE,
			"Fire must sustain at least four times the old reach")
	_check(fire._material.get_shader_parameter("reach") == Fire.RANGE and fire._jet.custom_aabb.end.y >= Fire.RANGE,
			"Full-length fire must fit in the visible volume")
	_check(_hp(far) == 900 and _hp(flank) == 900 and _hp(beyond) == 1000 and _hp(outside) == 1000,
			"Far cone must burn once per pulse inside its range and width")
	_check(fire._near_jet.visible and fire._far_jet.visible and fire._glow.position.distance_to(mouth) > 80.0,
			"Long casts light the length of the stream")
	fire.advance(.7, mouth, Vector3.ZERO, 0.0)
	_check(not fire._near_jet.visible and not fire._far_jet.visible, "Extension lights must extinguish")
	_stage.free()
	await process_frame
	print("Dragon breath ", "FAILED" if _failed else "passed")
	quit(int(_failed))
