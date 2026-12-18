# Foraging

Press **G** near a flower patch to gather one bunch. A pink campion patch grows about two metres ahead of the starting position. All six meadow species stack as Wildflower, up to 20 bunches per slot. The nearest loose pickup wins when wood and flowers are both within 2.5 metres. A full pack leaves the flowers intact.

The starting pack includes one bunch, two honey oatcakes and two linen bandages. Oatcakes restore 100 stamina and bandages restore 250 health. Use them from the inventory or assign them to a shortcut.

Each clump uses one seeded transform. Harvest swaps the final visible transform into the gap and shortens the visible list. Only pickup requests search nearby batches. Harvested locations survive streaming for the current scene and reset on restart.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/flowers.gd` to test pickup, capacity, reload and consumables.
