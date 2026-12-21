class_name FighterSpawner
extends Node3D
## Creative summons belong to the scene, independent of any one terrain chunk.
## This container is created only when a spawn command is used.

const PARTNER := preload("res://scenes/characters/sparring_partner.tscn")
const FIGHTER := preload("res://scripts/characters/faction_fighter.gd")
const LOADOUT := preload("res://scripts/equipment/armor_loadout.gd")
const TITLES := {
	&"knight": "Knight",
	&"skeleton": "Skeleton warrior",
	&"mage": "Skeletal mage",
	&"knight_archer": "Knight archer",
	&"skeleton_archer": "Skeleton archer",
	&"soldier": "Soldier",
	&"aptyne": "Aptyne",
	&"ocopton": "Ocopton",
	&"tiamat": "Tiamat",
	&"dragon": "Red Dragon",
	&"villager": "Villager",
}
const MELEE_WEAPONS: Array[StringName] = [&"longsword", &"shortsword", &"battleaxe"]
const REACH := 48.0
const TERRAIN := 1
const PROPS := 2
const BODIES := 4 | 8 | 16  # Player, living characters and ragdolls.
const MAX_SLOPE := deg_to_rad(32.0)

var water_query: Callable = WorldGen.get_water_level
var height_query: Callable = WorldGen.get_height
var _player: CharacterBody3D
var _serial := 0
# Replaying the same spawns in a new session can yield different gear
# without changing world placement, fighter appearance or tactical seeds.
var _kit_salt := randi()
var _next_check := 0.0


static func spawn(player: CharacterBody3D, kind: StringName) -> String:
	if not player.creative_mode or not TITLES.has(kind):
		return "Spawn command unavailable"
	return for_player(player)._place(kind)


## A preview can register its local terrain before the first summon.
static func for_player(player: CharacterBody3D) -> FighterSpawner:
	var host := player.get_parent().get_node_or_null("CreativeFighters") as FighterSpawner
	if not host:
		host = FighterSpawner.new()
		host.name = "CreativeFighters"
		host._player = player
		player.tree_exiting.connect(host.queue_free)
		player.get_parent().add_child(host)
	return host


static func clear(player: CharacterBody3D) -> String:
	if not player.creative_mode:
		return "Creative mode only"
	var host := player.get_parent().get_node_or_null("CreativeFighters")
	if not host or not host.get_child_count():
		return "No spawns to clear"
	# The same host owns in-flight spells and their fading effects.
	for child in host.get_children():
		child.queue_free()
	return "Spawns cleared"


func _place(kind: StringName) -> String:
	var camera := _player.get_viewport().get_camera_3d()
	if not camera:
		return "No active camera"
	var space := _player.get_world_3d().direct_space_state
	if kind in [&"dragon", &"tiamat"]:
		return _place_dragon(space, camera, kind)
	var hit := _aim(space, camera)
	if hit.is_empty() or not (hit.collider.collision_layer & TERRAIN):
		return "Aim at open ground within %d m" % int(REACH)
	var target: Vector3 = hit.position
	if not _dry(target):
		return "Aim at dry ground"
	if hit.normal.y < cos(MAX_SLOPE):
		return "Ground too steep"
	var hovering := kind in [&"aptyne", &"ocopton"]
	var height := Aptyne.HEIGHT + 0.08 if hovering else 2.0
	var spot := _free_spot(space, camera, target, height)
	if not spot.is_finite():
		return "Find more open ground"

	_serial += 1
	var actor_seed := WorldGen.chunk_seed(WorldGen.chunk_coord_for(spot), _serial)
	var facing := _player.global_position - spot
	var yaw := atan2(facing.x, facing.z)
	var actor: CharacterBody3D
	if hovering:
		var caster: AptyneCaster = Ocopton.new() if kind == &"ocopton" else AptyneCaster.new()
		caster.appearance_seed = actor_seed
		caster.rotation.y = yaw
		caster.faction = ItemCatalog.SPAWN_FACTIONS[kind]
		actor = caster
	else:
		if kind == &"villager":
			actor = load("res://scenes/characters/villager.tscn").instantiate()
			actor.appearance_seed = actor_seed
		else:
			actor = _fighter(kind, actor_seed)
			actor.faction = ItemCatalog.SPAWN_FACTIONS[kind]
		actor.get_node("Model").rotation.y = yaw
	actor.name = "%s%d" % [TITLES[kind].replace(" ", ""), _serial]
	actor.position = to_local(spot + Vector3.UP * 0.08)
	add_child(actor)
	if actor is FactionFighter:
		LOADOUT.outfit(actor, _kit_salt)
	return "%s spawned" % TITLES[kind]


