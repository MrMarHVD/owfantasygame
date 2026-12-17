class_name ChakraFavour
extends Resource
## How a class favours one chakra. The exact form of favour is not decided, so
## this bundles every candidate form; leave unused fields at their defaults.
## New forms can be added here (or in a subclass) without touching other code.

@export var chakra_id: StringName
## Persistent stat modifiers while the class is held, e.g. +25 % on the
## chakra's spell power stat, or +5 on the chakra stat itself.
@export var modifiers: Array[StatModifier] = []
## Infinite effects applied while the class is held (for favours that need
## tags or periodic behaviour).
@export var effects: Array[EffectDef] = []
## Multiplier on the experience cost of opening this chakra (0.5 = half price).
@export var open_cost_multiplier: float = 1.0
## Extra spell tiers accessible within this chakra beyond the class's cap.
@export var tier_cap_bonus: int = 0
