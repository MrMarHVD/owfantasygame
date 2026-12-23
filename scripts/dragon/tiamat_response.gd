class_name TiamatResponse
extends Node3D
## Impact, renewal and departure effects follow the body through a bank.
const BAR := preload("res://scripts/ui/hud/tiamat_bar.gd")
var _dragon: RedDragon
var _cooldown := 0.0
var _light := OmniLight3D.new()
var advice := 0.0


func setup(dragon: RedDragon) -> void:
	_dragon = dragon
	dragon.combatant.struck.connect(_struck)
	dragon.add_to_group(&"dragon_queens")
	add_child(_light)
	_light.omni_range = 9.0
	_light.light_energy = 0
	var player := get_tree().get_first_node_in_group(&"player")
	var hud := player.get_node_or_null("Inventory/Display") if player else null
	if hud and not hud.has_node("TiamatBar"):
		var bar := BAR.new()
		bar.name = "TiamatBar"
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.add_child(bar)
		bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _physics_process(delta: float) -> void:
	advice -= delta
	_cooldown -= delta
	_light.light_energy = move_toward(_light.light_energy, 0, delta * 9.0)


func _struck(attacker: Combatant, point: Vector3, _direction: Vector3, _kind: StringName, damage: float) -> void:
	if attacker and attacker.get_parent().is_in_group("player"):
		advice = 0.0
	if damage <= 0.0 or _cooldown > 0.0 or _dragon.combatant.action == &"death":
		return
	_cooldown = .35
	_flash(point, Color("ef5943"), 2.6)
	_sparks(point, .25, 15, .35, false)
	_dragon._sound.growl()


func deflect(point: Vector3, source: CharacterSheet) -> void:
	if source and source.get_parent().is_in_group("player"):
		advice = 3.0
	if _cooldown > 0:
		return
	_cooldown = 0.18
	_flash(point, Color("ffcd7f"), 3.0)
	_sparks(point, 0.14, 24, 0.48, false)
	SpellAudio.impact(self, &"brace", point)


func regenerate() -> void:
	var point := _dragon.to_global(RedDragon.CHEST)
	_flash(point, Color("e35540"), 6.0)
	_sparks(point, 3.0, 64, 0.85, true)
	SpellAudio.impact(self, &"mend", point)


func discorporate() -> void:
	var point := _dragon.to_global(RedDragon.CHEST)
	_flash(point, Color("ff612f"), 28.0)
	_sparks(point, 7.0, 450, 4.2, true)
	SpellAudio.impact(self, &"fireball", point)


func _flash(point: Vector3, tint: Color, power: float) -> void:
	_light.global_position = point
	_light.light_color = tint
	_light.light_energy = power


func _sparks(point: Vector3, radius: float, count: int, duration: float, rising: bool) -> void:
	var embers := CPUParticles3D.new()
	embers.amount = count
	embers.lifetime = duration
	embers.one_shot = true
	embers.explosiveness = 0.78 if rising else 1.0
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	embers.emission_sphere_radius = radius
	embers.direction = Vector3.UP
	embers.spread = 44.0 if rising else 106.0
	embers.initial_velocity_min = 1.5
	embers.initial_velocity_max = 5.5
	embers.gravity = Vector3.UP * (1.7 if rising else -10.0)
	embers.scale_amount_min = 0.25
	embers.particle_flag_align_y = true
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.055, 0.32, 0.055) if rising else Vector3(0.026, 0.21, 0.026)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	embers.mesh = mesh
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(6, 3, 1), Color(3, .2, .04), Color(1, .1, 0, 0)])
	embers.color_ramp = fade
	embers.finished.connect(embers.queue_free)
	add_child(embers)
	embers.global_position = point
	embers.emitting = true
