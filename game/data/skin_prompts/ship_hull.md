# Own ship's hull: `ship_hull`

Prompt file for the skin slot target `ship_hull` (#1727, SKN-5, decision record 0014). The
method is in `docs/skins.md`.

- Size: **512 x 512 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 1 m of hull per repeat.
- Where it is seen: The outside of the pilot's own ship: the canopy frame from inside and the whole ship on its cradle at the home base.
- How it lies (#1905): **left to right is nose to tail**, **top to bottom runs round the
  body** (spine, right side, belly, left side) and across the wings from the left tip to the
  right. One repeat covers 1 m each way: about two repeats along the 1.9 m ship and three
  round its body. Draw seams that should run the length of the ship as horizontal lines.
  `docs/skins.md` has the details.

## Readability

- Clearly a different material from the mine walls so the ship reads as the player's own: painted metal plates, not rock.
- Plate lines and wear at 10 to 30 cm; avoid fine repeating stripes, which shimmer.
- No hostile-looking markings and nothing resembling a robot's colours, so the own ship is never mistaken for an enemy.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `ship_hull.albedo.png`: the colour, from the prompt below.
- `ship_hull.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `ship_hull.roughness.png`: greyscale, black glossy and white matt.
- `ship_hull.emission.png`: black except what glows; keep glow small and dim.

## Prompt

```text
seamless tileable texture, painted metal spacecraft hull plating, long horizontal riveted panels, chipped pale grey and muted teal paint, light grime along seams, flat even lighting, orthographic, no shadows
```

## Negative prompt

```text
text, letters, numbers, insignia, logo, watermark, vignette, perspective, rust holes, bright red, warning stripes, faces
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
