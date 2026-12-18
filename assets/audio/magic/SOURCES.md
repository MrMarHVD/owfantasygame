All four WAVs are original procedural audio for this project (CC0 1.0).
No recordings or third-party samples are used. The seeded generator produces
24 kHz mono PCM using noise resonators, swept tones and envelopes.

Run `godot --headless --path . -s res://tools/bake_spell_audio.gd` followed by
`godot --headless --path . --import` to regenerate the two Fireball and two Ice Storm
cues. Keep cast accents aligned with spell release times and storm gusts aligned
with damage pulses.
