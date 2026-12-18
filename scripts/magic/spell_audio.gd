class_name SpellAudio
extends RefCounted
## Wind-up follows the caster. Impact rings out at the point of contact.

const CAST := {
	&"brace": preload("res://assets/audio/magic/brace_cast.wav"),
	&"mend": preload("res://assets/audio/magic/mend_cast.wav"),
	&"spark_lance": preload("res://assets/audio/magic/spark_lance_cast.wav"),
	&"rally": preload("res://assets/audio/magic/rally_cast.wav"),
	&"hush": preload("res://assets/audio/magic/hush_cast.wav"),
	&"second_sight": preload("res://assets/audio/magic/second_sight_cast.wav"),
	&"fireball": preload("res://assets/audio/magic/fireball_cast.wav"),
	&"ice_storm": preload("res://assets/audio/magic/ice_storm_cast.wav"),
}
const IMPACT := {
	&"brace": preload("res://assets/audio/magic/brace_impact.wav"),
	&"mend": preload("res://assets/audio/magic/mend_impact.wav"),
	&"spark_lance": preload("res://assets/audio/magic/spark_lance_impact.wav"),
	&"rally": preload("res://assets/audio/magic/rally_impact.wav"),
	&"hush": preload("res://assets/audio/magic/hush_impact.wav"),
	&"second_sight": preload("res://assets/audio/magic/second_sight_impact.wav"),
	&"fireball": preload("res://assets/audio/magic/fireball_impact.wav"),
	&"ice_storm": preload("res://assets/audio/magic/ice_storm_impact.wav"),
}


static func cast(player: Node3D, id: StringName) -> void:
	if not CAST.has(id):
		return
	cancel(player)
	var source := _source(player, CAST[id], Vector3.UP * 1.35, 2.5, 20.0)
	source.name = "SpellCast"


## Fade a disrupted charge before the throw. A fresh cast can start immediately.
static func cancel(player: Node3D) -> void:
	var source := player.get_node_or_null("SpellCast") as AudioStreamPlayer3D
	if source:
		source.name = "FadingCast"
		var fade := source.create_tween()
		fade.tween_property(source, "volume_db", -60.0, 0.035)
		fade.tween_callback(source.queue_free)


static func impact(parent: Node, id: StringName, point: Vector3) -> void:
	if IMPACT.has(id):
		_source(parent, IMPACT[id], point, 4.5, 62.0, true)


static func _source(parent: Node, stream: AudioStreamWAV, position: Vector3,
		near: float, distance: float, world_space := false) -> AudioStreamPlayer3D:
	var source := AudioStreamPlayer3D.new()
	source.stream = stream
	source.top_level = world_space
	source.position = position
	source.unit_size = near
	source.max_distance = distance
	source.max_db = -6.0
	parent.add_child(source)
	if AudioServer.get_driver_name() == "Dummy":
		# The dummy mixer uses wall time. Keep sources inspectable for their
		# normal lifetime in game time without starting voices that outlive tests.
		source.create_tween().tween_callback(source.queue_free).set_delay(stream.get_length())
	else:
		source.finished.connect(source.queue_free)
		source.play()
	return source
