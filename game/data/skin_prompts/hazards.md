# Meltdown hazards: `hazards`

Prompt file for the skin slot target `hazards` (#1988, part 3e of #1945; SKN-1, SKN-2,
SKN-5, SKN-6, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 1 m per repeat.
- Where it is seen: the rock that falls in a cave-in and lies in the tunnel, the slabs
  of a collapsed ceiling or a blast door that came down, and the meltdown fires burning
  in the tunnels while the reactor runs down.
- How it lies on fallen rock and slabs (#1988): **laid on each piece from outside, in
  the piece's own space**, as on the robots, the reactor and the pickups. On its sides
  the image's top is up and it reads unmirrored as you look at that side; on its top and
  underside the image's top points to the mine's -Z. One repeat covers 1 m each way, on
  every side of a slab, however the slab is stretched.
- How it lies on a fire: the same rule in the flame's own space, but only the colour
  image's light and dark are used, as a pattern in the fire's glow. It dims the glow to
  no less than six tenths, and never below the dimmest the fire's own flicker reaches;
  it never changes the fire's colour, and never makes it brighter than it is.

## Readability

- A hazard must stay a hazard under any pack. The orange glow of a rock about to fall,
  the yellow of a slab about to come down, the see-through shell of a cave-in that held,
  a fire's cold blue and its particle flames and embers are drawn by the game from the
  look data and never taken from the image, so a coming danger is seen at once.
- The pack dresses only what has already fallen: keep it rock and rubble, mid to dark,
  so a fallen piece reads as solid and the warnings and fires stay the brightest things
  in the tunnel.
- Cracks, grit, broken faces and dust at 5 to 30 cm; avoid fine repeating stripes, which
  shimmer at a distance.
- No glowing colours, warning stripes, flames or anything that looks like a light: those
  are the game's, and they are how a pilot knows what is dangerous.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `hazards.albedo.png`: the colour, from the prompt below. On a fire only its light and
  dark are read.
- `hazards.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `hazards.roughness.png`: greyscale, black glossy and white matt.
- `hazards.emission.png`: black except what glows; keep glow small and dim. It adds to a
  fallen piece's own faint glow; it never reaches a warning, a held shell or a fire.

## Prompt

```text
seamless tileable texture, broken rock and rubble, cracked stone faces, grit and dust, dark grey and brown, flat even lighting, orthographic, no shadows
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