## The head and tail extend well beyond the body capsule. Probe a few clear
## sites around the aim before falling back to an arrival above the canopy.
func _place_dragon(space: PhysicsDirectSpaceState3D, camera: Camera3D, kind: StringName) -> String:
	var aim := -camera.global_basis.z
	var forward := aim.slide(Vector3.UP).normalized()
	if forward.is_zero_approx():
		forward = Vector3.UP.cross(camera.global_basis.x).normalized()
	var spot := Vector3.INF
	if aim.y <= 0.12:
		spot = _dragon_site(space, camera, forward)
	var airborne := not spot.is_finite()
	if airborne:
		spot = _player.global_position + forward * 40.0
		# Sample the full span and the water surface, even on distant chunks
		# where the physics mesh is still streaming in.
		var ceiling := -INF
		for lateral: float in [-22.0, 0.0, 22.0]:
			for depth: float in [-12.0, 6.0, 25.0]:
				var sample := spot + forward * depth + forward.cross(Vector3.UP) * lateral
				var height: float = height_query.call(sample.x, sample.z)
				ceiling = maxf(ceiling, maxf(height, water_query.call(sample.x, sample.z)))
		spot.y = maxf(camera.global_position.y, ceiling + 34.0)
		if not _dragon_fits(space, spot, forward, true):
			return "Aim toward clear sky"

	_serial += 1
	var actor: RedDragon = Tiamat.new() if kind == &"tiamat" else RedDragon.new()
	actor.start_airborne = airborne
	actor.fighter_seed = WorldGen.chunk_seed(WorldGen.chunk_coord_for(spot), _serial)
	actor.name = "%s%d" % [TITLES[kind].replace(" ", ""), _serial]
	var facing := _player.global_position - spot
	actor.rotation.y = atan2(facing.x, facing.z)
	actor.position = to_local(spot + Vector3.UP * 0.08)
	add_child(actor)
	return TITLES[kind] + (" spawned in flight. Look up!" if airborne else " spawned")


func _dragon_site(space: PhysicsDirectSpaceState3D, camera: Camera3D, forward: Vector3) -> Vector3:
	for distance: float in [32.0, 42.0, 46.0]:
		for angle: float in [0.0, 0.15, -0.15, 0.3, -0.3, 0.45, -0.45, 0.6, -0.6]:
			var heading := forward.rotated(Vector3.UP, angle)
			var spot := _player.global_position + heading * distance
			spot.y = height_query.call(spot.x, spot.z)
			spot = DragonMotion.ground_site(space, spot, -heading)
			if spot.is_finite() and _dragon_fits(space, spot, heading, false) \
					and _visible(space, camera.global_position, spot + Vector3.UP * 3.0):
				return spot
	return Vector3.INF


func _dragon_fits(space: PhysicsDirectSpaceState3D, spot: Vector3, heading: Vector3, airborne: bool) -> bool:
	var clearance := BoxShape3D.new()
	clearance.size = Vector3(50, 36, 44) if airborne else Vector3(14, 15, 40)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = BODIES | PROPS
	var center := spot + heading * 8.0 + Vector3.UP * (4.0 if airborne else 7.6)
	query.transform = Transform3D(Basis.looking_at(heading), center)
	if not space.intersect_shape(query, 1).is_empty():
		return false
	# The feet have already been fitted. Also reject hills through the
	# neck or tail, leaving room for smaller undulations on the ground.
	query.collision_mask = TERRAIN
	if not airborne:
		query.transform.origin.y += 2.0
	return space.intersect_shape(query, 1).is_empty()


func _fighter(kind: StringName, actor_seed: int) -> CharacterBody3D:
	return make_fighter(kind, actor_seed, _kit_salt)


