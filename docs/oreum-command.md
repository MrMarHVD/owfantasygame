# Oreum squad command proposal

An Aptyne leads three to five nearby skeletons. The player can read an order before it takes effect, break it or exploit the opening it creates. This is a design proposal. The current game implements the shared faction and individual combat AI.

## First encounter

The Aptyne spots a knight, turns, extends one arm and points for 0.6 seconds. Its medallion flashes. The eyes of the skeletons accepting the order brighten in sequence. The shield bearer steps into the knight’s path. The axe fighter circles to the open side. An archer moves until the firing lane is clear. A second knight can still draw the axe fighter away by attacking it.

If the knight pushes through the line, the Aptyne raises an open palm to call back one defender. The defender covers the retreat or buys time for Siphon. The player can interrupt the gesture, stagger the defender or break the drain by ducking behind a wall. Aptyne orders and Siphon compete for the same casting time.

## Rules to prototype

- Each follower answers to one nearby living commander. Keep assignments stable through brief separation. Replace missing roles only when needed.
- Give an order a target, last seen position, role and four-second expiry. Select one pinning fighter and at most one flanker per target. A second squad can engage elsewhere.
- Apply a small preference in [FighterSenses](../scripts/characters/fighter_senses.gd#L90) to members who accept the order. Try subtracting 2.5 from the target cost. Recent attackers already get a 4-point preference. Finish an arrow draw, committed swing or defensive reaction before switching.
- Followers use their own sight checks. A lost target leaves a search point. No one tracks the target through a building. Let blocked fighters yield their assignments.
- A stagger or silence during the point prevents the order. Death releases all assignments. The skeletons finish their immediate actions and resume independent fighting. The player can see the formation loosen.
- Test in both an open field and the new market lane. Measure simultaneous attackers, blocked shots, interrupted casts and how often a fighter switches targets. Check that players can identify the order and the commander without HUD markers.

## Design precedents

Jeff Orkin describes how exchanges among soldiers make squad coordination apparent to the player in [Three States and a Plan, p. 15](https://www.gamedevs.org/uploads/three-states-plan-ai-of-fear.pdf#page=15). The point and answering eye flashes adapt that idea to silent skeletons.

Valve's [Source SDK squad code](https://github.com/ValveSoftware/source-sdk-2013/blob/master/src/game/server/ai_squad.cpp#L539-L593) reserves tactical slots for squad members. Reserving a role against a particular enemy gives a second fighter a reason to flank or cover another threat. The numbers above are initial tuning suggestions for this game.
