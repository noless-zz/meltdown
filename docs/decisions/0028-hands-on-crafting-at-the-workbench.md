# 0028 Crafting at the Workbench is a short task for the hands

Date: 2026-12-28. Decided by the owner on issue #3040, relayed from his chat sessions of 25 and
27 Dec. The details are the Planner's proposal (issue #3201). Recorded by a Builder run for issue
#3201 (CRF-3, CRW-2, CRW-3, LOT-2, DEV-4). The requirement wording is CRF-8 in
`docs/requirements.md`, added in the same pull request, as record 0012 asks.

It takes effect when the owner merges that pull request. The task is built in M4b, which opens
when gate G6 closes. Record 0027 is kept for the saved team run (#3206).

## The owner's words

25 Dec: "We'll work on workbench later but is should also move in g4b to mini game in workbench
to craft a new device".

27 Dec, asked whether a poor round may lose components, and whether a good round makes the device
better: "poor takes longer but perfect can improve states by a small margin". Read back to him as
"a poor round only takes longer; a perfect round can improve the item's stats by a small margin",
and confirmed with "Yes".

## What his words settle

- In M4b, crafting at the Workbench becomes a small game played with the hands.
- A poor round loses no components. It only takes longer.
- A perfect round can improve the item's stats by a small margin.

## The Planner's proposal (the owner may change any of it)

1. **The margin is at most 5%, on one number the item already has**, written like a trait (LOT-2).
   It comes on top of what the maker and the element give, and counts once.
2. **CRW-3 holds.** The best item that the seed sweep of #2167 flies has the margin of a perfect
   round too, so the sweep judges both together.
3. **What was crafted before** stays as it is.
4. **Seated and on every preset:** all of it within arm's reach, the view never moved, one hand is
   enough, and either hand will do (CMF-3, CMF-11, PLT-5). Margin and timings are the same on every
   preset (CMF-6).
5. **It can be skipped.** One press crafts the plain item, without the margin, for the same
   components. Nobody is kept from an upgrade by a task they cannot or do not want to do. CRF-8
   does not name this, so it can change without a new wording.
6. **Where chance comes in.** The round is the pilot's hands, not the simulation. Its result is
   saved with the item, and a run reads only the item (ARC-1, ARC-2). The margin is not drawn, so
   it is no part of the item's roll (LOT-1), which still comes from its seed.

"Plain" here means without the margin. A skipped craft still gets its maker and its element's
traits (LOT-1, LOT-3).

## What 5% means in play

Worked out from the data files as they are today, for an item with no traits:

| Item | Number | Plain | After a perfect round |
| --- | --- | --- | --- |
| Slug Thrower | damage of a shot | 30 | 31.5 |
| Shield Capacitor | the ship's shield | 60 | 63 |
| Layered Plating | the ship's hull | 125 | 131.25 |

- **Fire rate suits the margin badly.** It is counted in whole ticks, and 5% of the Needle Gun's 4
  or the Ember Coil's 8 is less than half a tick, so nothing would change.
- **The four utility modules have no such number** (Look-Aim Gimbal, Aim Assist Lens, Wide Radar,
  Mine Scanner). LOT-2 names none of theirs, and CMB-6 asks that look-aim is the same however the
  pilot has it.

## What stays open

Each has a default, suggested by this Builder run, so the work can be planned if the owner merges
without answering.

- **Which number a perfect round improves.** Default: one fixed number for each kind of item, set in
  data and shown before the round: damage for weapons, the shield for shields, the hull for hull
  parts, and afterburner use for engines, the one engine number planned for traits (#2154). The
  Lumen Dart is a flare and does no damage, so it gets shot speed.
- **Utility modules.** Default: they are crafted by hand too, but a perfect round gives them nothing,
  and the bench says so before the round.
- **What "longer" means.** Default: a mistake adds some seconds to the task itself. There is never a
  wait after it, and no clock runs while the game is closed.
- **Leaving in the middle.** Default: the components are spent when the item is made, at the end. A
  pilot who leaves before that has spent nothing and made nothing.
- **What the hands do, and how long a round takes.** Not decided. The Planner proposes it when M4b
  opens.

## What does not change

Costs, the tech tree and what each upgrade needs (CRF-6, CRF-7) stay as they are, and a crafted
upgrade is still permanent (CRF-3). Nothing is crafted in the mine (LOT-4). No existing requirement
row is reworded; M4b's line in section 9 names CRF-8.
