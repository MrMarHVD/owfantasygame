# Player UI

Mount `scenes/ui/player_hud.tscn` once under Player. Its node name stays
`Inventory` for existing pickup and inventory integrations. The layer owns
the gameplay display, inventory, spellbook, map and frame counter. Opening a
menu pauses gameplay. Switching menus retains the original mouse mode.

## Components

- `components/surface.gd` owns palette, typography, spacing, scale, panels,
  banners and diamond motifs. Derive new custom-drawn controls from this
  surface. Call `_begin_layout()` for edge-anchored HUD coordinates or
  `_begin_layout(true)` to center a 1280 × 720 menu. Use the same offset and
  scale for pointer conversion. Keep hit testing and drawing on one layout.
  Use the shared text helpers for pixel snapping and font oversampling at the window scale.
- `components/item_slots.gd` owns the icon atlas order and the appearance of
  armor, backpack and shortcut slots. Their capacities come from PlayerInventory.
- `components/vitals.gd` draws labelled bars using live pool fractions.
  Health uses coral, low health uses red, stamina uses mint and mana uses blue.

## Composition

`hud/player_hud.gd` listens for changes to the player and encounter stats.
To add an encounter, call `watch([partner], "TITLE")` once during scene setup.
For a group, supply the third argument for numbered labels, for example
`watch(wolves, "WOLF PACK", "Wolf")`. Group rows display health only.
The shared controls banner reserves HINT_INSET below the quickbar.

`inventory/inventory_controller.gd` handles local input and gameplay bindings.
`inventory/inventory_panel.gd` renders snapshots and emits interaction signals.
Inventory rules and item definitions stay under `scripts/inventory`.
Keep drawing code out of game and development scenes.

`spellbook/spellbook_pages.gd` groups spells by chakra and tier and checks
access. Crown remains outside the six standard tabs. The spellbook uses
the shared belt renderer. A spell binding keeps its purple frame even
when neither hand holds that spell. Enforce shortcut locks in PlayerInventory.

`map/world_map.gd` draws the minimap and full map. Both share the north-up
`map_atlas.gd` texture cache. Workers paint images and the main thread handles
texture creation. The map continues loading tiles while gameplay is paused.
`map_cartography.gd` paints terrain from the seed at each zoom level.
`landmark_survey.gd` resolves generated locations without loading their scenes.
Keep point features in world coordinates and register new symbols in
`landmark_icons.gd` and the corresponding sheet in `tools/cinematic/map_landmarks.cjs`.
The additional landscape and town plate is `assets/textures/map/survey.svg`.
Below one metre per sample, tile keys store negative samples per metre.
Use `sample_step(key.z)` in tile painters. Keep terrain data immutable while
tile jobs run. Density filters can use `view_units` and `view_bounds` in world
coordinates to keep the minimap and full survey legible.

The Journey scene opens the illustrated world sheet. The XZ projection is the
same at all scales. Near the player it blends into terrain samples, and the
local symbols come from streamed objects. The itinerary supplies signposts,
landings and two-way ferry links. The survey scene retains free flight.

The debug map displays each site’s true type immediately, including Oreic Dens.

Run the headless scripts in `tests/player_hud.gd`, `tests/inventory_ui.gd`
and `tests/inventory.gd` when changing presentation or interaction. Check
`tests/spellbook.gd`, `tests/tier_one.gd`, `tests/map_ui.gd`, `tests/map_zoom.gd` and
`tests/map_atlas.gd` for the associated menus.

## Creative controls

Both cameras use the HUD centre for free aim. The spell lock marker remains
projected over its target. In creative mode the inventory controller mounts
two additional controls. P opens the catalogue and T inspects the fighter
under the crosshair. Both use the same menu pause and cursor handling as
the pack. See [creative playtests](../../notes/creative.md).
