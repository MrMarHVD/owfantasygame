extends "res://scripts/ui/components/vitals.gd"
## A separate belt leaves the human's items and spell bindings untouched.
## Aiming, channelling and recovery can appear on different keys at once.

const GLYPHS := preload("res://assets/textures/inventory/ocopton.svg")
const CELL := 96.0
const PITCH := 82.0
const CENTER := HORIZONTAL_ALIGNMENT_CENTER
const TINT := [Color("ffb28a"), Color("abedff"), Color("98beff"),
		VIOLET, VIOLET, VIOLET, Color("e7b1ff"), Color("fda6be"), PAPER, MANA]

var _actor: CharacterBody3D
var _glow := GradientTexture2D.new()
var _selected := -1
var _valid := false
var _status := ""
var _lit := PackedByteArray()
var _seconds := PackedInt32Array()


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_glow.fill = GradientTexture2D.FILL_RADIAL
	_glow.fill_from = Vector2(.5, .5)
	_glow.fill_to = Vector2(1, .5)
	_glow.gradient = Gradient.new()
	_glow.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	_lit.resize(OcoptonLoadout.IDS.size())
	_seconds.resize(OcoptonLoadout.IDS.size())


func setup(actor: CharacterBody3D) -> void:
	if is_instance_valid(_actor):
		_actor.combatant.sheet.stats.stat_changed.disconnect(_stat_changed)
	_actor = actor
	if actor:
		actor.combatant.sheet.stats.stat_changed.connect(_stat_changed)
		_process(0.0)
	queue_redraw()


func _stat_changed(id: StringName, _from: float, _to: float) -> void:
	if id in [&"hp", &"mana", &"max_hp", &"max_mana"]:
		queue_redraw()


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(_actor) or get_tree().paused:
		return
	var dirty: bool = _selected != _actor.selected_slot or _valid != _actor.aim_valid or _status != _actor.status_text
	_selected = _actor.selected_slot
	_valid = _actor.aim_valid
	_status = _actor.status_text
	for i in OcoptonLoadout.IDS.size():
		var id: StringName = OcoptonLoadout.IDS[i]
		var lit := int(_actor.is_active(id))
		var seconds := ceili(_actor.cooldown(id))
		if _lit[i] != lit or _seconds[i] != seconds:
			_lit[i] = lit
			_seconds[i] = seconds
			dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	if not is_instance_valid(_actor):
		return
	var view := _begin_layout()
	_shade(Rect2(0, 0, view.x, 168), Color("04071591"), true)
	_shade(Rect2(0, view.y - 208, view.x, 208), Color("050614fa"), true, true)
	draw_texture_rect(_glow, Rect2(-340, -222, 1000, 592), false, Color("040614cf"))
	_vitals(view)
	_sight(view * .5)
	var prompt := Vector2(view.x * .5, view.y - 119)
	draw_texture_rect(_glow, Rect2(prompt - Vector2(292, 72), Vector2(584, 118)), false, Color("050618bb"))
	_prompt(prompt)
	var first := view.x * .5 - (OcoptonLoadout.IDS.size() - 1) * PITCH * .5
	for i in OcoptonLoadout.IDS.size():
		_slot(i, Vector2(first + PITCH * i, view.y - 79))
	_key_hint("O", "Forms", Vector2(HUD_MARGIN, view.y - 35))


func _vitals(view: Vector2) -> void:
	var stats: StatsComponent = _actor.combatant.sheet.stats
	var rect := _card_rect(view, false, 2)
	rect.position.y += 16
	var center := Vector2(rect.position.x + 20, rect.get_center().y)
	draw_texture_rect(_glow, Rect2(center - Vector2.ONE * 38, Vector2.ONE * 76), false, Color("693ec46f"))
	draw_texture_rect_region(GLYPHS, Rect2(center - Vector2.ONE * 23, Vector2.ONE * 46),
			Rect2(6 * CELL, 0, CELL, CELL), GOLD)
	_caps("Ocopton", rect.position.x + 52, rect.position.y - 5, rect.size.x, 13, GOLD)
	_pool(rect, 0, stats, &"hp", false, "Health")
	_pool(rect, 1, stats, &"mana", false, "Mana")
	for row in 2:
		var amount := ceili(stats.get_value(&"mana" if row else &"hp"))
		_text(str(amount), rect.end.x + 12, rect.position.y + ROW_HEIGHT * (row + .5) + 5, 55, 14, PAPER)


