extends Node3D
## Live encounter. R restarts the patrol. Run res://scenes/dev/ocopton.tscn
## with -- --capture-ocopton to photograph the first use of each ability.

const SITE := 73519
const OUT := "res://screenshots/ocopton/"
const INTRO := 1.65
const ARRIVAL := Vector3(0, 0.08, -4.65)
const SHOTS := {
	&"ocopton_chain": 1.04, &"ward": .22,
	&"cleave": OcoptonTentacles.WINDUP + .14, &"bind": OcoptonTentacles.WINDUP + .37,
	&"impale": OcoptonTentacles.WINDUP + .13,
	&"summon_skeleton": 1.69,
}
const ESCORT := [
	Vector3(0, .08, 5.55), Vector3(2.2, .08, 6.19), Vector3(-1.87, .08, 6.50),
	Vector3(-3.08, .08, 7.98), Vector3(1.02, .08, 8.07),
]

@onready var _camera: Camera3D = $Camera3D
@onready var _room: Node3D = $Gallery

var _boss := Ocopton.new()
var _capture := OS.get_cmdline_user_args().has("--capture-ocopton")
var _elapsed := 0.0
var _deployed := 0
var _encounter := false
var _reserve := false
var _party: Array[FactionFighter] = []
var _pending: Dictionary[StringName, float] = {}
var _shot: Dictionary[StringName, bool] = {}
var _focus := Vector3.ZERO
var _summoning_until := 0.0
var _ash_until := 0.0
var _ash_focus := Vector3.ZERO


func _ready() -> void:
	# Leave the middle of the gallery clear for the circle. All characters,
	# their weapons and projectile effects stay on an unscaled world root.
	CatacombVault.build(_room, SITE, &"gallery", 0)
	CatacombLamps.build(_room, SITE, &"gallery", 0)
	CatacombSeep.build(_room, SITE, &"gallery", 0)
	CatacombDecay.build(_room, SITE, &"gallery", 0)
	CatacombBedrock.build(_room, SITE, &"gallery", 0)
	CatacombBurials.build(_room, SITE, &"gallery")
	var beam := _room.get_node("Daybreak") as SpotLight3D
	beam.spot_range = 26.0
	beam.spot_angle = 26.0
	beam.light_color = Color("c4d7ff")
	beam.light_energy = 4.0
	beam.distance_fade_enabled = false
	beam.look_at(Vector3(0, 0, -2))
	# Raking light from the eastern wall catches the plate edges.
	var rim := SpotLight3D.new()
	rim.position = Vector3(12.1, 6.45, .6)
	rim.light_color = Color("ffd4ac")
	rim.light_energy = 6.1
	rim.spot_range = 25.0
	rim.spot_angle = 43.0
	rim.spot_attenuation = .54
	rim.shadow_enabled = true
	rim.light_volumetric_fog_energy = .45
	add_child(rim)
	rim.look_at(Vector3(0, 1, -.4))

	_boss.appearance_seed = SITE
	_boss.position = ARRIVAL
	add_child(_boss)
	_boss.ability_started.connect(_on_ability)
	if _capture:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
		_pending[&"arrival"] = .88
	_portrait()


func _deploy(kind: StringName, at: Vector3) -> void:
	_deployed += 1
	var guard := FighterSpawner.make_fighter(kind, SITE + _deployed, SITE) as FactionFighter
	guard.faction = &"knight"
	guard.position = at
	guard.get_node("Model").rotation.y = PI
	add_child(guard)
	ArmorLoadout.outfit(guard, SITE)
	_party.append(guard)


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if not _encounter and _elapsed >= INTRO:
		_encounter = true
		for i in ESCORT.size():
			_deploy(&"soldier" if i == 3 else &"knight", ESCORT[i])
		# The wounded rear guard can succumb to the circle alone.
		_party[3].combatant.sheet.stats.set_base_value(&"hp", 175.0)
		_focus = Vector3(0, 1.26, -.67)
		_camera.reset_physics_interpolation()
	# Reinforcements arrive after the first channel to test close-range attacks.
	var duration := MassWither.SPELL.cast_time + MassWither.PULSES * MassWither.INTERVAL
	if not _reserve and _elapsed >= INTRO + duration and is_instance_valid(_boss):
		_reserve = true
		for i in 3:
			_deploy(&"soldier" if i == 1 else &"knight", Vector3((i-1) * 1.88, .08, 9.71))


