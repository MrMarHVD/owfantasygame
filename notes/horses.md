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
