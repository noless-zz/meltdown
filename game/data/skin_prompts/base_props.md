# The home base props: `base_props`

Prompt file for the skin slot target `base_props` (#1991, part 3h of #1945; SKN-1, SKN-2,
SKN-5, SKN-6, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 50 cm per repeat.
- Where it is seen: in the home base around the seated pilot, on the cradle the ship
  rests on, the tool racks on the right wall and the tall rack on the far left, the
  pedestal under each station's screen, and the posts and lintel framing the shaft mouth.
- How it lies (#1991): **laid on each piece from outside, in its own space**, as on the
  robots, the guns and the miners' pods. On a side the image's top is the piece's up and
  it reads unmirrored from outside; on a top or bottom the image's top points to the
  piece's front. On a station's pedestal the side facing the seat shows the image the
  right way up and unmirrored. One repeat covers 50 cm each way; a pedestal is 30 cm
  wide, a cradle arm 1.8 m long, a shaft post 1.9 m tall.
- The room's own wear, panel seams and bare metal edges are drawn over the image.

## Readability

- The station screens must stay the easiest thing in the room to read. Their words, the
  frame marking the chosen station, the shaft mouth's amber rim, the tools and the
  cradle's glowing pad are drawn by the game, never from the pack; keep the image mid to
  dark in tone and low in contrast so the pedestals sit quietly under the screens.
- Painted metal, scuffs, bolts and panel lines at 3 to 15 cm; avoid fine repeating
  stripes, which shimmer at a distance.
- No glowing colours or anything that looks like a light or a screen: a glow on a
  pedestal could be taken for a station, an amber one for the shaft mouth.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `base_props.albedo.png`: the colour, from the prompt below.
- `base_props.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `base_props.roughness.png`: greyscale, black glossy and white matt.
- `base_props.emission.png`: black except what glows; keep glow small and dim, or leave
  it out.

## Prompt

```text
seamless tileable texture, painted industrial steel, bolted plates, scuffed edges, chipped paint, dark grey green, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, arrows, insignia, logo, watermark, vignette, perspective, faces, glowing lights, neon, screens, warning stripes, bright colours, orange
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, mines, hangars, robots, logos or textures, and no other game's or film's look
  by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself.