func _portrait() -> void:
	var root := _boss.get_global_transform_interpolated()
	var angle := .4 - .26 * _elapsed
	var center := root.origin + Vector3.UP * 1.24
	_camera.position = center + root.basis * Vector3(sin(angle), .04, cos(angle)) * 3.63
	_camera.look_at(center)


func _battle(delta: float) -> void:
	if _ash_until == 0.0:
		var dust := get_tree().get_first_node_in_group(&"wither_dust") as Node3D
		if dust:
			_ash_focus = dust.global_position + Vector3(.62, .9, 0)
			_ash_until = _elapsed + 1.04
			if _capture:
				_pending[&"dust"] = _elapsed + .49
	if _elapsed < _ash_until:
		_camera.position = _ash_focus + Vector3(-3.1, .54, -2.9)
		_camera.look_at(_ash_focus)
		return
	if _elapsed < _summoning_until:
		var origin := _boss.global_position + Vector3.UP * .9
		_camera.position = origin + Vector3(-1.5, 5.2, 7.6)
		_camera.look_at(origin)
		return
	var bounds := AABB(_boss.global_position, Vector3.ZERO)
	for fighter in _party:
		if is_instance_valid(fighter) and fighter.combatant.action != &"death":
			bounds = bounds.expand(fighter.global_position)
	var amount := 1.0 - exp(-4.4 * delta)
	var center := bounds.get_center() + Vector3.UP * 1.19
	_focus = _focus.lerp(center, amount)
	var width := bounds.size.slide(Vector3.UP).length()
	var distance := clampf(4.4 + .65 * width, 6.6, 12.4)
	var orbit := .93 + .11 * cos(_elapsed * .56)
	var offset := Vector3(-cos(orbit), .21, -sin(orbit)) * distance
	if _reserve:
		# Keep the same shoulder view as the caster glides around the patrol.
		var forward := (center - _boss.global_position).slide(Vector3.UP).normalized()
		if not forward.is_zero_approx():
			offset = (Vector3.UP * .31 - forward.rotated(Vector3.UP, .6)) * distance
	var eye := (_focus + offset).clamp(Vector3(-10.0, 2, -10.25), Vector3(10, 6, 10))
	var cut := _elapsed < maxf(INTRO, maxf(_summoning_until, _ash_until)) + .12
	_camera.position = eye if cut else _camera.position.lerp(eye, amount)
	_camera.look_at(_focus)


func _on_ability(id: StringName) -> void:
	if id == &"summon_skeleton":
		_summoning_until = _elapsed + 2.2
	if not _capture or _pending.has(id) or _shot.has(id):
		return
	if id == Ocopton.WITHER:
		_pending[&"mass_wither_warning"] = _elapsed + MassWither.SPELL.cast_time * .45
		_pending[id] = _elapsed + MassWither.SPELL.cast_time + .74
	elif SHOTS.has(id):
		if id in OcoptonTentacles.STRIKES:
			_pending[StringName(String(id) + "_warning")] = _elapsed + OcoptonTentacles.WINDUP * .55
		_pending[id] = _elapsed + SHOTS[id]


func _process(delta: float) -> void:
	if is_instance_valid(_boss):
		if _encounter:
			_battle(delta)
		else:
			_portrait()
	if _capture:
		for id: StringName in _pending.keys():
			if _elapsed >= _pending[id]:
				_pending.erase(id)
				_shot[id] = true
				_save(id)
		if _elapsed > 18.0:
			get_tree().quit()


func _save(id: StringName) -> void:
	var original := _camera.transform
	# A strike can coincide with a summon. Photograph it broadside so that
	# the full blade and its point of contact are visible in the same frame.
	var strike := StringName(String(id).trim_suffix("_warning"))
	if strike in OcoptonTentacles.STRIKES and is_instance_valid(_boss) and is_instance_valid(_boss.target):
		var toward := (_boss.target.global_position - _boss.global_position).slide(Vector3.UP)
		var center := _boss.global_position + .5 * toward + Vector3.UP * 1.02
		var side := toward.normalized().rotated(Vector3.UP, 1.27)
		_camera.position = center - side * (3.86 + toward.length() * .7) + Vector3.UP * 1.58
		_camera.look_at(center)
	# An offscreen window can skip several frames between swaps.
	_camera.force_update_transform()
	RenderingServer.force_draw(false, 1.0 / 60.0)
	var path := OUT + "live_" + String(id) + ".png"
	var err := get_viewport().get_texture().get_image().save_png(path)
	_camera.transform = original
	if err:
		push_error(error_string(err))
	else:
		print("Captured ", path)


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		get_tree().reload_current_scene()
