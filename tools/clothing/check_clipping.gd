extends SceneTree
## Garment clipping checker: plays the player's animations (through the real
## PlayerAnimator blend tree, garment spring physics and wind included), poses every
## visible mesh on the CPU at many sampled times and measures how far anything that
## should be underneath a garment layer pokes out through it.
##
##   perl -e 'alarm 900; exec @ARGV' godot --headless --path . --fixed-fps 60 \
##       --script res://tools/clothing/check_clipping.gd -- [options]
##
## Options:
##   --scenarios=walk,sneak_idle,...   subset of SCENARIOS (prefix match)
##   --samples=N                       samples per scenario (default 12; transitions use their own)
##   --tolerance=0.003                 penetration (m) below which a sample counts as clean
##   --wind=<strength>                 GarmentWind.strength (default: game default)
##   --nophysics                       garment chains stay in their rest pose
##   --json=<path>                     also write the full results as JSON
##   --worst=N                         print the N worst points per failing pair (default 3)
##
## Layers. Every visible mesh surface is a layer: the body's visible parts (head skin,
## hands, the LEGS/FEET slot clothing) are layer 0; garment surfaces take the garment's
## GarmentDef.layer plus the material's "sublayer" from its garment.json (e.g. linen 0,
## leather 0.1, belt 0.2), and materials with "check": false (small hardware) are skipped.
## For every pair (lower, upper) the lower layer's points that are covered by the upper
## surface in the rest pose (closest upper point inside the surface, not on a hem, the
## point on its inner side, normals agreeing) must stay on the inner side in every pose:
## penetration = signed distance in front of the upper surface along its normal.
## Body regions hidden by a garment slot (e.g. the torso under the tunic) must be covered
## by some garment at rest; uncovered points are reported as holes (see-through gaps).

const MODEL_SCENE := "res://scenes/player/player_model.tscn"
const GARMENT_SOURCES := "res://tools/sculta/clothing/"
## Visible non-garment parts that garments must cover: node -> surface names.
const BODY_SURFACES := {
	"Head": ["skin"],
	"Hands": ["skin"],
	"LegsCloth": ["wool", "belt"],
	"FeetCloth": ["leather"],
	"Torso": ["skin"],
}
## Lower-layer points are thinned to one per voxel of this size (metres).
const SAMPLE_VOXEL := 0.008
const GRID_CELL := 0.02
## Upper triangles with a vertex closer than this to the garment's free edge (UV.x) count
## as the hem: penetration right at an edge is a point beside the garment, not through it.
const EDGE_BAND := 0.0025
## Rest-pose coverage search radius per upper layer kind (the cape hangs loose).
const COVER_RADIUS := 0.07
const COVER_RADIUS_LOOSE := 0.1
## Loose layers (cloaks) swing far from the body, so the closest point in a pose may be an
## unrelated part of the cloth (a side panel swung behind the back). For them a point only
## counts as penetrating if the cloth it pokes through lay within this distance (rest
## space) of the cloth that covered it at rest.
const LOOSE_LOCALITY := 0.25
## The same for close-fitting layers: a skirt tab lifted aside by a raised thigh exposes the
## trousers next to it; that is not the thigh passing through the tab it lay under.
const TIGHT_LOCALITY := 0.12
const CHECK_RADIUS := 0.2
## Reverse check (upper layer sinking into a lower one): how deep below the lower surface
## a point may be and still be attributed to it (limbs are thicker than this).
const REVERSE_RADIUS := 0.035
const COARSE_CELL := 0.05

