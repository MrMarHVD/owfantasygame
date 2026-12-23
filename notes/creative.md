# Creative mode

Start exploration with `./run --creative` or `godot --path . -- --creative`. Ordinary exploration keeps the crosshair. The catalogue, fighter inspector and flight require the flag.

## Playtest

1. Press **P**. Each command shows its faction under the creature name. The knight command is selected on first open. Press **7**, **Right**, **8**, **Right**, **9** to bind the knight, skeleton warrior and skeletal mage to empty shortcuts. Mouse selection works too. **Enter** adds an item without assigning it. Remove a spell binding in the spellbook before reusing its slot.
2. Close with **P** or **Esc**. Look down at clear ground and press **7**. Aim at the knight within 30 m and press **T** to pause. Click an armour piece or select with arrows and press Enter. **T** or **Esc** resumes play.
3. Press **8** nearby. Press **9** behind the skeleton warrior to add a skeletal mage to its side. Both fight for Oreum against the knights. Spawn more on either side to test group tactics. The commands are reusable. **P** then **X** twice clears spawned characters. Equip armour or the villager’s tunic via **I**.
4. Double-tap **Space** within 0.30 s to toggle flight. Hold Space to climb, Ctrl or C to descend, and Shift to boost. WASD flies level as you look around. Touching ground or entering deep water ends flight.

Select **Villager** at the end of the Spawn tab. Villagers are allied with knights and soldiers. Oreum forces hunt them on sight. A villager wears a patched wool tunic over work trousers and laced shoes. Villagers flee as soon as they see an enemy within 28 metres. They only flee from a neutral character after that character hits them. They can sneak into cover or crouch with their hands over their head. They can take damage but never fight back. They look for nearby hiding places around a single obstacle and return to walking when the danger passes.

Knights and knight archers share a closed visor helm, fluted breastplate, articulated greaves and pointed sabatons. Equipping the cuirass also equips the gauntlets and shoulder cloak. Removing it restores the previous clothing.

Humanoid placement uses the current camera's centre ray up to 48 m horizontally. Level aim over open ground falls back to about 7 m ahead. Water, steep slopes and obstructions reject placement. Repeated casts try nearby open positions. There is no fixed fighter count. Spawning leaves existing fighters and bodies in place. Actors more than 64 m away horizontally leave with the collision neighbourhood. Reloading resets the scene.

## Tiamat

Choose **Tiamat** between Ocopton and Red Dragon in the **P** catalogue. She fights every faction, including other dragons. Use [the encounter guide](tiamat.md) for her attacks and the playable duel.

## Red dragon

On first opening, press **P**, **Left**, **Left**, **7**, **P**, then **7** to summon a red dragon. It uses a reusable shortcut just like the other creatures. Use **P**, **X**, **X**, **P** to clear spawned creatures.

Aim level or down to search for dry, open ground 32–46 m ahead. Look upward for an airborne arrival. If the ground is obstructed, look up to see the dragon flying above the canopy. Dragons stay active within 192 m horizontally to allow for wide turns. Run `./run --dragon` for the dedicated preview.

Dragon fire reaches up to 92 m from the jaws in about 0.82 seconds. Terrain and solid cover stop the flame. A dragon can attack from the ground or bank into a diving pass when a target gets under its neck.

## Aptyne

Run `./run --aptyne` to watch one caster face five melee knights. Press Space to skip the idle preview or R to start again. Each Aptyne has 1,650 HP, 1,000 mana, 16 mana regeneration per second and a 20% spell power bonus. It can glide while charging attacks. Siphon anchors it in place and leaves it vulnerable to an interruption.

Select **Aptyne** beside Ocopton and press a free number key. Close the menu and press the same key several times over level ground to compare faces, skin tones and hair colours. Aptynes fight for Oreum alongside the skeletons. They drain life at close range, favour Lightning Bolt with a clear shot and also cast Spark Lance, Ice Storm and Fireball. Appearance depends on the world seed, terrain chunk and summon order.

## Ocopton

Run `./run --ocopton` to watch the boss fight a patrol in the catacombs. Press **R** to restart. For a custom encounter, open **P → Spawn**, select **Ocopton** beside Aptyne, assign a number and use it on clear ground. The Ocopton fights for Oreum. It ignores Creative spectators and attacks Survival players on sight.

Press **O** in the world to open **Character Forms**. Choose **Ocopton** with the mouse or press **Enter**. Repeat to return to your human. Health and mana carry over proportionally. The original equipment, shortcut bar and camera settings return with the human. Summons disperse on changing back. Death in either form ends the run.

