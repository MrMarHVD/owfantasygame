# Magic, class, stat and levelling framework

Backend groundwork for the decisions in [notes/magic-system.md](../notes/magic-system.md) and [notes/classes.md](../notes/classes.md). The [spellbook notes](../notes/magic-system.md) cover all nine playable spells, their controls, costs and tuning.

## Playable spells

`spellbook_pages.gd` groups spell definitions into three rows per ordinary chakra, ordered by the database. Crown is reserved. The demo grants seven learned spells through `ItemCatalog.LEARNED`. Their bindings share the ten-slot belt with Fireball, Ice Storm and items. Learned spells do not use backpack capacity. The current grants bypass a missing class and a closed chakra. Any assigned class cap and the required level still apply.

Single casts supply `hand()` and `launch()` through `SpellDelivery.LEARNED`. The player and Aptynes use `LightningBolt.begin()` after windup and supply the current hand and aim positions every physics tick. Each additional pulse checks access and charges mana again. See `tests/lightning_bolt.gd` for interruption, cost and shock lifetime coverage. The pose, art and sound systems provide matching presentation. See `tests/spellbook.gd`, `tests/tier_one.gd` and `tests/tier_poses.gd` for integration coverage.

The inventory selects a hand. `SpellHands` handles preparation, interruption, release and recovery. `SpellRules.pay` checks access and pays on release. `SpellDelivery` resolves projectile sweeps, ground projection, sight lines and individual targets. `SpellRules.hit` applies the effects defined in `data/spells/` and `data/effects/` through the target sheet. The caster pays once even if multiple bodies are in range. Damage over time and movement modifiers use the same combat and stat paths as direct damage and movement.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/spell_gameplay.gd` for encounter checks. See also `inventory_spells.gd`, `spell_hands.gd`, `spell_delivery.gd`, `spell_wildlife.gd`, `spell_pose.gd` and `fireball_fx.gd`.

## Architecture

Everything hangs off one node, `CharacterSheet` (`scripts/systems/character/`), which works for any humanoid, player or NPC. It creates and wires four child components:

| Component | Folder | Responsibility |
|---|---|---|
| `StatsComponent` | `stats/` | Base values, modifiers grouped by source, cached final values, resource pools (HP, mana), regeneration |
| `EffectsComponent` | `effects/` | Active buffs/debuffs, durations, periodic ticks, stacking, gameplay tags |
| `LevelProgression` | `progression/` | Experience, level from `LevelCurveDef` milestones, spendable XP pool, one chakra slot every N levels |
| `ChakraProgression` | `magic/` | Open chakras (chosen or granted), opening requirements, XP cost through a `ChakraXpPolicy` |

Rules that span components are static services: `SpellAccess` (tier access, spell castability) and `SpellCaster` (pay costs, apply effects scaled by spell power). Both return a `CheckResult` listing every failure reason (`level_too_low`, `tier_not_allowed_by_class`, `chakra_not_open`, ...) so UI and AI can explain or react. Reason codes are constants on the checking class.

All content is `GameDefinition` resources referenced by id and loaded by `GameDatabase` from `res://data/` (recursively; any folder). Logic never hard-codes chakra, class or spell names.

### Stats and modifiers

`StatDef` (`data/stats/`) defines id, default, min/max and optionally `max_stat_id` (makes it a resource pool clamped to another stat, e.g. `hp` ≤ `max_hp`), `starts_full` and `regen_stat_id`. A `StatModifier` (stat, op, value) is aggregated as

`final = (base + Σ ADD_FLAT) × (1 + Σ ADD_PCT) × Π MUL`, or the latest `OVERRIDE`.

Modifiers are added under a source key (`&"class"`, an active effect, an item object) and removed with `remove_modifiers_from_source()`. Resource pools change through base changes (`apply_base_change`, `add_to_base_value`), not modifiers. Core stats: `max_hp`, `hp`, `hp_regen`, `max_mana`, `mana`, `mana_regen`, `move_speed` (multiplier for the controller), `stealth_detection_threshold`, `spell_power`, the seven chakra stats (`stability`, `flow`, `force`, `resonance`, `command`, `insight`, `ascendance`) and a spell power multiplier per chakra (`solar_spell_power`, ...). Default values are placeholders.

### Effects

`EffectDef`: `INSTANT` / `HAS_DURATION` / `INFINITE`; `modifiers` (held while active), `base_changes` (once, or every `period` seconds), stacking (`REFRESH`, `STACK` up to `max_stacks`, `INDEPENDENT`, `IGNORE`), `granted_tags` and `blocked_by_tags`. A `magnitude` (e.g. spell power) and the stack count scale modifiers and base changes. The sheet ticks its effects once per physics frame; there are no per-effect timers.

### Levelling and chakras

