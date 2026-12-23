# Combat system

## Decided (2026-12-18)

- Combat includes melee weapons, ranged weapons and magic.
- Stamina is spent when attacking or blocking with physical weapons.
- Should be more advanced than repeatedly swinging a sword (design in progress).
- Damage types are part of the system (decided 2026-12-18), e.g. slashing, piercing, blunt interacting differently with armour types; exact list and armour interactions not yet decided.

## Plan (decided 2026-12-18)

- **Start simple: one weapon, a longsword.**
- **Weapon classes later** (e.g. shortsword, longsword, greataxe), each working differently (moveset, reach, speed, stamina cost, damage type).
- **Fighting style similar to Elden Ring:** mobile (jumping/dodging around), parrying, and various moves.
- **Attack direction for now:** successive attacks cycle round robin through left swing, right swing and straight thrust. Player-controlled directional attacks may come later.
- Poise/posture: explained (Elden Ring hidden poise + stance break, Sekiro visible posture + deathblow); proposed hybrid — visible balance bar sized by armour weight and Root chakra, hyperarmour on heavy attacks, parries and heavy/blunt hits deal most balance damage, break opens a finisher, balance break interrupts channelled spells. Not yet decided.

## V1 on dev — longsword duel

Run `godot --path . res://scenes/dev/longsword_duel.tscn` manually from the project root. Normal exploration remains the default scene.

Left click attacks, hold right click to guard, F parries, Alt dodges, middle click locks on, Space jumps, Shift sprints and R restarts.

The integrated version samples hand-authored hilt keys and solves poses at runtime in `scripts/player/longsword_motion.gd` and `longsword_pose.gd`. This replaces the proposed combat clip bake below. Both hands and the swept blade use the same pose.

The headless import, unit suite, exploration startup and standalone tests passed. Run the latter with `godot --headless --path . --fixed-fps 60 -s res://tests/<name>.gd` for `combat_physics`, `longsword_motion` and `longsword_duel`. Visual review of footwork, grip, clothing, camera and bars, plus listening to the impact cues, remains open.

## Approved V1 plan

Player input and one sparring opponent → shared physics-driven combat → animated contact, damage, defence, death and rematch in `scenes/dev/longsword_duel.tscn`.

The two-handed grip, controls and mechanics below are approved for V1. Both bars are continuous, with fractional changes retained. Values are initial playtest settings. Defer ranged combat, magic, class bonuses, armour interactions, additional weapons, posture and finishers.

### First playable strike

1. **Fighters** — Add `CharacterSheet` and a new `scripts/combat/combatant.gd` to `scenes/player/player.tscn` and a camera-free `scenes/characters/sparring_partner.tscn`. Reuse the humanoid model, animator and collision capsule. Set the player mask to include layer 4 and the opponent mask to include layer 3, terrain and props. Start with a stationary target. Enable the sword and duel controls in the duel scene.
2. **Resource pools** — Reuse `data/stats/hp.tres`, `max_hp.tres` and `hp_regen.tres` (1,000 HP, no passive healing). Add `stamina.tres`, `max_stamina.tres` and `stamina_regen.tres` under `data/stats/`. Start full at 1,000 stamina. Use `StatsComponent.add_to_base_value()` and the existing sheet tick. Suppress regeneration with a source-scoped zero multiplier during committed actions, guarding, death and for 0.6 s after spending. Recover 200/s otherwise. Sprinting in combat costs an initial 100/s while moving. Exploration sprint and jumping remain free.
3. **Sword and grip** — Create `tools/sculta/weapons/longsword.sculta`, export to `assets/models/weapons/`, and instance `scenes/weapons/longsword.tscn` on a `RightHand` bone attachment under `Model/Skeleton3D`. Mark both grips, blade base and tip. Use closed-hand mesh variants while wielding because the rig has no finger bones. Keep the sword separate from clothing slots.
4. **Action timings** — New `scripts/combat/move_def.gd` resources in `data/combat/longsword/` hold clip, damage type, damage, stamina cost, phase boundaries and forward displacement. In `combatant.gd`, use one physics clock for wind-up, contact and recovery. Reject illegal actions before paying. Spend once on commitment even on a miss. Allow one queued press in the last 0.15 s of recovery. No cancelling a committed strike into defence.
5. **Animation** — Extend `tools/player/bake_animations.gd` with sword poses and two-arm solving against one hilt trajectory. Bake ready stance and left cut first. Animate weight shift, planted lead foot, hip and shoulder rotation, blade follow-through and recovery. In `scripts/player/player_animator.gd`, blend ready arms over locomotion and sample full-body actions at combat time. Apply lunges once through the body controller. Test grip separation through blends.
6. **Contact** — New `scripts/combat/blade_sweep.gd` samples the posed blade after animation advances. Sweep the blade length from previous to current pose during the active interval, subdividing fast rotations. Include the first active pose and thrust tip. Respect terrain and solid props, exclude the wielder, deduplicate targets per attack. Deliver a hit with attacker, direction, contact point, damage and type. At zero HP, stop attacks, clear input, disable damage reception and play death once.

