# Magic system — designer decisions

## Spellbook and Tier I · 2026-12-18

**Crown is reserved for special cases.** Its progression data remains available, outside the six ordinary tabs. Each tab has three tiers. Only Tier I has playable definitions. The classless demo grants the eight learned spells below. The two older Solar spells still come from reusable pack items. Grants bypass the need for a class or an open chakra, while a class that is present still imposes its tier cap, including favours. Level requirements apply. Casting also checks mana, cooldown and silence.

Press **B** or click **Spellbook** in the pack. Choose a tab and spell, then click one of the ten belt slots or press **1–9** or **0**. Arrows left and right change tabs, up and down change spells. A violet frame with gold side gems marks a spell binding. Moving a spell onto an item replaces its shortcut and keeps the item. An item cannot replace a spell until you right-click its slot in the book or press Delete on the selected spell. In the pack, press Delete over the belt slot. Clearing a shortcut leaves hand assignments intact.

During play, the number key toggles the default hand. In the inventory, left click or **J** assigns the left hand, right click or **K** assigns the right. The matching mouse button casts. Opening a menu cancels pending clicks and pauses the game. Single casts cost mana on release. For Lightning Bolt, hold the mouse button to keep casting. Each pulse costs mana and the cooldown starts when the channel ends.

| Chakra | Learned spell | Default hand | Mana | Cast / cooldown | Effect |
|---|---|---|---:|---|---|
| Root | Brace | Left | 12 | 0.14 / 2 s | Ward the next physical blow for 0.9 s. Deflect completely in the first 0.25 s. Otherwise prevent stagger and absorb 70% of damage. |
| Sacral | Mend | Left | 22 | 1.35 / 3 s | Restore 300 base HP. Taking damage breaks the channel. Full health prevents payment. |
| Solar | Explosion | Left | 32 | 0.48 / 1.6 s | Travel at 25 m/s for up to 38 m. Deal up to 360 damage on contact. Damage and knockback fall off across a 3.4 m radius. |
| Solar | Lightning Bolt | Right | 6 per pulse | 0.35 / 1.25 s | Strike the first target within 24 m for 50 base shock damage every 0.25 s. Each hit refreshes two seconds of reduced mana and stamina recovery. Cover blocks the bolt. |
| Solar | Spark Lance | Right | 24 | 0.4 / 1 s | Pierce targets in a 28 m line for 300 base damage each. Stops at solid cover. |
| Heart | Rally | Left | 26 | 0.5 / 10 s | Restore 180 stamina to the caster and visible allies within 8 m. Add 50% stamina regeneration and resist light stagger for 6 s. Allies use the `player_allies` group. |
| Throat | Hush | Right | 18 | 0.28 / 4 s | Interrupt an aimed foe within 16 m and silence spells for 4 s. |
| Brow | Second Sight | Left | 18 | 0.48 / 10 s | Reveal nearby creatures within 24 m for 8 s. Tracks show the previous 5 s of movement observed while held or active. Solid cover blocks detection. |

### Ideas only for later tiers

| Chakra | Tier II | Tier III |
|---|---|---|
| Root | Stone Refuge raises waist-high cover. | Bastion stores blows in a dome and releases a shockwave. |
| Sacral | Second Wind trades mana for stamina and clears exhaustion. | Rebirth plants a seed that restores the caster there after a lethal hit. |
| Solar | Thunderhead marks a target for delayed chain lightning. | Falling Sun steers a descending fire orb until detonation. |
| Heart | Spirit Hound summons a flanking companion. | Shared Pulse shares healing across linked allies. |
| Throat | Compel draws a foe out of formation. | Stillness holds a crowd until damage breaks the command. |
| Brow | Afterimage leaves a decoy repeating the previous attack. | False Horizon makes the caster appear several metres away. |

## Starter attack spells · 2026-12-18

The first two playable spells supersede the framework-only status of 2026-12-17. They are reusable starter items pending progression design. Both use the solar chakra at tier 1. Equipping either grants temporary access without changing the character's class or opening a chakra. Silence, resource and level restrictions still apply.

Press **5** for Fireball in the left hand and **6** for Ice Storm in the right. In **I**, left click or **J** toggles the selected spell in the left hand and right click or **K** toggles the right. Close the pack and use the matching mouse button to cast. Aim at the reticle or use middle click to lock on during encounters. **E** or **1** returns to the sword. Both hands can carry the same spell and share its cooldown. Only one cast runs at a time.

| Spell | Mana | Cast / cooldown | Reach | Base effect |
|---|---:|---|---|---|
| Fireball | 20 | 0.36 / 0.7 s | 38 m at 20 m/s, 2.2 m blast radius | 200 impact damage and 35 every 0.5 s for 4 s |
| Ice Storm | 35 | 0.55 / 2.5 s | Centre within 12 m of the caster's feet, 3.6 m radius | Five 65-damage pulses over 3 s. Movement falls to 50% and stamina regeneration to 35% for 2.5 s after a hit. |

