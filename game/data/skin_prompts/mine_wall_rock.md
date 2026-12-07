# Mine walls, rock theme: `mine_wall_rock`

Prompt file for the skin slot target `mine_wall_rock` (#1727, SKN-5, decision record 0014). The
method is in `docs/skins.md`.

- Size: **1024 x 1024 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 2 m of wall per repeat.
- Where it is seen: Every tunnel and room wall of the rock-themed mines, seen up close at speed and from across a room.
- How it lies (#1955): seen from inside the tunnel or room, **the image's top is up and left
  to right runs left to right** on every wall, so it is never upside down or mirrored. On
  floors and ceilings the image's top points one fixed way through the whole mine (the
  level's +Z), so it may lie turned to the way the pilot flies. One repeat covers 2 m each
  way. `docs/skins.md` has the details.

## Readability

- Mid-dark and low in contrast. Robots, pickups, hazards and the reactor must stand out against it under every light (SKN-2, GFX-5); bright or busy walls hide them.
- Coarse shapes the eye can track when flying fast: strata, cracks and plates about 10 to 50 cm across. Fine noise shimmers in the headset and is faded by the game at speed anyway.
- No glowing colours close to the warning red and amber of the alarm, or the pickup colours: keep any glow a dim cool tint.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `mine_wall_rock.albedo.png`: the colour, from the prompt below.
- `mine_wall_rock.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `mine_wall_rock.roughness.png`: greyscale, black glossy and white matt.
- `mine_wall_rock.emission.png`: black except what glows; keep glow small and dim.

## Prompt

```text
seamless tileable texture, rough dark grey-brown rock face of a deep industrial mine, layered strata, angular fractured plates, faint metallic ore flecks, worn tool marks, flat even lighting, top-down orthographic, no shadows, photographic detail, muted colours
```

## Negative prompt

```text
text, letters, logo, watermark, frame, border, vignette, perspective, horizon, sky, plants, bright colours, red glow, orange glow, people, faces, strong shadows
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
