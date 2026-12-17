class_name SpellDef
extends GameDefinition
## A spell: belongs to one chakra (its category), one tier, optional elements.
## Casting applies its effects scaled by the caster's spell power.

enum Targeting { SELF, TARGET, AREA, PROJECTILE }

@export var chakra_id: StringName
@export var tier_index: int = 1
@export var element_ids: Array[StringName] = []
## Resource stat id -> amount paid on cast (e.g. `{&"mana": 20.0}`).
@export var costs: Dictionary[StringName, float] = {}
## Effects applied to the target (or to the caster when targeting is SELF).
@export var target_effects: Array[EffectDef] = []
## Effects always applied to the caster.
@export var caster_effects: Array[EffectDef] = []
## Character tags that prevent casting this spell (e.g. `&"state.silenced"`).
@export var blocked_by_tags: Array[StringName] = []

@export_group("Cast (placeholders, not used yet)")
@export var targeting: Targeting = Targeting.TARGET
@export var cast_time: float = 0.0
@export var cooldown: float = 0.0
@export var cast_range: float = 0.0


func get_kind() -> StringName:
	return &"spell"
