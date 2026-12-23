class_name TiamatSaves
extends RefCounted
## A fresh character can just survive DC 27 on a natural twenty. Levels
## grant up to four more points, plus investment in the relevant chakra.


static func passes(sheet: CharacterSheet, attribute: StringName, dc: int, rng: RandomNumberGenerator) -> bool:
	var training := 7 + mini(4, floori((sheet.get_level() - 1) / 4.0))
	return rng.randi_range(1, 20) + training + floori(sheet.get_stat(attribute)) >= dc
