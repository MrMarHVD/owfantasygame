class_name ItemCatalog
extends RefCounted
## Item IDs also identify shortcut bindings and UI artwork.

## The battle system keeps the original identifiers. Display names can change
## without changing saved faction relationships or combat targeting.
const SPAWN_FACTIONS := {
	&"knight": &"knight", &"knight_archer": &"knight", &"soldier": &"knight",
	&"skeleton": &"skeleton", &"skeleton_archer": &"skeleton",
	&"mage": &"skeleton", &"aptyne": &"skeleton", &"dragon": &"dragon",
}

const ITEMS := {
	"longsword": {"name": "Longsword", "category": "Weapon", "description": "A two-handed blade for sweeping cuts and thrusts."},
	"shortsword": {"name": "Shortsword & shield", "category": "Weapon",
		"description": "Fast cuts and thrusts behind a heater shield. Hold guard to block incoming arrows."},
	"battleaxe": {"name": "Battleaxe", "category": "Weapon",
		"description": "A heavy two-handed axe. Commit to broad swings to break through a guard."},
	"bow": {"name": "Bow & arrows", "category": "Weapon",
		"description": "Hold attack to draw and release to shoot. Guard cancels the shot. Includes a quiver."},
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
	"oreic_keys": {"name": "Oreic key ring", "category": "Key",
		"description": "Each pair opens the two cells of its own den. Press G beside the lock."},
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
		"description": "Summon a knight with a longsword, battleaxe or shortsword and shield."},
	"spawn_skeleton": {"name": "Spawn skeleton", "category": "Command", "spawn": &"skeleton",
		"description": "Summon a skeleton of Oreum with a longsword, battleaxe or shortsword and shield."},
	"spawn_mage": {"name": "Spawn mage", "category": "Command", "spawn": &"mage",
		"description": "Summon a skeletal mage who casts Fireball in support of Oreum."},
	"spawn_knight_archer": {"name": "Knight archer", "category": "Command", "spawn": &"knight_archer",
		"description": "Summon an archer to support the knights. Give them a clear line of fire."},
	"spawn_skeleton_archer": {"name": "Skeleton archer", "category": "Command", "spawn": &"skeleton_archer",
		"description": "Summon a skeleton archer to support Oreum from a distance."},
	"spawn_soldier": {"name": "Spawn soldier", "category": "Command", "spawn": &"soldier",
		"description": "Summon an armoured soldier with a shortsword and shield to support the knights."},
	"spawn_aptyne": {"name": "Spawn Aptyne", "category": "Command", "spawn": &"aptyne",
		"description": "Summon an Aptyne of Oreum to drain life and cast Fireball, Ice Storm and Spark Lance."},
	"spawn_dragon": {"name": "Red Dragon", "category": "Command", "spawn": &"dragon",
		"description": "Call a fire-breathing dragon. Aim over open ground to summon it on foot, or look up to summon it in flight."},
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
	"mage_hood": {"name": "Mage’s hood", "category": "Head", "armor_set": "mage", "slot": 24,
		"description": "A worn charcoal hood with a frayed, pointed brim."},
	"mage_robes": {"name": "Mage’s robes", "category": "Chest", "armor_set": "mage", "slot": 25,
		"description": "Layered charcoal cloth with torn bell sleeves and a knotted rope belt."},
	"mage_skirt": {"name": "Mage’s skirt", "category": "Legs", "armor_set": "mage", "slot": 26,
		"description": "Faded gold thread traces a celestial chart down the split skirt."},
	"mage_boots": {"name": "Mage’s boots", "category": "Feet", "armor_set": "mage", "slot": 27,
		"description": "Soft boots wrapped in dark cloth."},
	"soldier_helm": {"name": "Soldier’s helm", "category": "Head", "armor_set": "soldier", "slot": 24,
		"description": "A crested silver helm with a nasal guard and hanging mail."},
	"soldier_cuirass": {"name": "Soldier’s cuirass", "category": "Chest", "armor_set": "soldier", "slot": 25,
		"description": "Gilt-edged plate with a raised diamond over a quilted gambeson."},
	"soldier_greaves": {"name": "Soldier’s greaves", "category": "Legs", "armor_set": "soldier", "slot": 26,
		"description": "Pointed silver greaves, a leather belt and an embroidered sash."},
	"soldier_boots": {"name": "Soldier’s boots", "category": "Feet", "armor_set": "soldier", "slot": 27,
		"description": "Laced brown marching boots with reinforced soles."},
}

## Known through the spellbook. These never occupy physical pack slots.
const LEARNED: Array[String] = ["brace", "mend", "spark_lance", "rally", "hush", "second_sight"]

const STARTER := {
	"longsword": 1, "axe": 1, "apple": 4, "tonic": 2, "hide": 3,
	"wood": 8, "helm": 1, "cuirass": 1, "greaves": 1, "boots": 1,
	"oatcake": 2, "bandage": 2, "flower": 1, "fireball": 1, "ice_storm": 1,
	"shortsword": 1, "battleaxe": 1, "bow": 1,
}
const SHORTCUTS := ["longsword", "axe", "apple", "tonic", "fireball", "ice_storm"]


static func faction_name(faction: StringName) -> String:
	return "Oreum" if faction == &"skeleton" else String(faction).capitalize()
