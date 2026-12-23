class_name ArrowAudio
extends RefCounted
## A string pluck at the bow, moving air around the shaft, and separate
## resonances for a wooden shield and a body. All arrows share four samples.

static var _bank := {}


static func play(arrow: Node3D, kind: StringName) -> AudioStreamPlayer3D:
	if AudioServer.get_driver_name() == "Dummy":
		return null
	if not _bank.has(kind):
		_bank[kind] = _synthesize(kind)
	var voice := AudioStreamPlayer3D.new()
	voice.stream = _bank[kind]
	voice.volume_db = -4.0
	voice.unit_size = 3.0
	voice.max_distance = 26.0
	if kind == &"flight":
		voice.max_distance = 11.0
		voice.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	elif kind == &"release":
		voice.top_level = true
		voice.position = arrow.global_position
	if kind != &"flight":
		voice.finished.connect(voice.queue_free)
	arrow.add_child(voice)
	voice.play()
	return voice


static func _synthesize(kind: StringName) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 22050
	var samples := PackedByteArray()
	samples.resize(2 * int(stream.mix_rate * 0.34))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7641
	var low := 0.0
	var high := 0.0
	for i in samples.size() >> 1:
		var t := float(i) / stream.mix_rate
		var noise := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, noise, 0.12)
		high = lerpf(high, noise, 0.46)
		var wave := 0.0
		match kind:
			&"flight":
				wave = (high - low) * 0.21 + sin(TAU * 1050 * t) * 0.022
			&"release":
				var string := TAU * 128 * t + 2.1 * (1.0 - exp(-125 * t))
				wave = (0.42 * sin(string) + 0.2 * sin(2.06 * string)) * exp(-19 * t)
				wave += 0.54 * (noise - low) * exp(-86 * t)
				wave *= 0.72
			&"wood":
				wave = (0.38 * sin(TAU * 303 * t) + 0.29 * sin(TAU * 731 * t)) * exp(-31 * t)
				wave += 0.59 * noise * exp(-190 * t)
			&"hit":
				wave = (0.61 * sin(TAU * 94 * t) + 0.85 * low) * exp(-30 * t)
				wave += 0.48 * high * exp(-110 * t)
				wave *= 0.78
		wave *= smoothstep(0.0, 0.001, t) * (1.0 - smoothstep(0.33, 0.34, t))
		samples.encode_s16(2 * i, int(32767.0 * clampf(wave, -1.0, 1.0)))
	if kind == &"flight":
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = samples.size() >> 1
	stream.data = samples
	return stream
