# Wild horses

The first wildlife NPC uses a shared horse shape with randomized coats. Horses live in small herds, wander together and graze independently. They have health and can take damage from the player's longsword.

## Integration choices

- Seed herd placement, member positions and coat choices from the world seed and chunk coordinates. Use suitable open grassland and avoid steep terrain.
- Use the existing character and blade contact rules. Only a damaging hit produces blood. The impact creates a brief spray, a persistent terrain stain and blood on the player's blade.
- Ground stains remain until their streamed impact chunk unloads. Turning the camera, sheathing the sword or the horse dying does not remove them.
- Sword blood stays for 600 seconds of gameplay after the last damaging hit, including time spent sheathed. Every new damaging hit resets the timer, independent of chunk loading.
- Superseded: unloading an impact chunk used to remove its contribution to blade blood.
- Keep the sparring scene independent of wild herds. Verify contact and cleanup in the normal exploration scene.

## Playing and testing

- Explore the grassland in `scenes/main.tscn`. The default seed places a herd around X −20, Z +20, about 28 m diagonally from spawn.
- E draws or sheathes the sword. Left click swings. Sheathe before sneaking. Armed exploration sprint remains free.
- Horses have 1,000 HP and return with the same coat when their home chunk reloads. No damage persists after unload.
- Run `godot --headless --path . --fixed-fps 60 -s res://tests/horse_herds.gd` to verify the seeded herd, contact, visible-state lifetimes and reloading.

## Other wildlife

Sheep and cattle use the same herd behaviour, health, contact and blood rules. A damaging strike, arrow or spell sends the whole herd running from the attacker, even if the first hit kills its target. Once clear, survivors settle and wander back toward their pasture.

Wolves travel in packs of two or three. They pursue players they spot within 16 m. Attacking one alerts its pack even from farther away. Guard to block bites or open up a gap of more than 32 m and let the alert expire to escape. After defeat, R restarts the exploration session.

On the default seed, look near X +94, Z +26 for sheep, X +35, Z −26 for cattle and X −44, Z −40 for wolves. These are starting positions. Animals move as soon as the area loads.

Aim toward a nearby animal before attacking. The sword pose adjusts for torso height and slope at the start of a strike. It does not follow a moving target during the swing.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/wildlife.gd` to check herd sizes, behaviour, blade contact and blood for each new species.

## Standalone previews

Run one command from the project root, or open a scene in Godot and press F6. R restarts any preview.

| Command | Scene |
| --- | --- |
| `./run --horses` | Horse herd |
| `./run --sheep` | Sheep herd |
| `./run --cattle` | Cattle herd |
| `./run --wolves` | Hostile wolf pack with your sword drawn |

`./run` starts normal exploration. Use `./run --help` to list the flags.

- `scenes/dev/horse_herd.tscn`, `scenes/dev/sheep_herd.tscn` and `scenes/dev/cattle_herd.tscn` each show four different coats.
- `scenes/dev/wolf_pack.tscn` starts with a drawn sword against two hostile wolves. Middle click locks on, left click attacks, right click guards, F parries and Alt dodges. Lock transfers to the survivor. Exploration uses the same wolf behaviour.
