# Art direction

Short notes on Meltdown's own visual designs, so later work reuses them instead of
inventing again. Everything here is original (NAM-3): nothing is traced from, or
proportioned after, a ship, robot or level from the original Descent games.

## The player ship: "the skiff" (#2372)

The agreed shape (owner's answer on #2240, `docs/look-feel-benchmark.md` Q1): compact, wide
and low, with side gun pods and a forward cockpit, our own design in the spirit of the
genre. It replaces "the kite" (#679), a swept delta with a tall dorsal fin, which the owner
did not want. The hull is `game/view/ship_look.json`; its proportions are held by the
file's `silhouette` limits (`game/view/ship_look_silhouette.gd`). The held map's ship
marker (`game/xr/map_ship_marker.gd`, #2648) draws the same outline in 60 triangles and is
held to the same limits.

- **Plan view (from above):** wider than it is long (span about 1.15 of length). A short
  oval body on the centre line, a blunt wedge nose ahead of it, and one straight, thin
  wing across the rear half carrying a long, round gun pod at each tip. The pods reach
  further forward than the wing, so the guns sit out at the sides, ahead of the pilot's
  shoulders.
- **Side view:** low: the hull is about a quarter as high as it is wide. The cockpit
  bubble sits forward, over the nose and the front of the body, and is the highest
  thing on the ship; a small upright fin rides on the rear of each pod. No dorsal fin.
- **Reading:** the bubble marks the front and the top; the two pods and their fins make
  it read as a fighting craft rather than a rocket. The single engine glows across the
  flat tail of the body.
- **Colour:** light grey metal hull, dark gunmetal nose and pods (the trim), orange
  accents on the pod fins and the fitting marks; the engine glow is blue.

Sketch (from above, nose up):

```
              /\
             /  \            nose: blunt wedge, dark
   ||       |(  )|       ||  ( ) = cockpit bubble, forward
   ||       |    |       ||
   ||=======|    |=======||  = = straight wing; || = gun pods
   |^       |____|       ^|  ^ = pod fins, aft
                ~~           engine glow
```
