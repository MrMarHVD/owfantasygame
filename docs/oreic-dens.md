# Oreic Dens

## Watch a shift

Run `./run --den` from the project root. The default site is a forest den near X 429, Z −339. The preview starts in the laboratory at 16:36, two real minutes before nightfall at 19:00. The Aptyne moves between the still, the writing desk and a chair. Sentries rotate between doorways and inspection rounds.

| Key | Preview action |
|---|---|
| F4 | Watch the jail from the aisle |
| F5 | Return to the laboratory |
| G | Take the study keys or unlock the nearest cell |
| F6 | Look across the central hall at the assembly point |
| F7 | Look back at the mouth from the forest |
| N | Advance to nightfall, or to morning if it is already night |
| R | Restart the evening |

The preview always includes a jail with two prisoners. About 43 seconds into the default scene, the clock announces the Aptyne’s visit. Press F4 to see it arrive and draw life through the bars at about 1:03. The prisoner collapses unless you intervene. Pressing N before the visit skips it.

To rescue a prisoner, press G at the writing desk on the right side of the laboratory. Stand just outside the occupied cell and press G again. Opening the lock interrupts an active drain. Prisoners run out through the hall and up the ramp. One key ring holds the pairs you collect for different dens.

At nightfall, watch the escort assemble from F6. Move to F7 after about 20 seconds to see the independent patrol and then the Aptyne and two escorts emerge. Watch them range among the trees. Press N for the recall. Give the group time to retrace the route uphill or downhill before checking the lab.

The observer can move normally and the garrison leaves them alone. The preview guarantees both night excursions. The escorts keep the nearer flank when the Aptyne reverses course. Run `./run --den -- --site 3` for another generated den, `./run --cave` for an unoccupied cave, or `./run --aptyne` for an Aptyne battle.

## Exploration

- A full day lasts 20 real minutes. Night patrols start at 19:00 and return at 05:00.
- The world seed selects forest outcrops away from ruins, flooding and steep entrances. Roughly one in three suitable caves has a faint violet light and an Oreum garrison. The first 24 metres of tunnel have no torches. The terrain, ramp and chambers form a continuous walkable route.
- Every den has one laboratory and two further rooms selected from an armory, archive, mess and quarters. About 40% of dens replace one side room with a jail for one or two people. Occupied jails have a 45% chance of a visit per day while the den is active. The lab equipment is decorative. Pressure doors open for people passing through. Some galleries connect the passages around the hall.
- Five to seven skeletons guard the den. One Aptyne lives there, with a 10% chance of two. When enough guards survive, each night has a 64% chance of scouts and an independent 23% chance of an escorted Aptyne. At least two guards stay back.
- Regular explorers are intruders. Creative players can observe without attracting the garrison. Combat overrides the daily routine. Every 10 seconds, in or out of combat, each Aptyne has a 30% chance to attempt Summon Skeleton at its next casting opportunity. Each caster can sustain two living summons. These temporary allies use the longsword, axe, shortsword and shield, archer or mage kits.
- Like other streamed landmarks the den belongs to its home chunk. Layout and starting occupants reproduce from the seed. Combat, prisoner and patrol state reset when the chunk unloads. Collected keys remain in the pack for the session.
