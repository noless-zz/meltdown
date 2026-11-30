# 0014 Skins, as a developer feature first

Date: 2026-11-30. Decided by the owner on issue #1544, relayed from his chat session of
28 Nov 14:57 and 15:07 Israel time. Recorded by a Builder run for issue #1560 (DEV-4,
ARC-4, ARC-3, NAM-3). The requirement wording is the SKN group in section 5 of
`docs/requirements.md`, added in the same pull request.

## The owner's words

28 Nov 14:57: "Skin idea for now let's test it for dev and allow later public access to
pilots, for now enable function and prompt process and method to load via dev new skins".

28 Nov 15:07, asked "generate images on your PC with a local model, as suggested?": "Agree",
and: "build a windows tool to run local AI and has the assets to simulate the generated
skins to validate look".

## Decision

Skins are built now, for the developer only. Pilots get access later.

1. **The skin function (SKN-1, SKN-2, SKN-3).** Surfaces take their look from named slots
   filled by a skin pack: a folder with a manifest (`skin.json`: id, name, the slots it
   fills, source, generator, licence) and its textures. The first slots are the mine walls
   per theme, the cockpit, the own ship's hull, and the home base walls and floor; robots
   and icons come later. The default look ships as the pack `default`. Packs live in
   `view/` and `xr/` only and are data (ARC-3, ARC-4). Nothing in a pack may change
   simulation state or hide hazards, pickups and robots. A broken or over-budget pack is
   refused with the reason and the default stays.
2. **Loading a new pack without a new build (SKN-4).** Packs are read from the game's own
   storage on the headset as well as from the build. A PC script pushes a pack over adb,
   and the dev menu lists the packs and switches between them live, with `default`
   always there.
3. **The prompt process.** A documented method (`docs/skins.md`), a prompt file per slot,
   and a PC script that turns a folder of generated images into a valid pack: resized,
   checked for tiling and the texture memory budget, with a manifest naming the generator
   and licence for `docs/licences.md`. The guidance text says that nothing may come from
   the original games (NAM-3).
4. **Generation stays outside the game and the build (SKN-5).** The headset cannot run an
   image model. Images are made on the owner's Windows PC with a local image model, or
   made elsewhere and given to the tool as files. No service, and no key in the
   repository or the build (DEV-10).
5. **A Windows "skin workbench" in `tools/` (SKN-5).** It runs the local model for a slot
   from the slot's prompt file plus the developer's own words; previews the candidate pack
   in the desktop flat build (PLT-4) in a skin preview scene showing a mine tunnel and
   room, the cockpit, the ship on its cradle and the home base, under the game's own
   normal and emergency lighting, with a before/after toggle against `default`, the
   readability checks and the texture memory budget shown as pass or fail; and packs the
   result and sends it to the headset. The preview scene is also a simulator acceptance
   step, so a pack can be checked in CI with screenshots.

## Order

After the playtest items in every lane (DEV-7), then:

1. Skin slots and the loader: the pack format, the `default` pack, the mine wall slot
   (#1561), then the cockpit, ship hull and home base slots.
2. Packs from the headset's storage, the push script and the dev menu's pack list; the
   prompt files, `docs/skins.md` and the pack script.
3. The skin preview scene in the flat build, as a simulator acceptance step.
4. The generation runner in the skin workbench, last.

The Planner files each part as the one before it merges (#1544 keeps the table).

## Left open

- **The local runner.** Which local image model runner the workbench calls (for example a
  local ComfyUI or diffusers endpoint) is for the owner to pick when that part is filed.
  When it is chosen, the runner and the model's licence are recorded in
  `docs/licences.md`. The workbench must accept images made elsewhere either way.

## Left for later

- **Pilots making skins in the game.** A service or companion app, its cost, content
  limits and sharing skins in co-op. This needs its own decision record and its own
  requirement wording before any work starts. Until then SKN-4 and SKN-5 are developer
  features and nothing in a player build lets a pilot load or make a pack.

## What does not change

No existing requirement is reworded. The only other change to `docs/requirements.md` is
one clause in M6's line of section 9, naming "skins (developer feature)". Gate G6's text is
unchanged.