### Complete the duel

7. **Moveset** — Cycle left cut → right cut → thrust → repeat on accepted attacks. Slashes cover a wide arc, thrusts reach farther in a narrow line. Add mirrored cut, thrust, guarded footwork, block impact, parry, attacker recoil, guard break, directional quicksteps, hit reactions and death to the bake. Preserve jumping with a two-handed airborne pose. Jumping has no invulnerability. Attacks and dodges start on the ground.
8. **Controls and movement** — Extend `scripts/core/input_setup.gd` with mouse bindings and keys. Left click attacks, hold right click to guard, F parries, Alt dodges in the movement direction or steps back at rest, middle click toggles target lock. Preserve Space jump and Shift sprint. In `scripts/player/player.gd`, consume the mouse recapture click, face the opponent while locked, otherwise aim attacks and guard along camera yaw. Allow strafing and backpedalling. Commit facing at contact. Use collision-aware movement for steps and lunges.
9. **Defence** — Resolve dodge immunity → frontal parry → frontal guard → HP damage. Test the attacker's position against a 120° forward arc. Parry costs 100 stamina, catches contact from 0.05–0.22 s, staggers the attacker for 0.65 s and leaves 0.4 s recovery on a miss. Guard costs 200 per impact, negates frontal damage when affordable, otherwise drains remaining stamina, takes the hit and breaks guard for 0.7 s. Rear strikes bypass both. Dodge costs 250 and travels up to 2.5 m over 0.45 s, with immunity from 0.08–0.25 s. A successful parry earns a normal counterattack opportunity.
10. **Opponent and feedback** — `scripts/combat/sparring_ai.gd` approaches, faces, telegraphs, strikes, occasionally guards and backs off to recover using the same action requests and costs as the player. No reading queued player input. `scenes/ui/player_hud.tscn` reads initial values and listens to `stat_changed` for both fighters. Draw unsegmented HP and stamina bars from the current-to-maximum ratios. Distinguish hit, block and parry with reactions and sound. End the duel on death. R reloads the duel with full pools and cleared action state.
11. **Verification** — `tests/unit/test_combat.gd` covers resource caps, regen delay, failed inputs, sequence, defence boundaries, exhausted guard and death. Headless duel tests cover fast blade sweeps, reach, misses, obstruction, one hit per target, wall-limited dodges and reset. Sample both grips and clothed poses throughout each clip. Run the headless import and `tests/run_tests.gd`. Manual playtest checks readable wind-ups, foot sliding, camera tracking and whether a missed thrust leaves time to counter. Agents stay headless.

### Initial attack tuning

| Attack | Wind-up | Active | Recovery | Damage | Stamina |
|---|---:|---:|---:|---:|---:|
| Left cut | 0.30 s | 0.16 s | 0.34 s | 250 slashing | 180 |
| Right cut | 0.28 s | 0.16 s | 0.36 s | 250 slashing | 180 |
| Thrust | 0.36 s | 0.12 s | 0.46 s | 300 piercing | 220 |

One complete sequence costs 580 stamina and deals 800 damage. At full stamina the attacker can still dodge once, but cannot also afford a block before regenerating.


## Swordfighting review branch

Keep this pass separate pending playtest. Input bindings, strike windows,
costs and damage stay as above. The single-slot buffer accepts the next strike from the start of active
contact. Dodge, parry and other timed actions retain the 150 ms late buffer. The first valid press
wins. Interruptions clear it, airborne execution is rejected, and commitment
still spends stamina once. A queued return cut blends into its chamber.

