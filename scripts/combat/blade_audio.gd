class_name BladeAudio
extends AudioStreamPlayer3D
## Separate 3D channels let contact cut through a trailing swing. Both
## fighters share a small bank of deterministic, synthesized mono samples.

const AXE_SWINGS := {&"slash": &"axe", &"heavy": &"cleave", &"spin": &"cleave", &"thrust": &"hook"}

static var _cut: AudioStreamWAV
static var _point: AudioStreamWAV
static var _rushes := {}
static var _contacts := {}

var _trace := preload("res://scripts/combat/blade_trace.gd").new()
var _fighter: Combatant
var _contact: AudioStreamPlayer3D


static func equip(fighter: Combatant) -> void:
	if not _cut:
		_cut = _rush(0.235, 0.5)
		_point = _rush(0.165, 0.33)
		_rushes = {
			&"slash": _rush(0.27, 0.66, 0.11),
			&"thrust": _rush(0.225, 0.45, 0.07),
			&"heavy": _rush(0.32, 0.78, 0.22),
			&"spin": _rush(0.43, 0.72, 0.14),
			&"short": _rush(0.25, 0.61, 0.045),
			&"hook": _rush(0.28, 0.57, 0.32),
			&"axe": _rush(0.32, 0.61, 0.43),
			&"cleave": _rush(0.36, 0.72, 0.56),
		}
		_contacts = {
			&"slash": _impact(0.20, 98),
			&"thrust": _impact(0.15, 123),
			&"heavy": _impact(0.28, 73),
			&"block": _impact(0.28, 575, true),
			&"parry": _impact(0.54, 1020, true),
			&"guard_break": _impact(0.18, 372, true),
			&"axe": _impact(0.26, 78),
			&"cleave": _impact(0.32, 61),
			&"shield": _impact(0.24, 522, true, 132),
			&"shield_parry": _impact(0.43, 873, true, 174),
		}
	var source := BladeAudio.new()
	source.name = "BladeAudio"
	source.position = Vector3.UP * 1.25
	source._fighter = fighter
	source.unit_size = 3.0
	source.max_distance = 15.0
	source._contact = AudioStreamPlayer3D.new()
	source._contact.name = "Contact"
	source._contact.unit_size = source.unit_size
	source._contact.volume_db = -3.0
	source._contact.max_distance = source.max_distance
	source.add_child(source._contact)
	source.add_child(source._trace)
	fighter.get_parent().add_child(source)
	# Their blade trails and sparks stay visible from the player's eyes.
	if fighter.faction != &"":
		source._trace.layers = 1
	fighter.swing.connect(source._play_swing)
	fighter.landed.connect(source._play_hit)


## First-person longsword and felling axe keep their original close cues.
## The camera layer mask hides any other first-person blade trails.
func _use_full_feedback() -> bool:
	if _fighter.faction != &"" or _fighter.weapon_kind in [&"shortsword", &"battleaxe"]:
		return true
	var player := get_tree().get_first_node_in_group("player")
	return not _fighter.using_axe and player and not player.first_person


func _play_swing(clip: StringName) -> void:
	pitch_scale = 1.045 if clip == &"cut_right" else 1.0
	if _use_full_feedback():
		volume_db = -5.0
		# The axe chain ends in a descending hook, still a swinging edge.
		if clip != &"thrust" or _fighter.weapon_kind == &"battleaxe":
			_trace.start(_fighter)
		var kind := &"slash"
		match clip:
			&"heavy", &"plunge":
				kind = &"heavy"
				pitch_scale = 1.07 if clip == &"plunge" else 1.0
			&"spin", &"thrust":
				kind = clip
			&"running_cut":
				pitch_scale = 1.1
		match _fighter.weapon_kind:
			&"shortsword":
				if kind == &"slash":
					kind = &"short"
				pitch_scale *= 1.08
			&"battleaxe":
				if kind == &"spin":
					pitch_scale = 0.74
				kind = AXE_SWINGS[kind]
		stream = _rushes[kind]
	else:
		volume_db = 0.0
		stream = _point if clip == &"thrust" else _cut
	_play_voice(self)


