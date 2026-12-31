# 0029 A pilot who is out watches the others from a control room

Date: 2026-12-28. From the owner's words of 25 to 27 December (#3163). Recorded by the Builder run for #3198
(MP-1, MP-10, COOP-3, COOP-4, CMF-3, CMF-8, MP-2).

## The owner's words

25 Dec, out of the mine and waiting: "there should be some way to see how he's flying and maybe see third
person of him". 26 Dec: "Yes file 3rd person or control room view so escaped pilot aren't stuck".
27 Dec, asked whether he means a dark control room with a large screen that shows the teammate from behind:
"yes, with option to switch view and watch different perspectives".

## Decision

1. **The view stays on a screen.** The watcher sits still in a closed dark room, on every preset the same, and
   only the picture moves. CMF-8 is unchanged.
2. **Who:** a co-op pilot who has escaped, or whose ship is lost, with or without a pod, while somebody else
   still flies. Never in solo.
3. **It comes by itself after 5 seconds** of today's words ("You are out", or the pod's). The view goes dark in
   0.5 seconds and the room comes up in another 0.5. The numbers are data: `data/coop/watch.json`.
4. **The confirm button** goes back to the words, and pressed again to the screen.
5. **The stick:** right is the next view and left the one before, of three: from behind, from the seat, from ahead.
   Up is the next pilot still flying and down the one before.
6. **When the watched pilot escapes or is lost,** the next one still flying is shown in the same view.
7. **It ends** with the level, in one dark with the escape or lost screen; at once when a tow puts the pilot back in
   their ship; and when the pilot goes home.

## The Builder's readings, the owner's to overrule

- A press while the words still stand brings the room at once. After a press nothing comes or goes by itself
  until the pilot is out the next time.
- Either stick does, as neither flies anything then.
- The five seconds stand still while the menu is open, so the room never closes a menu.
- While the host is silent the room gives way to the cockpit, where "Waiting for the host" is shown as before,
  and comes back with the host. A frozen picture would say less.
- Hull, shield and who still flies are the agreed game's. Where the ship is drawn is the guess that every
  teammate is drawn by (record 0021), so the picture is as smooth as the pilot's own view of a teammate.

## Not decided here

What the picture costs on the headset (#3199).

## Added for #3200 (2026-12-29): what the watcher hears

While the screen shows a ship, the mine is heard from that ship, with left and right as the picture has them. From
ahead they are therefore the other way round than for the watched pilot. The mine plays `mine_quieter_db` (8 dB,
`data/coop/watch.json`) quieter than in flight, so voices come first; music and the menu are as loud as ever. The
watcher's own ship is silent. A teammate who is out too is heard close by, wherever they left the mine. This part is
the Planner's addition and the number the Builder's guess, both the owner's to overrule.

## Added for #3256 (2026-12-31): what the watcher's own view draws

While the room is whole the pilot's own camera draws only what the base's camera would: the room, the hands, an open
menu and the signs that are up everywhere (`WatchOwnView`). The mine is drawn for the picture on the screen alone. During
the fades it is drawn for both, as before.
