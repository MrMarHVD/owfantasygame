extends PlayerAppearance
## A summoned fighter owns its face before any equipment is attached.
## Fixed sparring partners use their scene path as a stable identity.

func _ready() -> void:
	super._ready()
	var actor := get_parent()
	if actor.get("faction") == &"skeleton":
		return
	var identity: Variant = actor.get("fighter_seed")
	HumanFeatures.for_npc(int(identity) if identity != null else hash(actor.get_path())).fit(self)