Use **WASD** to move, **Shift** to accelerate, **Space** to jump and the mouse to aim. Press a number to preview an ability, then press it again or left-click to confirm. Right-click or **Esc** cancels. Another number changes the preview. The bar shows blocked targets, active spells and remaining cooldowns.

| Key | Ability | Aim |
| --- | --- | --- |
| 1 | Fireball | Aim the projectile and its blast |
| 2 | Ice Storm | Place the storm on the ground |
| 3 | Chain Lightning | Target a hostile creature |
| 4 | Cleave | Sweep across the marked strip |
| 5 | Bind | Restrain a marked foe |
| 6 | Impale | Thrust along the marked line |
| 7 | Mass Wither | Fix the circle to the ground |
| 8 | Siphon | Drain a nearby enemy |
| 9 | Summon | Rotate the formation to find up to four clear sites |
| 0 | Ward | Protect yourself with a free hand |

Press **3**, **7** or **8** during its channel to end it early. While maintaining Mass Wither, you can use the other hand for spells and still attack with tentacles.

The boss has 10,400 HP and 1,750 mana. It can raise up to four skeletons in one cast. Occupying a seal blocks that summon. Later casts refill empty places and killing the boss dismisses its guard.

An amber outline and red ground mark show where the next strike will land. The moving line reaches the outline at impact. The marks stay fixed, and NPCs ignore them. Mass Wither gives you 1.9 seconds to leave its five-metre radius. For the tentacles, step out of the small circle or across the nearest long edge of a marked strip within 1.15 seconds. Cleave sweeps over 0.48 seconds and knocks victims diagonally up to 2.25 metres. Impale travels over 0.38 seconds and drives victims back up to 3.15 metres. Blocking stops the shove. Bind restrains without knockback.

Mass Wither occupies one hand. Once caught, enemies stay suspended for up to 4.8 seconds. Interrupting the caster, breaking its sight to the seal or exhausting its mana frees them. Lethal Wither pulses reduce the victim to ash. The free hand can cast other spells, including Chain Lightning. Spread out beyond 5.5 metres from the primary target or use cover to prevent a fork. Up to three nearby enemy NPCs can conduct the shock.

The ward blocks spells for 1.6 seconds. Physical attacks still get through. Within 8.5 metres the tendrils can bind one foe, sweep across a group or impale enemies in a line.

## Weapons and archers

Select **Spawn soldier** in the sixth position of the command row for a knight ally with a fixed shortsword and shield. The soldier wears a crested helm, layered cuirass, embroidered sash with greaves and laced boots. Removing the cuirass also takes off the gloves.

The knight and skeleton warrior commands each roll one of three melee kits on every spawn. Use **T** to inspect the roll. Both **Knight archer** and **Skeleton archer** have dedicated commands immediately after **Spawn mage**. The two archer roles wear their own faction’s equipment and carry a bow and quiver. Give them clear sight of an enemy at 10–20 m to watch them lead a moving shot.

The same weapons are in the player’s starting pack. Open **I**, select a kit and press a number. Close the pack and press that number again. Select the same shortcut to put the weapon away.

- **Shortsword and shield** favour close cuts. Hold right click to cover the front against melee and arrows. Left click during a successful block queues a counterthrust.
- **Battleaxe** swings need space. The head cuts, the haft deals reduced blunt damage at close range and a committed swing can continue through a light hit. **Q** still draws the separate felling axe.
- **Bow and arrows** share one kit. Hold left click to draw and release to loose an arrow. Right click cancels. The reticle closes and turns gold at full draw. A partial draw reduces speed and damage. Holding the string costs stamina. The quiver has unlimited arrows.

## Combat

