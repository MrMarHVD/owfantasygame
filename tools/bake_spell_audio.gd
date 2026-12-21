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
	_ward()
	_healing()
	_lightning()
	_lightning_bolt()
	_call()
	_silence()
	_vision()
	quit(1 if failed else 0)


## Three facets converge and lock. Save the heavier blow for a blocked strike.
func _ward() -> void:
	_begin(0.79, 512)
	for i in 3:
		var t := 0.05 * i
		_air(t, 0.092, 0.003, 2350, 610, 860, 0.72)
		_ring(t, 0.43, [415, 623, 830][i], 0.29)
	_air(0.04, 0.14, 0.10, 120, 775, 320, 0.97)
	_tone(0.14, 0.13, 0.004, 184, 65, 1.1)
	_ring(0.14, 0.59, 208, 0.53)
	_room()
	_save("brace_cast", -9.0)

	_begin(1.05, 591)
	_air(0, 0.19, 0.002, 4100, 490, 1950, 1.6)
	_tone(0.003, 0.124, 0.005, 211, 61, 1.6)
	_air(0.008, 0.52, 0.02, 194, 73, 143, 1.52)
	_ring(0, 0.9, 208, 0.98)
	_ring(0.007, 0.69, 312, 0.79)
	_shards(0.04, 0.25, 12, 0.86)
	_room()
	_save("brace_impact", -6.5)


## Interleaved watery grains build into a sustained sixth. The resolving
## chord is in the impact sample so an interrupted channel never plays it.
func _healing() -> void:
	_begin(1.54, 267)
	_air(0, 1.5, 1.24, 270, 710, 250, 0.41)
	_air(0.2, 1.34, 1.13, 610, 2390, 840, 0.22)
	for i in 28:
		var t := 0.026 + i * 0.046 + rng.randf_range(-0.025, 0.025)
		var hz := rng.randf_range(380, 820) * (1.0 + t * 0.65)
		_tone(t, 0.103, 0.009, hz, hz * 1.65, rng.randf_range(0.05, 0.16))
	for i in 4:
		var t := i * 0.23
		var pitch: float = [294, 392, 494, 588][i]
		_tone(t, 1.54 - t, 1.26 - t, pitch * 0.986, pitch, 0.16)
		_tone(t, 1.5 - t, 1.32 - t, pitch * 2.01, pitch * 2, 0.09)
	_room()
	_save("mend_cast", -10.0)

	_begin(1.72, 280)
	_air(0, 1.38, 0.09, 665, 344, 250, 0.36)
	_air(0, 0.74, 0.08, 2540, 3810, 1200, 0.25)
	for i in 5:
		var hz: float = [294, 392, 494, 588, 784][i]
		_tone(i * 0.044, 1.3, 0.055, hz, hz * 1.004, 0.34 - i * 0.028)
		_ring(i * 0.044, 1.3, hz, 0.30)
	for i in 12:
		var hz: float = [988, 1175, 1568, 1976][rng.randi() % 4]
		var t := rng.randf_range(0.08, 0.98)
		_ring(t, 0.71, hz, 0.23 * (1.05 - t))
	_room()
	_save("mend_impact", -9.0)


## A climbing electric buzz breaks into a close whip crack. Staggered
## return strokes carry through the spatial tail at the actual hit point.
func _lightning() -> void:
	_begin(0.79, 399)
	_crackle(0.02, 0.36, 27, 0.56)
	_air(0, 0.45, 0.39, 340, 2490, 460, 0.76)
	for i in range(1, 7):
		_tone(0, 0.43, 0.39, i * 73, i * 327, 0.58 / i)
	_air(0.4, 0.08, 0.001, 6210, 870, 2730, 1.64)
	_air(0.4, 0.32, 0.015, 635, 108, 380, 1.21)
	_tone(0.4, 0.119, 0.001, 1870, 201, 0.52)
	_save("spark_lance_cast", -11.0)

	_begin(1.02, 790)
	for t in [0.0, 0.034, 0.091, 0.18]:
		_air(t, 0.091, 0.001, 3680, 740, 2300, 1.65 - t * 6.0)
		_air(t, 0.361, 0.009, 385, 100, 330, 1.32 - t * 5.0)
		_tone(t, 0.13, 0.002, 336, 65, 0.88)
	_air(0.021, 0.92, 0.106, 138, 65, 83, 1.37)
	_crackle(0.125, 0.79, 74, 1.08)
	for i in 18:
		var t := rng.randf_range(0.112, 0.54)
		_air(t, 0.15, 0.004, rng.randf_range(700, 2200), 5100, 261, 0.55 * (0.68 - t))
	_room()
	_save("spark_lance_impact", -8.0)


