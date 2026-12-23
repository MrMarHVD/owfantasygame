class_name Villager
extends CharacterBody3D
## An unarmed civilian allied with the knights.

const Fear := preload("res://scripts/characters/villager_fear.gd")
const Appearance := preload("res://scripts/characters/villager_appearance.gd")

@export var appearance_seed := 0

var faction: StringName = ItemCatalog.SPAWN_FACTIONS[&"villager"]
var current_height: float:
	get:
		return _collider.position.y * 2.0

# Allies check for a shared target when deciding whether to flank.
var target: CharacterBody3D:
	get:
		return null

# IdlePatrol uses this seed to vary the route and how long each stop lasts.
var fighter_seed: int:
	get:
		return appearance_seed

var combatant := preload("res://scripts/characters/villager_damage.gd").new()
var fear := Fear.new()
var _patrol := preload("res://scripts/characters/idle_patrol.gd").new()

@onready var _fighter_grid := FighterGrid.new(self)
@onready var _collider: CollisionShape3D = $CollisionShape3D
@onready var model: Appearance = $Model
@onready var animator: PlayerAnimator = $Model/AnimationTree
@onready var _pose := preload("res://scripts/characters/villager_cower.gd").new(model.skeleton)


func _ready() -> void:
	HumanFeatures.for_npc(appearance_seed).fit(model)
	model.dress_for_work()
	var bag := PlayerInventory.new()
	bag.add("villager_tunic")
	bag.toggle_armour(0)
	set_meta(&"inventory", bag)
	ArmorLoadout.watch(model, bag)

	animator.setup($Model/AnimationPlayer)
	animator.advance(float(hash([appearance_seed, &"idle"]) % 300) / 100.0)
	_patrol.setup(self)
	fear.setup(self)
	# Route sweeps keep the standing capsule so we can always get back up.
	# Only the live hitbox follows this villager into a crouch.
	_collider.shape = _collider.shape.duplicate()
	combatant.attach(self)
	add_to_group(FighterGrid.GROUP)
	combatant.attacked.connect(_flee)


func _notification(what: int) -> void:
	if (what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED or what == NOTIFICATION_TRANSFORM_CHANGED) and _fighter_grid:
		_fighter_grid.update()


func _flee(origin: Vector3, source: Node3D) -> void:
	_patrol.interrupt()
	fear.alarm(origin, source)


func _physics_process(delta: float) -> void:
	if combatant.advance_victim(delta):
		_pose.cancel()
		return
	var enemy := fear.observe(delta)
	if enemy:
		_flee(enemy.global_position, enemy)
	var motion := Vector3.ZERO
	var turn := 0.0
	var alarmed := fear.state != Fear.State.CALM
	if is_on_floor():
		var forward := model.global_basis.z
		var heading: Vector3
		var turn_speed := 2.2
		if alarmed:
			motion = fear.motion(forward, delta)
			heading = fear.facing
			turn_speed = 7.0
		else:
			motion = _patrol.motion(self, forward, delta)
			heading = _patrol.facing
		var angle := forward.signed_angle_to(heading, Vector3.UP)
		turn = clampf(angle * (8.0 if alarmed else 4.5), -turn_speed, turn_speed)
		model.rotation.y += turn * delta

	motion *= clampf(combatant.sheet.get_stat(&"move_speed"), 0.0, 1.0)
	var horizontal := velocity.slide(Vector3.UP)
	var acceleration := 3.0 if motion.length_squared() > horizontal.length_squared() else 4.8
	horizontal = horizontal.move_toward(motion, (Fear.BRAKE if alarmed else acceleration) * delta)
	velocity = horizontal + Vector3.UP * velocity.y + get_gravity() * delta
	move_and_slide()
	var crouched := fear.state in [Fear.State.SNEAK, Fear.State.COWER]
	animator.update_state(delta, get_real_velocity().slide(Vector3.UP).length(), crouched, not is_on_floor(), turn)
	_pose.update(delta, fear.state == Fear.State.COWER and is_on_floor())
	var capsule := _collider.shape as CapsuleShape3D
	var height := move_toward(capsule.height, 1.24 if crouched else 1.8, 2.4 * delta)
	if capsule.height != height:
		capsule.height = height
		_collider.position.y = height * .5