## A scenario drives PlayerAnimator.update_state like the controller would. Each step:
## [duration s, ground speed m/s, sneaking, airborne, turn rate rad/s, event ("jump"/"land"/"")].
## Samples are taken uniformly over the last `sample_span` seconds (or `samples` override).
const SCENARIOS := {
	"idle": {"steps": [[7.0, 0.0, false, false, 0.0, ""]], "sample_span": 6.0},
	"walk": {"steps": [[2.5, 1.4, false, false, 0.0, ""]], "sample_span": 0.97},
	"run": {"steps": [[2.5, 3.8, false, false, 0.0, ""]], "sample_span": 0.71},
	"sprint": {"steps": [[2.5, 6.5, false, false, 0.0, ""]], "sample_span": 0.63},
	"sneak_idle": {"steps": [[8.0, 0.0, true, false, 0.0, ""]], "sample_span": 6.0},
	"sneak_walk": {"steps": [[3.0, 1.4, true, false, 0.0, ""]], "sample_span": 1.0},
	"turn_left": {"steps": [[2.0, 0.0, false, false, 3.0, ""]], "sample_span": 1.0},
	"turn_right": {"steps": [[2.0, 0.0, false, false, -3.0, ""]], "sample_span": 1.0},
	"jump_start": {"steps": [[1.5, 3.8, false, false, 0.0, ""], [0.35, 3.8, false, false, 0.0, "jump"]], "sample_span": 0.35},
	"fall": {"steps": [[1.0, 3.8, false, false, 0.0, ""], [0.2, 3.8, false, false, 0.0, "jump"], [1.4, 3.8, false, true, 0.0, ""]], "sample_span": 1.2},
	"land": {"steps": [[1.0, 0.0, false, true, 0.0, ""], [0.5, 0.0, false, false, 0.0, "land"]], "sample_span": 0.5},
	# Transitions, sampled throughout.
	"trans_idle_to_sneak": {"steps": [[1.5, 0.0, false, false, 0.0, ""], [1.2, 0.0, true, false, 0.0, ""]], "sample_span": 1.2, "samples": 12},
	"trans_sneak_to_walk": {"steps": [[3.0, 0.0, true, false, 0.0, ""], [1.0, 1.4, true, false, 0.0, ""]], "sample_span": 1.0, "samples": 12},
	"trans_sneak_to_stand": {"steps": [[3.0, 1.4, true, false, 0.0, ""], [1.2, 1.4, false, false, 0.0, ""]], "sample_span": 1.2, "samples": 12},
	"trans_walk_to_sprint": {"steps": [[1.5, 1.4, false, false, 0.0, ""], [1.0, 6.5, false, false, 0.0, ""]], "sample_span": 1.0, "samples": 12},
	"trans_sprint_stop": {"steps": [[2.0, 6.5, false, false, 0.0, ""], [1.0, 0.0, false, false, 0.0, ""]], "sample_span": 1.0, "samples": 12},
	"trans_run_turn": {"steps": [[2.0, 3.8, false, false, 0.0, ""], [0.8, 0.3, false, false, 6.0, ""]], "sample_span": 0.8, "samples": 12},
}

var _options := {"samples": "12", "tolerance": "0.003", "worst": "3"}
var _model: Node3D
var _skeleton: Skeleton3D
var _captured_poses: Array[Transform3D] = []
var _capture_requested := false
## Layer records (see _collect_layers).
var _layers: Array[Dictionary] = []
var _results := {}


func _initialize() -> void:
	for argument in OS.get_cmdline_user_args():
		var parts := argument.trim_prefix("--").split("=", true, 1)
		_options[parts[0]] = parts[1] if parts.size() > 1 else "true"
	if _options.has("wind"):
		GarmentWind.strength = float(_options["wind"])
	_run.call_deferred()


func _run() -> void:
	var tolerance := float(_options["tolerance"])
	var names: Array = SCENARIOS.keys()
	if _options.has("scenarios"):
		var wanted := String(_options["scenarios"]).split(",")
		names = names.filter(func(n: String) -> bool:
			for prefix in wanted:
				if n.begins_with(prefix):
					return true
			return false)
	var first := true
	for scenario_name in names:
		await _spawn()
		if first:
			_collect_layers()
			_report_rest()
			first = false
		var poses := await _play(SCENARIOS[scenario_name])
		_results[scenario_name] = _evaluate(scenario_name, poses, tolerance)
	_print_summary(tolerance)
	if _options.has("json"):
		var file := FileAccess.open(String(_options["json"]), FileAccess.WRITE)
		file.store_string(JSON.stringify(_results, "  "))
	quit()


# ------------------------------------------------------------------ simulation

func _spawn() -> void:
	if _model != null:
		_model.queue_free()
		await process_frame
	_model = load(MODEL_SCENE).instantiate()
	root.add_child(_model)
	var animation_player := AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	_model.add_child(animation_player)
	var animator := PlayerAnimator.new()
	animator.name = "AnimationTree"
	_model.add_child(animator)
	animator.setup(animation_player)
	_skeleton = _model.get_node("Skeleton3D")
	_skeleton.skeleton_updated.connect(_on_skeleton_updated)
	await process_frame
	for child in _skeleton.get_children():
		if child is GarmentPhysics or child is GarmentDeflector:
			child.call("reset_motion")
			if _options.has("nophysics"):
				(child as SkeletonModifier3D).active = false