## A gathering field, sustained arc, return stroke at the victim and final
## discharge. Keep the contact shorter than the 250 ms damage period.
func _lightning_bolt() -> void:
	_begin(0.58, 1061)
	_air(0, 0.39, 0.34, 210, 1940, 200, 0.59)
	for harmonic in [1, 2, 3, 5]:
		_tone(0, 0.394, 0.336, 64 * harmonic, 177 * harmonic, 0.44 / harmonic)
	for i in 22:
		var t := 0.35 * sqrt(rng.randf())
		_air(t, 0.014, 0.0003, rng.randf_range(2300, 6900), 810, 1200, 2.3 * t)
	_air(0.35, 0.072, 0.00045, 5100, 870, 2850, 1.8)
	_air(0.35, 0.22, 0.005, 430, 96, 340, 1.24)
	_tone(0.35, 0.131, 0.002, 210, 67, 1.13)
	_save("lightning_bolt_cast", -9.0)

	# Unevenly spaced clusters of hot arcs over a low, unstable buzz.
	# Crossfade the extra lead-in into the end to close the loop.
	_begin(4.35, 1062)
	var phase := 0.0
	for i in samples.size():
		var t := float(i) / RATE
		var surge := sin(20 * t) * 0.55 + sin(43 * t) * 0.26 + sin(6.1 * t) * 0.19
		phase += TAU * (72 + 4 * surge + rng.randf_range(-7, 7)) / RATE
		var hum := sin(phase) + 0.64 * sin(2 * phase) + 0.3 * sin(5 * phase)
		samples[i] = (0.21 + 0.067 * surge) * hum + rng.randf_range(-0.052, 0.052)
	var start := 0.0
	while start < 4.35:
		var gain := rng.randf_range(0.42, 1.0)
		_air(start, 0.254, 0.018, 388, 131, 219, 0.56 * gain)
		_air(start, 0.16, 0.007, 2400, 611, 1350, 0.38 * gain)
		_crackle(start, 0.12, rng.randi_range(9, 21), gain)
		start += rng.randf_range(0.026, 0.112)
	var overlap := samples.size() - 4 * RATE
	for i in overlap:
		var angle := smoothstep(0, overlap, i) * PI * 0.5
		samples[4 * RATE + i] = cos(angle) * samples[4 * RATE + i] + sin(angle) * samples[i]
	samples = samples.slice(overlap)
	_save("lightning_bolt_arc", -12.0, true)

	_begin(0.22, 1063)
	_air(0, 0.063, 0.00025, 4850, 1040, 2730, 1.33)
	_air(0, 0.172, 0.002, 478, 116, 338, 1.0)
	_crackle(0.008, 0.14, 13, 0.91)
	_room()
	_save("lightning_bolt_impact", -12.0)

	_begin(0.51, 1064)
	_air(0, 0.19, 0.002, 2280, 260, 1440, 0.94)
	_tone(0, 0.18, 0.004, 142, 48, 0.83)
	_air(0, 0.46, 0.012, 335, 61, 123, 1.04)
	_crackle(0, 0.36, 31, 0.93)
	_room()
	_save("lightning_bolt_release", -10.0)


## A low horn sounding two open fifths, with a heartbeat underneath.
func _call() -> void:
	_begin(0.64, 660)
	for t in [0, 0.18]:
		_tone(t, 0.19, 0.013, 123, 65, 1.1)
		_air(t, 0.23, 0.025, 220, 86, 84, 0.93)
	_air(0.09, 0.55, 0.4, 260, 1520, 520, 0.57)
	_horn(0.07, 0.57, 147, 0.62)
	_save("rally_cast", -9.5)

	_begin(1.68, 665)
	_air(0, 0.94, 0.035, 340, 110, 180, 1.36)
	_air(0, 0.57, 0.048, 1180, 2900, 1550, 0.39)
	_tone(0.01, 0.39, 0.013, 124, 54, 1.16)
	_horn(0.0, 1.19, 220, 0.78)
	_horn(0.063, 1.46, 146.83, 0.55)
	_horn(0.092, 1.15, 294, 0.32)
	_room()
	_save("rally_impact", -9.0)