- `FighterSenses` checks sight up to 28 m. Within 10 m it checks all directions. Terrain and props obstruct vision. Running footsteps within 6 m can prompt a search. Fighters remember their last sighting for 3.5 seconds. Incoming threats and allies' current targets affect whom they pursue.
- `FighterTactics` reacts to visible windups after a variable delay. Knights prefer counters, parries and sidesteps. Skeletons press with running cuts and follow-ups. Both spend real stamina, recover, punish openings and move to free attack angles. The design draws on [Sucker Punch's account of attack timing](https://blog.playstation.com/2020/06/23/ghost-of-tsushima-mastering-the-katana/) and [Bend Studio's approach to squad positioning](https://www.gdcvault.com/play/1027237/AI-Summit-Squad-Coordination-in).
- `MageHands` equips Fireball in the left hand. The mage has 600 HP. It leads moving targets, sidesteps for a clear shot and plants its feet during the throw. A fighter hit from behind can search in the direction of the shot. Fireball damage and burning spare Oreum allies and the neutral player. Hush interrupts the cast.
- `FactionFighter` steers locally around props and banks. Complex barriers can defeat local steering. The player is neutral. Faction weapons can only hurt the opposing faction. Arrows fall under gravity and lodge in scenery, shields or animated bodies. The existing combat clock, posed blade sweeps and humanoid ragdoll determine the outcome. The sparring preview keeps its own controller.

## Character assets

Skeleton warriors and archers roll fractured plate, torn hide or a quilted gambeson independently of their weapon. The inventory stores the design for all four slots and the inspection view. The last two designs use a collar in the helmet slot. Item names and stats stay the same. Players keep the original lamellar fit and skeletal mages keep their robes.

Each fighter with interchangeable armour owns a `PlayerInventory` in its `inventory` metadata. `ArmorLoadout` mirrors its equipment on the rig. Removing a piece restores the matching clothing or underlying bones. The same items fit the player. The chest blocks wound decals. Equipping armour leaves damage values unchanged.

`HumanFeatures.from_seed` creates adjustable proportions, facial features, complexion and hair. Apply the resource to a fresh player rig. The skeleton uses the same humanoid bone names and grip. Rebuild generated assets from the repository root.

```sh
uv run tools/player/sculpt_skeleton.py
godot --headless -s res://tools/clothing/bake_knight.gd
sh tools/clothing/build.sh knight_cloak
sh tools/clothing/build.sh villager_tunic
godot --headless -s res://tools/sculta/clothing/villager_basics/bake.gd
godot --headless -s res://tools/clothing/bake_rust_armor.gd
for design in broken_plate torn_hide quilted; do
    godot --headless -s "res://tools/clothing/relics/$design.gd"
done
godot --headless -s res://tools/clothing/bake_mage_armor.gd
godot --headless -s res://tools/clothing/bake_soldier.gd
```

## Checks

```sh
./run --creative --headless --fixed-fps 60 -s res://tests/creative_exploration.gd
godot --headless --fixed-fps 60 -s res://tests/creative_exploration.gd
godot --headless --fixed-fps 60 -s res://tests/faction_battle.gd
godot --headless --fixed-fps 60 -s res://tests/weapon_battle.gd -- --balance
godot --headless --fixed-fps 60 -s res://tests/player_weapons.gd
godot --headless --fixed-fps 60 -s res://tests/skeletal_mage.gd
godot --headless --fixed-fps 60 -s res://tests/mage_tactics.gd
godot --headless -s res://tests/mage_armor.gd
for check in villager villager_damage villager_fear villager_cower knight_armor armor_loadout; do
    godot --headless --fixed-fps 60 -s "res://tests/$check.gd"
done
```

The weapon test above runs 96 duels and one mixed battle. Append `-- --balance` to `faction_battle.gd` to run 96 duels, 48 two-on-two fights and 12 four-on-four fights on open ground. This uses the live controllers and sword contacts and skips cosmetic equipment. For an armour fit check, export the posed actors with `godot --headless -s tools/player/fighter_sheet.gd`, then run `tools/blender/player/fighter_sheet.py` in headless Blender. Pass `-- --mage` to both commands for the casting pose. For civilian poses, pass `-- villagers` or `-- cower` to both `tools/player/human_study.gd` and `tools/blender/player/human_study.py`. For the knight, use `tools/player/knight_study.gd` and `tools/blender/player/knight_study.py`. The studio renders approximate the Godot materials.


## Siphon

Aptynes and Ocoptons can start this channel. Below 80% health it looks for a target within six metres and enough time to wind up safely. A 0.45-second windup costs 24 mana on completion. The stream carries life from the target’s chest into the caster’s medallion, transferring up to 20 HP every 0.2 seconds for 13 pulses. Healing is capped by actual health lost. Breaking sight, leaving range, silencing or staggering the caster, or killing either participant stops it. Cooldown is 11 seconds.

The creative menu displays Oreum for the internal faction key `skeleton`. The warriors, archers and skeletal mages share violet eyes. Aptyne eyes keep their blue rosettes. [Squad command ideas](../docs/oreum-command.md) remain a design proposal.
