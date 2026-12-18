class_name BowAudio
extends RefCounted
## A muted nock click followed by short pulses of wood strain as tension
## increases. ArrowAudio handles the travelling shaft and release.

static var _draw: AudioStreamWAV


static func equip(actor: CharacterBody3D) -> AudioStreamPlayer3D:
	if not _draw:
		_draw = _synthesize()
	var sound := AudioStreamPlayer3D.new()
	sound.name = "BowDraw"
	sound.position.y = 1.45
	sound.stream = _draw
	sound.unit_size = 3.0
	sound.volume_db = -7.0
	sound.max_distance = 12.0
	actor.add_child(sound)
	return sound


static func draw(sound: AudioStreamPlayer3D) -> void:
	if AudioServer.get_driver_name() != "Dummy":
		sound.play()


static func _synthesize() -> AudioStreamWAV:
	var sample := AudioStreamWAV.new()
	sample.format = AudioStreamWAV.FORMAT_16_BITS
	sample.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(2 * int(sample.mix_rate * 0.61))
	var noise := RandomNumberGenerator.new()
	noise.seed = 34135
	var phase := 0.0
	var wood := 0.0
	for i in data.size() >> 1:
		var t := float(i) / sample.mix_rate
		var grit := noise.randf_range(-1.0, 1.0)
		wood = lerpf(wood, grit, 0.10)
		var click := (sin(TAU * 853.0 * t) + grit) * 0.32 * exp(-90.0 * t)
		phase += TAU * (155.0 + 180.0 * t + wood * 163.0) / sample.mix_rate
		var creak := 0.09 * sin(phase) + 0.05 * sin(phase * 2.44) + wood * 0.39
		var strain := maxf(0.0, sin(t * 43.0 + 7.0 * sin(t * 3.0))) * sin(t * PI / 0.61)
		var wave := (click + creak * strain) * smoothstep(0.0, 0.001, t)
		data.encode_s16(2 * i, int(32767.0 * clampf(wave, -1.0, 1.0)))
	sample.data = data
	return sample
