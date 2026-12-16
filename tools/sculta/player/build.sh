#!/bin/sh
# Regenerates the player model: Python generator -> Sculta source -> GLB (+ preview render).
# Run from the project root: sh tools/sculta/player/build.sh
set -e
SCULTA=${SCULTA:-/Users/havardvd/git/clones/sculta/sculta/target/release/sculta}
python3 tools/sculta/player/gen_player.py
"$SCULTA" eval --no-strict --scene \
    --out assets/models/player/player_male.glb \
    --render /tmp/fw_player_sculta_preview.png --size 768 \
    tools/sculta/player/player_male.sculta | grep -E "^(OK|ERR)"