The initial storm reach of 26 m from the hand was too long. Measure the final centre in three dimensions, including on slopes and drops. This limit applies to free aim and lock-on. The outer edge can still catch someone beyond the target range. Terrain and solid obstacles can stop casts and shield targets. The initial hit excludes the caster. Repeated applications refresh the status duration. Burning can finish an encounter.

The player starts with 100 mana and recovers 8 per second. Charges and cooldowns begin on release.

## Impacts and terrain

Open **B → Solar**, select **Explosion** and assign a number. Close the book, press that number to equip it and use the left mouse button to cast. On Crown Isle, press **F3** and aim at the sand or inner wall. Creatures behind cover are protected on the strike that breaks the wall. A later shot through the opening can reach them.

A ground hit cuts a bowl about 1.12 m deep at the centre. A high impact reaches less ground. Overlapping cuts keep the lowest surface at each point. Distant terrain in Journey and Wilds uses the original coarse mesh. Terrain edits last for the session. Streamed Journey and Wilds terrain retains cuts across chunk reloads. Rebuilding a cave or crypt restores its bedrock, and Alpine rock cuts reset when their region unloads.

Fireball leaves seven seconds of ground fire and preserves the struck surface. Red dragon breath leaves five. A creature in contact takes 35 damage every half second after a short grace period. Leaving the flames stops contact damage. The four-second burn from a direct hit runs independently and takes precedence over contact damage. Faction rules and cover apply. An unowned fire affects everyone.

Equip Ice Storm with **6** and aim at the burning ground to put out the fire. Each pulse can extinguish fires within reach. Ice shards lodge in the struck surface, remain for five seconds after the storm and melt over 2.5 seconds. They do not block movement. Removing their support also clears them.

In Highroad or Town, aim at a wall away from the doorway. Check the breach from both sides and try walking through it. Damage to the same support only counts once. A house starts falling after losing 48% of its sampled ground-storey wall supports. Loose debris fades within six seconds. The low rubble remains and the map keeps the original street plan.

### Triggering an impact from another system

Call [WorldImpact](../scripts/world/world_impact.gd) during a physics tick with a scene node and world coordinates. Resolve direct damage first so walls still provide cover. A trigger that runs in a physics overlap signal should defer the call until the physics server finishes its queries.

```gdscript
WorldImpact.explode(self, point)                        # Physical blast
WorldImpact.explode(self, point, 4.0, true, attacker)   # Add fire
WorldImpact.ignite(self, ground_point, 2.5, 7.0)       # Fire only
WorldImpact.extinguish(self, ground_point, 3.6)
```

For a surface impact, also pass the hit normal and collider to `explode`. A ground provider in the `blast_terrain` group implements `excavate(point, radius)` and can supply `blast_material(point)`. Water providers in `blast_water` supply `blast_water_level(point)` in world metres. Static props with a mesh and static body use shared mesh and collision cutting. Set `blast_material` metadata on the mesh to choose a debris profile. The cut samples the struck surface for the fragment colour.

For batched geometry, register the owner in `blast_structure` with `blast(point, radius, normal) -> bool` or in `blast_forest` with `blast(point, radius) -> bool`. Return true if the blast removed material. Set `last_blast_material` and optionally `last_blast_tint` for the pressure flash and dust. Mark specialised geometry with the `blast_managed` group to exclude it from generic prop cutting. All positions and radii are in world metres.

## Decided (2026-12-16)

- Magic is chakra-based. All humanoid characters have a fixed number of chakras (in-game name may differ; the concept is chakra-like energy centres).
- Each chakra is associated with a different aspect or kind of magic.
- Each chakra has its own stat.
- Chakras can be upgraded (experience, artifacts or other means), which enhances the magic associated with that chakra.
- ~~Elements are part of the system~~ → superseded below: elements dropped for now.

## Plan (decided 2026-12-16)

- Each chakra governs one type of magic. Adopted chakra → magic type mapping:

| Chakra | Stat | Magic type | Passive |
|---|---|---|---|
| Root | Stability | wards, armour, knockback resistance | max HP |
| Sacral | Flow | healing, regeneration, transmutation | HP/mana regen |
| Solar | Force | projectiles, damage (attack magic) | spell damage |
| Heart | Resonance | buffs, allies, summons | buff duration |
| Throat | Command | control, debuffs, shouts | debuff potency |
| Brow | Insight | perception, illusion, detection, divination | max mana, crit |
| Crown | Ascendance | endgame; amplifies/combines the others | raises caps |

- Each chakra has its own stat; upgrading it (experience, artifacts, other means) strengthens its magic type.
- ~~Elements are dropped for now~~ → superseded 2026-12-17: elements return as a separate aspect, not tied to chakras.
- **Progression must be logical:** the order in which magic types become available must make sense (e.g. never advanced divination before any attack spell). Basic attack magic must be reachable early; advanced/"refined" types (control, perception/divination, Crown) come later. The exact unlock/gating rules still need designing — note that a strict bottom-up order would put attack (Solar) third, after wards and healing.

## Fixed design (decided 2026-12-17)

