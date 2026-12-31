# 0020 M5 is shared between the Duet team and the Builder lanes

*Replaced by decision record 0030 (#3300): since 29 December the scheduled Builders do all of M5.*

Date: 2026-12-23. Decided by the owner in his chat session (about 16:25 Israel time), issue #2925.
It takes effect when the pull request that adds this file merges. It replaces the part of
record 0016 that gives all of M5 to the Duet team. The rest of 0016 holds.

## The owner's words

"what about help duet close m5 also... im missing some key featuers/stability to play with my
son and duet is quite expensive so i cant budget it as much as i do here"

"can we re-split the task via a planner run so lane a-c and duet work toghther?"

## Decision

One issue has one owner: the Duet team or a Builder lane, never both.

- **Duet team** keeps the label `team-2` on: finding, joining and the lobby (#2297, #2701,
  #2702), the flow checker (#2697), other ships' sounds (#2742, already in pull request #2922),
  and gate #2312 with its checklist.
- **Builder lanes** take: #2743, #2744, #2921 and #2703. The Planner removes `team-2`, keeps
  milestone M5, and gives each `ready` and one lane like any other issue.
- **The Planner** may shape, label and lane the M5 issues listed for the Builders, and no other
  `team-2` issue.
- **New co-op issues** (playtest notes included): about finding, joining or the lobby, they go to
  Duet (`team-2`, M5). Anything else the Planner puts in a lane. It may move an issue from Duet
  to a lane only when the owner asks.
- **Files.** The two still do not edit the same files. The Planner lists the files each lane owns
  in the Status issue; where a lane issue needs a file of an open Duet pull request, it waits
  with an `After #<n>` line.