func _on_skeleton_updated() -> void:
	if not _capture_requested:
		return
	_captured_poses.clear()
	for bone in _skeleton.get_bone_count():
		_captured_poses.append(_skeleton.get_bone_global_pose(bone))
	_capture_requested = false


## Runs a scenario and returns the bone poses at its sample times: [{time, poses}].
func _play(scenario: Dictionary) -> Array:
	var animator: PlayerAnimator = _model.get_node("AnimationTree")
	var delta := 1.0 / 60.0
	var total := 0.0
	for step in scenario["steps"]:
		total += float(step[0])
	var span: float = scenario["sample_span"]
	var count := int(scenario.get("samples", int(_options["samples"])))
	var sample_frames := {}
	var total_frames := int(round(total / delta))
	for i in count:
		var t := total - span + span * float(i) / float(count)
		if count == 1:
			t = total
		sample_frames[clampi(int(round(t / delta)), 1, total_frames)] = t
	var samples := []
	var frame := 0
	var yaw := 0.0
	var vertical := 0.0
	for step in scenario["steps"]:
		var step_frames := int(round(float(step[0]) / delta))
		var speed: float = step[1]
		var sneaking: bool = step[2]
		var airborne: bool = step[3]
		var turn_rate: float = step[4]
		var event: String = step[5]
		if event == "jump":
			animator.play_jump()
			vertical = 4.5
		elif event == "land":
			animator.play_land()
			vertical = 0.0
		for i in step_frames:
			frame += 1
			if airborne:
				vertical = maxf(vertical - 9.8 * delta, -7.0)
			elif event != "jump":
				vertical = 0.0
			yaw += turn_rate * delta
			_model.rotation.y = yaw
			var forward := Vector3(sin(yaw), 0.0, cos(yaw))
			_model.position += forward * speed * delta + Vector3.UP * vertical * delta
			animator.update_state(delta, speed, sneaking, airborne, turn_rate)
			var capture := sample_frames.has(frame)
			_capture_requested = capture
			await process_frame
			if capture:
				await process_frame  # the skeleton updates at the end of the frame
				samples.append({"time": sample_frames[frame], "poses": _captured_poses.duplicate()})
	return samples


# ------------------------------------------------------------------ layers

## Collects every checked surface of the visible meshes into layer records:
## {name, layer, loose, hidden, bind_bones, rest positions/normals, per-vertex
## bones/weights, indices, edge flags, sample indices}.
func _collect_layers() -> void:
	_layers.clear()
	for child in _skeleton.get_children():
		if not child is MeshInstance3D:
			continue
		var instance := child as MeshInstance3D
		var garment: GarmentDef = instance.get_meta("garment_def") if instance.has_meta("garment_def") else null
		var config := {}
		if garment != null:
			var path := GARMENT_SOURCES + String(garment.garment_id) + "/garment.json"
			config = JSON.parse_string(FileAccess.get_file_as_string(path)).get("materials", {})
		elif not BODY_SURFACES.has(String(instance.name)):
			continue
		var mesh: Mesh = instance.mesh
		for surface in mesh.get_surface_count():
			var surface_name: String = mesh.surface_get_name(surface)
			var layer := 0.0
			var hidden := false
			if garment != null:
				if not instance.visible:
					continue
				var material: Dictionary = config.get(surface_name, {})
				if not material.get("check", true):
					continue
				layer = float(garment.layer) + float(material.get("sublayer", 0.0))
			else:
				if not surface_name in BODY_SURFACES[String(instance.name)]:
					continue
				hidden = not instance.visible
			_layers.append(_layer_record(instance, surface, "%s:%s" % [instance.name, surface_name], layer, hidden, garment))
	_layers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["layer"] < b["layer"])
	for layer in _layers:
		print("layer %-28s %4.1f  %6d vertices %6d samples%s" % [layer["name"], layer["layer"], layer["rest"].size(),
			layer["samples"].size(), "  (hidden)" if layer["hidden"] else ""])


