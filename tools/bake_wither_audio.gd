extends "res://tools/bake_spell_audio.gd"
## Original CC0 Mass Wither drone. Regenerate with
## godot --headless --path . -s res://tools/bake_wither_audio.gd
## Keep forward looping in the imported WAV resource.

func _initialize() -> void:
	_begin(4.60, 71367)
	# Staggered voices settle into a minor ninth over a throbbing low D.
	for pitch: float in [73.42, 146.83, 155.56, 220.00, 294.72]:
		var phase := rng.randf() * TAU
		var breath := rng.randf() * TAU
		for i in samples.size():
			var t := float(i) / RATE
			var drift := 0.004 * sin(t * 3.1 + breath) + 0.003 * sin(t * 27.0 + breath)
			phase += TAU * pitch * (1.0 + drift) / RATE
			var pressure := 0.72 + 0.20 * cos((t - 1.5) * TAU / .4) + 0.08 * sin(t * PI + breath)
			var vowel := sin(phase) + 0.34 * sin(phase * 3.0 + cos(t * 2.1 + breath))
			vowel += 0.14 * sin(phase * 7.0) + 0.07 * sin(phase * 11.0)
			samples[i] += vowel * pressure * (0.22 if pitch < 150 else 0.095)
	# Each inhalation crests on a 400 ms tick after the 900 ms windup.
	# The first 600 ms of the synthesis are trimmed in the loop below.
	for i in 12:
		var start := i * .4 + .02
		_air(start, 0.98, 0.28, 80, 340, 94, 0.29)
		_air(start, 0.84, 0.41, 1600, 530, 240, 0.17)
		_ring(start + 0.14, 1.8, rng.randf_range(872, 891), 0.032)
	_room()
	# Fold the extra 600 ms of resonator and room history into the tail.
	var overlap := samples.size() - 4 * RATE
	for i in overlap:
		var end := 4 * RATE + i
		samples[end] = lerpf(samples[end], samples[i], smoothstep(0, overlap, i))
	samples = samples.slice(overlap)
	_save("mass_wither", -10, true)
	quit(int(failed))
