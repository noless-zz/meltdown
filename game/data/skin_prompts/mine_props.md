# Meltdown mine room props: `mine_props`

Prompt file for the skin slot target `mine_props` (#2451; SKN-1, SKN-2, SKN-5, SKN-6,
decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 1 m per repeat.
- Where it is seen: the large props that dress the mine's rooms: steel girders and
  columns, pipes along the ceiling and floor, machinery housings and tanks, and rock
  outcrops on the floors and ceilings (`game/view/room_props.json`). One image covers all
  of them, the steel, the painted metal and the rock alike, and **the game tints it by each
  one's own colour** (#2661): grey-blue steel, ochre paint, brown rock.
- How it lies (#2451): **laid on each prop from outside, in the prop's own space**, as on
  the robots, the reactor and the fallen rock. On its sides the image's top is up and it
  reads unmirrored as you look at that side; on its top and underside the image's top
  points to the mine's -Z. One repeat covers 1 m each way, counted from the prop's centre,
  so a 20 m girder shows it twenty times along its length. A pipe or a rock takes the side
  it leans most towards, as a box around it would.

## Readability

- The props are scenery: they give a room its size and shape at a glance and must never
  be mistaken for something that matters in a fight. Keep the image **mostly neutral,
  around mid grey**, worn metal and stone, with no glowing colours, warning stripes or anything that looks like a
  pickup, a robot's light or a hazard.
- The room's own light still falls on the image and darkens each prop towards its foot,
  so the shapes read in the dark; an image that is too dark makes them vanish into the
  walls.
- Bolts, seams, scratches, worn paint and grit at 5 to 30 cm; avoid fine repeating
  stripes, which shimmer at a distance.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `mine_props.albedo.png`: the colour, from the prompt below. The game multiplies it by the
  steel's, the paint's and the rock's own colour. Mid grey, `rgb(128, 128, 128)`, shows that
  colour as it is without a pack; darker and lighter parts darken and lighten it. A strong
  colour in the image mixes with all three and makes them harder to tell apart.
- `mine_props.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `mine_props.roughness.png`: greyscale, black glossy and white matt.
- `mine_props.emission.png`: black except what glows; keep glow small and dim, or leave
  it out. It adds to the room's light on the prop.

## Prompt

```text
seamless tileable texture, worn industrial metal plates with bolts and seams, scratched paint, grit and dust, neutral mid grey, little colour, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, faces, glowing lights, neon, fire, lava, warning stripes, bright colours
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, mines, hazards, robots, logos or textures, and no other game's or film's look
  by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
