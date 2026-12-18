extends Node3D
## Run with godot --path . res://scenes/dev/longsword_duel.tscn

@onready var player := $Player
@onready var partner := $Partner
@onready var hud := $Player/Inventory/Display
@onready var audio: AudioStreamPlayer = $Impact
var finished := false
var _sounds := {}


func _ready() -> void:
	# Resolve contact after both fighters have advanced their pose and defence.
	process_physics_priority = 10
	player.position.y = WorldGen.get_height(0, 0) + 0.05
	partner.position = Vector3(0, WorldGen.get_height(0, 4) + 0.05, 4)
	partner.model.rotation.y = PI
	partner.target = player
	player.enter_duel(partner)
	hud.watch([partner], "SPARRING PARTNER")
	player.combatant.impact.connect(_impact.bind(true))
	partner.combatant.impact.connect(_impact.bind(false))
	_sounds = {&"hit": _sound(110, 0.16), &"block": _sound(780, 0.28), &"parry": _sound(1240, 0.5)}


func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("rematch"):
		get_tree().reload_current_scene()
		return
	if finished:
		return
	player.combatant.sample_blade(player.animator.blade_segment())
	if not finished:
		partner.combatant.sample_blade(partner.animator.blade_segment())


func _impact(kind: StringName, on_player: bool) -> void:
	# A lingering effect can kill the survivor after the duel has ended.
	if finished:
		return
	if player.first_person:
		audio.stream = _sounds.get(kind, _sounds[&"hit"])
		audio.play()
	elif kind in [&"block", &"parry", &"guard_break"]:
		# Third-person damage sounds come from the attacking blade.
		# Reserve steel clashes for two armed combatants.
		var defender := player if on_player else partner
		var source := defender.get_node("BladeAudio") as BladeAudio
		var attacker := partner if on_player else player
		source.clash(kind, attacker.animator)
	hud.show_result(kind, on_player)
	if kind == &"death":
		finished = true
		player.duel_over = true
		partner.duel_over = true


## Short noise burst followed by inharmonic metallic partials or a low thud.
func _sound(frequency: float, duration: float) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * int(duration * sound.mix_rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = 32
	for i in samples.size() >> 1:
		var t := float(i) / sound.mix_rate
		var phase := TAU * frequency * t
		var ring := sin(phase) + 0.6 * sin(phase * 2.71) + 0.3 * sin(phase * 4.12)
		var strike := rng.randf_range(-1, 1) * exp(-85 * t)
		samples.encode_s16(i * 2, int(10500 * (strike + ring * exp(-6 * t / duration))))
	sound.data = samples
	return sound
