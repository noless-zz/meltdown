# 2026-12-14 08:58 Team A (team-2): dev menu and update sign follow the view

Requirements: DEV-8, CMF-8, CRW-2, MP-2, ARC-3. Decision record 0009 is unchanged.

## Why

The owner asked for the update notice and the dev menu to be anchored to his
point of view, not to the home base chair. At the base both were fixed to the
seat (#1548, #1450), and elsewhere the menu stayed where it opened (#1206).

## What changed

- `ViewFollow` (xr/): a panel stays still while the head looks around it, and
  once the head turns more than 35 degrees away it eases back in front of the
  view over a few frames and settles. Only the panel moves (CMF-8).
- The dev menu uses it everywhere while open. At the base it keeps the base
  place's height and distance from the seat's eye point, so it stays above the
  station screens, but turns to the head's heading (`DevMenu.target`).
- The "Update available" sign at the base takes its place on the head's
  heading and follows the same way while shown (`UpdateSign.follow_head`).
- The `menu_plate` acceptance check now reads the plate from the seat's eye
  point on the head's heading, since that is where the menu now opens.

## Tests

New `test_view_follow.gd`. `test_dev_menu_place.gd` and
`test_dev_menu_base_place.gd` updated from "stays where it opened" and "fixed
to the seat" to the new behaviour. The `menu_plate` step passes at every
preset.
