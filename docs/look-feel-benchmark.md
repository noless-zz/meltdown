# Look and feel benchmark

Meltdown's own targets for how the game looks and feels, the gap between them and today's
build, and the first slices to close it (#2240, from the idea on #2224). The eight qualities
were read from still frames of the reference video the owner attached to #2224. This file
turns each into a target of our own. It keeps no names, ship or robot shapes, level
layouts, HUD artwork, logos, sounds or music from that game or any game it descends from
(NAM-3), and no frame of the video is in the repository. Meltdown stays co-op against
robots (MP-1), with the digging carrier and its ships as home base (RUN-3, #1883). No
gameplay is proposed here (#2224).

## How to read it

Each quality below has the same five lines:

- **Target.** What the pilot should see and feel in Meltdown.
- **Requirements.** The requirement IDs the target serves, or "needs a requirements change"
  for the part no requirement covers; those parts are the owner's to decide and are not
  sliced.
- **Today.** What the build has now, by file, and the simulator acceptance step whose
  screenshots show it. Screenshots are not committed; every step is shot as it starts and
  every 5 s (`docs/device-acceptance.md`), and steps with `screenshot_at_ticks` take more.
- **Gap.** What is missing.
- **Quest 3.** Whether a Quest 3 can afford it inside PRF-1 to PRF-6 and GFX-1, and the
  cheap stand-in where the video's way cannot be afforded.

What this file did not check: nothing was looked at in a headset or run in the simulator
for this document. "Today" comes from reading the code, the data files and the suite
files on `main` at 45c5d0c8. The video's sound and motion were never reviewed (#2224), so
nothing below is about audio or how effects play out over time.

## The budget everything fits inside

- **Frame.** 90 Hz, so 11.1 ms of CPU and of GPU each (PRF-1, PRF-2); about 150 draw
  calls (PRF-4) and 600,000 triangles for both eyes (PRF-5); memory under 3.5 GB (PRF-6).
  Forward mobile renderer, 4x MSAA, fixed foveation (GFX-1).
- **Lights.** At most 8 dynamic lights in view, the headlight and the cockpit lamp
  included, and only the headlight casts shadows (GFX-4, `game/view/light_budget.json`:
  2 reserved, 6 shared).
- **No full-screen passes** (GFX-6): no bloom, no full-screen glow, no screen-space blur.
  `m6/no_screen_pass` and `m6/no_screen_pass_base` check it.
- **Where we stand.** In the stress scene (PRF-8) the GPU is within budget (p95 10.88 ms)
  but the CPU is not: the view update alone takes 9.65 ms on average, and p99 frame time
  is 16.6 ms against the step's 12.1 ms limit (`m6/stress_scene_frames`, #2237). Anything
  that adds per-frame work to the mine's view competes with #2237 and must be measured
  in that step.
- **The cheap tools the build already uses**, which every stand-in below reaches for
  first: colour baked into wall vertices per box (`ambient_bake.gd`, GFX-5, no cost per
  frame); glow drawn as emission or unshaded colour, which adds no light (GFX-4); shader
  uniforms the data files tune (ARC-4); pooled lights that go through the light budget;
  pieces that share a material merged into one mesh or one `MultiMeshInstance3D`, one
  draw call each.

## The owner's priorities

The owner answered on #2240 (13 Dec): first the screens between flights (quality 8), then
the cockpit and the ship's shape (quality 1), then more detail in the rooms (quality 4),
then weapons and their effect on the surroundings (quality 5). The qualities are listed
in that order, the other four after them. The ship is our own design in the spirit of
the genre: compact, wide and low, side gun pods, a forward cockpit, built to match the
mine and the base. No copied shape; NAM-3 stays as it is.

## The eight qualities

### Q8 Flow between flights

- **Target.** A run reads as one continuous story, from the base out to the mine and
  back: every change of place is a small scene of its own, not white text on a black
  fade. After each level the pilot gets a summary of what the level gave and cost
  (salvage banked by kind, miners brought out, what was lost) and, at the end of a run,
  a clear win or loss banner before the carrier takes him home. The pilot always knows
  where in the run he is: which level, how deep, how many to go. Nothing moves his view
  except as CMF-8 allows.
- **Requirements.** RUN-1, RUN-3, RUN-7, CRF-2, SLV-3, LOT-5, CRW-2, CMF-3, CMF-8, PRF-7;
  the co-op hangar lobby is MP-1 and MP-4, milestone M5, which the Duet track owns
  (decision record 0016). A ship picker: needs a requirements change, since there is one
  ship data file (`game/data/ships/default_ship.json`) and no requirement asks for more
  ships to choose from.
- **Today.** At the base the hangar door's panel offers Resume, Launch and the first mine
  (`xr/hub_door_panel.gd`). Launch raises the cradle ship's engine glow, then fades to a
  plain colour and loads the level (`xr/launch_fade.gd`; step `m6/base_launch`). A level
  ends in text over the dark fade: `ESCAPED` with the time left and lists of what was
  banked and who was brought out, `RUN WON` on the last level, or `SHIP DESTROYED` with
  what was kept and lost (`xr/escape_screen.gd`, `xr/destroyed_screen.gd`,
  `xr/end_screen_lists.gd`; steps `m4/run_advances` and
  `m2/ship_destroyed_in_test_tunnel`, which shoots its end). Between levels the shaft
  panel is drawn over the fade (`xr/shaft_panel.gd`; step `m6/shaft_choice_look`), then
  the dig scene shows rock streaming past the hangar's port with a depth readout
  (`xr/dig_scene.gd`; step `m6/dig_scene`). Arriving home, the dock scene shows a lit
  channel, closing clamps and a "Docking..." sign (`xr/dock_scene.gd`; step
  `m6/dock_scene`).
- **Gap.** The end of a level and the end of a run are text on black, with no place
  around them and no pictures; the summary is a list of words. There is no run-end banner
  of its own beyond the `RUN WON` line, and none for a lost run. The launch shows nothing
  of the hangar iris opening (RUN-3) before the fade. No ship picker (one ship) and no
  co-op lobby (M5). Nothing between flights says how many levels the run has left.
- **Quest 3.** Affordable: these scenes replace the mine on screen, so the mine's
  costs are gone while they show. Each is a few unshaded panels and simple shapes, as the
  dock and dig scenes already are. A still camera on preset 1 (CMF-3), and the view moved
  only as CMF-8 allows: a camera flight is allowed only in the docking scene, so a launch
  scene shows the iris opening from a still view and then fades.

### Q1 Cockpit as a frame around the view

- **Target.** The cockpit is a solid, balanced frame around a clear middle: thick canopy
  ribs at the edges of the view (as solid as each preset's row of the comfort table
  allows: heaviest on preset 1, a minimal glass canopy on preset 4), instruments low and angled like panels on a dash, one
  round instrument at the centre of the dash. It is built from the same plating, wear and
  colours as the base's hangar and the mine's walls, so the pilot feels he sits in a
  machine from this world. The ship seen from outside (at the base, and by co-op
  partners) is compact, wide and low, with side gun pods and a forward cockpit, and its
  canopy is the one the pilot sits in.
- **Requirements.** CMF-1 (the cockpit row of the comfort table: solid frame and small
  windows on preset 1 down to a minimal glass canopy on preset 4), CMF-6, ARC-3, GFX-2,
  SKN-1, CRW-2, NAM-3.
- **Today.** One cockpit file per preset (`xr/cockpits/anchored.json`, `guided.json`,
  `open.json`, `glass.json`), each a shell outside the window with a dash ledge, two
  canopy pillars and a rim (`xr/cockpit_frame.gd`, `xr/cockpit_frame_shapes.gd`), modelled
  dash pieces such as raised consoles, vents, knobs and indicator lamps
  (`xr/cockpit_dash_piece.gd`), lit materials (`xr/cockpit_materials.gd`) and one sheet
  of tinted glass. Steps `m6/cockpit_look` (shots at set ticks on each preset) and
  `m6/glass_clear`. The ship's outside is eight primitives in `view/ship_look.json`: a
  capsule body, a cone nose, three prisms, two cylinders and a torus, with the canopy of
  the pilot's cockpit style (`view/ship_look_canopy.gd`); step `m6/base_ship`. The
  written silhouette, "the kite" in `docs/art-direction.md`, is a swept delta with a tall
  dorsal fin.
- **Gap.** The pillars are thin (8 degrees on preset 1, 6 on preset 2) and presets 3 and
  4 have none, nor a rim, so the frame reads as a window more than a canopy; the dash is
  a ledge with boxes and knobs on it rather than angled panels; there is no centre
  instrument (the three gauges sit right of centre on every preset). The cockpit's materials are its own, not the base's plating and wear
  (`view/hub_room_surface.gdshader`). The ship's outside is the capsule-and-cone
  "rocket" the owner does not want, and the kite note no longer matches what he agreed
  (wide and low, side pods); the note needs rewriting before the hull is rebuilt.
- **Quest 3.** Affordable. The frame is opaque and close, so thicker ribs cover pixels
  that would otherwise draw the mine; each frame part is already one multimesh, so more
  ribs add vertices, not draw calls. Sharing the base's surface shader adds no texture
  (it works from noise and uniforms). The ship's outside is a few hundred triangles of
  primitives. Keep the single glass sheet: more transparent layers cost fill rate.

### Q4 Mixed surroundings

- **Target.** The mine changes character as the pilot goes: rough rock caves, ribbed
  metal tunnels, industrial halls with girders, pipes and walkways, a hot area lit from
  below. Rooms the owner already likes keep their shape and gain detail: big readable
  pieces (girders, ribs, machinery, rock outcrops) rather than many small bright marks,
  which made him feel sick at speed (#1715). Open space outside the rock, with a large
  structure in view: needs a requirements change.
- **Requirements.** GEN-1, GEN-4 (four themes, M7), GFX-2, GFX-3, GFX-5, ARC-4, CMF-1;
  the open space outside: needs a requirements change, as GEN-5 and RUN-3 keep every
  level inside the mine.
- **Today.** One wall theme, `rock`, in `view/level_wall_material.json`: plates, a grid,
  and veins and dots worked out from noise in `view/level_wall.gdshader` with no images.
  Eight modules in `game/data/modules/` (straight tunnel, corner, T junction, offset and
  vertical shafts, a dead-end alcove, four-way and six-way rooms). Openings have collars
  as deep as the wall (`view/level_faces_frames.gd`). The fine detail dims at speed
  (`view/wall_detail_fade.gd`). The base's hangar has merged detail pieces: ribbed
  panels, cable runs, a gantry (`view/hub_room_details.gd`). Steps `m6/wall_material`,
  `m6/wall_depth`, `m6/steep_view`, `m6/base_layout`.
- **Gap.** No props inside mine rooms: nothing modelled stands in a room besides the
  reactor, robots, pickups and debris. One theme, so every room is the same material.
  Nothing industrial in the mine itself. The comfort test of fading fine detail at speed
  is its own issue (#2274).
- **Quest 3.** Affordable with care. Props are drawn only where the room is drawn
  (GFX-3 portals), merged per material per room, so a room adds one draw call per prop
  material; the stress scene's room is the largest, so `m6/stress_scene_frames` and the
  PRF-4 and PRF-5 counts set the ceiling. Detail is carried by shape and baked ambient
  (GFX-5), not by extra dynamic lights or textures. A lava-lit area is an emissive floor
  and a warm baked ambient, not a light.

### Q5 Weapons light the scene

- **Target.** Firing lights the pilot's world: each shot tints the cockpit and the walls
  it passes, hits throw sparks and leave scorches, and a robot's destruction fills part
  of the view with fire and flying pieces without ever blanking it. Every weapon looks
  different in its bolt, beam, trail and impact, and so does every rolled maker and
  element (#2156 to #2165), so a pilot knows what he is firing by its look.
- **Requirements.** LGT-1, GFX-4, GFX-6, CMB-1, CMB-3, LOT-1, LOT-6, SKN-2, PLT-6.
- **Today.** Each weapon has its own row of bolt shape, length, colour, trail and sparks
  (`view/projectile_look.json` under `weapons`, `view/projectile_weapon_looks.gd`).
  Muzzle and impact flashes (`view/bolt_flashes.gd`), sparks (`view/bolt_sparks.gd`),
  scorch decals that fade (`view/bolt_scorches.gd`), and up to 4 pooled lights on the
  bolts nearest the viewer, range 6 m, through the light budget (`view/bolt_lights.gd`).
  A robot's destruction has a hot core, a glowing shell and sparks, kept short of the eye
  (`view/robot_bursts.gd`, `view/blast_glow.gdshader`), and debris
  (`view/debris_effects.gd`). Steps `m6/weapon_effects` and `m6/secondary_effects`.
- **Gap.** No light at the muzzle as a shot leaves, so firing does not visibly light the
  cockpit; whether a bolt's own light reaches the cockpit has not been checked. Makers and
  elements have no look of their own: `view/` and `xr/` read nothing of them. Explosions
  are small next to the target.
- **Quest 3.** A muzzle light is affordable if it is one of the budget's shared lights,
  short lived and without shadows; firing fast must reuse it, not add more. Bigger
  explosions are affordable as additive shells and sparks as today, not as full-screen
  flashes (GFX-6), and must stay short of the eye (`robot_bursts.gd`). Maker and element
  looks are data rows tinting what each weapon already draws: no new draw calls.

### Q2 Readouts at a glance

- **Target.** The pilot reads shield, energy and his active weapon without looking away
  from the aim point: two short slanted bars either side of the middle of the window, one
  warm and one cool, each with a small number, and each weapon slot as its own panel
  with the weapon's picture and its rounds, in that weapon's colour.
- **Requirements.** CMB-1, CMB-2, FLT-2, RUN-2, CMF-8, PLT-5, ARC-3.
- **Today.** Hull, shield and energy are lit bars with an icon and a caption on the
  console, part of the cockpit model (`xr/console_gauges.gd`); the weapon slots, hold,
  carried components, miners and countdown are dark plates with pictures
  (`xr/console_readouts.gd`); a world-locked ring shows where the guns point
  (`view/aim_reticle.gd`); a hit flashes the edge of view on the side it came from
  (`xr/hit_flash.gd`); the meltdown countdown is large with an arrow out
  (`view/meltdown_cue.gd`). Steps `m6/console_gauges`, `m6/console_readouts`,
  `m6/console_rounds`.
- **Gap.** Every readout sits low on the console (about 30 degrees below straight ahead),
  so reading one means looking down, away from the fight. Nothing sits next to the aim
  point.
- **Quest 3.** Affordable: two unshaded bars and two small numbers on the cockpit model's
  canopy, a draw call or two. They must be part of the cockpit, fixed to the frame and
  never to the head (CMF-8), sit outside the clear middle the comfort presets keep, and
  show no blinking (CMF-3).

### Q3 Strong, saturated light per place

- **Target.** Each place has a colour of its own the pilot remembers it by: a red room, a
  green junction, a blue shaft, while the mine stays dark by default (LGT-1). Tunnels are
  dark rock with bright man-made rings, ribs and light strips that show the tunnel's shape
  and which way it runs.
- **Requirements.** LGT-1, GFX-4, GFX-5, GFX-2, ARC-4.
- **Today.** Baked ambient per box: tunnels cool blue, rooms warm, the reactor's
  surroundings red (`ambient_rules` in `view/level_look.json`, `view/ambient_bake.gd`);
  coloured light strips set into the walls by kind of space, tunnel blue, room amber,
  junction green, reactor orange (the light strips in `view/level_look.json`, drawn
  through the wall shader's `strip_energy`, no light and no draw call of their own);
  dark fog. Steps `m6/wall_material`, `m6/reactor_and_fire`, and the two light-strip
  steps after it in `m6/look.json`.
- **Gap.** The colours are muted and set by size and kind, not by place: every room of a
  size looks alike. No rings or ribs across tunnels. As far as the look file shows,
  nothing on the strips says which way a tunnel runs.
- **Quest 3.** Affordable: a place colour is a baked ambient per box picked from the
  seed (GFX-5, GEN-2), no cost per frame; rings are a merged mesh per level with emission
  only. A whole room washed in coloured dynamic light is not affordable in the 8 lights of
  GFX-4 and is dropped: the baked colour and the strips stand in for it.

### Q6 Target markers

- **Target.** Every robot in view is marked with a bright bracket that reads against dark
  rock, and so is every pickup worth flying to; the marker on the robot the guns would
  hit stands out from the rest. A lead marker near the aim point: needs a requirements
  change.
- **Requirements.** CMB-3, CMB-6, CMB-7, SLV-1, CRF-1, SLV-3, SKN-2; the lead marker:
  needs a requirements change, as it helps aiming the way aim assist does (CMB-7), and
  any aiming help is a module the pilot crafts (CMB-8) or the owner's call.
- **Today.** The aim ring moves onto a robot within range and cone and draws at its
  depth (`view/aim_reticle.gd`); parts have a ring that brightens within reach
  (`view/salvage_ring.gd`); component heaps glow in their kind's colour
  (`view/component_view.gd`); trapped miners have labels (`view/miner_label.gd`); the
  exit has a ring and the word EXIT (`view/exit_marker.gd`). Steps `m6/robot_look`,
  `m6/pickup_look`, `m6/exit_iris`.
- **Gap.** Robots are not marked unless the aim ring is on one; a robot in a dark corner
  can be missed. Pickups have their own marks but not one shared marker language with the
  robots'.
- **Quest 3.** Affordable as unshaded brackets in one multimesh, one draw call. The
  per-frame update for up to 20 robots must be one pass over a buffer, measured in
  `m6/stress_scene_frames`, which is already over its CPU limit (#2237).

### Q7 Hazards and pickups as bright simple shapes

- **Target.** Anything that matters stands out from the rock by shape and colour alone:
  pickups as round, friendly shapes in their kind's colour; hazards (fire, falling rock,
  fallen slabs, closing doors) as angular shapes in one warning colour no pickup uses,
  readable under every skin pack.
- **Requirements.** SLV-1, CRF-1, RUN-4, SKN-2, LGT-1, ARC-4.
- **Today.** Pickups are a few primitives with a lit body and glowing pieces
  (`view/pickup_model.gd`), with a ring (`view/salvage_ring.gd`) and a fading mark where
  a heap was taken (`view/pickup_marks.gd`). Fallen rock, fallen slabs and fire are
  dressed materials (`view/debris_materials.gd`, `view/skin_hazard.gd`); the meltdown
  changes the walls (`view/meltdown_walls.gd`). Steps `m6/pickup_look`,
  `m6/pickup_marks`, `m6/meltdown_walls`, `m6/reactor_and_fire`.
- **Gap.** Pickups already follow the target. Hazards read by their material, with no
  shape of their own that says danger, and no colour is reserved for hazards. Not
  checked in a headset.
- **Quest 3.** Affordable: an emissive outline on each hazard piece, shared material, no
  light; no new draw call per entry, as `skin_hazard.gd` already shares one material per
  state.

## Suggested first slices

At most eight, each one Builder run, in the order this file recommends. The order follows
the owner's priorities, so the chat session's default of a canopy frame, tunnel rings and
weapon light comes in, but after the screens between flights and the ship. Lanes and
milestones are the Planner's to set when filing them; anything marked "needs a
requirements change" above is not sliced.

1. **End of level and end of run as a summary scene** (Q8). The escape and loss screens
   become a panel in a small lit scene: icons with counts for banked salvage and miners,
   losses, and a run-end banner for a won and for a lost run. Files: `game/xr/escape_screen*`,
   `game/xr/destroyed_screen*`, `game/xr/end_screen_lists*`, `game/xr/end_screen_icon_rows.gd`,
   their tests. Check: unit tests for what each panel lists; screenshots of
   `m4/run_advances` and `m2/ship_destroyed_in_test_tunnel`; `m6/no_screen_pass`.
2. **The launch through the iris** (Q8). Before the fade, a still view from the cockpit
   of the hangar iris opening onto the mine, on every preset. Files:
   `game/xr/launch_fade.gd`, `game/xr/launch_fade.json`, the iris view
   (`game/view/exit_iris*`). Check: `m6/base_launch` and `m6/launch_ask`, a test that the
   view does not move (CMF-3, CMF-8).
3. **The ship's silhouette** (Q1). Rewrite the ship note in `docs/art-direction.md` to the
   agreed shape (compact, wide and low, side gun pods, forward cockpit) and rebuild
   `game/view/ship_look.json` to it, data only. Check: `m6/base_ship` screenshot,
   `m6/ship_model`, a unit test on the look's proportions (span against length, height
   against span).
4. **Canopy ribs and an angled dash** (Q1). Thicker ribs at the window's edges and dash
   panels angled toward the eye, with a round centre instrument, in all four cockpit
   files and within each preset's frame limits. Files: `game/xr/cockpits/*.json`,
   `game/xr/cockpit_frame_shapes.gd`, `game/xr/cockpit_spec*.gd`. Check:
   `m6/cockpit_look` screenshots, `m6/glass_clear`, the frame limit tests.
5. **The cockpit in the base's materials** (Q1). The cockpit's structure takes the
   plating and wear of the base's surface shader, so ship, base and mine read as one
   world. Files: `game/xr/cockpit_materials.gd`, `game/xr/cockpit_surface.gdshader`.
   Check: `m6/cockpit_look`, `m6/no_screen_pass`, `m6/stress_scene_frames` unchanged.
6. **Room props** (Q4). A data list of large props per room module (girders, pipes,
   machinery, rock outcrops), drawn in the view only and merged per material per room.
   Files: a new view data file keyed by module id, `game/view/level_view_parts.gd` or a
   new class beside it, tests. Check: `m6/wall_depth`, `m6/portal_visibility`,
   `m6/stress_scene_frames`, PRF-4 and PRF-5 counts.
7. **Weapon light on the cockpit and walls** (Q5). A short muzzle light from the budget's
   shared slots as a shot leaves, so firing tints the cockpit and nearby walls. Files:
   `game/view/bolt_lights.gd`, `game/view/projectile_look.json`, tests. Check:
   `m6/weapon_effects` screenshots, `m6/lights_in_view` (never more than 8),
   `m6/stress_scene_frames`.
8. **Tunnel rings and place colours** (Q3). Emissive rings across tunnels at a set
   spacing, merged per level, and baked place colours picked from the seed. Files:
   `game/view/level_look.json`, `game/view/ambient_rules.gd`, `game/view/level_view_meshes.gd`.
   Check: `m6/wall_material`, the light-strip steps in `m6/look.json`, a determinism
   test that the same seed gives the same colours (GEN-2).

Left for after these, with the reason:

- **Maker and element looks** (Q5): wait until the rolled makers and elements reach the
  view (#2164, #2160), then one data row per maker and element tints each weapon's bolt
  and impact.
- **Readouts by the aim point** (Q2), **robot brackets** (Q6) and **hazard outlines**
  (Q7): not among the owner's four priorities; brackets also wait for #2237.
- **For the owner** (needs a requirements change, not started): a ship picker with more
  than one ship, open space outside the rock, a lead marker. The co-op hangar lobby is
  M5's, on the Duet track.
