# Axe and felling

Run `./run --axe` for a birch at chopping distance, then an ash, oak and spruce at five-metre intervals along +X. R resets this scene. In exploration Q equips or stows the axe, E switches to the longsword. Face the tree with the camera, stand about a metre from the bark and click the left mouse button repeatedly. Each chop spends 145 stamina. Rest between swings if needed.

A swept edge tests actual collisions during the downward stroke. The axe pulls back on impact. Chopping a living creature uses the existing combat and wound rules. A tree takes four to eight hits according to its diameter. Bites open the exposed wood at the first strike height and deepen on the struck side. The tree falls away from the first attacker. Moving around the trunk adds another notch. The cut height and angle are approximate because the original trees have cylindrical collision.

Only struck trees leave the shared vegetation batches. A trunk split preserves the original flare, canopy, bark materials and wind. Gravity rotates the tree around its hinge, followed by a damped landing. Four tapered collision sections follow the bole. Landing samples the heightfield with a yielding crown allowance. Nearby obstacles do not redirect falls. Reloading a chunk restores existing cuts or a settled log. Resetting the world clears this session state.

Run `godot --headless --path . --fixed-fps 60 -s res://tests/axe.gd` for real swings and contacts, progressive cuts, falling and streaming.