func _layer_record(instance: MeshInstance3D, surface: int, layer_name: String, layer: float, hidden: bool, garment: GarmentDef) -> Dictionary:
	var arrays := instance.mesh.surface_get_arrays(surface)
	var skin := instance.skin
	var bind_bones := PackedInt32Array()
	var bind_poses: Array[Transform3D] = []
	for bind in skin.get_bind_count():
		bind_bones.append(_skeleton.find_bone(skin.get_bind_name(bind)))
		bind_poses.append(skin.get_bind_pose(bind))
	var rest: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var influences := bones.size() / rest.size()
	var edge := PackedByteArray()
	edge.resize(rest.size())
	var uv: Variant = arrays[Mesh.ARRAY_TEX_UV]
	if garment != null and uv is PackedVector2Array and (uv as PackedVector2Array).size() == rest.size():
		for i in rest.size():
			edge[i] = 1 if (uv as PackedVector2Array)[i].x < EDGE_BAND else 0
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	_mark_open_borders(rest, indices, edge)
	# Dominant bone per vertex (for region reports).
	var dominant := PackedInt32Array()
	for i in rest.size():
		var best := 0
		for k in influences:
			if weights[i * influences + k] > weights[i * influences + best]:
				best = k
		dominant.append(bind_bones[bones[i * influences + best]])
	# Thinned sample points (one per voxel).
	var samples := PackedInt32Array()
	var seen := {}
	for i in rest.size():
		var key := Vector3i((rest[i] / SAMPLE_VOXEL).floor())
		if not seen.has(key):
			seen[key] = true
			samples.append(i)
	var triangles_of := []
	triangles_of.resize(rest.size())
	for i in rest.size():
		triangles_of[i] = []
	for t in indices.size() / 3:
		for k in 3:
			(triangles_of[indices[t * 3 + k]] as Array).append(t)
	return {"name": layer_name, "layer": layer, "hidden": hidden, "loose": layer >= 3.0,
		"bind_bones": bind_bones, "bind_poses": bind_poses, "rest": rest, "normals": normals,
		"bones": bones, "weights": weights, "influences": influences, "indices": indices,
		"edge": edge, "dominant": dominant, "samples": samples, "triangles_of": triangles_of}


## Flags vertices on open borders (edges used by one triangle, after welding vertices
## split at UV/normal seams) and their neighbours: region seams of the body meshes, garment
## hems the edge attributes missed.
func _mark_open_borders(rest: PackedVector3Array, indices: PackedInt32Array, edge: PackedByteArray) -> void:
	var weld := {}
	var welded := PackedInt32Array()
	for i in rest.size():
		var key := Vector3i((rest[i] * 20000.0).round())
		if not weld.has(key):
			weld[key] = i
		welded.append(weld[key])
	var uses := {}
	for t in indices.size() / 3:
		for k in 3:
			var a := welded[indices[t * 3 + k]]
			var b := welded[indices[t * 3 + (k + 1) % 3]]
			var key := Vector2i(mini(a, b), maxi(a, b))
			uses[key] = uses.get(key, 0) + 1
	var border := {}
	for key in uses:
		if uses[key] == 1:
			border[key.x] = true
			border[key.y] = true
	for t in indices.size() / 3:
		var touches := false
		for k in 3:
			if border.has(welded[indices[t * 3 + k]]):
				touches = true
		if touches:
			for k in 3:
				edge[indices[t * 3 + k]] = 1


## Skinned positions and normals of a layer for the given global bone poses.
func _pose(layer: Dictionary, poses: Array) -> Array:
	var bind_bones: PackedInt32Array = layer["bind_bones"]
	var bind_poses: Array = layer["bind_poses"]
	var transforms: Array[Transform3D] = []
	for bind in bind_bones.size():
		var bone := bind_bones[bind]
		transforms.append((poses[bone] as Transform3D) * (bind_poses[bind] as Transform3D) if bone >= 0 else Transform3D.IDENTITY)
	var rest: PackedVector3Array = layer["rest"]
	var normals: PackedVector3Array = layer["normals"]
	var bones: PackedInt32Array = layer["bones"]
	var weights: PackedFloat32Array = layer["weights"]
	var influences: int = layer["influences"]
	var out_positions := PackedVector3Array()
	var out_normals := PackedVector3Array()
	out_positions.resize(rest.size())
	out_normals.resize(rest.size())
	for i in rest.size():
		var p := Vector3.ZERO
		var n := Vector3.ZERO
		for k in influences:
			var w := weights[i * influences + k]
			if w <= 0.0:
				continue
			var t: Transform3D = transforms[bones[i * influences + k]]
			p += (t * rest[i]) * w
			n += (t.basis * normals[i]) * w
		out_positions[i] = p
		out_normals[i] = n.normalized()
	return [out_positions, out_normals]


