#!/bin/sh
# Regenerates the player model: CC0 MakeHuman base mesh + morphs -> Python generator ->
# Sculta source -> GLB (+ preview render). Run from the project root:
#   sh tools/sculta/player/build.sh
# Then bake in Godot (see scripts/player/README.md).
set -e
SCULTA=${SCULTA:-/Users/havardvd/git/clones/sculta/sculta/target/release/sculta}
if [ "${1:-}" = "--female" ]; then
    python3 -B tools/sculta/player/gen_female.py
    exec "$SCULTA" eval --strict --scene --out assets/models/player/.build/female.glb \
        tools/sculta/player/player_female.sculta
fi
python3 -B tools/sculta/player/gen_player.py
"$SCULTA" eval --no-strict --scene \
    --out assets/models/player/player_male.glb \
    --render /tmp/fw_player_sculta_preview.png --size 768 \
    tools/sculta/player/player_male.sculta | grep -E "^(OK|ERR)"
