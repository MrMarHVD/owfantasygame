# Magic system — designer decisions

Status: design phase, not implemented.

## Decided (2026-12-16)

- Magic is chakra-based. All humanoid characters have a fixed number of chakras (in-game name may differ; the concept is chakra-like energy centres).
- Each chakra is associated with a different aspect or kind of magic.
- Each chakra has its own stat.
- Chakras can be upgraded (experience, artifacts or other means), which enhances the magic associated with that chakra.
- Elements are part of the system; how they connect to chakras is undecided.

## Open questions

- Number of chakras and what each governs.
- How elements relate to chakras.
- Upgrade sources and progression pacing.

## Background research

- Architecture proposal (shared stat/modifier/effect pipeline for spells, equipment, potions and NPCs) and a survey of magic systems in existing games were gathered 2026-12-16; not yet adopted.

## Chakra research (2026-12-16, not adopted)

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