`LevelCurveDef` lists total-XP thresholds per level, or uses `base × (level − 1)^exponent`. `data/level_curves/default.tres` is a placeholder formula. Levels never go down. `LevelProgression.levels_per_chakra_slot` (default 10, set via `CharacterSheet.levels_per_chakra_slot`) gives one chakra slot per N levels.

A chakra can be *chosen* when there is a free slot, the level is at least `ChakraDef.min_level`, all `prerequisite_chakras` are open, and the character can pay `open_cost_xp` × the class favour multiplier. *Granted* chakras (class starting chakras, future artifacts) are free, use no slot and are revoked with their source. The seven chakras in `data/chakras/` currently have no prerequisites and a placeholder cost of 100.

**XP policy** (`CharacterSheet.xp_policy`, open design question):

- `SpendablePoolXpPolicy` (default): every XP gain also fills a separate spendable pool; opening a chakra spends from it and level progress is untouched.
- `LevelProgressXpPolicy`: spends XP earned since the current level was reached. It delays the next level but never removes one; a cost larger than one level's worth of XP can never be paid.

Subclass `ChakraXpPolicy` for other rules.

### Tiers, spells and classes

- `SpellTierDef`: `tier_index`, `required_level`.
- `SpellDef`: `chakra_id`, `tier_index`, `element_ids`, `costs` (stat → amount), `target_effects`, `caster_effects`, `blocked_by_tags`, plus targeting, cast time, cooldown and range.
- `CharacterClassDef`: `max_tier_index` (or an explicit `allowed_tier_indices` list), `base_modifiers` (non-magic traits such as more HP or a higher stealth threshold), `passive_effects`, `chakra_favours`, `starting_chakras`, `npc_only`.
- `ChakraFavour` bundles all candidate favour forms: stat `modifiers` (e.g. +25 % on `solar_spell_power`), `effects`, `open_cost_multiplier`, `tier_cap_bonus` (extra tiers within that chakra). Leave unused fields at default.

A tier is accessible if the class allows it (including favour bonus for that chakra) **and** the level is at least `required_level`. A spell is castable if its chakra is open, its tier is accessible, no blocking tag is held (spell or chakra `blocked_by_tags`) and costs can be paid. Spell magnitude is currently `spell_power × <chakra>_spell_power`.

## Adding content (pure data)

Create a resource in the Godot editor (New Resource → pick the type) or as a `.tres`, give it a unique `id`, and save it under `data/`:

| Content | Type | Folder |
|---|---|---|
| Class | `CharacterClassDef` (+ inline `ChakraFavour`/`StatModifier`) | `data/classes/` |
| Spell | `SpellDef` | `data/spells/` |
| Tier | `SpellTierDef` | `data/tiers/` |
| Element | `ElementDef` | `data/elements/` |
| Effect | `EffectDef` | `data/effects/` |
| Stat | `StatDef` | `data/stats/` |
| Level curve | `LevelCurveDef` | `data/level_curves/` |

Effects referenced by saved games must be standalone files with an `id`; inline effects are not restored on load. Set `save_with_character = false` on effects whose owner reapplies them. `tests/fixtures/fixture_factory.gd` shows complete examples built in code.

## Attaching to a character

Add a `CharacterSheet` child node to the character's root and set `initial_class_id` (and optionally `initial_level`). It initializes itself in `_ready()` from `GameDatabase.get_default()`. Find it from other code with `CharacterSheet.find_on(character)`; read `get_stat(&"move_speed")`, listen to `stats.stat_changed`, `progression.leveled_up`, `progression.chakra_slot_earned` and `chakras.chakra_opened`. Save with `to_dict()` / `from_dict()` (JSON-safe). Set `process_ticks = false` if a central ticker calls `tick(delta)`.

## Extension points (undecided design)

- **Element combination:** `ElementDef.affinity_stat_id` and `CharacterSheet.get_element_affinity()` are hooks; `SpellCaster.get_spell_magnitude()` is where affinity and chakra stats would enter the formula.
- **Chakra upgrades** (experience, artifacts): raise chakra stats with modifiers or base values; artifacts add modifiers under their own source.
- **Chakra requirements:** `min_level` and `prerequisite_chakras` per chakra; `ChakraProgression.bonus_slots` for extra slots.
- **Class favour forms:** add fields to `ChakraFavour` (or subclass it) and read them where needed.
- **Sealed/blocked chakras:** `ChakraDef.blocked_by_tags` plus an effect that grants the tag.
- **Mana model:** spells pay arbitrary stat costs, so per-chakra reserves only need new pool stats.
- **Level-based stat growth** remains undecided.

## Tests

`godot --headless --path . -s res://tests/run_tests.gd` runs every `test_*` method in `tests/unit/test_*.gd` and exits non-zero on failure.
