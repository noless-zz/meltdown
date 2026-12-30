# 0031 Pilots visit each other's base, and hand over components and miners at a terminal

Date: 2026-12-30. Decided by the owner on issue #3129, relayed from his chat sessions of 26 and
29 Dec. The details are the Planner's proposal (issue #3290) unless marked otherwise. Recorded by
a Builder run for issue #3290 (MP-1, COOP-5, CRW-2, CRW-3, CRF-2, DEV-4). The requirement wording
is COOP-7 and COOP-8 in `docs/requirements.md`, added in the same pull request, as record 0012
asks.

It takes effect when the owner merges that pull request. **The terminal is not built before
then.** The visit is built beside it (#3291 to #3299), as MP-1, MP-10, CRW-2 and CMF-8 already
allow it.

## The owner's words

26 Dec: "also missing in coop home base sharing so once in same lobby pilots can visit each other
base".

29 Dec: "3129 should allow a connection between the bases like a dock and allow travel between, no
changes allowed but a terminal that can transfer resources and miners one both side approve and
free travel to view each other base". "One both side approve" is read here as "once both sides
approve".

The same day the chat session suggested that pilots see each other in the base as bodies, with
voice, and that the team launches from the host's base. He answered "Agree".

## What his words settle

- Pilots in one lobby go to each other's base through a dock, freely, to look.
- A visitor changes nothing there. The one exception is a terminal.
- The terminal moves components and miners, and only when both pilots approve.
- Pilots see each other in the base and can talk. The team launches from the host's base.

## The Planner's proposal for the terminal (the owner may change any of it)

1. **What can be handed over:** banked components and miners. Crafted upgrades stay with the pilot
   who made them. So do rolled weapons and parts (LOT-5), once M4b brings them; that half is this
   Builder run's addition.
2. **One list for both.** Each pilot adds from their own store only. Any change to the list takes
   back both approvals, so both always approve the same list.
3. **Only in the lobby, before the launch.** A launch closes a list that is still open, and
   nothing on it has moved.
4. **Nothing is lost or doubled** when a headset drops out in the middle. See below.
5. **A miner keeps their role, rank and story.** See below.
6. **The caps hold.** What a whole crew can add is limited in `game/data/crew/roles.json`, however
   the miners came to it (CRW-3).

## When a headset drops out in the middle

This is the Builder run's worked-out form of proposal 4. No two headsets can save at exactly the
same moment, so one of the two saves decides:

1. Both have approved. **The first pilot's** save sets aside what they give: it leaves their store
   and waits in a pending deal in the same save, with the list and the deal's own number.
2. Only then does **the second pilot's** save take the whole deal at once, what they give and what
   they get, and note the deal's number. This one write decides that the deal is done.
3. The first pilot's save hears of it, takes what they get, and closes the pending deal. The
   second pilot's note is dropped when that has been confirmed.

Each step is one write of the save, and a save is already written so that a crash leaves either
the old one or the new one whole (`SafeFileWrite`).

| The link or a headset drops | First pilot | Second pilot | At their next contact |
| --- | --- | --- | --- |
| before step 1 | unchanged | unchanged | nothing to do |
| after step 1, before step 2 | goods set aside | unchanged | no note of the deal, so the first pilot takes the goods back |
| after step 2, before step 3 | goods set aside | done | the note is there, so the first pilot's half is finished |

- "Next contact" is the next lobby with both of them in it. It happens by itself, and both are told.
- The second pilot never does step 2 for a deal whose connection has gone, so the answer "no note"
  is final.
- Goods set aside can be neither used nor given away until then. The terminal shows them.
- To know each other again, each profile needs a lasting number of its own. The game has none
  today: a lobby gives a player a number for that lobby only.
- A deal that is still pending is never finished in the mine, so nobody's crew changes in flight.

**The case that cannot be closed:** the two never meet again, or one of the saves is gone for
good, as after a reinstall. The first pilot's headset cannot find out whether the other one
finished. Taking the goods back could double them, and dropping them could lose them. Also, a
pilot who copies an old save back over a new one can double things. Nothing on a headset prevents
that, with or without the terminal.

## How a miner keeps their story

Today a story is not saved. `CrewStories` works it out from the profile's seed and the miner's
place in the crew, counting the stories told before that place. So a miner who left would change
the stories of everyone after them, and in the new base would tell another story themselves.
CRW-5 says that a miner always has the same one. Therefore:

- **The save remembers the place a miner left**, with their role, in a list that only the stories
  read. Everyone who stayed keeps their place and their story, and nothing else counts the one who
  left.
- **The miner takes their story along.** It is saved with them. They join at the end of the new
  crew, as a rescued miner does.
- Role and rank are saved with each miner already (CRW-4) and go along. The miner's id is given
  anew, because ids are unique only within one profile.

The base card of #3291 works out the stories from seed and roles in the same way. It has to carry
the empty places and the stories brought along from the day the terminal is built.

## What a new pilot could be given (CRW-3)

Worked out from the data files as they are today:

- **Miners.** Twelve miners of rank 1 fill every cap, or eight of rank 4. The most any crew adds is
  25 shield, 2 salvage slots, 20 seconds of meltdown and the map reveal. A new pilot would have
  that on their first run instead of after many. It is never more than an old crew has.
- **Components.** All 33 upgrades together cost 160 components: 55 Scrap Alloy, 48 Circuit Shards,
  41 Cell Salts and 16 Core Glass. A new pilot who is given these can craft the whole tree on the
  first evening, in the tree's order (CRF-6).
- **CRF-7 becomes weaker for the one who receives.** It says that progress in the tree follows
  progress in depth, and given components skip the depth. Co-op already does this in part: the
  host's finished runs set the length of the run, and everyone present at an escape banks the same
  components.

## What stays open

Each has a default, so the terminal can be planned if the owner merges without answering.

- **A limit on components for each evening?** Default, the Planner's: none, as it is a family game.
  The other three defaults are suggested by this Builder run.
- **Must both pilots stand in the same base?** Default: yes, in either of the two. Each base has
  its terminal by the dock.
- **May one side give and get nothing back?** Default: yes. Both still approve.
- **What happens to goods set aside for a pilot who never comes back?** Default: they stay set
  aside. The other choice is a button that takes them back after a question, which can double them.

What the terminal looks like and how it is used by hand are not decided here.

## How it fits the other requirements

- **CRF-2, RUN-7:** only banked components can be given, never those of a run under way. Losing a
  ship still costs neither crew nor banked components.
- **CRW-1:** a miner's benefit goes with them. It counts for the new crew from the next launch, and
  no longer for the old one.
- **COOP-5:** what a co-op run earns is still saved to every participant. Pilots may give it away
  afterwards.
- **MP-2:** the terminal changes two profiles and never the simulation. A run reads the profile at
  its launch, as today.
- **CMF-3, CMF-8:** the dock is a hatch with a short fade behind it on every preset, the Planner's
  reading on #3129, so the view is never moved. COOP-7 only says "a dock", so this can change
  within CMF-8 without a new wording.

No existing requirement row is reworded. M5's line in section 9 names both new ones. Gate G5's
criteria stay as they are.
