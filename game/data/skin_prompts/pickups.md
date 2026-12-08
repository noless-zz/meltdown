# Component heaps and the salvage ring: `pickups`

Prompt file for the skin slot target `pickups` (#1987, part 3d of #1945; SKN-1, SKN-2,
SKN-5, SKN-6, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 25 cm per repeat.
- Where it is seen: the small heaps of components lying in the mine, slowly turning (cell
  salts, circuit shards, core glass, hull patches and scrap alloy), and the thin ring
  round a dropped gun that brightens as the ship comes within reach of it.
- How it lies on a heap (#1987): **laid on the heap from outside, in the heap's own
  space**, as on the robots, the reactor and the guns. On its sides the image's top is the
  heap's top and it reads unmirrored as you look at that side; on its top and underside
  the image's top points to the heap's front. One repeat covers 25 cm each way; a heap is
  about a third of a metre across, so the image shows a little more than once on it.
- How it lies on the ring: the same rule in the ring's own space, but only the colour
  image's light and dark are used: it dims the ring's own colour, never below six tenths,
  and never changes it. The ring's tube is only a few centimetres thick, so the image
  shows there as flecks, not as a picture.

## Readability

- The pack dresses only the heaps' bodies and the ring's metal. Each component kind's
  glowing pieces, in its own colour and shape, and the ring's glow are drawn by the game
  from the look data and never taken from the image, so the kinds are told apart without
  reading and the ring still shows how near a part is to being pulled in. Keep the image
  quiet and mid to dark so the glow stays the brightest thing on a heap.
- Scratches, dents, grime and small seams at 1 to 5 cm; avoid fine repeating stripes,
  which shimmer at a distance.
- No glowing colours, warning stripes or anything that looks like a light: those are the
  game's, and a kind's colour is how a pilot knows it.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `pickups.albedo.png`: the colour, from the prompt below.
- `pickups.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `pickups.roughness.png`: greyscale, black glossy and white matt.
- `pickups.emission.png`: black except what glows; keep glow small and dim. It glows on a
  heap's body only; it never replaces a kind's glowing pieces and never reaches the ring.

## Prompt

```text
seamless tileable texture, worn salvaged metal and composite, small dents and scratches, dull steel and dark grey, light grime, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, faces, glowing lights, neon, fire, warning stripes, bright colours
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, ships, robots, weapons, pickups, logos or textures, and no other game's or
  film's look by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
