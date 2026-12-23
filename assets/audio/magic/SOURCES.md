The original 20 WAVs are original procedural audio for this project (CC0 1.0).
The seeded generator produces 24 kHz mono PCM using noise resonators, swept
tones, tuned partials and short reflections. It uses no external samples.

Run `godot --headless --path . -s res://tools/bake_spell_audio.gd` followed by
`godot --headless --path . --import` to regenerate and import those 20 cues.

The Sound plugin generated `explosion_impact.wav` for this project. It is a 44.1 kHz mono impact with a low pressure thump and a short rumbling tail. Explosion reuses the Spark Lance wind-up.

Each spell has a cast cue attached to the caster and an impact cue placed
at the contact or release point. Lightning Bolt also uses a four-second
crossfaded loop with forward playback enabled in its WAV import settings,
and a discharge cue when the channel ends.

| Spell | Release | Sound direction |
|---|---:|---|
| Explosion | 480 ms | Percussive crack and low rolling pressure wave |
| Fireball | 360 ms | Cracking embers, air pressure and rolling combustion |
| Ice Storm | 550 ms | Tightening overtones and five gusts aligned with damage pulses |
| Brace | 140 ms | Crystalline clicks lock together, followed by a clang on a blocked blow |
| Mend | 1350 ms | Rising droplets resolve into a chord only when healing completes |
| Spark Lance | 400 ms | Charging buzz and whip crack with electrical return strokes at the target |
| Lightning Bolt | 350 ms | Sharp ignition, sustained crackling hum, short contact snaps and a falling discharge |
| Rally | 500 ms | A double heartbeat and overlapping horn fifths |
| Hush | 280 ms | A breath drawn into a sudden low thump |
| Second Sight | 480 ms | Converging pitches and receding echoes mark the scan |
