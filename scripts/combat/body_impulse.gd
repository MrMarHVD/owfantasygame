extends Node
## Victim-owned motion survives the caster's recovery. Integrate one decaying
## shove independently of voluntary movement, including unarmed players.

const DURATION := .32
var _fighter: Combatant
var _body: CharacterBody3D
var _travel: Vector3
var _remaining := 0.0


static func push(body: CharacterBody3D, fighter: Combatant, travel: Vector3) -> void:
	var impulse = body.get_node_or_null(^"ShadowImpulse")
	if not impulse:
		impulse = new()
		impulse.name = "ShadowImpulse"
		impulse._body = body
		impulse._fighter = fighter
		body.add_child(impulse)
	impulse._travel = travel
	impulse._remaining = 1.0


func _physics_process(delta: float) -> void:
	if _fighter.action == &"death" or OcoptonHold.held(_body):
		_finish()
		return
	var before := _remaining
	_remaining = maxf(0.0, before - delta / DURATION)
	var hit := _body.move_and_collide(_travel * (before * before - _remaining * _remaining))
	if hit:
		# Resolve the remaining slide along the floor or a glancing wall.
		# A head-on contact consumes the impulse rather than storing it.
		var normal := hit.get_normal()
		_body.move_and_collide(hit.get_remainder().slide(normal))
		if normal.y < .65:
			_travel = _travel.slide(normal).slide(Vector3.UP)
	if _remaining <= 0.0 or _travel.is_zero_approx():
		_finish()


func _finish() -> void:
	_body.remove_child(self)
	queue_free()
