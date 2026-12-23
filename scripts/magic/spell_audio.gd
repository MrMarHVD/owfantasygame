class_name SpellAudio
extends RefCounted
## Wind-up follows the caster. Impact rings out at the point of contact.

const CAST := {
	&"explosion": preload("res://assets/audio/magic/spark_lance_cast.wav"),
	&"brace": preload("res://assets/audio/magic/brace_cast.wav"),
	&"mend": preload("res://assets/audio/magic/mend_cast.wav"),
	&"spark_lance": preload("res://assets/audio/magic/spark_lance_cast.wav"),
	&"lightning_bolt": preload("res://assets/audio/magic/lightning_bolt_cast.wav"),
	&"rally": preload("res://assets/audio/magic/rally_cast.wav"),
	&"hush": preload("res://assets/audio/magic/hush_cast.wav"),
	&"second_sight": preload("res://assets/audio/magic/second_sight_cast.wav"),
	&"fireball": preload("res://assets/audio/magic/fireball_cast.wav"),
	&"ice_storm": preload("res://assets/audio/magic/ice_storm_cast.wav"),
}
const IMPACT := {
	&"explosion": preload("res://assets/audio/magic/explosion_impact.wav"),
	&"brace": preload("res://assets/audio/magic/brace_impact.wav"),
	&"mend": preload("res://assets/audio/magic/mend_impact.wav"),
	&"spark_lance": preload("res://assets/audio/magic/spark_lance_impact.wav"),
	&"lightning_bolt": preload("res://assets/audio/magic/lightning_bolt_impact.wav"),
	&"rally": preload("res://assets/audio/magic/rally_impact.wav"),
	&"hush": preload("res://assets/audio/magic/hush_impact.wav"),
	&"second_sight": preload("res://assets/audio/magic/second_sight_impact.wav"),
	&"fireball": preload("res://assets/audio/magic/fireball_impact.wav"),
	&"ice_storm": preload("res://assets/audio/magic/ice_storm_impact.wav"),
}
const ARC := preload("res://assets/audio/magic/lightning_bolt_arc.wav")
const DISCHARGE := preload("res://assets/audio/magic/lightning_bolt_release.wav")
static var _rng := RandomNumberGenerator.new()


static func cast(player: Node3D, id: StringName, voice := &"SpellCast") -> void:
	if not CAST.has(id):
		return
	cancel(player, voice)
	var source := _source(player, CAST[id], Vector3.UP * 1.35, 2.5, 20.0)
	source.name = voice


## Fade a disrupted charge before the throw. A fresh cast can start immediately.
static func cancel(player: Node3D, voice := &"SpellCast") -> void:
	var source := player.get_node_or_null(NodePath(voice)) as AudioStreamPlayer3D
	if source:
		source.name = "FadingCast"
		var fade := source.create_tween()
		fade.tween_property(source, "volume_db", -60.0, 0.035)
		fade.tween_callback(source.queue_free)


static func impact(parent: Node, id: StringName, point: Vector3) -> void:
	if IMPACT.has(id):
		var hit := _source(parent, IMPACT[id], point, 4.5, 62.0, true)
		if id == &"explosion":
			hit.pitch_scale = _rng.randf_range(.93, 1.07)
			hit.unit_size = 8.0
			hit.max_distance = 94.0
		elif id == &"lightning_bolt":
			hit.pitch_scale = _rng.randf_range(0.91, 1.14)
			hit.volume_db = _rng.randf_range(-3.0, 0.0)


## One sustained voice per caster. The short return strokes use impact()
## so a listener at the far end hears each connection close by.
static func lightning_start(caster: CharacterBody3D) -> void:
	if caster.has_node("LightningArc"):
		return
	var source := _source(caster, ARC, Vector3.UP * 1.35, 4.0, 42.0)
	source.name = "LightningArc"
	source.pitch_scale = _rng.randf_range(0.96, 1.04)
	source.volume_db = -60.0
	source.create_tween().tween_property(source, "volume_db", 0.0, 0.045)


static func lightning_stop(caster: CharacterBody3D) -> void:
	var source := caster.get_node_or_null("LightningArc") as AudioStreamPlayer3D
	if not source:
		return
	source.name = "FadingArc"
	var fade := source.create_tween()
	fade.tween_property(source, "volume_db", -60.0, 0.055)
	fade.tween_callback(source.queue_free)
	_source(caster, DISCHARGE, source.position, 3.5, 36.0)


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
		if stream.loop_mode == AudioStreamWAV.LOOP_DISABLED:
			source.create_tween().tween_callback(source.queue_free).set_delay(stream.get_length())
	else:
		source.finished.connect(source.queue_free)
		source.play()
	return source