func _sight(center: Vector2) -> void:
	var aiming := _selected >= 0
	var color := (GOLD if _valid else HEALTH) if aiming else PAPER
	var unit := maxf(1.0, 1.0 / _scale_factor())
	if aiming:
		for i in 4:
			var angle := i * PI * .5
			draw_arc(center, 12 * unit, angle + .25, angle + 1.32, 12, INK, 3 * unit, true)
			draw_arc(center, 12 * unit, angle + .25, angle + 1.32, 12, color, 1.4 * unit, true)
	_crest(center, 5 * unit, color)


func _prompt(at: Vector2) -> void:
	if _selected < 0:
		if not _status.is_empty():
			_text(_status, at.x - 350, at.y + 5, 700, 16, PAPER, CENTER)
			return
		var channels := {}
		for i in _lit.size():
			if _lit[i] and OcoptonLoadout.IDS[i] in [&"mass_wither", &"ocopton_chain", &"siphon"]:
				channels[str((i + 1) % 10)] = "End " + OcoptonLoadout.NAMES[i]
		if channels.is_empty():
			_key_hint("1–0", "Aim ability", at, CENTER)
		else:
			_controls(channels, at, VIOLET)
		return
	var hint: String = _status if _status else OcoptonLoadout.HINTS[_selected]
	var title: String = OcoptonLoadout.NAMES[_selected] + "   ·   " + hint
	_text(title, at.x - 350, at.y - 24, 700, 17, PAPER if _valid else HEALTH, CENTER)
	var key := "%d / LMB" % ((_selected + 1) % 10)
	_controls({key: "Confirm", "RMB / Esc": "Cancel"}, at, GOLD if _valid else SILVER)


func _controls(commands: Dictionary, at: Vector2, color: Color) -> void:
	var width := 26.0 * (commands.size() - 1)
	for key: String in commands:
		width += _key_hint_width(key, commands[key])
	at.x -= width * .5
	for key: String in commands:
		at.x += _key_hint(key, commands[key], at, HORIZONTAL_ALIGNMENT_LEFT, color) + 26


func _slot(index: int, center: Vector2) -> void:
	var chosen := _selected == index
	var live := _lit[index] != 0
	var waiting := not live and _seconds[index] > 0
	var accent: Color = GOLD if chosen else TINT[index]
	var tint := Color(accent, .31) if waiting else accent
	var radius := 19.5 if chosen or live else 17.0
	var icon := Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2)
	var cell := Rect2(index * CELL, 0, CELL, CELL)
	draw_texture_rect(_glow, icon.grow(16), false, Color("040617d9"))
	if chosen:
		_shade(Rect2(center.x - 36, center.y - 30, 72, 70), Color(GOLD, .25), true, true)
	if not waiting:
		draw_texture_rect(_glow, icon.grow(14), false, Color(accent, .36 if chosen or live else .13))
	draw_texture_rect_region(GLYPHS, icon, cell, tint)
	if waiting:
		_serif(str(_seconds[index]), center.x - 25, center.y + 7, 50, 21, PAPER, CENTER, true)
	elif live:
		draw_arc(center, 21, -.82 * PI, -.18 * PI, 24, accent, 1.6, true)
		_crest(center + Vector2.UP * 21, 3.8, accent)
	var caption: String = "Lightning" if OcoptonLoadout.IDS[index] == &"ocopton_chain" else OcoptonLoadout.NAMES[index]
	_text(caption, center.x - PITCH * .5, center.y + 32, PITCH, 14, GOLD if chosen else SILVER, CENTER)
	var axis := center + Vector2.DOWN * 40
	var edge := Vector2.RIGHT * (PITCH * .5 - 5)
	draw_line(axis - edge, axis + edge, Color(tint, .91 if chosen or live else .54), 2 if chosen or live else 1)
	if chosen or live:
		_crest(axis, 4.5, accent)
	_serif(str((index + 1) % 10), center.x - 20, axis.y + 20, 40, 17, GOLD if chosen else PAPER, CENTER)


func _line_text(face: Font, value: String, x: float, y: float, width: float, px: int,
		color: Color, align: HorizontalAlignment) -> void:
	super(face, value, x, y + 1.25, width, px, Color("02030bcc"), align)
	super(face, value, x, y, width, px, color, align)
