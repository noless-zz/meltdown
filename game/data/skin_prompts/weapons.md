# Guns and shots: `weapons`

Prompt file for the skin slot target `weapons` (#1986, part 3c of #1945; SKN-1, SKN-2,
SKN-5, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 25 cm of metal per repeat.
- Where it is seen: The guns floating where a robot dropped them, slowly turning; and,
  only as brightness, along the glowing core of every shot in flight.
- How it lies on a gun (#1986): **laid on the gun from outside, in the gun's own space**,
  as on the robots and the reactor, the muzzle at the gun's front. On its sides the
  image's top is the gun's top and it reads unmirrored as you look at that side: seen
  from the gun's left, the image's left-to-right runs muzzle to breech; seen from its
  right, breech to muzzle. On its top and underside the image's top points to the muzzle.
  One repeat covers 25 cm each way; a dropped gun is about half a metre long, so the
  image shows about twice along it. `docs/skins.md` has the details.
- How it lies on a shot (#1986): the middle row of the colour image runs back along the
  core from its nose, 25 cm per repeat. Only its brightness is used: it dims the core,
  never below six tenths, and never changes its colour.

## Readability

- The pack dresses only the guns' metal bodies. Each gun's glowing core, each shot's
  colour, trail and muzzle flash, and a dropped gun's ring are drawn by the game from the
  weapon's own look and never taken from the image, so every gun and its shot is still
  known; keep the image quiet and mid to dark so a dropped gun's glow stays the brightest
  thing on it.
- A shot takes only the image's light and dark along its length: strong stripes make a
  shot flicker as it flies, so keep the middle row's brightness gentle.
- Panel lines, vents and wear at 2 to 10 cm; avoid fine repeating stripes, which shimmer
  at a distance.
- No glowing colours, warning stripes or anything that looks like a light or a shot: those
  are the game's.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `weapons.albedo.png`: the colour, from the prompt below. On a shot only its brightness
  is read.
- `weapons.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `weapons.roughness.png`: greyscale, black glossy and white matt.
- `weapons.emission.png`: black except what glows; keep glow small and dim. It never
  replaces a gun's core glow and never reaches a shot.

## Prompt

```text
seamless tileable texture, machined gunmetal casing, small panel seams and vents, dark steel and graphite, light scuffs, fine grime, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, faces, glowing lights, lasers, fire, warning stripes, bright colours
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, ships, robots, weapons, logos or textures, and no other game's or film's look by
  name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
