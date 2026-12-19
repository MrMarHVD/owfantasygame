# Humanoid walking study

[Watch the local comparison](../screenshots/walk/humanoid-walk.mp4). The first two views show the original and revised walk from the side, first at 1.4 m/s and then at half speed. The front view shows step width and arm clearance. The final pass adds the cape. Headless Godot supplied the animated meshes and garment motion at 60 Hz. Studio lighting and materials were rendered offline.

## Motion references

- [Gait mechanics and knee flexion](https://pmc.ncbi.nlm.nih.gov/articles/PMC2953341/) informed the sequence of knee extension, loading and swing. The original knee stayed bent about 21° through midstance.
- [Moosabhoy and Gard](https://doi.org/10.1016/j.gaitpost.2005.12.004) describe a local minimum in toe clearance near the middle of swing. The revised boot lifts at push-off, passes low, then raises the toe for heel contact.
- A [healthy adult walking study](https://pmc.ncbi.nlm.nih.gov/articles/PMC4004446/) reported a mean step width of 10.9 cm. The rig now places ankle targets 12.4 cm apart, down from 19 cm, with clearance for the boots.

## Results

The shared unarmed walk retains the 1.36 m stride, 60% stance and alternating heel strikes. Constraining leg reach through late swing lets the pelvis descend before the heel lands. The hands swing wide of the tunic and the elbows follow the shoulders with a delay. The separately driven combat poses are unchanged.

| Flat-ground measurement | Original | Revised |
|---|---:|---:|
| Largest vertical hip change over 1/30 cycle, sampled at 1/60 intervals | 77.4 mm | 10.1 mm |
| Knee flexion at midstance | 21.3° | 6.4° |
| Peak knee flexion | 67.4° | 60.1° |
| Lowest boot vertex at 80% of stride | 60.9 mm | 18.2 mm |
| Maximum sole penetration | 17.1 mm | 2.4 mm |

Rebake and check both feet from the project root.

```sh
godot --headless --path . -s res://tools/player/bake_animations.gd
godot --headless --path . -s res://tests/walk_cycle.gd
godot --headless --path . --fixed-fps 60 -s res://tools/clothing/check_clipping.gd -- --scenarios=walk --samples=12
```

The clothing check still reports overlap between the tunic lining and outer cloth at the upper chest. Close views show trouser fabric through the boot shafts on both versions. Slopes, transitions and in-game lighting still need visual review.
