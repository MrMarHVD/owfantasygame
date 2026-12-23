# Tiamat at Mt. Davimishi

## Play

In Journey, open **M** and right-click **Mt. Davimishi**. The arrival screen pauses the fight. Tiamat stands 32 m down the summit trail. She hunts the player, both armies, wildlife, other dragons and rival summons. Creative observers remain safe.

**Cast Rally before attacking.** It enchants weapons for six seconds. Keep moving sideways as a head draws breath. Once she commits to a ground attack the aim stays fixed. A well-timed dodge clears the whole exhalation. Seek cover behind the basalt spires. Break away from her feet before a wounded character hears Divine Word.

- `./run --tiamat` starts a repeatable meadow fight with four knights, enchanted weapons and a bow on **7**. Press **R** to restart.
- `./run --tiamat -- --observe` lets the vanguard fight while you fly.
- In Creative, open **P**, choose **Tiamat**, bind a free number, close the panel and press the number. Look up to summon her in flight.

## Reference and adaptation

The [Forgotten Realms account](https://www.dndbeyond.com/posts/146-tiamat-the-goddess-of-evil-dragons) connects the five-headed dragon goddess with the Cult of the Dragon. Her followers can summon her from [Avernus](https://www.dndbeyond.com/posts/496-live-from-the-descent-who-is-zariel). The in-game mountain is a local setting. At zero health her manifested body falls and dissolves. Journey remembers her defeat until the scene restarts. Travelling away from an undefeated encounter can reset it when the tile unloads.

The [supplied 5e sheet](https://www.aidedd.org/dnd/monstres.php?vo=tiamat) describes the challenge 30 fiend from *Tyranny of Dragons*. The game uses ten health per tabletop hit point, average damage and a six-second round. Tiamat starts with 6,150 HP and restores 300 each round. One head can spend once per round from a shared pool of five legendary actions. A bite costs one and breath costs two. The ground combo uses both claws and a tail strike. An opponent leaving claw reach can provoke a separate opportunity bite.

| Head | Element | Shape | Damage before saves |
|---|---|---|---:|
| Black | Acid | 36.58 m line | 670 |
| Blue | Lightning | 36.58 m line | 880 |
| Green | Poison | 27.43 m cone | 770 |
| Red | Fire | 27.43 m cone | 910 |
| White | Cold | 27.43 m cone | 720 |

Bites deal 320 physical and 140 elemental damage. Claws deal 240 each and the tail deals 280. Animated contact, cover, guarding, parrying and dodging resolve melee hits in place of tabletop attack and armour rolls. Movement follows the project's dragon gait and banked flight paths. Breath saves use Flow or Stability. Voice saves use Insight or Command. Frightened characters can retreat and retry the save every round.

[Divine Word](https://www.dndbeyond.com/spells/2075-divine-word) has three uses per manifestation. At 500, 400 and 300 HP it progressively adds deafness, blindness and stun on a failed save. Durations are compressed to four, six and eight seconds respectively. At 200 HP or less it kills. The game has no planar travel system for banishing extraplanar targets.

Mundane weapons and the five elements cannot harm her. The game maps spell tiers to spell levels for immunity through tier six. Higher-tier spells face two saving rolls and up to five legendary resistances. The current player spell list lacks such direct attacks. Rally supplies the magical weapon route in Journey.

## Verification

Run the [project import](../CLAUDE.md) after rebuilding the [model](../tools/blender/tiamat/README.md). Use `godot --headless --path . --fixed-fps 60 -s res://tests/tiamat.gd` for the full fight. The adjacent `tiamat_pose`, `tiamat_melee`, `tiamat_breath`, `tiamat_voice` and `tiamat_lair` scripts cover each subsystem.

Run `./run --tiamat --position -20000,-20000 --fixed-fps 30 -- --capture-tiamat` for 14 in-engine views under `screenshots/tiamat/`. The capture script selects the attack and aim for each shot. It uses the gameplay skeleton and effects.
