# Red dragon motion study

[Watch the 15-second reel](../../../screenshots/dragon_motion/flight.mp4). The camera follows a straight pass across a studio floor. Blender evaluates the walk, takeoff, flight, landing and idle clips from the exported game model. The player camera, terrain navigation, banked turns, attacks, sound and particle effects are exclusive to the game.

Rebuild from the project root with Blender 5.3 and ffmpeg with libx264 on the search path.

```sh
/Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python-exit-code 1 -P tools/blender/red_dragon_preview/reel.py
```
