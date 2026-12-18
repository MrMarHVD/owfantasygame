class_name BladeAudio
extends AudioStreamPlayer3D
## Short filtered air rush. Cache the two waveforms across fighters.
static var _cut: AudioStreamWAV
static var _point: AudioStreamWAV


static func equip(fighter: Combatant) -> void:
	if not _cut:
		_cut = _rush(0.235, 0.5)
		_point = _rush(0.165, 0.33)
	var source := BladeAudio.new()
	source.name = "BladeAudio"
	source.position = Vector3.UP * 1.25
	source.unit_size = 3.0
	source.max_distance = 15.0
	fighter.get_parent().add_child(source)
	fighter.swing.connect(source._play_swing)


func _play_swing(clip: StringName) -> void:
	stream = _point if clip == &"thrust" else _cut
	pitch_scale = 1.045 if clip == &"cut_right" else 1.0
	play()


static func _rush(duration: float, strength: float) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * int(duration * sound.mix_rate))
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	var fast := 0.0
	var slow := 0.0
	for i in samples.size() >> 1:
		var t := float(i) / (duration * sound.mix_rate)
		var wind := rng.randf_range(-1, 1)
		var envelope := sin(t * PI)
		fast = lerpf(fast, wind, 0.25 - 0.16 * t)
		slow = lerpf(slow, wind, 0.038)
		var pressure := (fast - slow) * envelope * envelope * strength
		samples.encode_s16(i * 2, int(32767 * clampf(pressure, -1.0, 1.0)))
	sound.data = samples
	return sound
