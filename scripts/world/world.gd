extends Node3D
## STUB — owned by the world/terrain workstream. Streams terrain chunks
## around the node in group "player" and emits the signals below.

signal chunk_loaded(coord: Vector2i, chunk_root: Node3D)
signal chunk_unloaded(coord: Vector2i)
