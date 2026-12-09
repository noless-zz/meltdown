# Cockpit frame and consoles: `cockpit`

Prompt file for the skin slot target `cockpit` (#1727, SKN-5, decision record 0014). The
method is in `docs/skins.md`.

- Size: **512 x 512 pixels** (`texture_px` in `data/skins/slots.json`).
- Tiling: **seamless in both directions**, 0.5 m of panel per repeat.
- Where it is seen: The frame around the canopy and the console surfaces round the pilot, seen at arm's length the whole flight.
- How it lies (#2026, SKN-6): **read from the pilot's seat**. On the dash ledge, the
  canopy rim, the pillars and the shell beside you, the image's top is the cockpit's up
  and it reads unmirrored from the seat; on the roof and the floor the image's top points
  ahead, the way the ship flies. One repeat covers 0.5 m each way, from the eye point.
  The panel lines, bolts and edge highlights are drawn over the image. See "How the image
  lies on the cockpit" in `docs/skins.md`.

## Readability

- Calm and darker than the instruments: the dash read-outs, radar and warning lights must stay the brightest things in view.
- Small panel detail (seams, bolts, grip texture) at 2 to 10 cm, since it is seen close; no high-contrast stripes that strobe when the head moves.
- Emission only for tiny dim indicator dots, if any; nothing that reads as a warning light.

## The four images

Name each `<slot>.<texture>.png`; leave out any you do not make and the game keeps its
own pattern for it.

- `cockpit.albedo.png`: the colour, from the prompt below.
- `cockpit.normal.png`: a tangent-space normal map of the same surface (mostly
  `rgb(128, 128, 255)`), from the runner's normal-map step or a converter.
- `cockpit.roughness.png`: greyscale, black glossy and white matt.
- `cockpit.emission.png`: black except what glows; keep glow small and dim.

## Prompt

```text
seamless tileable texture, matte dark graphite spacecraft cockpit panel, subtle panel seams, small recessed bolts, fine rubberised grip pattern, slightly worn edges, flat even lighting, orthographic, no shadows, muted cool grey
```

## Negative prompt

```text
text, letters, numbers, labels, screens, buttons with symbols, logo, watermark, vignette, perspective, strong highlights, red lights, bright colours, faces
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
