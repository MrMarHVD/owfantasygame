extends SceneTree
## Inspect the live armed skeleton on level ground with no renderer.
## godot --headless --fixed-fps 60 -s res://tools/player/sword_sheet.gd [-- light]
## Orange marks the active window. Each column uses the same world coordinates
## within a row, so drifting ankles and abrupt changes of direction are visible.
## Time labels count physics ticks in the move, including airborne holds and
## excluding the wind-up shared with a previous cut.

const OUT := "res://screenshots/combat"
const TILE := Vector2i(229, 413)
const HEADER := 65
const LEFT := "66dbc8"
const RIGHT := "799bcc"
const STEEL := "dce6ee"
const LIVE := "ffb35a"
const GRID := "35414f"
const PLANT_HEIGHT := 0.095
var _drawing := ""
var _labels: Array[Array] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 1, 30)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position.y = -0.5
	root.add_child(floor_body)
	var light := "light" in OS.get_cmdline_user_args()
	var moves: Array = Combatant.MOVES if light else [
			Combatant.HEAVY, Combatant.SPIN, Combatant.RUNNING_CUT, Combatant.PLUNGE]
	var width := TILE.x * 8
	var height := HEADER + TILE.y * moves.size()
	_drawing = '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">' % [width, height]
	_drawing += '<rect width="100%" height="100%" fill="#141c26"/>'
	_labels.append(["Longsword    /    " + ("Light chain" if light else "Third person"), 21, 40, 26, STEEL])
	_labels.append(["Left", 652, 38, 17, LEFT])
	_labels.append(["Right", 718, 38, 17, RIGHT])
	_labels.append(["Active blade", 797, 38, 17, LIVE])
	_labels.append(["Profile and overhead    /    0.5 m ticks    /    Bars mark low ankles    /    60 Hz", 1020, 38, 17, STEEL])
	for i in moves.size():
		var frames := await _capture(moves[i])
		if frames.is_empty():
			push_error("No poses for " + moves[i].clip)
			quit(1)
			return
		_row(moves[i], frames, HEADER + TILE.y * i)
	var image := Image.new()
	if image.load_svg_from_string(_drawing + "</svg>") != OK:
		quit(1)
		return
	for label in _labels:
		_label(image, label[0], Vector2i(label[1], label[2]), label[3], Color(label[4]))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var path := OUT + ("/light.png" if light else "/longsword.png")
	print(path)
	quit(image.save_png(path))


## Start each move through the combat clock and include the actual preceding
## locomotion or chained strike, so the first frame includes the blended pose.
func _capture(move: MoveDef) -> Array:
	var player := load("res://scenes/player/player.tscn").instantiate() as CharacterBody3D
	root.add_child(player)
	player.equip_weapon(&"sword")
	var fighter := player.get_node("Combatant") as Combatant
	var rig := player.get_node("Model/Skeleton3D") as Skeleton3D
	for i in 6:
		await physics_frame
	if move == Combatant.RUNNING_CUT:
		Input.action_press("move_forward")
		Input.action_press("sprint")
		for i in 36:
			await physics_frame
		Input.action_release("sprint")
		Input.action_release("move_forward")
	if move == Combatant.PLUNGE:
		Input.action_press("jump")
		for i in 20:
			await physics_frame
		Input.action_release("jump")
	var lead := 1 if move == Combatant.SPIN else maxi(0, Combatant.MOVES.find(move))
	for i in lead:
		fighter.request_attack()
		for j in 60:
			await physics_frame
			if fighter.action == Combatant.MOVES[i].clip and not fighter.winding_up():
				break
	var variant := &"" if move in Combatant.MOVES else move.clip
	fighter.request_attack(&"heavy" if move == Combatant.SPIN else variant)
	var queue_next := move in Combatant.MOVES and lead + 1 < Combatant.MOVES.size()
	var frames := []
	var start := Vector3.BACK * player.position.z
	for i in 180:
		await physics_frame
		if fighter.action != move.clip:
			if not frames.is_empty():
				break
			start = Vector3.BACK * player.position.z
			continue
		if queue_next and not fighter.winding_up():
			fighter.request_attack()
			queue_next = false
		var bones := {}
		for bone in PlayerRig.BONE_ORDER:
			var pose := rig.global_transform * rig.get_bone_global_pose(rig.find_bone(bone))
			bones[bone] = pose.origin - start
		var blade: PackedVector3Array = player.animator.blade_segment()
		bones["Base"] = blade[0] - start
		bones["Tip"] = blade[1] - start
		bones["Root"] = player.position - start
		bones["t"] = fighter.elapsed
		frames.append(bones)
	player.free()
	return frames


## Cumulative horizontal ankle travel during the worst continuous low stance.
## A screening measure for skating, since a low foot can still be pivoting.
func _drift(frames: Array, foot: String) -> float:
	var peak := 0.0
	var distance := 0.0
	for i in range(1, frames.size()):
		var a: Vector3 = frames[i - 1][foot]
		var b: Vector3 = frames[i][foot]
		if maxf(a.y, b.y) < PLANT_HEIGHT:
			distance += Vector2(a.x - b.x, a.z - b.z).length()
			peak = maxf(distance, peak)
		else:
			distance = 0.0
	return peak


