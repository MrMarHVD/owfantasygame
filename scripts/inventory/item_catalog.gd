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
	"spawn_knight": {"name": "Spawn knight", "category": "Command", "spawn": &"knight",
		"description": "Aim at clear ground and press the shortcut to place a knight. Reusable."},
	"spawn_skeleton": {"name": "Spawn skeleton", "category": "Command", "spawn": &"skeleton",
		"description": "Aim at clear ground and press the shortcut to place a skeleton warrior. Reusable."},
	"knight_helm": {"name": "Knight’s helm", "category": "Head", "armor_set": "knight", "slot": 24,
		"description": "An open helm with a gilt rim framing the face."},
	"knight_cuirass": {"name": "Knight’s cuirass", "category": "Chest", "armor_set": "knight", "slot": 25,
		"description": "Fluted steel plate over the azure colours of the order."},
	"knight_greaves": {"name": "Knight’s greaves", "category": "Legs", "armor_set": "knight", "slot": 26,
		"description": "Bright steel shaped to the leg and edged in gold."},
	"knight_boots": {"name": "Knight’s sabatons", "category": "Feet", "armor_set": "knight", "slot": 27,
		"description": "Fitted plates protect the toes and ankles."},
	"rust_helm": {"name": "Rusted helm", "category": "Head", "armor_set": "rust", "slot": 24,
		"description": "An ancient iron helm pitted by rust."},
	"rust_cuirass": {"name": "Rusted cuirass", "category": "Chest", "armor_set": "rust", "slot": 25,
		"description": "Overlapping iron scales and remnants of oxblood cloth."},
	"rust_greaves": {"name": "Rusted greaves", "category": "Legs", "armor_set": "rust", "slot": 26,
		"description": "Hammered shin guards scarred by centuries of wear."},
	"rust_boots": {"name": "Rusted boots", "category": "Feet", "armor_set": "rust", "slot": 27,
		"description": "Old iron plates flecked with red rust."},
}

## Known through the spellbook. These never occupy physical pack slots.
const LEARNED: Array[String] = ["brace", "mend", "spark_lance", "rally", "hush", "second_sight"]

const STARTER := {
	"longsword": 1, "axe": 1, "apple": 4, "tonic": 2, "hide": 3,
	"wood": 8, "helm": 1, "cuirass": 1, "greaves": 1, "boots": 1,
	"oatcake": 2, "bandage": 2, "flower": 1, "fireball": 1, "ice_storm": 1,
}
const SHORTCUTS := ["longsword", "axe", "apple", "tonic", "fireball", "ice_storm"]
