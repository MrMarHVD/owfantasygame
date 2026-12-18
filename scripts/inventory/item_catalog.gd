class_name ItemCatalog
extends RefCounted
## Item IDs also identify shortcut bindings and UI artwork.

const ITEMS := {
	"longsword": {"name": "Longsword", "category": "Weapon", "description": "A two-handed blade for sweeping cuts and thrusts."},
	"axe": {"name": "Felling axe", "category": "Tool", "description": "A broad edge for cutting through timber."},
	"apple": {"name": "Wild apple", "category": "Food", "description": "Eat to restore 100 health.", "max": 10, "pool": &"hp", "amount": 100},
	"tonic": {"name": "Herbal tonic", "category": "Drink", "description": "Drink to restore 250 stamina.", "max": 5, "pool": &"stamina", "amount": 250},
	"hide": {"name": "Tanned hide", "category": "Material", "description": "Supple leather for crafting.", "max": 20},
	"wood": {"name": "Timber", "category": "Material", "description": "Split timber gathered from a fallen tree.", "max": 20},
	"helm": {"name": "Iron helm", "category": "Head", "description": "An open-faced helm with a padded lining.", "slot": 24},
	"cuirass": {"name": "Leather cuirass", "category": "Chest", "description": "Hardened leather plates bound with steel.", "slot": 25},
	"greaves": {"name": "Iron greaves", "category": "Legs", "description": "Curved plates secured by leather straps.", "slot": 26},
	"boots": {"name": "Trail boots", "category": "Feet", "description": "Stout leather boots with reinforced toes.", "slot": 27},
	"oatcake": {"name": "Honey oatcake", "category": "Food", "description": "Rolled oats baked with wild honey. Restores 100 stamina.", "max": 10, "pool": &"stamina", "amount": 100},
	"bandage": {"name": "Linen bandage", "category": "Medicine", "description": "A roll of clean linen. Use to restore 250 health.", "max": 5, "pool": &"hp", "amount": 250},
	"flower": {"name": "Wildflower", "category": "Material", "description": "A small bunch of meadow blooms. Press G beside a patch to gather more.", "max": 20},
	"fireball": {"name": "Fireball", "category": "Spell", "default_left": true,
		"description": "Hurl an explosive orb that sets nearby enemies ablaze for 4 seconds."},
	"ice_storm": {"name": "Ice Storm", "category": "Spell", "default_left": false,
		"description": "Cast up to 12 m away. Each hit slows movement and stamina recovery."},
	"brace": {"name": "Brace", "category": "Spell", "default_left": true,
		"description": "Ward the next blow. Cast just before impact to deflect it."},
	"mend": {"name": "Mend", "category": "Spell", "default_left": true,
		"description": "Channel healing light to restore health. Taking damage breaks the channel."},
	"spark_lance": {"name": "Spark Lance", "category": "Spell", "default_left": false,
		"description": "Pierce enemies in a line with a bolt of lightning up to 28 m long."},
	"rally": {"name": "Rally", "category": "Spell", "default_left": true,
		"description": "Bolster stamina and resist stagger for yourself and nearby allies."},
	"hush": {"name": "Hush", "category": "Spell", "default_left": false,
		"description": "Interrupt a foe and silence their spells for 4 seconds."},
	"second_sight": {"name": "Second Sight", "category": "Spell", "default_left": true,
		"description": "Reveal nearby creatures and their tracks through the undergrowth."},
}

## Known through the spellbook. These never occupy physical pack slots.
const LEARNED: Array[String] = ["brace", "mend", "spark_lance", "rally", "hush", "second_sight"]

const STARTER := {
	"longsword": 1, "axe": 1, "apple": 4, "tonic": 2, "hide": 3,
	"wood": 8, "helm": 1, "cuirass": 1, "greaves": 1, "boots": 1,
	"oatcake": 2, "bandage": 2, "flower": 1, "fireball": 1, "ice_storm": 1,
}
const SHORTCUTS := ["longsword", "axe", "apple", "tonic", "fireball", "ice_storm"]
