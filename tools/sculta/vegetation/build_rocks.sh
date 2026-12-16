#!/bin/sh
# Regenerates every rock GLB (and a preview PNG in /tmp) from the .sculta sources.
# Run from anywhere: tools/sculta/vegetation/build_rocks.sh
set -e
SCULTA=${SCULTA:-/Users/havardvd/git/clones/sculta/sculta/target/release/sculta}
HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/../../../assets/models/vegetation"
mkdir -p "$OUT"
for source in "$HERE"/rock_*.sculta; do
	name=$(basename "$source" .sculta)
	"$SCULTA" eval --strict --scene --out "$OUT/$name.glb" --render "/tmp/sculta_$name.png" "$source"
done
