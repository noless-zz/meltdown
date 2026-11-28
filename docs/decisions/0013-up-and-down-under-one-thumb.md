# 0013 Up and down under one thumb, boost on X, Y free

Date: 2026-11-28. Decided by the owner on issue #1542, relayed from his chat session of
28 Nov 14:12 Israel time (build `bce5522`, two headset recordings of the home base and one
mine run). Recorded by a Builder run for issue #1542 (PLT-5, FLT-1, FLT-2, ARC-3, DEV-1).

## The owner's words

"Button layout should change to A down, not Y. B should stay up and X can be boost."

## Decision

The face buttons in flight, thumbsticks default layout, right-handed:

| Button | Before (records 0004, 0011) | Now |
| --- | --- | --- |
| B (right upper) | up | up (unchanged) |
| A (right lower) | boost | **down** |
| X (left lower) | free | **boost** (hold; still gives full forward thrust) |
| Y (left upper) | down | **free** for later use |

Up and down now sit together under the right thumb.

**Left-handed mode** swaps each with its twin, as before: Y up, X down, A boost, B free.

Nothing else in the layout moves: sticks, grips, triggers, both stick clicks and the left
menu button are as records 0004, 0009 and 0011 leave them. Every action stays remappable
in the layout file (PLT-5).

## Two choices made by the Planner, for the owner to overrule

The owner's words cover the default layout. The Planner chose the rest so that boost is one
button in every control scheme:

1. **Paired layout** (`thumbsticks_paired.json`): its pairs stay as they are (B up and the
   right grip down; Y roll left and the left grip roll right). Boost moves from A to **X**.
   A is the free button in this layout.
2. **Gripped scheme**: the afterburner moves from Y to **X**, now that X is free again
   (record 0011). `GrippedSampler.AFTERBURNER_BUTTON` stays the one place it is named.
   Y and A are free in this scheme.

## What does not change

- **Menus, the home base and the shaft choice.** A still confirms there (record 0009).
  Which hand points and confirms is the subject of #1496 and #1538, not of this record.
- **The menu's seed steps.** "Seed +1 / -1" stay on B / Y. There they are plain buttons
  that step a number, not "up" and "down" of the ship, so Y keeps that one job in the open
  menu while it is free in flight.
- **Replays and pinned hashes.** Replays record `ShipInput`, not buttons. The two scripted
  control files of the M1 hand steps (`m1_controls.controls.json` and its mirrored twin) do
  press buttons; they now press the new ones and give the same flight and the same hash.
- **`docs/requirements.md`.** It names no buttons, so it is not touched.

## Keyboard (flat build)

The keys the player uses in flight do not change: R is up, F is down, Shift is boost. Each
key follows the button it stands in for: R presses B, **F presses A**, **Shift presses X**.

One consequence, on the flat build only: a key reaches the menus as its button, and A
confirms there. So in the menu, at the base and at the shaft choice **F now confirms and
Shift no longer does**, and no key presses Y (the menu's "seed -1"). The shaft choice's
flat prompt says "F: fly" accordingly. Whether the keyboard should get its own confirm key
is left to follow-up issue #1569; it does not affect the headset.

## What this amends

Neither earlier record is edited; this record overrides the parts listed here.

**In 0004 (default controller layout):**

- No longer holds: "Boost is **hold A**". Boost is hold X. Hold, not toggle, still holds.
- No longer holds: "**Down is on Y**, mirroring up on B" and the 2026-11-19 amendment's
  "up (B) and down (Y) sit on the upper button of each hand". Down is on A, below up.
- The layout table's rows for A and Y, and the left-handed paragraph ("X boosts, Y moves up,
  B moves down"), are replaced by the table above.
- The paired layout's "A boost" becomes X boost.
- The gripped-stick section's "afterburner ... **Y** (B in left-handed mode)" becomes X (A
  in left-handed mode).
- The keyboard section's "R / F press B / Y" and "Shift presses A" become R / F press
  B / A and Shift presses X.
- Still holds: "Boost gives full forward thrust" and "Pulling the stick back wins over
  boost", now on X. Still holds: up and down are on/off buttons, not analogue.

**In 0011 (both primaries fire, a slot popup, and X retired):**

- No longer holds: "X is free for future use". X boosts. Y is the free button now.
- Still holds: X is not the comfort preset button; the preset is chosen in the menu.
- Everything about firing and slotting is unchanged.

## Carried out by

Issue #1542 (lane-c): the two layout files and the built-in default, the gripped scheme's
afterburner button, the keyboard keys, the control labels (which follow the layout, so Y
carries no label and X reads "boost" in right-handed mode, B and A in left-handed mode),
the two M1 control files and the unit tests.

## Headset check

One session, right-handed and once left-handed:

- Up (B) and down (A) are both under the right thumb and are not confused with each other.
- Boost on X from a standstill moves the ship forward; pulling the left stick back while
  holding X still reverses.
- Y does nothing in flight and carries no label. In the open menu B / Y still step the seed
  and A still confirms.
- The labels on both controllers name the new buttons.
