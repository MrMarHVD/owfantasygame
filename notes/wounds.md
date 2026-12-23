# Combat wounds

On damaging contact, a living combatant with `has_blood` enabled and `armored` disabled gets a new wound. The game currently treats ordinary clothing as unarmored. Set these flags on the defender's Combatant when adding armor or a bloodless species. Guard, parry and successful dodge produce no wound.

The hit point comes from the blade sweep or wolf muzzle. Physics uses simplified colliders, so the visual mark is projected onto the posed surface near that point. Cuts follow the sword sweep. Thrusts and bites leave smaller punctures. Repeated hits can overlap. The new patch uses the original skin and weights to follow the victim through movement and death. Wounds last until the victim unloads. Blade and terrain blood keep their independent lifetimes.

For a new rig, put indexed skinned mesh instances directly under the Skeleton3D within Model, as in the existing rigs. The patch inherits the surface mesh's visibility when equipment changes. Add secondary effects and cutout cards to the `ignore_wounds` group to skip them. Groom is excluded automatically. The patch projects onto a single material surface and may end at its seam.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/wounds.gd` for wound eligibility, placement and skinning checks. The horse herd integration test checks four actual sword hits. For visual inspection, use `./run --horses`, draw with E, then strike the flank and circle the animal.
