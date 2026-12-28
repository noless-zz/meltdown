# Skins: making a pack

How to make a skin pack and try it on the headset. Skins are a developer feature for now
(decision record 0014): nothing in a player build lets a pilot load or make one.
Requirements SKN-1 to SKN-5, DEV-10 and NAM-3 apply.

## What a pack is

A skin pack is a folder named after its id, holding `skin.json` and PNG textures. It
changes how surfaces look and nothing else: no simulation state. On the meltdown hazards
a pack dresses only what has already fallen and the brightness of a fire's glow: the
warnings, the held shell of a cave-in, a fire's colour and its flames are the game's
(#1988). On a robot a pack dresses only the bare metal: each type's glowing lines, face
plate, eye and thrusters are drawn over it, so every type stays readable and told apart
under every pack (SKN-2). On the reactor a pack dresses only the machine's metal: its core,
pulse, light and the wreck's flames are drawn by the game, and its wreck stays dark under
any pack. On the guns a pack dresses only their metal bodies, and on a shot only the
brightness along its core: every gun's glow and every shot's colour, trail and muzzle flash
are drawn by the game, so each gun's shot is still known. On the exit a pack dresses
the iris's blades and only the brightness of the sign's ring: the ring's colour, the EXIT
text and how far the iris stands open are the game's (#1989). The hangar seen through the
open iris wears the home base's own wall and floor images; its ceiling and painted lamps
are the game's (#2658). The carrier's hangar shown while it digs or docks, and the room the
end screens stand in, wear the same images: their signs, gauges, lamps, frames and banners
are the game's (#2659). So does the hangar wall round the iris the ship launches through,
whose rim, blades and the rock beyond are the game's (#2725). On the miners a pack
dresses the trapped miners' pods and the crew's suits: the rescue beacon, its ring, the
pod's lit windows and the label are the game's, and a suit keeps its crew role's colour,
the pack setting only its light and dark (#1990). On the home base's props a pack
dresses the ship's cradle, the tool racks, the stations' pedestals and the shaft mouth's
frame: the station screens and their words, the shaft mouth's amber rim and everything
else in the room are the game's (#1991). The look the game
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

### The reserved warning colour

One colour belongs to the hazards alone: the hot pink every fire, fallen rock and fallen
slab is outlined in (`outline_color` in `game/view/hazard_look.json`, #2442). It was picked
in the widest gap between the pickups', components' and miners' own glows, so the outline
says "danger" before anything else on a hazard is read, under every pack (SKN-2, RUN-4). A
pack may not take that away (#2452). The game refuses, with the reason, and keeps
`default` (SKN-3):

- a `pickups` or `robots` colour image (`albedo` or `emission`) with more than 5% of its
  pixels in the warning colour: a pink pickup or robot would read as a hazard;
- a `hazards` colour image the same: a pink rock or fire would hide its own outline;
- `values` for `hazards` that set any key of the hazard look (`outline_color`,
  `outline_energy` and the rest): the outline is the game's own.

A pixel counts as the warning colour when its hue is within the hazard look's
`min_hue_degrees` (40) of the pink's, its saturation is at least `min_saturation` and its
brightness at least `min_value`: the same band the game keeps its own pickup colours out
of. Pure red sits just inside that band, so keep pickups, robots and hazards to
orange-reds or darker reds; a small pink fleck in a busy picture is fine. Normal and
roughness maps carry no colour and are not checked, and nor are the other targets. The
targets, texture kinds, the 5% and the brightness floor are in
`game/data/skins/warning_check.json`; `game/view/skin_warning_colour.gd` is the check, and
`tools/skin_warning.py` runs the same one on the PC.

## The slots

The slots are listed in `game/data/skins/slots.json`. A slot is `<target>.<texture>`:

| Target | Surface | Size the pack script makes | One repeat covers |
| --- | --- | --- | --- |
| `mine_wall_rock` | mine walls, rock theme | 1024 x 1024 | 2 m |
| `cockpit` | cockpit frame and consoles | 512 x 512 | 0.5 m |
| `ship_hull` | the own ship's hull | 512 x 512 | 1 m |
| `base_walls` | home base walls, the sides and back of the hangar behind the exit iris, the walls and roof of the rooms between flights, and the wall round the launch iris | 512 x 512 | 2 m |
| `base_floor` | home base floor, that hangar's deck, and the floors of the rooms between flights | 512 x 512 | 2 m |
| `robots` | every robot type's hull | 512 x 512 | 0.5 m |
| `reactor` | the reactor machine and its wreck | 256 x 256 | 1 m |
| `weapons` | the dropped guns' bodies and the shots' cores | 256 x 256 | 0.25 m |
| `pickups` | the component heaps' bodies and the salvage ring | 256 x 256 | 0.25 m |
| `hazards` | fallen rock and slabs of cave-ins and debris, the pattern on a fire | 256 x 256 | 1 m |
| `exit` | the exit iris's blades, the pattern on the exit sign's ring | 256 x 256 | 0.5 m |
| `miners` | the trapped miners' pods, the crew figures' suits at the base | 256 x 256 | 0.25 m |
| `base_props` | the home base's props: the ship's cradle, the tool racks, the stations' pedestals, the shaft mouth's frame | 256 x 256 | 0.5 m |
| `mine_props` | the mine rooms' large props: girders, pipes, machinery and rock outcrops | 256 x 256 | 1 m |

### How the image lies on the home base walls and floor

The home base's walls and floor lay the image straight on, in metres, so that seen from
inside the room it reads the right way up and not mirrored (#1954):

- **On every wall, the image's top is up** and its left-to-right runs left to right as you
  face the wall from inside the room. A word or an arrow drawn on the image reads correctly
  on all four walls and in the side rooms.
- **On the floor, the image's top points to the back wall, the one with the hangar door**
  (+Z in the room). Standing on the floor facing the hangar door, the image reads the right
  way up, as if it lay on the floor in front of you.
- One repeat covers 2 m each way (`tile_m`), starting from the middle of each wall and of the
  floor, so the room's 7 m walls show about three and a half repeats.

**The hangar behind the open exit iris** (#2658) wears the same two images by the same rule,
with no slot or texture memory of its own: the side and back walls take `base_walls`, the
deck `base_floor`, its image's top pointing into the hangar, so all of it reads upright and
unmirrored from the mine. One repeat covers 2 m, starting from the middle of each wall and of
the deck. Two things differ from the base. The hangar is painted, not lit, so only the colour
and emission images reach it, dimmed to `skin_light` in `game/view/exit_iris_hangar.json` at
the mouth and falling off into the dark; a white image stays dimmer than the lamps. And a
pack's colour *values* for the base do not reach it, only images. Its ceiling, ribs, light
strips and deck lamps are the game's under every pack.

**The rooms between flights** (#2659) wear them too: the carrier's hangar while it digs
deeper or docks, the room the end screens stand in, and the control room a co-op pilot who
is out watches a teammate from (#3197). Walls and roof take `base_walls`,
floors `base_floor`, 2 m a repeat from the middle of each wall, floor and roof. The pilot
looks one way in these rooms, so the images are laid for him: a wall's top is up, the floor's
points ahead of him, and the roof's back towards him, which stands it upright in his view.
The rooms are painted, not lit, so only the colour and emission images reach them, dimmed to
`skin_light` in `game/xr/dig_scene.json` (dig and dock), `game/xr/watch_room.json` (its screen,
panel, desk and racks stay the game's) and `game/xr/end_screen_scene.json`, where the pool of light under the lamps has its own `skin_pool_light`. That keeps the signs
readable over a white image. Colour *values* do not reach them. The end screens' room has no
roof to dress.

**The wall round the launch iris** (#2725), seen as the ship leaves the base, wears
`base_walls` too: upright and unmirrored from the cockpit, 2 m a repeat from the middle of
the iris. It is painted like the rooms above, so only the colour and emission images reach
it, dimmed to `skin_light` in `game/view/exit_iris_launch.json`. The iris's rim and blades
and the rock beyond are the game's here.

The skin preview shows these rooms in its `dig_hangar` (the dock has the same walls),
`end_screen_room` and `launch_wall` views (#2726), with the signs, lamps, banner and iris
that must stay readable over your images.

`game/view/skin_face_uv.gdshaderinc` holds the rule (`SkinFaceUV` in GDScript for the
tests). The skin preview's `--test-image` switch (step 4 below) shows a test picture, a red
arrow pointing up and a blue F, on the walls and floor, so you can see at a glance which way
an image lies.

### How the image lies on the mine walls

The mine walls lay the image by the same rule, seen from inside the tunnel or room, where
the pilot is (#1955):

- **On every wall, the image's top is up** and its left-to-right runs left to right as you
  face the wall from inside the tunnel or room. A word or an arrow drawn on the image reads
  correctly on every wall, whichever way the tunnel runs.
- **On floors and ceilings, the image's top points the same fixed way in the whole mine,
  towards the level's +Z.** The mine has no front, and a tunnel can run any way, so the
  image keeps one direction everywhere rather than turning with each tunnel; that way it
  runs on unbroken where one tunnel or room meets the next. Seen from inside, a floor or
  ceiling image is never mirrored, but it can lie turned a quarter or half way to the way
  you fly.
- One repeat covers 2 m each way (`tile_m`), counted from the level's origin, so the image
  lines up across neighbouring tunnels and rooms. The plating, seams and wear of the mine
  look do not move with it: under `default` the walls look exactly as before.
- A normal image leans the surface towards the image's right with its red and towards the
  image's top with its green (Godot's convention), so bumps light the way they are drawn.

### How the image lies on the cockpit

The cockpit is seen from the pilot's seat, from inside, so its image is laid in the
cockpit's own space and read from the seat (#2026, SKN-6). It uses the robots' rule (below),
with each face's side taken as the one towards the seat:

- **On a face ahead of or beside the pilot, the image's top is the cockpit's up** and it
  reads unmirrored from the seat. A word or an arrow drawn on the image reads correctly on
  the dash ledge, the canopy rim, the pillars and the shell beside you.
- **On the roof and the floor, the image's top points ahead** (the cockpit's -Z). Looking
  down at the floor, an arrow drawn up the image points the way the ship flies. Overhead it
  points ahead too, so a pilot facing forward who tips the head back sees the roof's image
  upside down; it reads upright when you look up with the top of your head towards the nose.
- A curved piece takes the side it leans most towards, so the image lies square on each and
  turns where the shell's curve passes 45 degrees between a front or side face and the roof
  or floor. Wide-window cockpits (presets 3 and 4) have no face ahead that leans more to
  the front than up or down: there the shell ahead takes the roof and floor rule.
- **One repeat covers 0.5 m each way** (`tile_m`), counted from the eye point. The panel
  lines, bolts, wear and edge highlights of each cockpit are drawn over the image and do not
  move with it: under `default` all four cockpits look exactly as before.
- The canopy glass, labels, console screens, read-outs and the status panel never take the
  image. One material per cockpit surface, as before (PRF-4).
- A normal image leans the surface towards the image's right with its red and towards its
  top with its green (Godot's convention).

`game/xr/cockpit_surface.gdshader` lays it with `game/view/skin_object_uv.gdshaderinc`
(`CockpitMaterials.skin_uv` in GDScript for the tests). The skin preview's `cockpit` view
seats preset 1's cockpit, with the test picture on it under `--test-image`.

### How the image lies on the ship's hull

The home base walls and floor and the mine walls lay their images the right way up from
inside the room or tunnel (above); the cockpit from the seat (above). The ship's hull is rounded, so its image is laid along the ship instead (#1905):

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

### How the image lies on the robots

Robots are seen from outside and from every side, so their image is laid on the robot
itself, in the robot's own space, and turns with it (#1984). The same rule will dress the
other things seen from outside (the reactor, guns, pickups, hazards, the exit and the
base's props) as they gain slots:

- **On its front, back and sides, the image's top is the robot's up** and it reads
  unmirrored as you look at that side. A word or an arrow drawn on the image reads
  correctly on all four sides.
- **On its top and bottom, the image's top points the way the robot faces.** Seen from
  above, an arrow drawn up the image points where the robot is heading.
- A rounded robot takes the side it leans most towards, as a box around it would, so the
  image lies square on each of the six sides and meets itself at an angle where two join.
- **One repeat covers 0.5 m each way**, counted from the robot's centre. Robots are about
  0.7 to 1.8 m across, so the image repeats one to four times across a side.
- One image dresses every robot type. The pack replaces only the bare metal: each type's
  accent lines, face plate, eye, thrusters and the flash, dimming and glow it shows when
  hit, hurt or about to fire are drawn over it and never taken from it. The emission
  image glows on the bare metal only. A pack may give `robots` no colour values
  (`"values": {"robots": {}}` or nothing); one that does is refused.

`game/view/skin_object_uv.gdshaderinc` holds the rule (`SkinObjectUV` in GDScript for the
tests). The skin preview's `robots` view shows all six types facing you and a drone turned
to show its right side, back and left side, with the test picture on them under
`--test-image`.

### How the image lies on the reactor

The reactor is seen from outside too, so its image follows the robots' rule, laid in the
reactor's own space (#1985):

- **On its ribs, the caps' rims and the pipes, the image's top is the reactor's up** and
  it reads unmirrored as you look at that side, from any side of the room.
- **On the caps' tops and bottoms, the image's top points to the reactor's -Z.**
- A rounded part takes the side it leans most towards, as a box around it would.
- **One repeat covers 1 m each way**, counted from the reactor's centre. Reactors are 1.5
  to 3 m in radius, so the image repeats a few times around one.
- The image belongs to the part it lies on: when the reactor dies and its top cap is
  knocked askew, the cap keeps its picture and tilts with it.
- One image dresses the live machine and its wreck. The core, its pulse, glow and light,
  and the wreck's flames and embers are drawn by the game and never taken from the image.
  On the wreck's scorched metal the image's colour and glow are darkened to a quarter and
  its roughness drawn towards the scorch's matt (`skin_shade` in
  `game/view/reactor_look.json`), so a dead reactor never looks like a live one. A pack may
  give `reactor` no colour values (`"values": {"reactor": {}}` or nothing); one that does is
  refused.

`game/view/skin_object.gdshader` lays it (`ReactorSkin` in GDScript). The skin preview's
`reactor` view shows a live reactor and a wreck side by side, with the test picture on
them under `--test-image`.

### How the image lies on the guns and shots

A dropped gun floats and turns, so it is seen from every side; its image follows the
robots' rule too, laid in the gun's own space with the muzzle at the gun's front (#1986):

- **On its sides, the image's top is the gun's top** and it reads unmirrored as you look
  at that side. So seen from the gun's left the image's left-to-right runs muzzle to
  breech, and seen from its right it runs breech to muzzle: the picture is never mirrored
  to make both sides run the same way.
- **On its top and underside, the image's top points to the muzzle.**
- A rounded part takes the side it leans most towards, as a box around it would.
- **One repeat covers 25 cm each way**, counted from the gun's centre. A dropped gun is
  about half a metre long, so the image shows about twice along it.
- The pack replaces only the body's metal. Each gun's glowing core (in its weapon's
  colour) and the ring round a drop are drawn by the game and never taken from the image.
- **On a shot the image only sets the brightness along its core.** The middle row of the
  colour image runs back from the shot's nose, 25 cm per repeat; where it is black the core
  is dimmed to six tenths, where it is white it is at full brightness. Its colour, its
  trail, its muzzle flash, its sparks and its light are the weapon's own
  (`game/view/projectile_look.json`) and never taken from the pack, so every gun's shot
  is told apart under any pack. The normal, roughness and emission images do not reach a
  shot.
- A pack may give `weapons` no colour values (`"values": {"weapons": {}}` or nothing); one
  that does is refused.

The guns fitted on the ship at the home base take the image too (#2012): each fitted
primary and secondary is laid by the same rules, in its own space with its mount as the
centre and the ship's nose as the muzzle. They are only a few centimetres across, so a
repeat of 25 cm shows only a small part of the image on each. Utility pieces on the ship
keep the hull's trim and take no image.

`game/view/skin_object.gdshader` lays the image on a gun (`WeaponSkin` in GDScript) and
`game/view/skin_shot.gdshader` on a shot (`ShotSkin`). The skin preview's `weapons` view
shows dropped guns, a pulse cannon turned to show its left and its right side, and the
shots of six guns flying to the right, with the test picture on them under
`--test-image`.

### How the image lies on the component heaps and the salvage ring

A component heap lies in the mine slowly turning, so it is seen from every side; its
image follows the robots' rule too, laid in the heap's own space (#1987):

- **On its sides, the image's top is the heap's top** and it reads unmirrored as you look
  at that side, from any side.
- **On its top and underside, the image's top points to the heap's front** (its -Z).
- A rounded part takes the side it leans most towards, as a box around it would.
- **One repeat covers 25 cm each way**, counted from the heap's centre. A heap is about
  35 cm across, so the image shows a little more than once on it.
- The pack replaces only the body. Each component kind's glowing pieces, their shape and
  their colour (`game/view/component_look.json`), are drawn by the game and never taken
  from the image, so the kinds are told apart without reading under any pack (#1308).
- **The salvage ring round a dropped gun** takes the same image by the same rule in the
  ring's own space, its axis turned to the ship, but **only as brightness**, as a shot
  does: where the colour image is black the ring's own colour is dimmed to six tenths,
  where it is white it is at full brightness, and its hue never changes. Its tube is a
  few centimetres thick, so the image shows there as light and dark flecks. The
  roughness and normal images lie on it too; the emission image does not reach it. Its
  glow, the ring's colour at the brightness that shows how near the part is to being
  pulled in (`ring` in `game/view/salvage_look.json`), is always the game's: a ring far
  out of reach glows only faintly, and a coloured picture would hide its colour.
- A pack may give `pickups` no colour values (`"values": {"pickups": {}}` or nothing); one
  that does is refused.

The miners' pods do not take this image; they wait for the `miners` target (#1990).

### How the image lies on the meltdown hazards

Fallen rock and the slabs of a collapsed ceiling or a blast door lie still in the tunnel,
never turned, so their image is laid by the robots' rule in each piece's own space, which
is the mine's (#1988, proposed SKN-6):

- **On its sides, the image's top is up** and it reads unmirrored as you look at that side.
- **On its top and underside, the image's top points to the mine's -Z.**
- **One repeat covers 1 m each way on every side**, counted from the piece's centre. A
  slab is stretched to its size on each axis on its own, and the image is laid in metres
  of that stretched piece, so it is the same size on a slab's long side as on its end.
- A rock takes the side it leans most towards, as a box around it would.
- The pack's colour, roughness and normal images are the fallen piece's surface; its
  emission image adds to the piece's own faint glow (`solid_energy`, `slab_energy` in
  `game/view/debris_look.json`), which stays so a fallen piece is seen in the dark.
- **A fire takes the image only as a pattern on its glow**, laid by the same rule in the
  flame's own space: where the colour image is black the glow is dimmed to six tenths,
  where it is white it is at full, and it never goes below the dimmest its own flicker
  reaches (`fire_energy` less `fire_flicker`) nor above the glow of the moment. Its
  colour (`fire_color`), its see-through alpha and its particle flames and embers
  (`fire_flames` in `game/view/debris_effects_look.json`) are always the game's. The
  normal, roughness and emission images do not reach it.
- **A coming danger never takes the pack.** A rock about to fall keeps its orange warning
  glow, a slab about to come down its yellow one, and a cave-in that held its see-through
  shell, under every pack, so a hazard is seen at once (SKN-2).
- A pack may give `hazards` no colour values (`"values": {"hazards": {}}` or nothing); one
  that does is refused.

`game/view/skin_hazard.gdshader` lays the image on fallen rock and slabs and
`game/view/skin_flame.gdshader` on a fire (`HazardSkin`, one material for each state shared
by every entry in it). The skin preview's `hazards` view shows two burning fires, a fallen
rock and block and a rock and block about to fall, with the test picture on them under
`--test-image`.

### How the image lies on the exit

The way out is a pressure iris of metal blades standing in the wall behind the ship's
start, inside the ring of the exit sign (#1989, proposed SKN-6):

- **On the iris's blades the image follows the robots' rule, laid in each blade's own
  space.** On a blade's broad faces the image's top runs across the blade's width and it
  reads unmirrored from either side; it turns with the blade as the iris opens and shuts.
  One repeat covers 50 cm each way, counted from the blade's centre; a blade is about
  2.3 m long and 90 cm wide.
- **On the sign's ring the image is laid round the ring, as on the hull round the
  body.** Left to right in the image runs round the ring, clockwise as seen from inside the
  mine, from its top; top to bottom runs over the tube from its outer edge, across its
  face, to its inner edge. So at the ring's top, seen from the mine, the image stands
  upright and reads unmirrored; at its bottom it stands on its head, as a picture wrapped
  round a ring does. Round the ring it fits a whole number of times (25 on the 2 m ring),
  so it meets itself without a seam; over the tube it meets itself at the back, in the
  wall.
- **On the ring the image only sets its brightness**, as on the salvage ring: where the
  colour image is black the ring's green is dimmed to three quarters, where it is white it
  is at full, and its colour never changes. The ring is the escape cue's light
  (`exit_color` in `game/view/escape_cue_look.json`) and is unshaded, so the normal,
  roughness and emission images do not reach it, and the EXIT text above it never takes
  the pack. The tube is 8 cm thick, so the image shows there as light and dark flecks.
- **Open and shut read apart under any pack.** How far the iris stands open is its blades'
  turn, which no pack changes: shut, the blades close the ring; open, they lie round its
  rim and leave it clear, with the lit ring round them either way.
- A pack may give `exit` no colour values (`"values": {"exit": {}}` or nothing); one that
  does is refused.

`game/view/skin_object.gdshader` lays the image on the blades (`ExitSkin.blade_material`,
one material per iris) and `game/view/skin_exit_ring.gdshader` on the ring
(`ExitSkin.ring_uv` holds its rule in GDScript). The skin preview's `exit` view shows a
shut and an open iris in their signs on the mine room's far wall, with the test picture on
them under `--test-image`. Its `exit_hangar` view looks through an open iris into the hangar,
which wears the base's images (above).

### How the image lies on the miners

A trapped miner sits in a small escape pod under its green rescue beacon; once rescued,
miners stand and sit in the home base's tavern as the crew, each in a work suit of their
crew role's colour (#1990, proposed SKN-6):

- **The image follows the robots' rule, laid on each pod and each figure from outside in
  its own space.** On a side the image's top is the pod's or the figure's up and it reads
  unmirrored from outside; on the pod's top its top points to the pod's front, the side
  with the lit window (-Z). A pod's space is the miner's position with the level's axes,
  so every pod shows the same face to the same side. A figure's space is the figure
  standing, feet at the origin, facing the way it looks; a seated figure's thighs carry
  the image they had standing. One repeat covers 25 cm each way, counted from the pod's
  centre or the figure's feet.
- **On the pod the image dresses the body.** The beacon, its rescue ring, the pod's lit
  windows and the label that names a miner when first seen are drawn by the game from
  `game/view/miner_look.json` and `miner_label_look.json`, so a trapped miner still reads
  as someone to rescue under any pack (SKN-2, #1308).
- **On the suits only the role's colour is kept.** The suit is the role-coloured jacket
  and sleeves and the trousers (`HubTavernFigureMesh.SUIT_PAINTS`). On the role-coloured
  pieces the colour image sets only the brightness, from half the role's colour at black
  to all of it at white, so a crew role is still told by its colour (CRW-1); on the
  trousers the colour image is drawn as it is. Skin, helmet, boots and stools never take
  the pack.
- A pack may give `miners` no colour values (`"values": {"miners": {}}` or nothing); one
  that does is refused.

`game/view/skin_object.gdshader` lays the image on the pods (`WeaponSkin`'s material under
the `miners` target, one material shared by every pod) and
`game/view/hub_tavern_figure.gdshader` on the figures (still one material and one draw call
for the whole crowd). The skin preview's `miners` view shows a trapped miner with its pod
and label, and three crew figures standing, one facing the camera, one turned to show its
side and one its back, with the test picture on them under `--test-image`.

`game/view/skin_object.gdshader` lays the image on a heap (`WeaponSkin`'s material under the
`pickups` target) and `game/view/skin_ring.gdshader` on the ring (`RingSkin`), one material
shared by every ring. The skin preview's `pickups` view shows a heap of every kind, a
cell salts heap turned to show its left and its right side, and a ring out of reach and
one within it, with the test picture on them under `--test-image`.

### How the image lies on the home base props

The home base's props stand around the seated pilot: the cradle the ship rests on, the
tool racks on the right wall and the tall rack on the far left, the pedestal under each
station's screen, and the posts and lintel framing the shaft mouth (#1991, proposed
SKN-6):

- **The image follows the robots' rule, laid on each piece from outside in its own
  space.** On a side the image's top is the piece's up and it reads unmirrored from
  outside; on a top or bottom its top points to the piece's front (-Z). A piece's space
  is its own box, centred, turned as the room file turns it, so the cradle's arms carry
  the image along their 35 degree turn. A station's pedestal faces the seat: on the side
  the pilot sees, the image reads the right way up and unmirrored. One repeat covers
  50 cm each way, counted from the piece's centre.
- **Only the marked pieces take it.** The pieces are marked `"skin": true` in
  `game/data/hub/room.json` (props, details and stations); a piece of the same material
  that is not marked, such as a wall rib beside the shaft's posts or the workbench's base,
  which shares the tall rack's green, draws as before. Marked pieces must use a worn material (one with
  `wear`, `edge` or `panel_m`), and a doorway frame takes no mark.
- **What you read stays the game's.** The station screens, their words and the frame
  that marks the chosen station, the shaft mouth's amber rim, the tools on the rack, the
  cradle's glowing pad and the floor markings never take the pack, so the stations are
  still the easiest thing in the room to read (SKN-2). Wear, seams and bare edges still
  show over the image, as on the walls.
- A pack may give `base_props` no colour values (`"values": {"base_props": {}}` or
  nothing); one that does is refused, since a value would reach every piece of that
  material, marked or not.

`game/view/hub_room_wear.gdshaderinc` lays the image (the worn surface the room already
draws with), so the props add no material and no draw call (PRF-4). The skin preview's
`base_props` view looks from beside the seat over the station pedestals to the cradle,
the shaft mouth and the racks, with the test picture on them under `--test-image`; it is
lit normally only, as the base has no emergency light.

### How the image lies on the mine room props

The mine's rooms are dressed with large props by their module (`game/view/room_props.json`,
#2366): steel girders and columns, pipes, machinery housings and tanks, and rock outcrops.
Props are never turned, so their image is laid by the robots' rule in each prop's own
space, which is the mine's (#2451, SKN-6):

- **On its sides, the image's top is up** and it reads unmirrored as you look at that side.
- **On its top and underside, the image's top points to the mine's -Z.**
- **One repeat covers 1 m each way on every side**, counted from the prop's centre (a
  girder's centre is that of the whole girder, flanges and web together), so a long
  girder or pipe shows the image again every metre along it.
- A pipe, a tank or a rock takes the side each of its flat faces leans most towards, as a
  box around it would, so the image lies square on its front, back, sides, top and
  bottom and meets itself at an angle where two of them join.
- The pack's colour image is **tinted** by the material's own colour (the steel's, the
  paint's and the rock's in `room_props.json`), so a rock outcrop still reads as rock under
  a metal picture (#2661, SKN-2). Mid grey (`rgb(128, 128, 128)`) shows the material's
  colour as it is without a pack; darker and lighter parts darken and lighten it. Make the
  picture mostly neutral, around mid grey: a strong colour in it mixes with all three
  tints. The room's baked light still falls on it
  and still darkens each prop towards its foot, so the shapes read in the dark (GFX-4,
  GFX-5). Its roughness and normal images are the surface, and its emission image adds
  to the room's light on it, untinted.
- A pack may give `mine_props` no colour values (`"values": {"mine_props": {}}` or
  nothing); one that does is refused, since one value would paint the steel, the paint
  and the rock alike.

`RoomPropMeshes` works the rule out for every corner of the props' mesh and stores it in
the mesh's UVs, in metres; `game/view/room_prop.gdshader` divides by the repeat and, for
the normal image, leans the surface along the same picture axes. The props keep one
material per material name, so a pack adds no draw call (PRF-4). The skin preview's
`mine_props` view looks into the mine room dressed as a four-way room, with the test
picture on the props under `--test-image`.

Each target takes four textures: `albedo` (colour), `normal` (a tangent-space normal map),
`roughness` (greyscale, black glossy, white matt) and `emission` (black except what
glows). A pack that fills all fifty-six slots at these sizes uses about 58.7 MiB of
the 64 MiB budget (`max_pack_bytes`).

## Make a pack on your PC

### The workbench window

Everything below in one window, without typing a command (#2180). Start Comfy Desktop
first (step 1 below); the Quest on adb for Push.

1. **Open it**: double-click `tools\skin_window.cmd` in Explorer.
2. **Choose a surface** on the left, and a recipe at the top if the pack follows one.
   Type the pack's name (left empty with a recipe chosen, the pack takes the recipe's name).
3. **Edit** the prompt, and the recipe's words if a recipe is chosen, then **Save**.
4. **Run** makes the chosen surface (**Run every slot** makes them all) and shows the new
   picture; run it again until you like it.
5. **Preview** opens the pack on the game's own assets on this PC (needs Godot 4 on the
   PATH); close the preview to come back to the window.
6. **Push** (the **Push to headset** button) sends the pack to the Quest. The line at the
   bottom says it was sent, or why not: no headset on adb, adb missing, or the pack refused.

Preview and Push start the same scripts with the same arguments as steps 3 and 4 below,
so the window and these commands always do the same thing. The command-line steps:

The quick way: one command makes the colour image of every slot with the ComfyUI on your
PC, then builds the pack. Steps 1 and 2 below are the same thing by hand, and still work
for images made anywhere else.

**Once.** Comfy Desktop is installed, `sd_xl_base_1.0.safetensors` is in its
`models\checkpoints` folder, and Python 3 is installed (python.org, "Add to PATH"
ticked). No add-on, no Comfy account and no key: the workbench sends whole job graphs
made of ComfyUI's built-in boxes (`tools/comfy/*.json`), so nothing is wired by hand in
the Comfy canvas.

1. **Start Comfy Desktop** and wait until its console says
   `To see the GUI go to: http://127.0.0.1:8188`. If it names another address, put that
   in `"server"` in `tools/skin_workbench.json`.
2. **Run one command** from the repository folder:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Pack rock1
   ```

   It runs every prompt file in `game/data/skin_prompts/` and saves
   `<slot>.albedo.png` in `%USERPROFILE%\skins\rock1_images`, then builds the pack
   `%USERPROFILE%\skins\rock1` with the pack script (step 2 below). About a minute per
   slot on an RTX 3070 Ti.
   - One slot only: add `-Slot mine_wall_rock`. The other images already in the folder
     go into the pack too, so a slot can be made again until you like it.
   - Your own words, added to the prompt: `-Words "rusty red veins"`.
   - The same pictures again: `-Seed 1234`. Each slot's seed is printed and kept in the
     pack's `skin.json`.
3. **Preview it** on the game's own assets (step 4 below; needs Godot 4 on the PATH):

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 rock1 -Root $HOME\skins
   ```

   The first time, and again after a pull changed the game's files, the script imports the
   game project before the preview opens (it says so in one line and takes a minute or
   two); without the import the preview would open as a plain grey window (#2280). If the
   import fails, the script says so and where Godot's output is, and opens nothing.

4. **Send it to the headset** (step 5 below):

   ```powershell
   powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\rock1
   ```

### Make a pack from a recipe

A recipe (`tools/skin_recipes/<id>.json`, #2196) says how a whole pack looks, so a pack is
one command instead of words typed per slot:

```powershell
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe winter_holiday
```

This makes the pack `%USERPROFILE%\skins\winter_holiday`; preview and send it as in steps 3
and 4 above. Each slot's prompt is the prompt file's prompt, then the recipe's `words`,
then that slot's words in the recipe, then any `-Words`; the recipe's `negative` is added
to every negative prompt. `-Pack`, `-Slot`, `-Seed` and `-Words` work as without a recipe,
and each slot's entry in `skin.json` names the recipe beside its seed. The pack is shown
in the dev menu by the recipe's `name` ("Winter holiday"); one given its own id with `-Pack`
is shown by that id (#2787). An unknown recipe stops with one line naming the recipes there
are.

| Recipe | Look |
| --- | --- |
| `winter_holiday` | New Year and Christmas (Novy God): snow, frost, garlands and warm lights on cold metal. Not Hanukkah. The base walls carry one big painted arrow, so a picture laid wrongly shows at once. |
| `future` | Clean seamless panels, thin dim light lines, smoked glass and brushed alloy in cool blue-grey and white. Robots stay dark alloy. |
| `retro` | Chunky rounded shapes, warm enamel (cream, mustard, deep teal, oxblood), big rivets, worn paint and a few bold, broad stripes; never fine stripes that strobe. Robots stay dull dark grey. |
| `high_vis` | High visibility: flat greys one step apart per surface kind, crisp dark edges, and safety yellow only as broad bands on the base walkways, the exit ring and the miners. No orange or red, so hazards keep their own colours; robots stay plain matte black. |
| `calm` | Soft, large, low contrast shapes in muted colours with no fine busy detail, so surfaces flicker less at speed. **A look the pilot picks, not a comfort setting**: no comfort preset selects it and it changes nothing in the simulation (CMF-6, ARC-3). Whether it eases queasiness is for the headset to tell. |

The two newer recipes (#2197) are one command each:

```powershell
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe future
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe retro
```

#### The five packs, one after another

`high_vis` and `calm` (#2198) are experiments to judge in the headset, not decided
features. For each pack, in this order (`winter_holiday`, `future`, `retro`, `high_vis`,
`calm`), from the repository with Comfy Desktop running and the Quest on adb:

1. Make it: `powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe <id>`
2. Preview it on the PC: `powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 <id> -Root $HOME\skins`
3. Push it: `powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\<id>`

Spelled out:

```powershell
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe winter_holiday
powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 winter_holiday -Root $HOME\skins
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\winter_holiday

powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe future
powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 future -Root $HOME\skins
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\future

powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe retro
powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 retro -Root $HOME\skins
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\retro

powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe high_vis
powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 high_vis -Root $HOME\skins
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\high_vis

powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Recipe calm
powershell -ExecutionPolicy Bypass -File tools\skin_preview.ps1 calm -Root $HOME\skins
powershell -ExecutionPolicy Bypass -File tools\push_skin.ps1 $HOME\skins\calm
```

4. Then, in the headset, switch between them: dev menu, Display, Skin, left and right to the
   pack, confirm. All five are listed beside `default` once pushed; look at every skinnable
   surface under each, and fly `high_vis` and `calm` at speed in a tunnel.

#### The packs with the PC job

The same packs can be made by a job on the PC instead of typing the commands (#2759):
`.github/workflows/skin-packs.yml` runs on the quest-pc runner, which runs in your
signed-in session, so it reaches the Comfy Desktop open there.

1. Start Comfy Desktop and wait for its address, as in step 1 above. Leave the number next
   to its Run button at 1: the job sends its own jobs and does not use it.
2. On GitHub: Actions, **Skin packs**, **Run workflow** on `main`. `recipes` holds the
   recipes to make, separated by spaces (all five by default); `seed` is empty for new
   pictures.
3. The job checks that Comfy answers, then runs `tools\skin_workbench.ps1 -Recipe <id>`
   for each recipe into its own folder: about 70 minutes for all five. It stops with one
   line at the first problem, and the packs made before it are still uploaded.
4. The packs (not the full-size images) are the run's `skin-packs` artifact, kept 14
   days. Put them into the build as in "Packs in the build" below.

A recipe has `id` (its file name), `name` (the pack's name in the dev menu, short enough
that "Skin: <name>" fits the menu's row), `purpose` (one line), `words`, `negative`, `slots`
(every target of `game/data/skins/slots.json`, `""` where the shared words fit) and
`readability` (a line per slot group, at least `hazards`, `pickups` and `robots`, saying
how they stay readable, SKN-2; neither the shared `words` nor the `pickups`, `robots` or
`hazards` words may ask for the warning colour by name, such as pink or magenta, #2452).
`python3 tools/skin_recipes.py` checks them all, and
`tools/test_skin_recipes.sh` runs that check in CI, with the banned names from
`game/tests/name_check.gd` (NAM-3). Recipes stay on the PC side: nothing in the game reads
them.

Two parts are optional (#2277). `replace` swaps words of a slot's prompt file prompt, so a
recipe can change the colours the prompt opens with instead of adding words after them
that pull the other way: `winter_holiday` turns the mine wall's "dark grey-brown rock
face" and "muted colours" into a snowy blue-grey, and asks for snow lying on the ledges.
A replacement whose words are no longer in the prompt file stops the run with one line.
`look` says what the made picture should measure against one made with no recipe and the
same seed: the share of near-white pixels (`white_share`, least and most, so the snow
shows and the wall stays mostly mid-dark for SKN-2) and the mean colour difference
(`differs_by`). Measure it on the PC:

```powershell
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Pack plain_rock -Slot mine_wall_rock -Seed 7
powershell -ExecutionPolicy Bypass -File tools\skin_workbench.ps1 -Pack winter_rock -Recipe winter_holiday -Slot mine_wall_rock -Seed 7
python tools\skin_look.py winter_holiday mine_wall_rock $HOME\skins\winter_rock_images\mine_wall_rock.albedo.png $HOME\skins\plain_rock_images\mine_wall_rock.albedo.png
```

It prints the snowy share and the colour difference, each with `ok` or `FAIL`.

**How the pictures repeat.** SDXL does not draw repeating pictures, and the tiling add-ons
crash ComfyUI 0.47, so each slot is three jobs: the picture; the picture shifted by half
both ways, with the cross where its edges now meet repainted under a soft mask; then
shifted by a quarter, with the two spots where that cross touched the border repainted.
Outside the masks the pixels stay exactly as they were, so every edge of the final image
is two pixels that were neighbours, and the pack script measures no seam.

**Settings** in `tools/skin_workbench.json`: `server`, `model` and `model_licence`
(written into each slot's `licence`), `size` (1024; the pack script scales the 512 slots
down), `steps`, `cfg`, `sampler`, `scheduler`, `repaint_denoise`, `repaint_band` (the
width of the repainted cross, as a share of the image), `out_dir`, `job_timeout_s` and
`poll_s`.

**When it stops.** Each problem ends the run with one plain line, and images already
made stay in the images folder; run again with `-Slot` for the ones left:

- `Nothing answers at http://127.0.0.1:8188`: Comfy Desktop is not running, or uses
  another address (`server`).
- `ComfyUI has no model "..."`: the file is not in `models\checkpoints`, or `model` is
  misspelt.
- `The <slot> <job> job failed in ComfyUI: ...` or `stopped answering`: ComfyUI's own
  console has the details.

The workbench makes the colour images only. Normal, roughness and emission maps can be
added to the images folder by hand as in step 1; the pack names them as added by hand,
so give their source and licence in `docs/licences.md` before such a pack is committed.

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
screenshots of the original games may go into a prompt, be used as an input image,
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

`-Name` is the name the dev menu shows. Left out, the pack takes the `name` of the recipe of
the same id in `tools/skin_recipes`, so a shipped recipe pack made again (`calm`, say) keeps
its menu name "Calm"; an id with no recipe is shown by the id (#2787). Only `default` is
refused as an id.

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
- for a `pickups`, `robots` or `hazards` colour image, prints the share of it in the
  hazards' reserved warning colour with `ok` or `FAIL`, and refuses it over the game's
  limit (see "The reserved warning colour" above). The workbench packs with this script,
  so it shows the same lines.

Only when every check passes does it write the pack, to `<the images folder's
parent>\rust` (or `-OutDir`), with `skin.json` naming the source, generator and licence of
each texture. A refused pack writes nothing and lists every problem, for example:

```text
Pack rust refused, nothing written:
  mine_wall_rock.albedo.png does not tile: it changes 0.214 more across its repeat than anywhere inside (limit 0.060)
```

An image whose name is not a slot, or that is not a PNG, is refused by name, so a typo
cannot drop a texture silently. A pack may not take the id `default`. A pack the build already ships, such as
`calm`, can be made again and put back with `tools/ship_skin.py --replace` (#2771); it
cannot be pushed to the headset under that id, because the build's copy wins.

## 3. Record it in `docs/licences.md`

A pack that is only tried on your headset needs nothing more. A pack that is committed to
the repository, or whose images are, needs a row in `docs/licences.md` before it merges:
the pack's path, the source, the licence and the generator (model and runner), as in the
rows already there. The values are in the pack's `skin.json`. If the runner or the model is
new to the project, its own licence goes in a row too.

## 4. Look at it on the PC

Before the pack goes to the headset, open it in the skin preview scene. It shows the pack
on the game's own assets and lighting, one view at a time: a mine tunnel, every robot type
in a mine room, a live reactor beside a wreck, dropped guns and shots, the mine room, the cockpit (seated in the
tunnel), the ship on its cradle
and the home base walls and floor from two corners (between them they show all four walls),
the carrier's hangar as it digs, the end screens' room and the wall round the launch iris.
From the repository, with Godot 4 on the PATH:

```powershell
godot --path game res://view/skin_preview.tscn -- --skin=rust --skin-root=C:\path\to\my_images
```

Started by hand like this, run `godot --headless --path game --import` once first on a new
clone and after a pull; `tools\skin_preview.ps1` does that for you.

- `--skin=<id>` is the pack's id; without it the preview shows `default`.
- `--skin-root=<folder>` is the folder that holds the pack's folder (the folder the pack
  script wrote `rust` into). Without it the pack is looked for in the build, then in the
  game's storage, as on the headset.
- `--test-image` shows a test picture instead of a pack: a red arrow pointing up on the
  left and a blue letter F on the right, on the mine walls, the home base walls and
  floor, the robots, the reactor and the guns and shots. Where it lies right, every arrow on a wall points up and every F reads normally; on
  the base floor the arrows point to the hangar door, and on the mine's floors and ceilings
  to the level's +Z (in the tunnel view, back towards the camera). On the robots every
  arrow on a side points up, and on a robot's top it points the way the robot faces; on
  the reactor's ribs and pipes and on a gun's sides every arrow points up and every F reads
  normally; along a shot only light and dark stripes show. On the exit's blades every
  arrow points across the blade, and on the exit ring's top only light and dark flecks
  show (the tube is narrower than the arrow). On a pod's sides and a crew figure's front,
  back and sides every arrow points up and every F reads normally; on a suit's jacket
  they show only as darker shapes in the role's colour. It is drawn by the game
  (`game/view/skin_test_image.gd`) and saved as the pack `test_image` in the game's own
  `user://meltdown_skin_test` folder, which the dev menu does not list. The `skin_preview`
  acceptance step shows it on the mine tunnel, the robots, the reactor, the guns and
  shots, the component heaps and rings, the hazards, the exit, the hangar behind it, the miners, the mine room, the
  mine room's props, the home base views and the rooms between flights (`skin_preview_test_image_*` screenshots). On the base props' sides
  every arrow points up and every F reads normally.
- Right and Left arrows step through the views. E switches between the normal lighting and
  the emergency lighting the mine takes once the reactor has died. The base views and the
  rooms between flights have no emergency lighting, because the game draws none there.
- T switches between your pack and `default` on the same view, so you can compare before
  and after; the caption says which one is shown.
- The panel in the top right says whether the pack is usable, each line PASS or FAIL with
  what was measured: the texture memory against the budget (the same number the game
  refuses a pack over), whether the pack names only skin surfaces (so hazards, pickups and
  robots stay as the game draws them), whether it keeps the hazards' warning colour to the
  hazards' outline (no pickup, robot or hazard image wears it), and whether the game's
  loader takes the pack. P hides and shows it.
- The tunnel view has a hazard (a fire), a pickup and a robot in it, drawn as in a run, so
  you can see by eye that they still stand out against your walls (SKN-2). The robots view
  has every type in it, so you can check each is still known by its lights and shape under
  your pack. A robot prop may take `"turn_deg"` to show its side or back. The reactor view
  has a live reactor and a wreck (props of kind `reactor`, id `live` or `wreck`, with an
  optional `radius`), so you can check the core still glows through your pack and the
  wreck still reads as burnt out. The weapons view has dropped guns (a pickup prop may
  take `"turn_deg"` too: 90 shows a gun's left side, -90 its right) and shots (props of
  kind `shot`, id a weapon row of `game/view/projectile_look.json`), so you can check every
  gun's glow and every shot's colour still show through your pack. The pickups view has a
  heap of every component kind (props of kind `component`, id a kind of
  `game/view/component_look.json`, with an optional `"turn_deg"`) and two salvage rings
  (kind `ring`, id `far` or `near`), so you can check each kind is still known by its
  glowing shape and colour and the near ring still outshines the far one. The hazards
  view has fires and fallen and falling rock and blocks (props of kind `hazard`, id
  `fire`, `rock`, `block`, `falling_rock` or `falling_block`; a block's side is twice its
  `"radius"`), so you can check a fire still burns blue and a warning still glows
  through your pack. The exit view has the exit sign and its iris twice on the room's far
  wall (props of kind `exit`, id `shut` or `open`), so you can check the ring still glows
  green and a shut iris still reads apart from an open one through your pack. The miners
  view has a trapped miner (a prop of kind `miner`, id `trapped`) and crew figures (kind
  `crew`, id a role of `game/view/hub_tavern_crowd.json`, with an optional `"turn_deg"`),
  so you can check the beacon, the pod's window and the label still stand out and each
  role still shows its colour through your pack.

The pack is loaded exactly as the game loads it, so a pack the game would refuse is refused
here too: the caption shows the reason and the preview carries on with `default` (SKN-3).
The views and their camera poses are in `game/data/skins/preview_views.json`; move a camera
or add a view there, no code needed. A view of a room between flights has `"place": "scene"`
and `"scene"`: `dig`, `end_screen` or `launch`; its camera stays at `[0, 0, 0]`, the pilot's
head, because these rooms are painted to be seen from there.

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
build, with no new build (SKN-4). Switch to it live in the dev menu: Display, Skin (#1726).
Opening the menu checks each pack's `skin.json` but reads no picture, so a pack with a bad
picture is listed like a good one until you choose it. It is then refused, its row gives the
reason, and the row keeps it until the pack's files change (#2783).
A chosen pack is read away from the main thread and goes on every surface in one frame when
it is ready; until then the old look stays and the row says "(loading)". A refused pack
leaves the look that was on, and the last of several quick choices wins (#2784).

## Packs in the build

A pack in `game/data/skins/<id>` ships in every build beside `default`, and is chosen
in the dev menu: Display, Skin (decision record 0014; nothing else in the game lists
packs). The game reads a pack's PNGs as raw bytes, but Godot imports a PNG under the
project as a texture and leaves the raw file out of the APK. So each built-in PNG has a
`<name>.png.import` holding only `importer="keep"`, which exports the file as it is.
`tools/ship_skin.py` copies a made pack in and writes those files:

```sh
python3 tools/ship_skin.py <the made pack's folder>
```

It copies `skin.json` and the PNGs it names, refuses `default` and an id already in the
build (`--replace` to replace it). `game/tests/test_skin_build_packs.gd` fails on a
built-in PNG without the keep import and on a built-in pack the loader refuses. Then add
the pack's rows to `docs/licences.md` (step 3 above). PNGs go through Git LFS
(`.gitattributes`).

## Later

Pilots making skins in the game is left for its own decision record (0014). The pack
script stays the last step whichever way the images are made, and it takes images made
anywhere.
