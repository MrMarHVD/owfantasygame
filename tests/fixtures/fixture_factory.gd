class_name FixtureFactory
extends RefCounted
## Test-only content: placeholder tiers, classes, effects and spells built in
## code on top of the real `res://data/` definitions (stats, chakras).
## None of this is game content.

const SILENCED_TAG: StringName = &"state.silenced"


## Database with real data plus all fixtures.
static func create_database() -> GameDatabase:
	var database := GameDatabase.new()
	database.load_directory(GameDatabase.DEFAULT_DATA_ROOT)
	database.register(create_level_curve())
	for tier_index in range(1, 5):
		if not database.get_spell_tier_by_index(tier_index):
			database.register(create_tier(tier_index, [1, 10, 20, 30][tier_index - 1]))
	for definition in [haste(), poison(), silence(), heal(), fire_damage()]:
		database.register(definition)
	database.register(wizard())
	database.register(warrior())
	database.register(rogue())
	database.register(firebolt())
	database.register(meteor())
	database.register(ward())
	return database


## Initialized sheet (not in the tree; caller must free it or `track()` it).
static func create_sheet(database: GameDatabase, class_id: StringName = &"",
		policy: ChakraXpPolicy = null) -> CharacterSheet:
	var sheet := CharacterSheet.new()
	sheet.initial_class_id = class_id
	sheet.level_curve_id = &"fixture_curve"
	sheet.xp_policy = policy
	sheet.initialize(database)
	return sheet


## Level L requires 100 × (L - 1) total XP; level 10 at 900 XP, 20 at 1900.
static func create_level_curve() -> LevelCurveDef:
	var curve := LevelCurveDef.new()
	curve.id = &"fixture_curve"
	var thresholds := PackedInt64Array()
	for level in range(2, 51):
		thresholds.append(100 * (level - 1))
	curve.thresholds = thresholds
	return curve


static func create_tier(tier_index: int, required_level: int) -> SpellTierDef:
	var tier := SpellTierDef.new()
	tier.id = StringName("fixture_tier_%d" % tier_index)
	tier.tier_index = tier_index
	tier.required_level = required_level
	return tier


static func haste() -> EffectDef:
	var effect := EffectDef.new()
	effect.id = &"fixture_haste"
	effect.duration = 10.0
	effect.modifiers = [StatModifier.create(&"move_speed", StatModifier.Op.ADD_PCT, 0.2)]
	return effect


static func poison() -> EffectDef:
	var effect := EffectDef.new()
	effect.id = &"fixture_poison"
	effect.duration = 5.0
	effect.period = 1.0
	effect.base_changes = [StatModifier.create(&"hp", StatModifier.Op.ADD_FLAT, -3.0)]
	effect.stacking = EffectDef.StackingPolicy.STACK
	effect.max_stacks = 3
	return effect


static func silence() -> EffectDef:
	var effect := EffectDef.new()
	effect.id = &"fixture_silence"
	effect.duration = 3.0
	effect.granted_tags = [SILENCED_TAG]
	return effect


static func heal() -> EffectDef:
	var effect := EffectDef.new()
	effect.id = &"fixture_heal"
	effect.duration_policy = EffectDef.DurationPolicy.INSTANT
	effect.base_changes = [StatModifier.create(&"hp", StatModifier.Op.ADD_FLAT, 30.0)]
	return effect


static func fire_damage() -> EffectDef:
	var effect := EffectDef.new()
	effect.id = &"fixture_fire_damage"
	effect.duration_policy = EffectDef.DurationPolicy.INSTANT
	effect.base_changes = [StatModifier.create(&"hp", StatModifier.Op.ADD_FLAT, -10.0)]
	return effect


## All tiers; less HP, more mana.
static func wizard() -> CharacterClassDef:
	var class_def := CharacterClassDef.new()
	class_def.id = &"fixture_wizard"
	class_def.max_tier_index = 4
	class_def.base_modifiers = [
		StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, -20.0),
		StatModifier.create(&"max_mana", StatModifier.Op.ADD_FLAT, 50.0),
	]
	return class_def


## Tier 1 only (2 within Solar); more HP; favours Solar; starts with Solar open.
static func warrior() -> CharacterClassDef:
	var favour := ChakraFavour.new()
	favour.chakra_id = &"solar"
	favour.modifiers = [StatModifier.create(&"solar_spell_power", StatModifier.Op.ADD_PCT, 0.25)]
	favour.open_cost_multiplier = 0.5
	favour.tier_cap_bonus = 1
	var root_favour := ChakraFavour.new()
	root_favour.chakra_id = &"root"
	root_favour.open_cost_multiplier = 0.5
	var class_def := CharacterClassDef.new()
	class_def.id = &"fixture_warrior"
	class_def.max_tier_index = 1
	class_def.base_modifiers = [StatModifier.create(&"max_hp", StatModifier.Op.ADD_FLAT, 50.0)]
	class_def.chakra_favours = [favour, root_favour]
	class_def.starting_chakras = [&"solar"]
	return class_def


## Tiers up to 2; harder to detect.
static func rogue() -> CharacterClassDef:
	var class_def := CharacterClassDef.new()
	class_def.id = &"fixture_rogue"
	class_def.max_tier_index = 2
	class_def.base_modifiers = [
		StatModifier.create(&"stealth_detection_threshold", StatModifier.Op.ADD_PCT, 0.5),
	]
	return class_def


static func firebolt() -> SpellDef:
	var spell := SpellDef.new()
	spell.id = &"fixture_firebolt"
	spell.chakra_id = &"solar"
	spell.tier_index = 1
	spell.costs = {&"mana": 20.0}
	spell.target_effects = [fire_damage()]
	return spell


static func meteor() -> SpellDef:
	var spell := SpellDef.new()
	spell.id = &"fixture_meteor"
	spell.chakra_id = &"solar"
	spell.tier_index = 3
	spell.costs = {&"mana": 50.0}
	return spell


static func ward() -> SpellDef:
	var spell := SpellDef.new()
	spell.id = &"fixture_ward"
	spell.chakra_id = &"root"
	spell.tier_index = 1
	spell.blocked_by_tags = [SILENCED_TAG]
	return spell