A damaging strike adds 33 ms of local attacker hold. A successful guard
arrests the attack with 400 ms of rebound. A parry still gives 650 ms.
Defence continues to resolve against the frontal arc on body contact,
without physical sword-on-sword collision. The partner observes visible
wind-up for 180 ms before reacting and alternates between short pressure
and longer circling retreats. Aim adjusts for terrain during preparation.

### Cadence revision

Recoveries are now 170, 180 and 230 ms for left cut, right cut and thrust.
Queued attacks overlap their first 80 ms of preparation with recovery.
Each still requires its own press. Input during the opening wind-up is ignored.
Blade contact windows, damage and stamina costs are unchanged.

Measured time between centreline keys at 60 Hz with no enemy in reach
using `tests/sword_cadence.gd` follows. A damaging contact still adds 33 ms.

| Transition | Previous | Press when ready | Buffered |
| --- | ---: | ---: | ---: |
| Left to right | 783 ms | 617 ms | 533 ms |
| Right to thrust | 900 ms | 733 ms | 650 ms |
| Thrust to left | 867 ms | 633 ms | 550 ms |

### Playtest

1. In exploration, draw the sword. Try isolated attacks, then click again
   as the blade returns. Check that the wind-up starts immediately, that
   the rear foot catches the lunge and that the air rush peaks during travel.
2. Run the duel scene and lock on. On the first approach, attack inside
   2 m. Check for the raised guard, clang and rebound. Follow with another
   cut and thrust. Watch grip, elbows and feet, especially across slopes.
3. Guard, then parry on a later swing. Compare counterattack windows.
   Press Alt during late recovery while strafing, then reverse direction.
   Verify the committed step keeps the captured direction.
4. In the wolf pack scene, lock onto a wolf. Tap again during each strike.
   Verify the blade lowers and retargets the surviving wolf after a kill.
5. Rematch and trade attacks without lock. Confirm that evading a committed
   strike works and that a missed thrust leaves time to punish.

Run the standalone suite above plus `tests/sword_exchange.gd` at fixed 60 fps.
The exchange exercises both controllers through a live guard, then holds
the target still for a deterministic linked cut and thrust. The motion test
samples angular speed around cut keys and wrist extension on slopes.

### Load, acceleration and two-handed carry

The cuts now load the rear leg, unwind from the hips, let the shoulders
lead the tip and brake on the far side. The thrust holds the hands back
during weight transfer and extends late. These are original pose keys.
No input delay, damage or contact-window changes were needed.

Written references consulted for this pass:

