# Home base walls: `base_walls`

Prompt file for the skin slot target `base_walls` (#1727, SKN-5, decision record 0014). The
method is in `docs/skins.md`.

- Size: **512 x 512 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 2 m of wall per repeat.
- Where it is seen: The walls of the home base room between runs, where the workbench, cradle and crew stand.
- How it lies (#1954): seen from inside the room, **the image's top is up and left to right
  runs left to right** on every wall, so it is never upside down or mirrored. One repeat
  covers 2 m each way. `docs/skins.md` has the details.

## Readability

- Quiet background for the base's panels and icons: medium-dark, low contrast.
- Large panels and ribs at 30 cm to 1 m read best at the distances seen in the base.
- Emission only for faint strip lighting along panel lines; nothing that competes with the station panels.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `base_walls.albedo.png`: the colour, from the prompt below.
- `base_walls.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `base_walls.roughness.png`: greyscale, black glossy and white matt.
- `base_walls.emission.png`: black except what glows; keep glow small and dim.

## Prompt

```text
seamless tileable texture, industrial hangar wall, large dark steel panels with recessed ribs, faint strip-light grooves, scuffed matte paint in charcoal and deep blue-grey, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, signs, numbers, logo, watermark, posters, windows, vignette, perspective, bright colours, faces, people
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, ships, logos or textures, and no other game's or film's look by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