# ------------------------------------------------------------------ geometry queries

func _grid(positions: PackedVector3Array) -> Dictionary:
	var grid := {}
	for i in positions.size():
		var key := Vector3i((positions[i] / GRID_CELL).floor())
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(i)
	return grid


## Closest point on the upper surface to p within `radius`:
## {distance, signed (along the interpolated normal), edge (on a hem band)} or {} if none.
func _closest(p: Vector3, upper: Dictionary, positions: PackedVector3Array, normals: PackedVector3Array, grid: Dictionary, radius: float) -> Dictionary:
	var centre := Vector3i((p / GRID_CELL).floor())
	var nearest := -1
	var nearest_distance := INF
	var reach := 0
	var max_reach := int(ceil(radius / GRID_CELL))
	while reach <= max_reach:
		for x in range(-reach, reach + 1):
			for y in range(-reach, reach + 1):
				for z in range(-reach, reach + 1):
					if maxi(absi(x), maxi(absi(y), absi(z))) != reach:
						continue
					var key := centre + Vector3i(x, y, z)
					if not grid.has(key):
						continue
					for index in grid[key]:
						var d := p.distance_to(positions[index])
						if d < nearest_distance:
							nearest_distance = d
							nearest = index
		# Cells further out than the current ring can't hold anything nearer.
		if nearest >= 0 and nearest_distance < float(reach) * GRID_CELL:
			break
		reach += 1
	if nearest < 0 or nearest_distance > radius:
		return {}
	# Candidate triangles: those around vertices nearly as close as the nearest one.
	var indices: PackedInt32Array = upper["indices"]
	var triangles_of: Array = upper["triangles_of"]
	var edge: PackedByteArray = upper["edge"]
	var best := {}
	var best_distance := INF
	var candidates := PackedInt32Array([nearest])
	var limit := nearest_distance + 0.012
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var key := Vector3i((positions[nearest] / GRID_CELL).floor()) + Vector3i(x, y, z)
				if grid.has(key):
					for index in grid[key]:
						if index != nearest and p.distance_to(positions[index]) < limit:
							candidates.append(index)
	var tested := {}
	for vertex in candidates:
		for t in triangles_of[vertex]:
			if tested.has(t):
				continue
			tested[t] = true
			var a := indices[t * 3]
			var b := indices[t * 3 + 1]
			var c := indices[t * 3 + 2]
			var bary := _closest_on_triangle(p, positions[a], positions[b], positions[c])
			var q: Vector3 = positions[a] * bary.x + positions[b] * bary.y + positions[c] * bary.z
			var d := p.distance_to(q)
			if d < best_distance:
				best_distance = d
				var n := (normals[a] * bary.x + normals[b] * bary.y + normals[c] * bary.z).normalized()
				var rest: PackedVector3Array = upper["rest"]
				best = {"distance": d, "signed": (p - q).dot(n), "edge": edge[a] + edge[b] + edge[c] > 0, "normal": n,
					"rest_point": rest[a] * bary.x + rest[b] * bary.y + rest[c] * bary.z}
	return best


## Barycentric coordinates of the point of triangle abc closest to p (Ericson, RTCD 5.1.5).
func _closest_on_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector3(1, 0, 0)
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector3(0, 1, 0)
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var v := d1 / (d1 - d3)
		return Vector3(1.0 - v, v, 0)
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector3(0, 0, 1)
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var w := d2 / (d2 - d6)
		return Vector3(1.0 - w, 0, w)
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var w2 := (d4 - d3) / ((d4 - d3) + (d5 - d6))
		return Vector3(0, 1.0 - w2, w2)
	var denominator := 1.0 / (va + vb + vc)
	var v2 := vb * denominator
	var w3 := vc * denominator
	return Vector3(1.0 - v2 - w3, v2, w3)


# ------------------------------------------------------------------ rest coverage