- [Bandai Namco's Elden Ring combat guide](https://www.bandainamcoent.com/pt_br/news/elden-ring-introduction-part-4-combat-guide)
  describes movement-dependent attacks. Here the current locomotion
  posture carries into the first 130 ms of an attack.
- [GamesRadar's Margit breakdown](https://www.gamesradar.com/elden-ring-margit-boss-how-to-beat-fell-omen/)
  describes a held wind-up. The player gets a short, fixed loading beat
  and an immediate opening movement.
- [Developer commentary on God of War](https://blog.playstation.com/2022/10/04/game-developers-explain-what-makes-god-of-war-2018s-combat-tick/)
  discusses broad follow-through and resistance on impact. The tip carries
  beyond the hips' braking point and retains the existing brief hit stop.

These are qualitative references. No video frames or game assets were
extracted. Measurements below come from this project's solved blade.

Run `godot --headless --fixed-fps 60 -s res://tests/sword_dynamics.gd`.
The script samples the tip at 120 Hz relative to a stationary model.
Values are mean m/s in the load, release and braking intervals.

| Move | Before | After |
| --- | --- | --- |
| Left | 7.28 / 18.71 / 11.18 | 1.70 / 26.42 / 6.35 |
| Right | 7.55 / 18.76 / 10.09 | 1.82 / 26.53 / 5.65 |
| Thrust | 3.40 / 3.46 / 1.15 | 0.89 / 4.72 / 1.24 |

Mean tip heights were previously 1.99 m across all four forward gaits.
Idle, walk, run and sprint now average 1.99, 1.87, 1.58 and 1.38 m.
Compare these poses from the side, then reverse strafe, turn in place,
brake from a sprint and raise guard. Check how the hands and point settle.
Try cutting directly out of a sprint and linking all three strikes. Check
that anticipation remains readable without a pause between attacks.

## Third-person longsword revision · 2026-12-18

This supersedes the V1 restriction to grounded attacks and the fixed three-move cycle in orbit view. First person retains the original sword inputs. The axe keeps its own chops. Try `./run --duel` against the partner, `./run --wolves` against a pack or draw the sword with **E** in exploration.

| Input | Move | Wind-up / active / recovery (s) | Travel | Damage | Stamina | Guard cost |
|---|---|---|---:|---:|---:|---:|
| **X** from rest | Overhead | 0.52 / 0.18 / 0.38 | 0.68 m | 435 | 310 | 500 |
| **X** during a light attack, running cut or dodge | Turning sweep | 0.38 / 0.32 / 0.35 | 0.88 m | 360 | 270 | 260 |
| Sprint forward, then **LMB** | Running cut | 0.24 / 0.17 / 0.27 | 1.60 m | 285 | 225 | 230 |
| Jump, then **LMB** | Plunge | 0.28 / 0.20 / 0.36 | Jump momentum | 390 | 280 | 420 |

- Press **LMB** once per light attack. The chain returns to the opener after 0.9 s at rest. Press **X** as the blade crosses the target or in recovery to turn through a second target. Pressing during wind-up is too early.
- In the second half of an **Alt** dodge, queue **LMB** for a thrust or **X** for a sweep. A single accepted input reserves the follow-up. Stamina is charged on execution. Guarding or parrying the incoming cut interrupts the chain.
- A running attack requires actual forward speed. The plunge holds the loaded pose at 0.20 s until landing. There is no midair immunity. A miss leaves a recovery opening.
- The full-body pivot rotates the skeleton and blade independently of camera and movement heading. Damage follows the swept physical blade. The turning sweep can contact multiple targets in one tick. Successful guard or parry stops the remaining arc. Hit stop is local, ranging from 38 ms on the running cut to 65 ms on the overhead.

Design references informed the handling of [movement-specific attacks and commitment](https://www.bandainamcoent.com/pt_br/news/elden-ring-introduction-part-4-combat-guide), [readable enemy attack strings](https://blog.playstation.com/2020/06/23/ghost-of-tsushima-mastering-the-katana/) and [weight through sound, motion and hit stop](https://blog.playstation.com/2022/10/04/game-developers-explain-what-makes-god-of-war-2018s-combat-tick/). The animation keys, timings and tuning are original to this project.

The second linked light cut rises across the body before the thrust. V waits for the committed third-person move to end before first-person switching is available again. Impacts deflect the torso in the direction of the blow. Blade trails, contact particles, camera response and sound distinguish blocks, parries and hits. In third person the sparring partner closes long gaps with a running cut, reacts to visible wind-ups and leaves an opening after a linked pair.

Use `tests/sword_branches.gd`, `sword_kinematics.gd`, `sword_feedback.gd` and `sparring_ai.gd` for regressions. Run `godot --headless --path . --fixed-fps 60 -s res://tools/player/sword_sheet.gd` and repeat with `-- light` for bone projections. Review foot sliding on blocked lunges, camera comfort and impact timing in a rendered playtest.

## NPC falls · 2026-12-18

The fixed upright roll is superseded. On death, cattle, sheep, horses and wolves retain their current stance and velocity. Weapon contacts add a directional impulse. A lethal status tick can drop the animal without a weapon contact. The front and rear joints buckle at different rates. Neck, head and tail settle under gravity with contact points fitted to each species. The solver samples world height directly, so it works outside streamed physics chunks. It substeps at 120 Hz and stops after two seconds. Animals can overlap rocks, trees and other bodies. A little mesh penetration remains at contact.

The sparring partner uses a separate 13-body Jolt rig built on death. Hips, limbs, torso and head follow joint limits. The sword falls separately, colliding with terrain and static props. Living actors can pass through the remains. Neither implementation changes player death. Check garment and finger intersections in a rendered playtest.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/animal_fall.gd` for both impact sides and status deaths at 30 and 60 Hz. Use `tests/humanoid_ragdoll.gd` for six fighter cases including an actual burn tick and a heavy hit during wind-up on a slope. `godot --headless -s res://tools/animal_fall_sheet.gd -- cattle walk` projects the skinned mesh against terrain. Add `slope` to check a 13° incline. In the walking cow sample, the lowest vertex at rest moved from 6.4 cm below ground to 1.2 cm below ground.
