# The reactor machine: `reactor`

Prompt file for the skin slot target `reactor` (#1985, part 3b of #1945; SKN-1, SKN-2,
SKN-5, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 1 m of metal per repeat.
- Where it is seen: The reactor at the heart of every mine: the ribbed housing around its
  glowing core, its two caps and the coolant pipes running out to the rock. After the
  reactor dies the same image dresses its wreck, darkened and scorched.
- How it lies (#1985): **laid on the reactor from outside, in the reactor's own space**,
  as on the robots. On its ribs, the caps' rims and the pipes the image's top is the
  reactor's up and it reads unmirrored as you look at that side. On the caps' tops and
  bottoms the image's top points to the reactor's -Z. A rounded part takes the side it
  leans most towards, as a box around it would. One repeat covers 1 m each way; the
  reactor is about 4 to 6 m across, so the image repeats a few times around it. The
  wreck's knocked cap keeps the picture it had in place, askew with it. `docs/skins.md`
  has the details.

## Readability

- The pack dresses only the machine's metal. The core, its orange pulse and light, and the
  wreck's flames are drawn by the game and never taken from the image, so the reactor still
  reads as the heart of the mine; keep the image quiet and mid to dark so the core's glow
  is the brightest thing in the room.
- On the wreck the game darkens the image to a quarter and draws it matt, so a dead reactor
  reads as burnt out whatever the pack. Do not rely on bright colours to show on it.
- Plate lines, bolts and wear at 10 to 40 cm; avoid fine repeating stripes, which shimmer
  at a distance.
- No orange or red glow, warning stripes or anything that looks like fire or a light: those
  are the core's and the wreck's.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `reactor.albedo.png`: the colour, from the prompt below.
- `reactor.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `reactor.roughness.png`: greyscale, black glossy and white matt.
- `reactor.emission.png`: black except what glows; keep glow small and dim. It never
  replaces the core's glow, and on the wreck it is darkened with the rest.

## Prompt

```text
seamless tileable texture, heavy industrial machine casing, thick riveted steel plates, dark grey and blue-grey metal, worn paint, grime in the seams, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, faces, glowing lights, fire, flames, warning stripes, orange, red, bright colours
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, ships, robots, reactors, logos or textures, and no other game's or film's look by
  name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
