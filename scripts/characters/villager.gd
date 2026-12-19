class_name Villager
extends CharacterBody3D
## A civilian shares the human rig and local patrol checks, but has no combat
## components and never registers as a faction target.

const Appearance := preload("res://scripts/characters/villager_appearance.gd")

@export var appearance_seed := 0

# IdlePatrol uses this seed to vary the route and how long each stop lasts.
var fighter_seed: int:
	get:
		return appearance_seed

var _patrol := preload("res://scripts/characters/idle_patrol.gd").new()

@onready var model: Appearance = $Model
@onready var animator: PlayerAnimator = $Model/AnimationTree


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


func _physics_process(delta: float) -> void:
	var motion := Vector3.ZERO
	var turn := 0.0
	if is_on_floor():
		var forward := model.global_basis.z
		motion = _patrol.motion(self, forward, delta)
		var angle := forward.signed_angle_to(_patrol.facing, Vector3.UP)
		turn = clampf(angle * 4.5, -2.2, 2.2)
		model.rotation.y += turn * delta

	var horizontal := velocity.slide(Vector3.UP)
	var accelerating := motion.length_squared() > horizontal.length_squared()
	horizontal = horizontal.move_toward(motion, (3.0 if accelerating else 4.8) * delta)
	velocity = horizontal + Vector3.UP * velocity.y + get_gravity() * delta
	move_and_slide()
	animator.update_state(delta, get_real_velocity().slide(Vector3.UP).length(), false, not is_on_floor(), turn)
