# Player inventory

Open the inventory with **I**. Gameplay pauses and the cursor appears. **I** or **Esc** restores the previous mouse mode. The ten shortcuts stay visible at the bottom during play.

| Action | Control |
|---|---|
| Browse the pack | Mouse wheel or Up and Down through the 14 visible rows |
| Switch between Pack and Armour | Click a tab or use Right from the pack and Left from armour |
| Open the spellbook | Click Spells or press B |
| Use an item or toggle equipment | Enter, double-click or right-click |
| Toggle a spell in the left or right hand | Left click or J for left, right click or K for right |
| Move, swap, merge stacks or equip armour | Drag between slots |
| Assign a shortcut | Select an item and press 1–9 or 0, or drag onto the bottom row |
| Swap two shortcuts | Drag one shortcut onto another |
| Clear a shortcut | Select it and press Delete or Backspace |
| Use a shortcut | Press its number during gameplay |
| Collect a nearby pickup | Press G within 2.5 metres |
| Draw or sheathe the longsword or axe | E or Q during exploration |

The pack holds 24 stacks. Four additional slots accept head, chest, leg and foot armour. Equipping moves an item out of the pack. Unequipping requires room. The knight and rusted sets change the visible outfit. Equipping either new chest piece suppresses wound decals. Damage values are unchanged. The four starter pieces still track equipment only. See [Creative mode](creative.md). Inventory state lasts for the player instance and resets on scene reload.

The shortcut bar refers to item IDs. It shows the total count across stacks. Moving an item preserves the shortcut, and consuming its final unit clears it. A full resource pool prevents unnecessary food or drink use. The duel and wolf pack scenes start with the sword drawn. They allow switching between the sword and spells. Spell items remain in the pack while equipped. Shortcuts 5 and 6 start bound to Fireball (left) and Ice Storm (right). See [spell controls](magic-system.md).

## Extending the system

- Define items in `scripts/inventory/item_catalog.gd`. The item ID links its definition, starter supply, shortcuts and icon. Add artwork in `assets/textures/inventory/items.svg` and the matching entry in `scripts/ui/components/item_slots.gd` in row-major cell order. Add a belt glyph to `glyphs.svg` and a matching portrait under `assets/textures/cinematic`.
- Use `player.get_node("Inventory").bag.add(id, count)` to grant items atomically. Use `bag.remove(index, count)` for a single stack. Model indices 0–23 address the pack, 24–27 armour and 28–37 shortcuts.
- A pickup is a visible Node3D in group `inventory_pickups`. Implement `pickup_id() -> String`, `pickup_count() -> int` and `collected() -> void`. The nearest pickup receives `collected()` only after a successful transfer. Remove it from the group or queue it for deletion. Batched scenery may expose a proxy through `prepare_pickup(player_position)` on group `pickup_sources`. The HUD samples this query every 0.2 seconds during play and repeats it when G is pressed. Keep it free of collection side effects.

## Tests

Run `godot --headless --path . --fixed-fps 60 -s res://tests/inventory.gd` for player input, equipment, pickups, pausing and encounter rules. Replace the filename with `inventory_ui.gd` for panel geometry, navigation and drag checks, or `run_tests.gd` for the unit suite.