## For every (lower, upper) pair: the lower sample points the upper surface covers at rest.
## Also reports hidden body points no garment covers (holes).
func _report_rest() -> void:
	for upper in _layers:
		upper["grid"] = _grid(upper["rest"])
	for lower_index in _layers.size():
		var lower: Dictionary = _layers[lower_index]
		lower["covered_by"] = {}
		var covered_any := {}
		for upper in _layers:
			if upper["layer"] <= lower["layer"] or upper["hidden"]:
				continue
			var radius := COVER_RADIUS_LOOSE if upper["loose"] else COVER_RADIUS
			var covered := {}  # lower vertex -> rest point of the upper surface covering it
			for i in lower["samples"]:
				var p: Vector3 = lower["rest"][i]
				var hit := _closest(p, upper, upper["rest"], upper["normals"], upper["grid"], radius)
				if hit.is_empty() or hit["edge"] or hit["signed"] > 0.0005:
					continue
				if (hit["normal"] as Vector3).dot(lower["normals"][i]) < 0.2:
					continue
				covered[i] = hit["rest_point"]
				covered_any[i] = true
			if not covered.is_empty():
				lower["covered_by"][upper["name"]] = covered
				print("rest: %-24s covered by %-22s %5d points" % [lower["name"], upper["name"], covered.size()])
		if lower["hidden"]:
			var holes := {}
			for i in lower["samples"]:
				if not covered_any.has(i):
					var bone := _skeleton.get_bone_name(lower["dominant"][i])
					holes[bone] = holes.get(bone, 0) + 1
			print("rest: hidden %s points not covered by any garment (holes, by bone): %s" % [lower["name"], holes])


# ------------------------------------------------------------------ evaluation

func _evaluate(scenario_name: String, samples: Array, tolerance: float) -> Dictionary:
	var pairs := {}
	var holes_worst := 0
	for sample in samples:
		var posed := {}
		for layer in _layers:
			if layer["hidden"] and (layer["covered_by"] as Dictionary).is_empty():
				continue
			posed[layer["name"]] = _pose(layer, sample["poses"])
		for upper in _layers:
			if upper["hidden"]:
				continue
			upper["posed_grid"] = _grid(posed[upper["name"]][0])
		_evaluate_reverse(pairs, posed, sample, tolerance)
		for lower in _layers:
			if lower["hidden"]:
				continue  # hidden skin poking through is invisible; holes are checked at rest
			for upper_name in lower["covered_by"]:
				var upper: Dictionary = _find_layer(upper_name)
				var lower_positions: PackedVector3Array = posed[lower["name"]][0]
				var upper_positions: PackedVector3Array = posed[upper_name][0]
				var upper_normals: PackedVector3Array = posed[upper_name][1]
				var key := "%s > %s" % [lower["name"], upper_name]
				var record: Dictionary = _pair_record(pairs, key)
				for i in lower["covered_by"][upper_name]:
					var p := lower_positions[i]
					var hit := _closest(p, upper, upper_positions, upper_normals, upper["posed_grid"], CHECK_RADIUS)
					record["points"] += 1
					if hit.is_empty() or hit["edge"]:
						continue
					var locality := LOOSE_LOCALITY if upper["loose"] else TIGHT_LOCALITY
					if (hit["rest_point"] as Vector3).distance_to(lower["covered_by"][upper_name][i]) > locality:
						continue
					var depth: float = hit["signed"]
					if depth <= 0.0:
						continue
					(record["depths"] as PackedFloat32Array).append(depth)
					if depth > tolerance:
						record["count"] += 1
						var bone := _skeleton.get_bone_name(lower["dominant"][i])
						record["by_bone"][bone] = maxf(record["by_bone"].get(bone, 0.0), depth)
						(record["worst"] as Array).append([depth, sample["time"], bone, (lower["rest"] as PackedVector3Array)[i]])
					record["max"] = maxf(record["max"], depth)
	var summary := {}
	for key in pairs:
		var record: Dictionary = pairs[key]
		var depths: PackedFloat32Array = record["depths"]
		depths.sort()
		var p99 := 0.0
		var total: int = record["points"]
		if total > 0 and depths.size() > 0:
			# Percentile over all tested points (clean points count as depth 0).
			var rank := int(floor(total * 0.99))
			var from_top := total - rank
			p99 = depths[depths.size() - from_top] if from_top <= depths.size() else 0.0
		var worst: Array = record["worst"]
		worst.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		summary[key] = {"max_mm": record["max"] * 1000.0, "p99_mm": p99 * 1000.0, "over_tolerance": record["count"],
			"tested": total, "by_bone_mm": _to_mm(record["by_bone"]), "worst": worst.slice(0, int(_options["worst"]))}
	print("\n== %s (%d samples)" % [scenario_name, samples.size()])
	var keys: Array = summary.keys()
	keys.sort()
	for key in keys:
		var s: Dictionary = summary[key]
		var flag := "  " if s["max_mm"] <= tolerance * 1000.0 else "!!"
		print("%s %-44s max %6.1f mm  p99 %5.1f mm  over %5d / %6d  %s" % [flag, key, s["max_mm"], s["p99_mm"], s["over_tolerance"], s["tested"],
			_format_bones(s["by_bone_mm"])])
		if s["max_mm"] > tolerance * 1000.0:
			for w in s["worst"]:
				print("      %.1f mm at t=%.2f %s rest %s" % [w[0] * 1000.0, w[1], w[2], (w[3] as Vector3).snapped(Vector3.ONE * 0.001)])
	return summary


