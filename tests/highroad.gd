extends SceneTree
## Walk the pass with normal player input, including the terrain/cobbles seam.
## godot --headless --fixed-fps 60 -s res://tests/highroad.gd

const Clearance := preload("res://scripts/highroad/highroad_clearance.gd")
const Contact := preload("res://scripts/highroad/highroad_contact.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var scene := preload("res://scenes/dev/highroad.tscn").instantiate()
	root.add_child(scene)
	var player: CharacterBody3D = scene.player
	if scene.town.city.plan.houses.size() < 30 or scene.get_node("Forest").tree_count < 400:
		push_error("Incomplete town or forest")
		quit(1)
		return
	if scene.town.city.has_node("Ground") or scene.town.city.has_node("Gardens"):
		push_error("Standalone city surroundings overlap the mountain district")
		quit(1)
		return
	# The town replaces exterior finishes after construction. The fountain
	# must keep the same transparent shader and flow data as the city preview.
	var flow := scene.town.city.get_node_or_null("Market/FountainWater") as MeshInstance3D
	if not flow or flow.material_override.shader != preload("res://assets/shaders/fountain.gdshader") \
			or not flow.material_override.get_shader_parameter("wind") \
			or not (flow.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2):
		push_error("Fountain water lost its material or stream coordinates")
		quit(1)
		return
	if not _check_ground(scene):
		push_error("Incomplete contact or moisture coverage")
		quit(1)
		return
	if not _check_planting(scene):
		push_error("Town verge missing or plant crown buried in solid terrain")
		quit(1)
		return
	if not _check_foliage_range(scene):
		push_error("Highroad foliage faded or culled too early")
		quit(1)
		return
	var hud := player.get_node("Inventory/Display") as Control
	for show_hud in [false, true]:
		var toggle := InputEventKey.new()
		toggle.keycode = KEY_H
		toggle.pressed = true
		scene._unhandled_key_input(toggle)
		if hud.visible != show_hud:
			push_error("Highroad HUD toggle failed")
			quit(1)
			return
	# A misplaced cap can stretch hundreds of metres without changing collision.
	for mesh: MeshInstance3D in scene.get_node("Walls").find_children("*", "MeshInstance3D", true, false):
		if mesh.get_aabb().get_longest_axis_size() > 20.0:
			push_error("Roadside mesh extends outside its wall section " + mesh.name)
			quit(1)
			return
	for index in range(scene.VIEWS.size() - 1, -1, -1):
		var key := InputEventKey.new()
		key.keycode = scene.KEYS[index]
		key.pressed = true
		scene._unhandled_key_input(key)
		for i in 24:
			await physics_frame
		var view: Vector4 = scene.VIEWS[index]
		var facing: Vector3 = -player.camera.global_basis.z
		var direction := Vector2(view.y - player.position.x, view.z - player.position.z).normalized()
		if not player.is_on_floor() or absf(player.position.z - view.x) > 0.1 \
				or Vector2(facing.x, facing.z).normalized().dot(direction) < 0.99:
			push_error("View %d failed at %s" % [index + 1, player.position])
			quit(1)
			return
	var worst_step := 0.0
	var last_y := player.position.y
	Input.action_press("move_forward")
	Input.action_press("sprint")
	for i in 5400:
		var p := player.position
		if p.z <= 10.0:
			break
		var yaw := atan2(p.x - HighroadPlan.road_x(p.z - 2.0), 2.0)
		player.rotate_camera(angle_difference(player._camera_yaw, yaw), 0.0)
		await physics_frame
		worst_step = maxf(worst_step, absf(player.position.y - last_y))
		last_y = player.position.y
	Input.action_release("sprint")
	Input.action_release("move_forward")
	if player.position.z > 10.0 or worst_step > 0.14:
		push_error("Pass traversal failed at %s, largest height change %.3f" % [player.position, worst_step])
		quit(1)
		return
	print("All views grounded. Reached the square at %s, largest height change %.3f m." % [player.position, worst_step])
	quit(0)


## Check actual shader bindings as well as the registration of soil with the
## generated geometry. A missing uniform would silently fall back to black.
func _check_ground(scene: Node) -> bool:
	var forest := scene.get_node("Forest") as HighroadForest
	var lane := scene.get_node("Lane") as HighroadLane
	var terrain := scene.get_node("Terrain") as HighroadTerrain
	var rocks := scene.get_node("Rocks") as HighroadRocks
	var mask := terrain.surface.get_shader_parameter("contact_map") as ImageTexture
	if not mask or not forest.root_feet.size() or not rocks.stone_feet.size():
		return false
	for material: ShaderMaterial in [terrain.surface, lane.soil, lane.paving, rocks.surface, scene.town.finish]:
		if material.get_shader_parameter("contact_map") != mask:
			return false
		for uniform in material.shader.get_shader_uniform_list():
			if uniform.type == TYPE_OBJECT and not material.get_shader_parameter(uniform.name):
				push_error("Missing texture %s on %s" % [uniform.name, material.shader.resource_path])
				return false
	var map := mask.get_image()
	if not map or not map.has_mipmaps():
		return false
	var oak: Vector4 = HighroadForest.VETERANS[0]
	var foot := _sample(map, HighroadPlan.road_x(oak.y) + oak.x, oak.y)
	var wall := HighroadWalls._bed(276, -1)
	var bed := _sample(map, wall.x, wall.z)
	var hollow := _sample(map, HighroadPlan.road_x(229), 229)
	var saddle := _sample(map, HighroadPlan.road_x(146), 146)
	return foot.g > .9 and foot.r > .8 and bed.b > .9 and bed.r > .8 \
			and hollow.r < .05 and hollow.a > saddle.a + .2


func _sample(map: Image, x: float, z: float) -> Color:
	var pixel := Vector2i((Vector2(x, z) + Contact.OFFSET) * Contact.SCALE)
	return map.get_pixelv(pixel)

## The view from the south gate once had a barren strip all the way to
## the first forest tile. Check actual plant positions and cliff clearance.
func _check_planting(scene: Node) -> bool:
	var meadow := scene.get_node("Meadow")
	var forest := scene.get_node("Forest") as HighroadForest
	var clearance := Clearance.new()
	clearance.index_cliffs(scene.get_node("Rocks"), scene.get_node("Terrain"))
	clearance.add_roots(forest.tree_feet)
	clearance.add_roots(forest.root_feet)
	var verge := Rect2(-24, 57.5, 20, 10)
	var stones := 0
	var herbs := 0
	for p: Vector4 in meadow.stone_feet:
		clearance.add_stone(Vector3(p.x, p.y, p.z), p.w * 1.08)
		if verge.has_point(Vector2(p.x, p.z)):
			stones += 1
	for group: PackedVector4Array in [meadow.plant_feet, forest.plant_feet]:
		for p in group:
			if absf(HighroadTerrain.visual_height(p.x, p.z) - p.y) > .005:
				return false
			if clearance.blocked(Vector3(p.x, p.y, p.z), .0):
				return false
			if verge.has_point(Vector2(p.x, p.z)):
				herbs += 1
	return stones >= 4 and herbs >= 20 and _check_wildflowers(scene, clearance)


## Check the CPU placement records. The headless rendering backend returns
## identity transforms for MultiMesh instances, even for nonzero positions.
func _check_wildflowers(scene: Node, clearance: Clearance) -> bool:
	var flora := scene.get_node("Wildflowers") as HighroadWildflowers
	var meadow := scene.get_node("Meadow") as HighroadMeadow
	var seats := {}
	for seat: Transform3D in scene.get_node("Walls").cap_joints + scene.get_node("Rocks").herb_ledges:
		seats[seat.origin] = seat.basis.y.normalized()
	var counts := {}
	var expected := 0
	var distant := 0
	var inner_bank := 0
	var outer_bank := 0
	for batch: MultiMeshInstance3D in flora.get_children():
		var mesh := batch.multimesh
		if batch.has_meta(&"species"):
			var kind: StringName = batch.get_meta(&"species")
			# The atlas handles distance. Auto-simplification collapses close petals.
			if not counts.has(kind) and not mesh.mesh.get("_surfaces")[0].get("lods", []).is_empty():
				return false
			counts[kind] = counts.get(kind, 0) + mesh.instance_count
			if batch.visibility_range_end < flora.Batches.DETAIL - .001:
				return false
		else:
			if not mesh.use_custom_data or batch.visibility_range_end < flora.Batches.REACH:
				return false
			distant += mesh.instance_count
	for kind: StringName in flora.Batches.SPECIES:
		var poses: Array = flora.colonies.get(kind, [])
		if poses.is_empty() or counts.get(kind, 0) != poses.size():
			return false
		expected += poses.size()
		var roadside := false
		for pose: Transform3D in poses:
			var p := pose.origin
			var verge := absf(p.x - HighroadPlan.road_x(p.z))
			roadside = roadside or (p.z > 55 and verge < 8)
			if seats.has(p):
				if pose.basis.y.normalized().dot(seats[p]) < .999:
					return false
				continue
			# Compare soil plants along the pass, excluding the town and
			# ledges. The woods should carry more than the narrow verge.
			if p.z >= 75 and p.z < 305:
				if verge < 10:
					inner_bank += 1
				elif verge >= 20:
					outer_bank += 1
			var radius: float = flora.REACH[kind] * pose.basis.y.length()
			if p.z > 44 and verge * absf(HighroadPlan.heading(p.z).z) < 3.15 + radius:
				return false
			if p.z < 70 and meadow.reserved(Vector2(p.x, p.z), radius):
				return false
			if absf(HighroadTerrain.visual_height(p.x, p.z) - p.y) > .001 or clearance.blocked(p, radius):
				return false
			var shade := flora._shade(Vector2(p.x, p.z))
			var wet := HighroadPlan.moisture(p.x, p.z)
			if kind in flora.WOOD and shade < .37:
				return false
			if kind in flora.SUNNY and (shade > .55 or wet > .56):
				return false
			if kind in flora.DAMP and wet < .59:
				return false
			if kind == &"pennywort" or kind == &"houseleek":
				return false
		if not roadside:
			return false
	print("Highroad wildflowers: ", expected, " clumps across ", counts.size(), " species")
	print("Forest soil clumps within 10 m / beyond 20 m: ", inner_bank, " / ", outer_bank)
	return expected == distant and outer_bank > inner_bank and inner_bank > 0


## Check the live material overrides, including the final tree LOD. Batch
## culling must leave room for the nearest plant to finish its own fade.
func _check_foliage_range(scene: Node) -> bool:
	const REACH := {"grass": 120.0, "sedge": 120.0, "chanterelle": 30.0, "buttercup": 56.0,
			"wood_sorrel": 34.0, "leaf_litter": 28.0, "plantain": 44.0, "bracken": 52.0,
			"fern": 56.0, "bramble": 58.0}
	var forest := scene.get_node("Forest")
	for kind: String in REACH:
		var patch := forest.find_child(kind, true, false) as MultiMeshInstance3D
		if not patch:
			return false
		var material := patch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		var reach: float = material.get_shader_parameter("fade_end")
		if reach < REACH[kind] or patch.visibility_range_end < reach:
			return false
		var start: Variant = material.get_shader_parameter("fade_start")
		if start != null and (start < REACH[kind] * .65 - .001 or start >= reach):
			return false
		if kind in ["grass", "sedge"] and not _check_grass_density(material):
			return false

	for species: String in HighroadForestFloor.FIELD_GRASSES:
		var patch := scene.get_node("Meadow").find_child(species, true, false) as MultiMeshInstance3D
		if not patch or not patch.multimesh.use_custom_data or patch.multimesh.instance_count == 0:
			return false
		var material := patch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		var reach: float = material.get_shader_parameter("fade_end")
		if reach < 120.0 or patch.visibility_range_end < reach or not _check_grass_density(material):
			return false

	var trees: Vector4 = forest.get_node("DistantTrees").get_instance_shader_parameter("lod_fade_range")
	if trees.x != HighroadForest.FAR.z or trees.y != HighroadForest.FAR.w or trees.z < 710 or trees.w < 820:
		return false
	const WOODY := {"shrub_a": 108.0, "hazel_a": 108.0, "CliffThickets": 316.0}
	for kind: String in WOODY:
		var bush := scene.find_child(kind, true, false) as MultiMeshInstance3D
		if not bush:
			return false
		var fade: Vector4 = bush.get_instance_shader_parameter("lod_fade_range")
		if fade.w < WOODY[kind] or bush.visibility_range_end < fade.w:
			return false

	var fern := forest.find_child("fern", true, false) as MultiMeshInstance3D
	var poses := [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(24, 0, 0))]
	var sample := HighroadForestFloor.plant_batch(fern.multimesh.mesh, poses)
	var padded := sample.visibility_range_end >= 56.0 + 12.0
	sample.free()
	return padded and scene.get_node("Walls/ShrineGarden/Foliage").visibility_range_end >= 86.0 \
			and scene.get_node("Town/StreetGardens/GateBorders/Foliage").visibility_range_end >= 112.0


func _check_grass_density(material: ShaderMaterial) -> bool:
	return material.get_shader_parameter("density_falloff_start") >= 24.0 \
			and material.get_shader_parameter("density_falloff_end") >= 78.0 \
			and material.get_shader_parameter("fade_start") >= 78.0
