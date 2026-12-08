# Robot hulls: `robots`

Prompt file for the skin slot target `robots` (#1984, part 3a of #1945; SKN-1, SKN-2,
SKN-5, decision record 0014). The method is in `docs/skins.md`.

- Size: **512 x 512 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 0.5 m of hull per repeat.
- Where it is seen: The bare metal of every robot type's body, in the mine, lit by the
  pilot's headlight and the mine's lights. One image dresses all six types.
- How it lies (#1984): **laid on the robot from outside, in the robot's own space**. On
  its front, back and sides the image's top is the robot's up and it reads unmirrored as
  you look at that side. On its top and bottom the image's top points the way the robot
  faces. A rounded robot takes the side it leans most towards, as a box around it would.
  One repeat covers 0.5 m each way; most robots are 0.7 to 1.8 m across, so the image
  repeats one to four times across a side. `docs/skins.md` has the details.

## Readability

- The pack dresses only the bare metal between each type's own markings. The type's
  glowing accent lines, its face plate, eye and thrusters are drawn over the image by the
  game, so types stay told apart; keep the image quiet enough that those read first.
- Mid to dark tones with modest contrast: no large bright areas that compete with the
  type colours, and no pure black that hides the robot's shape in the dark.
- Plate lines and wear at 5 to 20 cm; avoid fine repeating stripes, which shimmer at a
  distance.
- No colours that read as one robot type's (strong red, orange, green, cyan or violet
  stripes), and nothing that looks like an eye, a light or a face.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `robots.albedo.png`: the colour, from the prompt below.
- `robots.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `robots.roughness.png`: greyscale, black glossy and white matt.
- `robots.emission.png`: black except what glows; keep glow small and dim. It glows only
  on the bare metal, never on the type's lines or face plate.

## Prompt

```text
seamless tileable texture, industrial machine armour plating, small bolted panels, dark gunmetal and worn grey steel, scuffed edges, faint grime in the seams, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, faces, eyes, glowing lights, bright colours, warning stripes, red, orange, green, cyan, violet
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, ships, robots, logos or textures, and no other game's or film's look by name
  (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
