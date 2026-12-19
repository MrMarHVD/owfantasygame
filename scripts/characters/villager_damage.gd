extends Combatant
## Receive hostile weapon and spell hits without retaliating.
## The civilian controller only needs the source of danger and the death handoff.

signal attacked(origin: Vector3, source: Node3D)

var _fatal_impulse := Vector3.ZERO
var _fatal_point := Vector3.ZERO


func attach(body: CharacterBody3D) -> void:
	var stats := CharacterSheet.new()
	stats.name = "CharacterSheet"
	body.add_child(stats)
	name = "Combatant"
	faction = body.faction
	weapon_kind = &""
	body.add_child(self)
	setup(stats)
	struck.connect(_on_struck)
	spell_damaged.connect(_alarm)


func can_harm(_target: Combatant) -> bool:
	return false


## Covering their head is a pose. It cannot turn into a weapon block.
func set_guard(_held: bool) -> void:
	pass


func request_parry() -> bool:
	return false


func _on_struck(attacker: Combatant, point: Vector3, direction: Vector3, _kind: StringName, damage: float) -> void:
	if action == &"death":
		_fatal_impulse = direction * clampf(damage * 0.16, 36.0, 72.0)
		_fatal_point = point
	elif damage > 0:
		_alarm(attacker)


func _alarm(attacker: Combatant) -> void:
	if action == &"death":
		return
	var source := attacker.get_parent() as Node3D if is_instance_valid(attacker) else null
	var body := get_parent() as CharacterBody3D
	attacked.emit(source.global_position if source else body.global_position, source)


## A fatal strike resolves its contact after the health change, so hand off
## the pose on the following tick, including deaths from periodic damage.
func advance_victim(delta: float) -> bool:
	if action != &"death":
		if action != &"ready":
			advance(delta)
		return false
	var body := get_parent() as CharacterBody3D
	# Only the longsword combat system supplies a finishing animation.
	var hit = get("last_impact")
	if hit and hit.finish:
		load("res://scripts/combat/longsword_finish.gd").advance(body, delta)
	else:
		body.get_node("Model/AnimationTree").active = false
		var ragdoll := HumanoidRagdoll.new()
		body.add_child(ragdoll)
		ragdoll.start(body.get_node("Model/Skeleton3D"), body.get_real_velocity(), _fatal_impulse, _fatal_point)
		body.get_node("CollisionShape3D").disabled = true
		body.set_physics_process(false)
	return true