## World landmarks supply a stable kit salt. Creative spawns roll per session.
static func make_fighter(kind: StringName, actor_seed: int, kit_salt: int) -> CharacterBody3D:
	var fighter := PARTNER.instantiate() as CharacterBody3D
	fighter.set_script(FIGHTER)
	fighter.is_mage = kind == &"mage"
	fighter.is_soldier = kind == &"soldier"
	fighter.fighter_seed = actor_seed
	# The rig and combat controller both read the kit on entry to the tree.
	if kind in [&"knight_archer", &"skeleton_archer"]:
		fighter.weapon_kind = &"bow"
	elif fighter.is_soldier:
		fighter.weapon_kind = &"shortsword"
	elif not fighter.is_mage:
		var roll := hash([kit_salt, fighter.fighter_seed])
		fighter.weapon_kind = MELEE_WEAPONS[roll % MELEE_WEAPONS.size()]
	return fighter


## Use the centre ray even with the offset shoulder camera. A level view over
## flat ground usually has no hit, so project a nearby point down in that case.
func _aim(space: PhysicsDirectSpaceState3D, camera: Camera3D) -> Dictionary:
	var center := camera.get_viewport().get_visible_rect().get_center()
	var origin := camera.project_ray_origin(center)
	var direction := camera.project_ray_normal(center)
	var ray := PhysicsRayQueryParameters3D.create(origin, origin + direction * 160.0, TERRAIN | PROPS)
	ray.hit_from_inside = true
	var hit := space.intersect_ray(ray)
	if not hit.is_empty() and _distance_squared(hit.position) <= REACH * REACH:
		return hit
	if absf(direction.y) > 0.12:
		return {}
	var forward := direction.slide(Vector3.UP).normalized()
	var ahead := origin + forward * (7.0 + forward.dot(_player.global_position - origin))
	ray.from = ahead
	ray.to = ahead + Vector3.DOWN * 160.0
	hit = space.intersect_ray(ray)
	if hit.is_empty() or not _visible(space, origin, hit.position):
		return {}
	return hit


func _visible(space: PhysicsDirectSpaceState3D, origin: Vector3, spot: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(origin, spot + Vector3.UP * 0.15, TERRAIN | PROPS)
	ray.hit_from_inside = true
	return space.intersect_ray(ray).is_empty()


func _dry(spot: Vector3) -> bool:
	return water_query.call(spot.x, spot.z) == -INF


## Repeated commands on an occupied spot can form a small group. Only allow
## nearby alternatives on the same side of cover and at a similar elevation.
func _free_spot(space: PhysicsDirectSpaceState3D, camera: Camera3D, target: Vector3, height: float) -> Vector3:
	var clearance := CylinderShape3D.new()
	clearance.height = height
	clearance.radius = 0.55
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = clearance
	query.collision_mask = BODIES | PROPS
	for attempt in 9:
		var point := target
		if attempt:
			var offset := Vector3.RIGHT.rotated(Vector3.UP, (attempt - 1) * TAU / 8.0) * 1.85
			var probe := target + offset
			var ray := PhysicsRayQueryParameters3D.create(probe + Vector3.UP, probe + Vector3.DOWN, TERRAIN)
			var hit := space.intersect_ray(ray)
			if hit.is_empty() or hit.normal.y < cos(MAX_SLOPE):
				continue
			point = hit.position
			if _distance_squared(point) > REACH * REACH or not _dry(point):
				continue
			if not _visible(space, camera.global_position, point):
				continue
		query.transform = Transform3D(Basis.IDENTITY, point + Vector3.UP * (height * 0.5))
		if space.intersect_shape(query, 1).is_empty():
			return point
	return Vector3.INF


func _distance_squared(point: Vector3) -> float:
	return (point - _player.global_position).slide(Vector3.UP).length_squared()


## Terrain collision is guaranteed for one chunk around the player. Flight
## height must not evict fighters under observation.
func _physics_process(delta: float) -> void:
	_next_check -= delta
	if _next_check > 0.0:
		return
	_next_check = 0.25
	for fighter in get_children():
		if fighter is CharacterBody3D:
			# Flight circuits extend beyond the collision neighbourhood.
			var limit := 3.0 * WorldGen.CHUNK_SIZE if fighter is RedDragon else WorldGen.CHUNK_SIZE
			if _distance_squared(fighter.global_position) > limit * limit:
				fighter.queue_free()