- **Chakras = magic categories.** Each chakra represents a general category of magic (mapping in the Plan table above).
- **Elements are back, as a separate aspect** of magic, independent of chakras (supersedes "elements dropped for now"). How elements combine with chakra categories is still to be designed.
- **Classes** determine magical potential. Classes differ in which spell tiers they can ever access (e.g. wizard: all tiers; warrior: only the lower tiers).
- **Spell tiers:** spells are organised into tiers.
- **Levelling:** experience-based; reaching XP milestones levels the character up.
- **Chakra unlocks:** every 10th level grants access to a new chakra. The chakras you have access to determine which kinds (categories) of magic you can use.
- **Tier access requires both:** (1) the character's class allows that tier, and (2) the character has reached the level required for that tier.
- **Choosing chakras:** when a character meets the requirements to open a chakra, the player chooses which chakra to open, and opening it costs a certain amount of experience (decided 2026-12-17). Open: whether spent XP lowers level progress or comes from a separate spendable pool; exact requirements per chakra (level milestone, prerequisite chakras).
- **Class chakra favour:** some classes favour specific chakras, e.g. bonuses to spells of that chakra's category; the exact form of the favour is not yet determined (decided 2026-12-17). Candidate forms: spell power/cost bonuses, faster chakra training, cheaper XP cost to open, higher tier access within that chakra.
- **Classes fixed for now (2026-12-17):** Wizard, Cleric, Warrior, Rogue. Working definitions (proposals; caps/favours not yet confirmed):

| Class | Role | Tier cap | Favoured chakras |
|---|---|---|---|
| Wizard | Scholar mage | Master (all tiers) | none — breadth over specialisation |
| Cleric | Healer/support | High | Sacral, Heart |
| Warrior | Front-line fighter | Low | Root, Solar |
| Rogue | Stealth/trickery | Mid | Brow, Throat |

  Other suggested classes (Ranger, Paladin, Spellsword, Druid, Bard/Warcaller, Mystic/Seer, Necromancer, Monk) are parked for later.
- Still exploring further possibilities on top of this.

### Implementation status (2026-12-17)

Implemented as data-driven framework (no real classes, spells, tiers or elements yet): the seven chakras with their stats and categories; elements as a separate spell attribute; spell tiers with required levels; class tier caps, chakra favours (all candidate forms supported), non-magic class stats (HP, stealth detection threshold, ...); XP levelling with milestones; a chakra slot every 10th level; player-chosen chakra opening with XP cost (spendable pool by default, level-progress policy available) and data-expressible prerequisites; tier access requiring both class allowance and level; HP/mana and buffs/debuffs on any stat.

## Open questions

- (From framework build, 2026-12-17) Starting chakras: at level 1 no slot exists, so should every class start with one open chakra?
- Chakra prerequisites and opening costs (all currently none / 100 XP placeholders) — logical order, e.g. Solar early, Crown last.
- Spell power formula: currently global spell power × chakra spell power; should chakra stats, element affinity or tier also scale spells?
- Do class stat bonuses grow with level or stay fixed?
- XP policy: if opening spends level progress, costs must be tuned with the level curve (default is a separate spendable pool).

- Unlock/gating rules that guarantee a logical progression order.
- Upgrade sources and progression pacing.
- Authored spell list vs player-composed spells.
- One shared mana pool vs per-chakra reserves.

## Background research

- Architecture proposal (shared stat/modifier/effect pipeline for spells, equipment, potions and NPCs) and a survey of magic systems in existing games were gathered 2026-12-16; not yet adopted.

## Chakra research (2026-12-16; mapping adopted above, elements not adopted)

Models considered: (A) chakra = school; (B) chakra = element; (C) chakra = technique "verb" × element "noun" (spell = technique + element); (D) flow network where spells route through chakras.

Investigator recommendation — C + element affinities + bottom-up opening:

| Chakra | Stat | Technique | Passive | Home element |
|---|---|---|---|---|
| Root | Stability | wards, armour, knockback resist | max HP | Earth |
| Sacral | Flow | healing, regen, transmutation | HP/mana regen | Water |
| Solar | Force | projectiles, damage | spell damage | Fire |
| Heart | Resonance | buffs, allies, summons | buff duration | Air |
| Throat | Command | control, debuffs, shouts | debuff potency | Aether |
| Brow | Insight | perception, illusion, detection | max mana, crit | — |
| Crown | Ascendance | endgame: dual element/technique | raises caps | — |

- Elements (Earth, Water, Fire, Air, later Aether/Light-Dark) are per-character affinity stats; spell power = technique stat × element affinity; casting trains both.
- Upgrades: use-based XP, meditation at procedural places of power (biome favours an element), resonant equipment by body region (boots=root, legs=sacral, chest=solar/heart, helmet=throat/brow, rings/amulet=crown), artifacts to raise caps, themed trials for breakthroughs.
- Hooks: blocked/sealed chakra debuffs (enemy sealers), imbalance between adjacent chakras, adjacent-pair synergy passives, overdrive (force open for buff, pay HP/block), NPC archetypes as chakra stat presets, corrupting artifacts.
- Open questions: authored spell list vs player-composed spells; all chakras open vs unlocked bottom-up; one mana pool vs per-chakra reserves.
