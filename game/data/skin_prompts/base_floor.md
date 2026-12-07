# Home base floor: `base_floor`

Prompt file for the skin slot target `base_floor` (#1727, SKN-5, decision record 0014). The
method is in `docs/skins.md`.

- Size: **512 x 512 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 2 m of floor per repeat.
- Where it is seen: The home base floor under the ship's cradle, seen from standing and seated height.
- How it lies (#1954): **the image's top points to the back wall with the hangar door**.
  Standing on the floor facing the door, the image reads the right way up and not mirrored.
  One repeat covers 2 m each way. `docs/skins.md` has the details.

## Readability

- Darker than the walls so the room has a ground; worn but tidy.
- Deck plates and tread at 20 cm to 1 m; avoid fine grids, which shimmer when the head moves.
- No painted lines or arrows that look like directions or warnings.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `base_floor.albedo.png`: the colour, from the prompt below.
- `base_floor.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `base_floor.roughness.png`: greyscale, black glossy and white matt.
- `base_floor.emission.png`: black except what glows; keep glow small and dim.

## Prompt

```text
seamless tileable texture, heavy industrial hangar floor, worn dark steel deck plates with diamond tread, scuffs and faint oil stains, matte, flat even lighting, top-down orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, arrows, hazard stripes, painted lines, logo, watermark, vignette, perspective, bright colours, faces, people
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