func _play_hit(clip: StringName) -> void:
	if not _use_full_feedback():
		return
	var kind := &"slash"
	if clip in [&"heavy", &"plunge", &"spin"]:
		kind = &"heavy"
	elif clip == &"thrust":
		kind = &"thrust"
	_contact.pitch_scale = 0.94 if clip in [&"plunge", &"cut_right"] else 1.0
	match _fighter.weapon_kind:
		&"shortsword":
			_contact.pitch_scale *= 1.12
		&"battleaxe":
			kind = &"cleave" if kind == &"heavy" else &"axe"
	_contact.stream = _contacts[kind]
	_play_voice(_contact)


func clash(kind: StringName, attacker: PlayerAnimator) -> void:
	var model := get_parent().get_node("Model")
	var parry := kind == &"parry"
	var boss: Marker3D
	_contact.pitch_scale = 1.0
	if _fighter.weapon_kind == &"shortsword":
		boss = model.get_node_or_null("Skeleton3D/ShieldHand/Shield/Boss")
		match kind:
			&"block":
				kind = &"shield"
			&"parry":
				kind = &"shield_parry"
			&"guard_break":
				_contact.pitch_scale = 0.72
	elif _fighter.weapon_kind == &"battleaxe":
		_contact.pitch_scale = 0.81
	_trace.clash(model.get_node("AnimationTree"), attacker, parry, boss)
	_contact.stream = _contacts[kind]
	_play_voice(_contact)


## The dummy mixer has no listener and drains on wall time, so playback
## can outlive a whole scene in fixed-rate headless runs.
static func _play_voice(source: AudioStreamPlayer3D) -> void:
	if AudioServer.get_driver_name() != "Dummy":
		source.play()


## A moving band of wind over a broader, lower pulse from the flat of the blade.
static func _rush(duration: float, strength: float, weight := 0.0) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * int(duration * sound.mix_rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var fast := 0.0
	var slow := 0.0
	var bass := 0.0
	for i in samples.size() >> 1:
		var t := float(i) / (duration * sound.mix_rate)
		var wind := rng.randf_range(-1, 1)
		var envelope := sin(t * PI)
		fast = lerpf(fast, wind, 0.25 - 0.16 * t)
		slow = lerpf(slow, wind, 0.038)
		bass = lerpf(bass, slow, 0.025)
		var pressure := ((fast - slow) * strength + (slow - bass) * weight * 3) * envelope * envelope
		samples.encode_s16(i * 2, int(32767 * clampf(pressure, -1.0, 1.0)))
	sound.data = samples
	return sound


## Short, noisy edge transient. Steel rings at inharmonic frequencies,
## while a body hit drops in pitch as the initial blow dissipates.
static func _impact(duration: float, frequency: float, steel := false, board_hz := 0.0) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * int(duration * sound.mix_rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = int(frequency)
	var low := 0.0
	for i in samples.size() >> 1:
		var t := float(i) / sound.mix_rate
		var decay := t / duration
		var phase := TAU * frequency * t
		var grit := rng.randf_range(-1, 1)
		low = lerpf(low, grit, 0.32)
		var wave := 0.32 * grit * exp(-150 * t)
		if steel:
			wave += 0.24 * sin(phase) * exp(-5 * decay)
			wave += (0.17 * sin(phase * 2.67) + 0.11 * sin(phase * 4.49)) * exp(-9 * decay)
			wave += 0.24 * sin(TAU * 185 * t) * exp(-75 * t)
			if board_hz > 0.0:
				# The iron boss rings over a much shorter, hollow wooden knock.
				var board := TAU * board_hz * t
				wave = 0.66 * wave + (0.33 * sin(board) + 0.165 * sin(1.68 * board)) * exp(-49 * t)
		else:
			var drop := phase + 4.5 * (1.0 - exp(-120 * t))
			wave += 0.49 * sin(drop) * exp(-6 * decay)
			wave += 0.53 * low * exp(-8 * decay)
		wave *= smoothstep(0, 0.001, t) * (1.0 - smoothstep(0.85, 1.0, decay))
		samples.encode_s16(i * 2, int(32767 * clampf(wave, -1.0, 1.0)))
	sound.data = samples
	return sound
