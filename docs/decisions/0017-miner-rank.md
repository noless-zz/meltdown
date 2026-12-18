# 0017 Miner rank, from the depth of the rescue

Date: 2026-12-18. Decided by the owner on issue #2550, relayed from his chat session of
17 Dec 16:07, 16:10 and 17:13 Israel time. The numbers are the Planner's proposal (issue
#2591). Recorded by a Builder run for issue #2591 (CRW-1, CRW-3, ARC-1, ARC-4). The
requirement wording is CRW-4 in `docs/requirements.md`, added in the same pull request.

It takes effect when the owner merges that pull request. Rank is not built before then.

## The owner's words

16:07, asked whether miners of the same role should differ in strength, and by what: "2550
how deep".

16:10: "rank the miners already on your crew get - ask planner to have natural distribution
of all ranks and roles to have a broad overview of all types and how it would look after a
while".

17:13, asked whether that spread goes onto his real saved crew or a preview crew: "real
crew".

## What he decided

- A miner's rank comes from how deep they were rescued. A higher rank adds more.
- The miners already on his crew get a natural spread of ranks and roles.
- That spread goes onto his real saved crew, for good.

## The five choices the Planner proposes (the owner may change any of them)

1. **Four ranks by rescue depth.** The depth is the level's number in its run, counted from 1.
   The bands are data.

   | Rank | Rescued on level | Adds, times the role's amount | Share of the crew already saved |
   | --- | --- | --- | --- |
   | 1 | 1 or 2 | 1 | 50% |
   | 2 | 3 or 4 | 1.25 | 30% |
   | 3 | 5 or 6 | 1.5 | 15% |
   | 4 | 7 and deeper | 1.75 | 5% |

2. **A higher rank adds more of its role's benefit:** rank r adds the role's amount times
   1 + 0.25 × (r − 1). The multipliers are data. The cap per benefit in
   `game/data/crew/roles.json` still holds for the whole crew, so CRW-3 stays true.
3. **A newly rescued miner** gets the rank of the depth they were rescued at, saved with them.
4. **The crew already saved is changed once.** When a profile without ranks is loaded, every
   miner gets a rank from the shares above, with at least one of each rank when the crew has
   four or more. Roles are dealt again the same way, so that every role is on the crew. The
   spread comes from a seed made from the profile, never from unseeded randomness (ARC-1).
   No miner is added or lost. A profile that has been changed is marked and never changed again.
5. **The badge** on a miner's chest shows the rank as a number of bars beside the role badge
   (#2539).

## What this means in play

Worked out from the data files as they are today:

- A first run has 3 levels, so it can give ranks 1 and 2. Rank 4 needs a run of at least 7
  levels, which opens after four completed runs. The longest run has 8.
- The caps are low, so rank mostly means that fewer miners fill a cap:

  | Role | Rank 1 adds | Rank 4 adds | Cap for the crew | Miners to fill it, all rank 1 | All rank 4 |
  | --- | --- | --- | --- | --- | --- |
  | Surveyor | map reveal | no more | 1 | 1 | 1 |
  | Shield Technician | 5 shield | 8.75 | 25 | 5 | 3 |
  | Cargo Rigger | 1 slot | 1.75 | 2 | 2 | 2 |
  | Reactor Hand | 5 seconds | 8.75 | 20 | 4 | 3 |

- **A Surveyor's rank changes nothing**, because the map reveal is either on or off.
- Dealing the saved crew's roles again can move the crew's totals up or down, where a benefit
  is under its cap.

## What stays open

Each has a default, so #2592 can be built if the owner merges without answering.

- **Do miners already on the crew keep the role they were rescued with?** The Planner read
  "all ranks and roles" as dealing the roles again. Default: deal them again (choice 4).
- **How roles are shared out.** "The same way" names no shares. Default, suggested by this
  Builder run: the role weights in `roles.json`, which new rescues already use (Surveyor 30,
  Shield Technician 25, Cargo Rigger 25, Reactor Hand 20), with at least one of each when the
  crew is at least as large as the list of roles.
- **Fractions.** Slots and seconds are whole numbers in the simulation, and 1.75 slots is not.
  Default, suggested by this Builder run: add up the crew's amounts for a benefit exactly, round
  the total to the nearest whole number (a half goes up), then apply the cap. One rank 3 or
  rank 4 Cargo Rigger then gives 2 slots. Rounding down instead would give 1, and a Cargo
  Rigger's rank would never matter.

## Carried out by

- #2592: rank in the save, benefits by rank, the one-time change to the saved crew.
- #2593: the rank bars on the miner.

## What does not change

Roles, their amounts, the caps and how a new rescue's role is picked stay as they are. No
existing requirement is reworded. Losing a run still never changes the crew (RUN-7).