func _pair_record(pairs: Dictionary, key: String) -> Dictionary:
	if not pairs.has(key):
		pairs[key] = {"depths": PackedFloat32Array(), "max": 0.0, "count": 0, "points": 0, "worst": [], "by_bone": {}}
	return pairs[key]


## Reverse direction: points of an upper layer that sink into a lower one (behind its
## surface), e.g. a cape passing into a hand or the tunic, a tab edge into the trousers.
## Catches parts that enter a garment from outside, which rest coverage can't.
func _evaluate_reverse(pairs: Dictionary, posed: Dictionary, sample: Dictionary, tolerance: float) -> void:
	for lower in _layers:
		if lower["hidden"]:
			continue
		var lower_positions: PackedVector3Array = posed[lower["name"]][0]
		var lower_normals: PackedVector3Array = posed[lower["name"]][1]
		var lower_grid := _grid(lower_positions)
		# Coarse occupancy (5 cm cells, dilated by one cell) to skip far points quickly.
		var coarse := {}
		for key in lower_grid:
			coarse[Vector3i((Vector3(key) * GRID_CELL / COARSE_CELL).floor())] = true
		var near := {}
		for key in coarse:
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						near[key + Vector3i(x, y, z)] = true
		for upper in _layers:
			if upper["hidden"] or upper["layer"] <= lower["layer"]:
				continue
			var upper_positions: PackedVector3Array = posed[upper["name"]][0]
			var upper_edge: PackedByteArray = upper["edge"]
			var record := _pair_record(pairs, "%s < %s" % [lower["name"], upper["name"]])
			for i in upper["samples"]:
				if upper_edge[i]:
					continue
				var q := upper_positions[i]
				if not near.has(Vector3i((q / COARSE_CELL).floor())):
					continue  # nothing of the lower layer nearby
				var hit := _closest(q, lower, lower_positions, lower_normals, lower_grid, REVERSE_RADIUS)
				record["points"] += 1
				if hit.is_empty() or hit["edge"]:
					continue
				var depth: float = -hit["signed"]
				if depth <= 0.0:
					continue
				(record["depths"] as PackedFloat32Array).append(depth)
				if depth > tolerance:
					record["count"] += 1
					var bone := _skeleton.get_bone_name(upper["dominant"][i])
					record["by_bone"][bone] = maxf(record["by_bone"].get(bone, 0.0), depth)
					(record["worst"] as Array).append([depth, sample["time"], bone, (upper["rest"] as PackedVector3Array)[i]])
				record["max"] = maxf(record["max"], depth)


func _find_layer(layer_name: String) -> Dictionary:
	for layer in _layers:
		if layer["name"] == layer_name:
			return layer
	return {}


func _to_mm(by_bone: Dictionary) -> Dictionary:
	var result := {}
	for bone in by_bone:
		result[bone] = snappedf(by_bone[bone] * 1000.0, 0.1)
	return result


func _format_bones(by_bone: Dictionary) -> String:
	var entries := []
	for bone in by_bone:
		entries.append([bone, by_bone[bone]])
	entries.sort_custom(func(a: Array, b: Array) -> bool: return a[1] > b[1])
	var parts := []
	for entry in entries.slice(0, 4):
		parts.append("%s %.0f" % entry)
	return ", ".join(parts)


func _print_summary(tolerance: float) -> void:
	print("\n== SUMMARY (max penetration mm per scenario; tolerance %.1f mm)" % (tolerance * 1000.0))
	for scenario_name in _results:
		var worst := 0.0
		var worst_pair := ""
		for key in _results[scenario_name]:
			var value: float = _results[scenario_name][key]["max_mm"]
			if value > worst:
				worst = value
				worst_pair = key
		print("%s %-22s %6.1f mm  %s" % ["  " if worst <= tolerance * 1000.0 else "!!", scenario_name, worst, worst_pair])
