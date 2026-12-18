# Creative mode

Start exploration with `./run --creative` or `godot --path . -- --creative`. Ordinary exploration keeps the crosshair. The catalogue, fighter inspector and flight require the flag.

## Playtest

1. Press **P**. The knight command is selected on first open. Press **7**, **Right**, **8**, **Right**, **9** to bind the knight, skeleton warrior and skeletal mage to empty shortcuts. Mouse selection works too. **Enter** adds an item without assigning it. Remove a spell binding in the spellbook before reusing its slot.
2. Close with **P** or **Esc**. Look down at clear ground and press **7**. Aim at the knight within 30 m and press **T** to pause. Click an armour piece or select with arrows and press Enter. **T** or **Esc** resumes play.
3. Press **8** nearby. Press **9** behind the skeleton warrior to add a skeletal mage to its side. Both fight knights. Spawn more on either side to test group tactics. The commands are reusable. **P** then **X** twice clears fighters. The selector also offers all three outfits to wear via **I**.
4. Double-tap **Space** within 0.30 s to toggle flight. Hold Space to climb, Ctrl or C to descend, and Shift to boost. WASD flies level as you look around. Touching ground or entering deep water ends flight.

Placement uses the current camera's centre ray up to 48 m horizontally. Level aim over open ground falls back to about 7 m ahead. Water, steep slopes and obstructions reject placement. Repeated casts try nearby open positions. There is no fixed fighter count. Spawning leaves existing fighters and bodies in place. Actors more than 64 m away horizontally leave with the collision neighbourhood. Reloading resets the scene.

## Combat

- `FighterSenses` checks sight up to 28 m. Within 10 m it checks all directions. Terrain and props obstruct vision. Running footsteps within 6 m can prompt a search. Fighters remember their last sighting for 3.5 seconds. Incoming threats and allies' current targets affect whom they pursue.
- `FighterTactics` reacts to visible windups after a variable delay. Knights prefer counters, parries and sidesteps. Skeletons press with running cuts and follow-ups. Both spend real stamina, recover, punish openings and move to free attack angles. The design draws on [Sucker Punch's account of attack timing](https://blog.playstation.com/2020/06/23/ghost-of-tsushima-mastering-the-katana/) and [Bend Studio's approach to squad positioning](https://www.gdcvault.com/play/1027237/AI-Summit-Squad-Coordination-in).
- `MageHands` equips Fireball in the left hand. The mage leads moving targets, sidesteps for a clear shot and plants its feet during the throw. A fighter hit from behind can search in the direction of the shot. Fireball damage and burning spare other skeletons and the neutral player. Hush interrupts the cast.
- `FactionFighter` steers locally around props and banks. Complex barriers can defeat local steering. The player is neutral. Faction swords can only hurt the opposing faction. The existing combat clock, posed blade sweeps and humanoid ragdoll determine the outcome. The sparring preview keeps its own controller.

## Character assets

Each spawned fighter owns a `PlayerInventory` in its `inventory` metadata. `ArmorLoadout` mirrors its equipment on the rig. Removing a piece restores the matching clothing or underlying bones. The same items fit the player. The chest blocks wound decals. Equipping armour leaves damage values unchanged.

`HumanFeatures.from_seed` creates adjustable proportions, facial features, complexion and hair. Apply the resource to a fresh player rig. The skeleton uses the same humanoid bone names and grip. Rebuild generated assets from the repository root.

```sh
uv run tools/player/sculpt_skeleton.py
godot --headless -s res://tools/clothing/bake_knight.gd
godot --headless -s res://tools/clothing/bake_rust_armor.gd
godot --headless -s res://tools/clothing/bake_mage_armor.gd
```

## Checks

```sh
./run --creative --headless --fixed-fps 60 -s res://tests/creative_exploration.gd
godot --headless --fixed-fps 60 -s res://tests/creative_exploration.gd
godot --headless --fixed-fps 60 -s res://tests/faction_battle.gd
godot --headless --fixed-fps 60 -s res://tests/skeletal_mage.gd
godot --headless --fixed-fps 60 -s res://tests/mage_tactics.gd
godot --headless -s res://tests/mage_armor.gd
```

Append `-- --balance` to the battle test to run 96 duels, 48 two-on-two fights and 12 four-on-four fights on open ground. This uses the live controllers and sword contacts and skips cosmetic equipment. For an armour fit check, export the posed actors with `godot --headless -s tools/player/fighter_sheet.gd`, then run `tools/blender/player/fighter_sheet.py` in headless Blender. Pass `-- --mage` to both commands for the casting pose. The studio renders approximate the Godot materials.
