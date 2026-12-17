#!/bin/sh
# Regenerates one garment end to end. Run from the project root:
#   sh tools/clothing/build.sh <garment id>      (e.g. leather_tunic, wool_cape)
# 1. tools/sculta/clothing/<id>/gen_<id>.py: Python generator (fitted to the MakeHuman
#    body; may run Blender headless for cloth draping) -> build/*.obj, <id>.sculta,
#    build/attributes.json, build/rig.json; then Sculta -> build/<id>.glb.
# 2. tools/clothing/bake_garment.gd: weights, materials, LODs -> assets/models/clothing/<id>/.
# Needs the baked player body (tools/player/bake_player.gd) for weight transfer.
set -e
ID=${1:?usage: sh tools/clothing/build.sh <garment id>}
python3 "tools/sculta/clothing/$ID/gen_$ID.py"
perl -e 'alarm 600; exec @ARGV' godot --headless --path . --script res://tools/clothing/bake_garment.gd -- --garment="$ID" 2>&1 \
    | grep -E "triangles|saved|ERROR|WARNING|body reference" || true
