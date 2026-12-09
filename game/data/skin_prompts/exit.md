# The exit: `exit`

Prompt file for the skin slot target `exit` (#1989, part 3f of #1945; SKN-1, SKN-2,
SKN-5, SKN-6, decision record 0014). The method is in `docs/skins.md`.

- Size: **256 x 256 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 50 cm per repeat.
- Where it is seen: the way out of the mine. The pressure iris of overlapping metal
  blades stands in the wall behind the ship's start, shut while the level is flown and
  open for the escape, inside the glowing ring of the exit sign.
- How it lies on the iris's blades (#1989): **laid on each blade from outside, in the
  blade's own space**, as on the robots, the guns and the hazards. On a blade's broad
  faces the image's top runs across the blade's width and it reads unmirrored from
  either side; it turns with the blade as the iris opens and shuts. One repeat covers
  50 cm each way; a blade is about 2.3 m long and 90 cm wide.
- How it lies on the sign's ring: **round the ring, as on the ship's hull round its
  body.** Left to right in the image runs round the ring, clockwise seen from inside the
  mine; top to bottom runs over the ring's tube from its outer edge to its inner edge, so
  at the ring's top the image stands upright and unmirrored to a pilot in the mine. The
  tube is only 8 cm thick, so there it shows as a band of light and dark more than as a
  picture, and only its light and dark are used: they set the ring's brightness, from
  three quarters at black to full at white, never its colour.

## Readability

- The way out must read as the way out under any pack. The sign's green ring and its EXIT
  text are the escape cue's light, drawn by the game from `escape_cue_look.json`; the
  image only brightens and darkens the ring, never changes its colour, and never reaches
  the text.
- Open and shut must read apart at a glance. How far the iris stands open is the turn of
  its blades, which the pack never changes; keep the blades plain metal, mid to dark, so
  a shut iris reads as a closed door against the lit ring and an open one as a clear
  hole through it.
- Plates, rivets, seams and wear at 5 to 20 cm; avoid fine repeating stripes, which
  shimmer at a distance, and avoid arrows or marks that would read as a direction to fly.
- No glowing colours or anything that looks like a light: the ring's glow is how a pilot
  finds the exit.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own look for it.

- `exit.albedo.png`: the colour, from the prompt below. On the ring only its light and
  dark are read.
- `exit.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter. It reaches the
  blades only.
- `exit.roughness.png`: greyscale, black glossy and white matt. It reaches the blades
  only.
- `exit.emission.png`: black except what glows; keep glow small and dim. It reaches the
  blades only, never the ring or the text.

## Prompt

```text
seamless tileable texture, heavy blast door metal plates, overlapping steel, rivets and seams, worn paint, dark grey, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, arrows, insignia, logo, watermark, vignette, perspective, faces, glowing lights, neon, warning stripes, bright colours
```

Add your own words to the prompt (a colour, a mood, a material) and keep the rest.

## Rules for every slot

- Original work only: nothing copied or imitated from the original Descent games, their
  levels, mines, exits, doors, robots, logos or textures, and no other game's or film's
  look by name (NAM-3).
- Seamless: the left edge must continue into the right edge and the top into the bottom.
  Ask the runner for a tileable or seamless texture (for example its "tiling" or
  "seamless" option); `make_skin.ps1` refuses an image with a visible seam.
- Square, at least the slot's size. Larger images are scaled down; smaller ones are
  scaled up and look soft.
- No text, letters, numbers, logos or faces in the texture.
- Lit flat and even, with no baked shadows, highlights or vignette: the game lights the
  surface itself, under normal and emergency light.
