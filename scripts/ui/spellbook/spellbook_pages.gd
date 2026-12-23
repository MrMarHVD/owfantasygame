extends RefCounted
## A snapshot of the spell catalogue for one character. Empty tiers still have
## a place in the book. Temporary combat conditions never change a binding.

const LABELS := ["Tier I", "Tier II", "Tier III"]


static func build(sheet: CharacterSheet, bag: PlayerInventory) -> Array:
	var pages := []
	var spells := sheet.database.get_all(&"spell")
	spells.sort_custom(func(a: SpellDef, b: SpellDef) -> bool:
		return a.get_display_name().naturalnocasecmp_to(b.get_display_name()) < 0)
	for chakra in sheet.database.get_all_chakras():
		# Crown is reserved for special encounters and grants.
		if chakra.id == &"crown":
			continue
		var tiers := []
		for i in LABELS.size():
			var entries := []
			var status := _tier_error(sheet, chakra.id, i + 1)
			if status.is_empty():
				status = "Unlocked"
			for spell: SpellDef in spells:
				if spell.chakra_id != chakra.id or spell.tier_index != i + 1:
					continue
				var reason := binding_error(sheet, bag, spell)
				entries.append({"id": String(spell.id), "name": spell.get_display_name(),
					"description": spell.description, "tier": LABELS[i],
					"mana": int(spell.costs.get(&"mana", 0)),
					"cast_time": spell.cast_time, "cooldown": spell.cooldown,
					"available": reason.is_empty(), "reason": reason})
				if reason.is_empty() and SpellRules.granted(spell.id):
					status = "Starter spells" if spell.id in SpellRules.STARTERS else "Learned"
			tiers.append({"label": LABELS[i], "status": status, "spells": entries})
		pages.append({"id": chakra.id, "name": chakra.get_display_name(),
			"category": String(chakra.magic_category).capitalize(), "tiers": tiers})
	return pages


static func first_available(pages: Array) -> int:
	# Keep the first page on the original attack spells when available.
	for i in pages.size():
		if pages[i].id == &"solar":
			for entry in pages[i].tiers[0].spells:
				if entry.available:
					return i
	for i in pages.size():
		for tier in pages[i].tiers:
			for entry in tier.spells:
				if entry.available:
					return i
	return 0


static func binding_error(sheet: CharacterSheet, bag: PlayerInventory, spell: SpellDef) -> String:
	if not spell or bag.quantity(spell.id) == 0:
		return "Spell unavailable"
	return _tier_error(sheet, spell.chakra_id, spell.tier_index, SpellRules.granted(spell.id))


static func _tier_error(sheet: CharacterSheet, chakra: StringName, tier: int, starter := false) -> String:
	var access := sheet.check_tier_access(tier, chakra)
	if access.has_reason(SpellAccess.REASON_UNKNOWN_TIER):
		# The book reserves three rows even before all tiers have data.
		if sheet.character_class and not sheet.character_class.allows_tier(tier, chakra):
			return "Class restricted"
		return "Uncharted"
	if access.has_reason(SpellAccess.REASON_TIER_NOT_ALLOWED_BY_CLASS):
		return "Class restricted"
	if access.has_reason(SpellAccess.REASON_LEVEL_TOO_LOW):
		return "Level %d required" % sheet.database.get_spell_tier_by_index(tier).required_level
	# The playable demo grants access without spending progression points.
	if not starter:
		if not sheet.chakras.is_open(chakra):
			return "Chakra closed"
		if access.has_reason(SpellAccess.REASON_NO_CLASS):
			return "Class required"
	return ""
