# Skins: making a pack

How to make a skin pack and try it on the headset. Skins are a developer feature for now
(decision record 0014): nothing in a player build lets a pilot load or make one.
Requirements SKN-1 to SKN-5, DEV-10 and NAM-3 apply.

## What a pack is

A skin pack is a folder named after its id, holding `skin.json` and PNG textures. It
changes how surfaces look and nothing else: no simulation state, and hazards, pickups and
robots are never skinned, so they stay readable under every pack (SKN-2). The look the game
ships with is the pack `default`, in `game/data/skins/default`.

`skin.json` names the pack and, for every slot it fills, the file and where it came from:

```json
{
	"id": "rust",
	"name": "Rust",
	"slots": {
		"cockpit.albedo": {
			"file": "cockpit.albedo.png",
			"source": "made on my PC from game/data/skin_prompts/cockpit.md (image cockpit.albedo.png)",
			"generator": "<model> in <runner>",
			"licence": "<the model's output licence>"
		},
		"cockpit.normal": ""
	}
}
```

An empty slot (`""` or left out) keeps the game's own pattern. Textures are square PNGs, a
power of two from 4 to 2048 pixels. The game refuses a broken pack, or one whose textures
need more memory than the budget, with the reason, and keeps `default` (SKN-3).
`game/view/skin_pack.gd` has the full format.

## The slots

The slots are listed in `game/data/skins/slots.json`. A slot is `<target>.<texture>`:

| Target | Surface | Size the pack script makes | One repeat covers |
| --- | --- | --- | --- |
| `mine_wall_rock` | mine walls, rock theme | 1024 x 1024 | 2 m |
| `cockpit` | cockpit frame and consoles | 512 x 512 | 0.5 m |
| `ship_hull` | the own ship's hull | 512 x 512 | 1 m |
| `base_walls` | home base walls | 512 x 512 | 2 m |
| `base_floor` | home base floor | 512 x 512 | 2 m |

### How the image lies on the ship's hull

The mine walls, cockpit and base surfaces lay their images straight on from whichever side
faces you. The ship's hull is rounded, so its image is laid along the ship instead (#1905):

- **Left to right in the image runs nose to tail.** A line drawn across the image from
  left to right becomes a straight line along the ship; draw panel seams that should run
  the length of the ship as horizontal lines.
- **Top to bottom in the image runs round the body**: from the spine along the top of the
  ship, down the right side, under the belly and up the left side back to the spine. The
  wings take the same image as seen from above, top to bottom running from the left
  wingtip to the right.
- **One repeat covers 1 m each way** (`tile_m` in `slots.json`). The ship is about 1.9 m
  from nose to tail, its body about 2.9 m round and its wings 2 m from tip to tip, so the
  image repeats about twice along the ship and three times round it. Keep panels to a few
  per repeat; a panel a quarter of the image wide is about 25 cm on the hull.
- Near the very nose and tail the lines running nose to tail draw together, as lines of
  longitude do at a globe's poles; those tips sit under the nose cone and engine.

Each target takes four textures: `albedo` (colour), `normal` (a tangent-space normal map),
`roughness` (greyscale, black glossy, white matt) and `emission` (black except what
glows). A pack that fills all twenty slots at these sizes uses about 45 MB of the 64 MB
budget (`max_pack_bytes`).

## 1. Make the images

Images come from a local image model on your PC, or from anywhere else as files. No online
service and no key: nothing in the repository or the build may hold one (DEV-10, SKN-5).

1. Open the target's prompt file in `game/data/skin_prompts/`, for example
   `cockpit.md`. It gives the size, the tiling, what keeps the surface readable in the
   headset, a prompt and a negative prompt.
2. Run the prompt in your local runner with its tiling or seamless option on. Add your own
   words (a colour, a mood, a material) and keep the rest.
3. Make the other maps of the same surface if you want them: a normal map and a
   roughness map from the runner's own steps or a converter, an emission map by hand.
4. Save each image as a square PNG named after its slot, in one folder:
   `cockpit.albedo.png`, `cockpit.normal.png`, `mine_wall_rock.albedo.png` and so on.
   Images larger than the slot's size are scaled down; make them at least that size.

**Nothing from the original games (NAM-3).** No names, levels, ships, logos, textures or
screenshots of the original Descent games may go into a prompt, be used as an input image,
or end up in a pack. Do not ask for another game's or film's look by name either. The unit
tests check the prompt files for the banned names; the rest is yours to keep to.

## 2. Make the pack

On Windows, from the repository folder:

