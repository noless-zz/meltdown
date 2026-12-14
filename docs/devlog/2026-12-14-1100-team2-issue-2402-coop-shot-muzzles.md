# 2026-12-14 Team-2 (Duet Team B): co-op bolts start at the guns (#2402)

From Noam's first co-op headset run: shots looked as if they came from the eyes.

- Cause: `combat_wiring.gd` handed `ProjectileView` only the local ship, as entry 0, but the view finds a bolt's muzzles by the firing ship's number. A co-op player who is not ship 0 got no muzzle offset or flash, so the bolt started at the ship's centre, where the eye is. Ship 0's bolts took the local player's muzzles.
- Fix: `ShotShips` (game root, beside `combat_wiring.gd`) builds every ship's blended pose and state by ship number, from `NetOthers.ships` in co-op or `OtherShips` in solo. Numbers with no copy yet hold the local ship. View only (MP-2).
- Tests: `test_shot_ships.gd`, including a hosted game where the joiner (ship 1) fires; with the old one-pose list that test fails with bolts drawn at the eye.
- Earlier "alive" look: before #2397 every co-op bolt was rebuilt each tick, so each looked like a new shot with its own flash and sound. Nothing from it is worth keeping.
