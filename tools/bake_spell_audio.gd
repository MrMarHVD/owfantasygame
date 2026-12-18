extends SceneTree
## Synthesize spatial one-shots offline so the first impact never stalls the game.
## Run godot --headless --path . -s res://tools/bake_spell_audio.gd then reimport.

const RATE := 24000
const OUTPUT := "res://assets/audio/magic/"

var samples := PackedFloat32Array()
var rng := RandomNumberGenerator.new()
var failed := false


func _initialize() -> void:
	# Flame catches in the hand, then air rushes out with the throw at 360 ms.
	_begin(0.73, 52)
	_crackle(0.0, 0.33, 18, 0.52)
	_air(0.0, 0.41, 0.35, 95, 385, 110, 0.86)
	_air(0.08, 0.46, 0.28, 590, 1910, 430, 0.36)
	_air(0.34, 0.36, 0.03, 360, 82, 105, 1.6)
	_tone(0.355, 0.23, 0.006, 148, 48, 0.51)
	_save("fireball_cast", -9.0)

	# A sharp crack, pressure wave and rolling combustion with a tail of embers.
	_begin(1.48, 133)
	_air(0.0, 0.085, 0.001, 3300, 530, 1800, 1.45)
	_tone(0.003, 0.097, 0.003, 208, 55, 1.20)
	_tone(0.034, 0.54, 0.043, 76, 35, 0.87)
	_air(0.005, 0.61, 0.013, 340, 70, 145, 1.48)
	_air(0.047, 1.22, 0.14, 122, 79, 63, 1.12)
	_air(0.025, 0.89, 0.081, 1310, 306, 650, 0.61)
	_crackle(0.08, 1.24, 68, 0.68)
	_save("fireball_impact", -5.0)

	# Rising breath, tightening overtones and a snap at the 550 ms release.
	_begin(0.91, 211)
	_air(0.0, 0.59, 0.53, 260, 1450, 160, 0.62)
	_air(0.06, 0.76, 0.49, 1460, 3700, 1050, 0.37)
	_tone(0.0, 0.61, 0.50, 378, 417, 0.14)
	_tone(0.08, 0.55, 0.44, 582, 622, 0.11)
	_shards(0.0, 0.47, 7, 0.45)
	_air(0.54, 0.29, 0.009, 978, 128, 490, 1.08)
	_shards(0.548, 0.05, 4, 0.86)
	_save("ice_storm_cast", -11.0)

	# Five gusts in time with damage pulses. Scatter glass across their fronts.
	_begin(3.38, 410)
	_air(0.0, 3.2, 0.34, 180, 90, 83, 0.89)
	_air(0.0, 0.27, 0.008, 630, 114, 370, 1.55)
	_tone(0.003, 0.28, 0.01, 128, 66, 0.70)
	for pulse in 5:
		var t := pulse * 0.6
		var strength := rng.randf_range(0.72, 1.0)
		_air(t, 0.78, 0.14, 392, 118, 125, strength)
		_air(t, 0.69, 0.055, 4900, 1100, 1100, strength * 0.52)
		_air(t, 0.91, 0.26, rng.randf_range(510, 850), 467, 29, 0.32)
		_shards(t, 0.51, 13, strength)
	_save("ice_storm_impact", -7.0)
	quit(1 if failed else 0)


func _begin(duration: float, seed_value: int) -> void:
	samples.resize(roundi(duration * RATE))
	samples.fill(0.0)
	rng.seed = seed_value


func _crackle(start: float, span: float, count: int, gain: float) -> void:
	for i in count:
		var time := rng.randf() * span
		var pitch := rng.randf_range(1400, 5600)
		_air(start + time, rng.randf_range(0.007, 0.036), 0.00045,
				pitch, pitch * 0.38, 890, gain * (1.0 - time / span))


func _shards(start: float, span: float, count: int, gain: float) -> void:
	for i in count:
		var time := start + span * rng.randf() ** 2
		var pitch := rng.randf_range(940, 2840)
		var strength := gain * rng.randf_range(0.10, 0.34)
		_air(time, 0.046, 0.001, 4200, 1560, 1700, strength)
		_tone(time, rng.randf_range(0.09, 0.29), 0.002, pitch, pitch * 0.995, strength)
		_tone(time, 0.094, 0.001, pitch * 2.71, pitch * 2.69, strength * 0.41)


func _envelope(t: float, attack: float, duration: float) -> float:
	var tail := (t - attack) / (duration - attack)
	return smoothstep(0.0, attack, t) * (1.0 - smoothstep(0.0, 1.0, tail)) ** 3


func _tone(start: float, duration: float, attack: float, hz: float, end_hz: float, gain: float) -> void:
	var offset := roundi(start * RATE)
	var phase := 0.0
	for i in mini(roundi(duration * RATE), samples.size() - offset):
		var t := float(i) / RATE
		phase += TAU * lerpf(hz, end_hz, t / duration) / RATE
		samples[offset + i] += sin(phase) * gain * _envelope(t, attack, duration)


## Swept resonator excited by white noise. The delayed difference removes DC.
func _air(start: float, duration: float, attack: float, hz: float, end_hz: float,
		bandwidth: float, gain: float) -> void:
	var offset := roundi(start * RATE)
	var pole := exp(-PI * bandwidth / RATE)
	var drive := sqrt(1.0 - pole)
	var y1 := 0.0
	var y2 := 0.0
	var x1 := 0.0
	var x2 := 0.0
	for i in mini(roundi(duration * RATE), samples.size() - offset):
		var t := float(i) / RATE
		var angle := TAU * lerpf(hz, end_hz, t / duration) / RATE
		var noise := rng.randf_range(-1, 1)
		var value := drive * (noise - x2) + pole * (2 * cos(angle) * y1 - pole * y2)
		x2 = x1
		x1 = noise
		y2 = y1
		y1 = value
		samples[offset + i] += value * gain * _envelope(t, attack, duration)


func _save(cue: String, peak_db: float) -> void:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	var gain := db_to_linear(peak_db) * 32767.0
	for i in samples.size():
		var fade := smoothstep(0, int(0.05 * RATE), samples.size() - 1 - i)
		bytes.encode_s16(i * 2, roundi(tanh(samples[i]) * fade * gain))
	sound.data = bytes
	if sound.save_to_wav(OUTPUT + cue + ".wav") != OK:
		push_error("Cannot save " + cue)
		failed = true