```powershell
powershell -ExecutionPolicy Bypass -File tools\make_skin.ps1 my_images\rust rust `
  -Name "Rust" `
  -Source "made on my PC from game\data\skin_prompts" `
  -Generator "<model> in <runner>" `
  -Licence "<the model's output licence>"
```

It needs Python 3 (python.org, "Add to PATH" ticked) and nothing else; the work is done by
`tools/make_skin.py`, which uses only Python's standard library. Keep double quotes out of
the texts: Windows PowerShell 5.1 passes them on badly.

For every image the script:

- scales it to the slot's size (`texture_px` in `slots.json`) as a repeating tile, so a
  seamless image stays seamless; a non-square image is stretched, not cropped;
- checks the seam: how much more the image changes where it repeats than between any two
  neighbouring columns or rows inside it. Over `max_tile_seam_excess` (in `slots.json`) the
  image is refused as not tiling;
- adds its texture memory, counted as the game counts it, and refuses the pack over
  `max_pack_bytes`.

Only when every check passes does it write the pack, to `<the images folder's
parent>\rust` (or `-OutDir`), with `skin.json` naming the source, generator and licence of
each texture. A refused pack writes nothing and lists every problem, for example:

```text
Pack rust refused, nothing written:
  mine_wall_rock.albedo.png does not tile: it changes 0.214 more across its repeat than anywhere inside (limit 0.060)
```

An image whose name is not a slot, or that is not a PNG, is refused by name, so a typo
cannot drop a texture silently. A pack may not take the id of a pack in the build, such as
`default`.

## 3. Record it in `docs/licences.md`

A pack that is only tried on your headset needs nothing more. A pack that is committed to
the repository, or whose images are, needs a row in `docs/licences.md` before it merges:
the pack's path, the source, the licence and the generator (model and runner), as in the
rows already there. The values are in the pack's `skin.json`. If the runner or the model is
new to the project, its own licence goes in a row too.

## 4. Look at it on the PC

Before the pack goes to the headset, open it in the skin preview scene. It shows the pack
on the game's own assets and lighting, one view at a time: a mine tunnel, a mine room, the
cockpit (seated in the tunnel), the ship on its cradle and the home base walls and floor.
From the repository, with Godot 4 on the PATH:

```powershell
godot --path game res://view/skin_preview.tscn -- --skin=rust --skin-root=C:\path\to\my_images
```

- `--skin=<id>` is the pack's id; without it the preview shows `default`.
- `--skin-root=<folder>` is the folder that holds the pack's folder (the folder the pack
  script wrote `rust` into). Without it the pack is looked for in the build, then in the
  game's storage, as on the headset.
- Right and Left arrows step through the views. E switches between the normal lighting and
  the emergency lighting the mine takes once the reactor has died. The base views have no
  emergency lighting, because the game draws none there.
- T switches between your pack and `default` on the same view, so you can compare before
  and after; the caption says which one is shown.
- The panel in the top right says whether the pack is usable, each line PASS or FAIL with
  what was measured: the texture memory against the budget (the same number the game
  refuses a pack over), whether the pack names only skin surfaces (so hazards, pickups and
  robots stay as the game draws them), and whether the game's loader takes the pack. P
  hides and shows it.
- The tunnel view has a hazard (a fire), a pickup and a robot in it, drawn as in a run, so
  you can see by eye that they still stand out against your walls (SKN-2).

The pack is loaded exactly as the game loads it, so a pack the game would refuse is refused
here too: the caption shows the reason and the preview carries on with `default` (SKN-3).
The views and their camera poses are in `game/data/skins/preview_views.json`; move a camera
or add a view there, no code needed.

The same scene is a step of the m6 acceptance suite (`skin_preview` in
`game/acceptance/suites/m6/look.json`): it saves one screenshot per view and lighting with
`default`, as `m6/skin_preview_<view>_<lighting>.png` among the run's screenshots, then
`m6/skin_preview_toggled_default.png` after T and `m6/skin_preview_panel.png` with the panel. Where
nothing can be drawn (a headless machine) the step reports skipped, never passed.

## 5. Send it to the headset

With a debuggable build installed and the Quest on adb:

```powershell
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 my_images\rust
```

The pack lands in the game's storage, `user://meltdown_skins/rust`, beside the packs in the
build, with no new build (SKN-4). The dev menu's pack list, where packs are switched live,
is issue #1726. Until it lands, the pack can be applied from code with `Skins.apply("rust")`.

## Later

The preview's before / after toggle against `default` and its pass / fail panel (#1816),
and the Windows skin workbench that runs the local model from these prompt files, are later
parts of #1544 (decision record 0014). The pack
script stays the last step either way, and it takes images made anywhere.