## Contracting breath and a sudden vacuum in place of a long release.
func _silence() -> void:
	_begin(0.41, 901)
	_air(0, 0.315, 0.09, 6330, 1960, 2520, 0.68)
	_air(0.015, 0.31, 0.18, 3460, 2440, 760, 0.66)
	_air(0.037, 0.26, 0.21, 2460, 512, 640, 0.72)
	_tone(0, 0.315, 0.255, 792, 198, 0.12)
	_tone(0.27, 0.14, 0.007, 230, 49, 0.85)
	_save("hush_cast", -10.5)

	_begin(0.51, 913)
	_air(0, 0.31, 0.013, 2450, 260, 734, 1.1)
	_air(0.03, 0.4, 0.09, 338, 60, 83, 1.11)
	_tone(0.015, 0.361, 0.04, 148, 51, 1.0)
	_ring(0, 0.24, 559, 0.39)
	_save("hush_impact", -8.5)


## Two detuned glissandi come into focus. Spacious receding pings mark
## the scan, spaced further apart as the wave moves out.
func _vision() -> void:
	_begin(0.66, 1060)
	_air(0, 0.58, 0.455, 1060, 475, 180, 0.62)
	_air(0.064, 0.59, 0.4, 2010, 4200, 1060, 0.25)
	_tone(0, 0.56, 0.455, 291, 528, 0.43)
	_tone(0, 0.56, 0.455, 673, 464, 0.43)
	_tone(0.18, 0.395, 0.28, 742, 1054, 0.23)
	_room()
	_save("second_sight_cast", -11.0)

	_begin(1.86, 1070)
	_air(0, 1.28, 0.074, 465, 93, 165, 0.78)
	_air(0, 0.61, 0.031, 1860, 4900, 1350, 0.48)
	for i in 4:
		var t := i * 0.165 + i * i * 0.048
		var gain := 0.44 * 0.69 ** i
		_ring(t, 0.81, 494, gain)
		_tone(t, 0.83, 0.037, 989, 978, gain * 0.48)
		_air(t, 0.32, 0.04, 1160, 1940, 190, gain)
	_room()
	_save("second_sight_impact", -9.0)


func _ring(start: float, length: float, hz: float, gain: float) -> void:
	_tone(start, length, 0.003, hz, hz * 0.994, gain)
	_tone(start, length * 0.8, 0.002, hz * 2.64, hz * 2.631, gain * 0.42)
	_tone(start, length * 0.53, 0.001, hz * 4.82, hz * 4.81, gain * 0.28)


func _horn(start: float, length: float, hz: float, gain: float) -> void:
	for i in range(1, 8):
		var pitch := hz * i
		var strength := gain / i
		_tone(start, length, 0.15, pitch * 0.994, pitch * 1.003, strength)
		_tone(start, length, 0.19, pitch * 1.008, pitch * 0.999, strength * 0.58)
		_air(start, length, 0.14, pitch, pitch, 18.0, strength * 0.32)


## Diffuse reflections baked into the mono voice, before spatialisation.
func _room() -> void:
	var dry := samples.duplicate()
	for i in 14:
		var delay := roundi(RATE * (0.02 + i * 0.012 + rng.randf_range(0, 0.011)))
		var gain := 0.22 * 0.88 ** i * (1 if i % 2 == 0 else -1)
		for j in range(delay, samples.size()):
			samples[j] += dry[j - delay] * gain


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


func _save(cue: String, peak_db: float, loop := false) -> void:
	var sound := AudioStreamWAV.new()
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	var gain := db_to_linear(peak_db) * 32767.0
	for i in samples.size():
		var fade := 1.0 if loop else smoothstep(0, int(0.05 * RATE), samples.size() - 1 - i)
		bytes.encode_s16(i * 2, roundi(tanh(samples[i]) * fade * gain))
	sound.data = bytes
	if sound.save_to_wav(OUTPUT + cue + ".wav") != OK:
		push_error("Cannot save " + cue)
		failed = true
