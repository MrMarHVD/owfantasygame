class_name SpellAccess
extends RefCounted
## Rules for spell tier access and spell castability.
##
## - A tier is accessible when (1) the character's class allows it and (2) the
##   character has reached the tier's required level.
## - A spell is castable when its chakra is open, its tier is accessible, no
##   blocking tag is present and (optionally) the caster can pay its costs.
## Checks return every failing reason, for UI explanations and AI decisions.

const REASON_UNKNOWN_SPELL: StringName = &"unknown_spell"
const REASON_UNKNOWN_TIER: StringName = &"unknown_tier"
const REASON_NO_CLASS: StringName = &"no_class"
const REASON_TIER_NOT_ALLOWED_BY_CLASS: StringName = &"tier_not_allowed_by_class"
const REASON_LEVEL_TOO_LOW: StringName = &"level_too_low"
const REASON_UNKNOWN_CHAKRA: StringName = &"unknown_chakra"
const REASON_CHAKRA_NOT_OPEN: StringName = &"chakra_not_open"
const REASON_BLOCKED_BY_TAG: StringName = &"blocked_by_tag"
const REASON_INSUFFICIENT_RESOURCE: StringName = &"insufficient_resource"


## Can `sheet` access spells of `tier_index`? Pass `chakra_id` so chakra
## favours that raise the tier cap are taken into account.
static func check_tier_access(sheet: CharacterSheet, tier_index: int,
		chakra_id: StringName = &"") -> CheckResult:
	var result := CheckResult.new()
	var tier: SpellTierDef = sheet.database.get_spell_tier_by_index(tier_index)
	if tier == null:
		result.add_reason(REASON_UNKNOWN_TIER, {"tier": tier_index})
		return result
	var character_class: CharacterClassDef = sheet.character_class
	if character_class == null:
		result.add_reason(REASON_NO_CLASS)
	elif not character_class.allows_tier(tier_index, chakra_id):
		result.add_reason(REASON_TIER_NOT_ALLOWED_BY_CLASS, {
			"tier": tier_index,
			"class": character_class.id,
			"class_max_tier": character_class.get_max_tier_index(chakra_id),
		})
	if sheet.get_level() < tier.required_level:
		result.add_reason(REASON_LEVEL_TOO_LOW, {
			"tier": tier_index,
			"required": tier.required_level,
			"current": sheet.get_level(),
		})
	return result


## Can `sheet` cast `spell`? With `include_costs` false only the permanent
## requirements are checked ("does the character know how to cast this?").
static func check_spell(sheet: CharacterSheet, spell: SpellDef,
		include_costs: bool = true) -> CheckResult:
	var result := CheckResult.new()
	if spell == null:
		result.add_reason(REASON_UNKNOWN_SPELL)
		return result
	var chakra: ChakraDef = sheet.database.get_chakra(spell.chakra_id)
	if chakra == null:
		result.add_reason(REASON_UNKNOWN_CHAKRA, {"chakra": spell.chakra_id})
	elif not sheet.chakras.is_open(spell.chakra_id):
		result.add_reason(REASON_CHAKRA_NOT_OPEN, {"chakra": spell.chakra_id})
	result.merge(check_tier_access(sheet, spell.tier_index, spell.chakra_id))

	var blocking_tags: Array[StringName] = spell.blocked_by_tags.duplicate()
	if chakra != null:
		blocking_tags.append_array(chakra.blocked_by_tags)
	for tag in blocking_tags:
		if sheet.tags.has_tag(tag):
			result.add_reason(REASON_BLOCKED_BY_TAG, {"tag": tag})

	if include_costs:
		for stat_id in spell.costs:
			var cost: float = spell.costs[stat_id]
			var available: float = sheet.stats.get_value(stat_id)
			if available < cost:
				result.add_reason(REASON_INSUFFICIENT_RESOURCE, {
					"stat": stat_id,
					"required": cost,
					"available": available,
				})
	return result


## Tier indices (among defined tiers) the character can access right now.
static func get_accessible_tier_indices(sheet: CharacterSheet,
		chakra_id: StringName = &"") -> Array[int]:
	var indices: Array[int] = []
	for definition in sheet.database.get_all(&"spell_tier"):
		var tier: SpellTierDef = definition
		if check_tier_access(sheet, tier.tier_index, chakra_id).is_allowed():
			indices.append(tier.tier_index)
	indices.sort()
	return indices
