# The miners: `miners`

Prompt file for the skin slot target `miners` (#1990, part 3g of #1945; SKN-1, SKN-2,
SKN-5, SKN-6, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 25 cm per repeat.
- Where it is seen: on the trapped miners in the mine, on the body of the small escape
  pod each one sits in under its green rescue beacon; and at the home base, on the work
  suits of the rescued miners who stand and sit in the tavern as the crew.
- How it lies (#1990): **laid on each pod and each crew figure from outside, in its own
  space**, as on the robots, the guns and the hazards. On a side the image's top is the
  pod's or the figure's up and it reads unmirrored from outside; on the pod's top the
  image's top points to its front, the side with the lit window. A seated figure's
  thighs carry the image as they had it standing. One repeat covers 25 cm each way; a pod
  is about 60 cm wide and 85 cm long, a figure's chest about 40 cm wide.
- On the suits the image only lights and darkens the crew role's colour, from half at
  black to full at white, so a role always keeps its colour. On the trousers and on the
  pods the colour is the image's own.

## Readability

- A trapped miner must still read as someone to rescue under any pack. The green beacon,
  its ring, the pod's lit windows and the label naming the miner are drawn by the game
  from `miner_look.json` and `miner_label_look.json`, never from the pack; keep the pod's
  body mid to dark so the window and beacon stand out against it.
- Crew roles are told apart by their suit colour. Keep the image mostly light to mid grey
  in tone: a dark image dims every suit to half its role's colour.
- Seams, pockets, patches and padding at 3 to 10 cm; avoid fine repeating stripes, which
  shimmer at a distance.
- No glowing colours or anything that looks like a light: a glow on the pod could be
  taken for the beacon, or an orange one for the reactor.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `miners.albedo.png`: the colour, from the prompt below. On the role-coloured suit only
  its light and dark are read.
- `miners.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `miners.roughness.png`: greyscale, black glossy and white matt.
- `miners.emission.png`: black except what glows; keep glow small and dim, or leave it
  out.

## Prompt

```text
seamless tileable texture, heavy canvas work suit fabric, stitched seams, padded panels, worn patches, light grey, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, arrows, insignia, logo, watermark, vignette, perspective, faces, glowing lights, neon, warning stripes, bright colours, orange
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, mines, miners, hostages, robots, logos or textures, and no other game's or
  film's look by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