func _row(move: MoveDef, frames: Array, y: int) -> void:
	print("%s peak low-ankle travel, L %.1f cm, R %.1f cm" % [
			move.clip, 100 * _drift(frames, "LeftFoot"), 100 * _drift(frames, "RightFoot")])
	_line(Vector2(0, y), Vector2(TILE.x * 8, y), 1, GRID)
	_labels.append([String(move.clip).capitalize(), 21, y + 31, 21, STEEL])
	_labels.append(["%.2f m travel" % frames.back().Root.z, 255, y + 30, 16, "a9b5c3"])
	var first := 0
	var last := 0
	for i in frames.size():
		if frames[i].t < move.wind_up:
			first = i + 1
		if frames[i].t <= move.wind_up + move.active:
			last = i
	_labels.append(["Active samples from %d to %d ms" % [roundi((first + 1) * 1000.0 / 60),
			roundi((last + 1) * 1000.0 / 60)], 475, y + 30, 16, "a9b5c3"])
	var indices := [0, roundi(first * 0.55), first, roundi(lerpf(first, last, 0.33)),
			roundi(lerpf(first, last, 0.67)), last, roundi(lerpf(last, frames.size() - 1, 0.45)), frames.size() - 1]
	var profile_scale := 52.0 if move in [Combatant.PLUNGE, Combatant.RUNNING_CUT, Combatant.SPIN] else 64.0
	var center := 0.5 * move.lunge + (0.0 if move == Combatant.SPIN else 0.40)
	for col in indices.size():
		var index: int = indices[col]
		var frame: Dictionary = frames[index]
		var x := col * TILE.x
		var color := LIVE if index >= first and index <= last else STEEL
		_labels.append(["%d ms" % roundi((index + 1) * 1000.0 / 60), x + 81, y + 397, 15, color])
		if col:
			_line(Vector2(x, y + 48), Vector2(x, y + 395), 1, GRID)
		for overhead in [false, true]:
			var origin := Vector2(x + 115, y + (309 if overhead else 237))
			var scale := 36.0 if overhead else profile_scale
			var project := func(p: Vector3) -> Vector2:
				var across := -p.x if overhead else -p.y
				var along := p.z if overhead else 0.94 * p.z + 0.34 * p.x
				return origin + Vector2(along - center, across) * scale
			var ground: Vector2 = project.call(Vector3.ZERO)
			_line(origin + Vector2.LEFT * 100, origin + Vector2.RIGHT * 100, 1, GRID)
			for tick in range(-10, 11):
				var p := ground + Vector2.RIGHT * tick * 0.5 * scale
				if absf(p.x - origin.x) < 100:
					_line(p + Vector2.UP * 4, p + Vector2.DOWN * 4, 1, GRID)
			for j in range(maxi(0, index - 8), index):
				_line(project.call(frames[j].Tip), project.call(frames[j + 1].Tip), 2, "87633e" if color == LIVE else "57667d")
			_figure(frame, project, scale, overhead, color)


func _figure(bones: Dictionary, project: Callable, scale: float, overhead: bool, color: String) -> void:
	var p := {}
	for bone in bones:
		if bone != "t":
			p[bone] = project.call(bones[bone])
	if not overhead:
		_line(p.Hips, p.UpperChest, 0.30 * scale, "8795a7")
		_line(p.UpperChest, p.Head, 0.15 * scale, "8795a7")
		_line(p.Head, p.Head + Vector2.UP * 0.065 * scale, 0.20 * scale, STEEL)
	_line(p.LeftUpperArm, p.RightUpperArm, scale * 0.16, STEEL)
	for side in ["Right", "Left"]:
		var ink := LEFT if side == "Left" else RIGHT
		if not overhead:
			_line(p[side + "UpperLeg"], p[side + "LowerLeg"], 0.155 * scale, ink)
			_line(p[side + "LowerLeg"], p[side + "Foot"], 0.105 * scale, ink)
		_line(p[side + "UpperArm"], p[side + "LowerArm"], 0.095 * scale, ink)
		_line(p[side + "LowerArm"], p[side + "Hand"], 0.08 * scale, ink)
		var ankle: Vector2 = p[side + "Foot"]
		_line(ankle, p[side + "Toes"], 0.14 * scale, ink)
		if not overhead and bones[side + "Foot"].y < PLANT_HEIGHT:
			var mark := Vector2(ankle.x, project.call(Vector3.ZERO).y + 6)
			_line(mark + Vector2.LEFT * 4, mark + Vector2.RIGHT * 4, 2, ink)
	_line(p.LeftHand, p.Base, 3, "aa9370")
	_line(p.Base, p.Tip, 3, color)


func _line(a: Vector2, b: Vector2, width: float, ink: String) -> void:
	_drawing += '<path d="M%.1f %.1f L%.1f %.1f" stroke="#%s" stroke-width="%.1f" stroke-linecap="round"/>' % [
			a.x, a.y, b.x, b.y, ink, width]


## Headless SVG rasterization has no fonts. Use Godot's bundled glyph atlas.
func _label(image: Image, caption: String, pos: Vector2i, size: int, color: Color) -> void:
	var ts := TextServerManager.get_primary_interface()
	var font := ThemeDB.fallback_font.get_rids()[0]
	var key := Vector2i(size, 0)
	for ch in caption:
		var glyph := ts.font_get_glyph_index(font, size, ch.unicode_at(0), 0)
		ts.font_render_glyph(font, key, glyph)
		var texture := ts.font_get_glyph_texture_idx(font, key, glyph)
		if texture >= 0:
			var atlas := ts.font_get_texture_image(font, key, texture)
			var uv := Rect2i(ts.font_get_glyph_uv_rect(font, key, glyph))
			var offset := pos + Vector2i(ts.font_get_glyph_offset(font, key, glyph))
			for y in uv.size.y:
				for x in uv.size.x:
					var alpha := atlas.get_pixel(uv.position.x + x, uv.position.y + y).a
					var dest := offset + Vector2i(x, y)
					image.set_pixelv(dest, image.get_pixelv(dest).lerp(color, alpha))
		pos.x += roundi(ts.font_get_glyph_advance(font, size, glyph).x)
