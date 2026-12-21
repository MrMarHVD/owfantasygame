class_name TiamatAffliction
extends Node3D
## Follow the victim, including after a Divine Word caster despawns.
## The character sheet owns duration and cleansing. This node owns the
## presentation and restrictions that need a world position or listener.

const ECHO := preload("res://assets/shaders/magic/tiamat_echo.gdshader")
const VEIL := preload("res://assets/shaders/magic/tiamat_veil.gdshader")
const ROUND := 6.0
const DAY := 1200.0
const NAMES := [&"frightened", &"deafened", &"blinded", &"stunned"]
# Divine Word's minutes and hours are compressed to playable debuff windows.
const DURATIONS := [60.0, 4.0, 6.0, 8.0]

var _fighter: Combatant
var _source: RedDragon
var _body: CharacterBody3D
var _effect: ActiveEffect
var _rng: RandomNumberGenerator
var _severity: int
var _mark := ShaderMaterial.new()
var _veil: ShaderMaterial
var _filter: AudioEffectLowPassFilter
var _age := 0.0
var _last: Vector3


static func resolve(sheet: CharacterSheet) -> void:
	if sheet.tags.has_tag(&"tiamat.resolve"):
		return
	var immunity := EffectDef.new()
	immunity.id = &"tiamat_resolve"
	immunity.duration = DAY
	immunity.save_with_character = false
	immunity.granted_tags = [&"tiamat.resolve"]
	sheet.apply_effect(immunity)


static func apply(foe: Combatant, source: RedDragon, severity: int, rng: RandomNumberGenerator) -> void:
	var status := EffectDef.new()
	status.id = NAMES[severity]
	status.duration = DURATIONS[severity]
	status.save_with_character = false
	status.granted_tags.append(&"state.frightened" if severity == 0 else &"state.deafened")
	if severity == 0:
		status.modifiers = [
			StatModifier.create(&"stamina_regen", StatModifier.Op.MUL, .65),
			StatModifier.create(&"spell_power", StatModifier.Op.MUL, .75),
		]
	if severity >= 2:
		status.granted_tags.append(&"state.blinded")
		status.modifiers.append(StatModifier.create(&"move_speed", StatModifier.Op.MUL, .55))
	if severity >= 3:
		status.granted_tags.append(&"state.stunned")
		status.granted_tags.append(&"state.silenced")
	var active := foe.sheet.apply_effect(status, source.combatant.sheet)
	if not active:
		return
	var mark := TiamatAffliction.new()
	mark.name = "Dread" if severity == 0 else "DivineWord"
	mark._fighter = foe
	mark._effect = active
	mark._body = foe.get_parent()
	mark._source = source
	mark._severity = severity
	mark._rng = rng
	foe.get_parent().add_child(mark)
	if severity >= 3:
		OcoptonHold.apply(mark._body, mark, &"stun", status.duration)


func _ready() -> void:
	_last = _body.global_position
	_fighter.sheet.effects.effect_removed.connect(_removed)
	_mark.shader = ECHO
	_mark.set_shader_parameter("word", _severity > 0)
	_mark.set_shader_parameter("mark", true)
	var seal := MeshInstance3D.new()
	seal.mesh = QuadMesh.new()
	seal.material_override = _mark
	seal.scale = Vector3.ONE * .44
	seal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(seal)
	position = _body.to_local(RedDragon.vital_point(_body)) + Vector3.UP * 1.2
	if _body.is_in_group(&"player"):
		var layer := CanvasLayer.new()
		var overlay := ColorRect.new()
		overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_veil = ShaderMaterial.new()
		_veil.shader = VEIL
		_veil.set_shader_parameter("severity", _severity)
		overlay.material = _veil
		layer.add_child(overlay)
		add_child(layer)
		if _severity > 0:
			_filter = AudioEffectLowPassFilter.new()
			_filter.cutoff_hz = 260.0
			_filter.db = AudioEffectFilter.FILTER_24DB
			AudioServer.add_bus_effect(0, _filter)


func _removed(active: ActiveEffect) -> void:
	if active != _effect:
		return
	if _severity == 0 and _fighter.action != &"death":
		resolve(_fighter.sheet)
	if _severity >= 3:
		OcoptonHold.release(_body, self, &"stun")
	queue_free()


func _exit_tree() -> void:
	if _filter:
		for i in AudioServer.get_bus_effect_count(0):
			if AudioServer.get_bus_effect(0, i) == _filter:
				AudioServer.remove_bus_effect(0, i)
				break


func _physics_process(delta: float) -> void:
	if _fighter.action == &"death":
		_fighter.sheet.effects.remove_effect(_effect)
		return
	_age += delta
	_mark.set_shader_parameter("phase", _age * .4)
	if _veil:
		_veil.set_shader_parameter("age", _age)
		_veil.set_shader_parameter("remaining", _effect.remaining_time)
	if _severity != 0:
		return
	if not is_instance_valid(_source) or _source.combatant.action == &"death" \
			or (floori(_age / ROUND) != floori((_age - delta) / ROUND)
			and TiamatSaves.passes(_fighter.sheet, &"insight", TiamatVoice.DC, _rng)):
		_fighter.sheet.effects.remove_effect(_effect)
		return
	# Remove only the voluntary inward component, never a fall, teleport
	# or knockback. Sweep the correction against actual ground and walls.
	var step := _body.global_position - _last
	var toward := (_source.global_position - _last).slide(Vector3.UP).normalized()
	var inward := step.dot(toward)
	if inward > .0001 and inward <= delta * 16.0 and _fighter.action in [&"ready", &"guard"]:
		_body.move_and_collide(-toward * inward)
		_body.velocity -= toward * maxf(0.0, _body.velocity.dot(toward))
	_last = _body.global_position
