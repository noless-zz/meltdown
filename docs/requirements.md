# Meltdown requirements

Exported from the requirements document "Descent: Meltdown - Requirements for a Quest 3
Roguelike Tunnel Shooter" on 2026-11-14. This file is the single source of requirement IDs.
Priorities: **M** Must, **S** Should, **C** Could.

## 1. Concept

An original six-degrees-of-freedom tunnel shooter for Meta Quest 3. Each run is one descent
into a generated mine:

1. **Descend.** Fly through a mine assembled differently every run; choose how deep to push.
2. **Blow the reactor.** This starts the meltdown timer.
3. **Escape through what you explored.** Every looted side tunnel lengthens the way out,
   and the collapsing mine closes some passages and opens others.

First release: solo and online co-op for 1-4 players; roguelike layer (salvage as the
build, rescued miners and crafted upgrades as permanent progression, branching mine types); four comfort
presets. Out of scope: competitive modes, more than 4 players, store publication, other
headsets (see M9).

### Naming

| ID | Requirement | P |
| --- | --- | --- |
| NAM-1 | Repository, Android package ID, save files and code use the codename `meltdown`; the display title is one setting. | M |
| NAM-2 | No public store page, trailer or paid release uses "Descent" without written permission from the trademark owner. | M |
| NAM-3 | No names, levels, ship or robot designs, sounds or music from the original games under any title. | M |

## 2. Game design

The first run lasts 20-30 minutes; runs grow longer as the player completes them (RUN-1) and
can be split with suspend (RUN-8). A run ends in escape or loss of the ship.

| ID | Requirement | P |
| --- | --- | --- |
| FLT-1 | Six-degrees-of-freedom flight: forward/back, strafe, up/down, pitch, yaw, roll; light inertia, no gravity. | M |
| FLT-2 | Afterburner with a recharging energy pool. | M |
| FLT-3 | Wall collisions bounce and deal minor damage, never stop the ship dead. | M |
| CMB-1 | Two primary and two secondary weapon slots. A ship starts each run with the loadout named in its ship data file, changed only by what the player fitted at the hub (CRF-4); every other weapon comes from salvage found during the run. | M |
| CMB-2 | Shields recharge from energy; hull damage is permanent for the run unless repaired with salvage. | M |
| CMB-3 | At least 12 robot types at release, each with distinct movement, attack and salvage drop. | M |
| CMB-4 | A boss guarding the reactor on every third level. | S |
| CMB-5 | Flares and a headlight the player switches on and off. | M |
| CMB-6 | Look-aim: the ship's guns aim along the pilot's head direction (the Quest 3 has no eye tracking) within a cone around the nose, following it at a gimbal turn rate. The aim direction is part of the player's input each tick, so the authoritative simulation fires along it and replays record it. Cone width and gimbal rate are data and are the same however the pilot has look-aim. | M |
| CMB-7 | Aim assist: a shot bends towards a target within a small cone of where it is aimed. It is separate from look-aim and can be used alongside it; its cone is data. | S |
| CMB-8 | Look-aim and aim assist are utility modules (CRF-5), crafted (CRF-3) and fitted (CRF-4) like any other module. Presets 1 and 2 have look-aim without a module, as the comfort table says. Changing preset, including mid-run, sets look-aim to the new preset's value unless a look-aim module is fitted, in which case it stays on. | M |
| RUN-1 | A run is one dig by the carrier (CRW-2): a chain of levels. The first run has 3 levels. Each run the player completes lets the next run be longer, by a growth curve and a cap that are data; losing the ship does not shorten the next run. Between levels the player picks one of two or three shafts with shown risks and rewards. | M |
| RUN-2 | Each level ends by destroying its reactor, which starts a visible meltdown timer. | M |
| RUN-3 | The exit is the entrance: the player escapes back through explored tunnels. The entrance is the carrier's hangar door, a pressure iris that opens to launch the ship into the level and closes behind it when it returns. | M |
| RUN-4 | During meltdown the mine changes (cave-ins, failed blast doors, fire, debris). A route to the exit always exists. | M |
| RUN-5 | The timer scales with the shortest escape path at the moment the reactor dies. | M |
| RUN-6 | An alarm level rises with time and noise; robots seal doors, reroute and call reinforcements. | S |
| RUN-7 | Losing the ship ends the run; salvage is lost, the hold included (LOT-4); crew, unlocks, banked components (CRF-2) and rolled weapons and parts kept at an escape (LOT-5) are kept. | M |
| RUN-8 | A run can be suspended between levels and resumed later. | M |
| RUN-9 | A daily seed gives every player the same mines. | C |
| SLV-1 | Destroyed robots drop the weapon or part they used, with its roll (LOT-1); the player pulls it into the cockpit and slots it by hand, or puts it in the hold (LOT-4). | M |
| SLV-2 | At least 30 parts at release across weapons, shields, engines and utilities. | M |
| SLV-3 | Trapped miners can be rescued on most levels; each is lost if the player does not escape. | M |
| CRF-1 | Destroyed robots also drop components, a small number of resource kinds collected by flying through them. Each component carries an element (LOT-3). Kinds, elements and drop tables are data. | M |
| CRF-2 | Components are banked each time the player escapes a level. Components picked up on a level the player does not escape are lost with the ship. | M |
| CRF-3 | At the hub the player crafts upgrades from banked components: weapons, shields, hull, engines and utility modules. A crafted upgrade is permanent. | M |
| CRF-4 | Before a run the player fits crafted upgrades to the ship at the hub: weapons into the weapon slots, modules into the utility slots (CRF-5). | M |
| CRF-5 | A ship has utility slots, separate from the four weapon slots, for modules that are not weapons (for example an extended radar or a mine scanner). The number of slots is ship data. | M |
| CRF-6 | Upgrades form a tech tree with separate branches (weapons, defence, engines, utility). An upgrade needs the one before it and a component cost. The tree is data. | S |
| CRF-7 | Higher tiers need components that only deeper levels and riskier shafts drop, so progress in the tree follows progress in depth. | S |
| CRF-8 | At the Workbench the player crafts (CRF-3) in a short hands-on task. A poor round loses no components; it only takes longer. A perfect round improves one number the crafted item already has, of the kinds a trait may change (LOT-2), by a small margin; an item without such a number is crafted as it is. The margin and the task's timings are data. | S |
| CRW-1 | Rescued miners join the hub ship as crew with a role that unlocks a permanent benefit. | M |
| CRW-2 | The hub is a small base, a main room with at most a side room or two off it (such as a tavern for the crew), where the player views crew, unlocks and statistics, crafts and fits upgrades (CRF-3, CRF-4) and launches runs. The base is inside the carrier, a digging ship that bores down the mine from level to level. | S |
| CRW-3 | Permanent progression widens options and never trivialises early levels. | S |
| CRW-4 | A rescued miner has a rank, set by the depth of the level they were rescued at: deeper is higher. A higher rank adds more of the role's benefit (CRW-1), under the same cap per benefit for the whole crew (CRW-3). Ranks, depths and amounts are data. Crew saved before ranks existed are given a spread of ranks and roles once, from a seed, and every miner is kept. | S |
| CRW-5 | A rescued miner has a short story of two or three sentences, shown when the player points at or walks up to them at the base. The stories are written ahead of time, kept as data files and given out from the profile's seed, so a miner always has the same one. They change nothing in play. | S |
| GEN-1 | Levels are assembled from hand-authored room and tunnel modules joined at standard connectors, from one seed. | M |
| GEN-2 | The same seed always produces the same level on every device. | M |
| GEN-3 | Every generated level passes automatic checks: connected, tunnels wide enough, reactor and exit reachable, escape possible in time. | M |
| GEN-4 | At least four mine themes at release, each with its own modules, hazards and robots. | S |
| GEN-5 | Levels are three-dimensional: shafts, loops, rooms entered from any side, no fixed floor. | M |
| LGT-1 | Mines are dark by default; player lights, weapons, flares and restored power are the main light sources. | M |
| LGT-2 | Some robots detect light and sound, so flying dark and slow is a valid stealth approach. | S |
| MAP-1 | A 3D wireframe map of explored tunnels appears as a hologram the player holds, turns and scales by hand. | M |
| MAP-2 | During meltdown the map marks blocked passages and suggests the shortest known route. | S |

### Random loot

Words used in this file, defined once:

- **Roll:** the random values a weapon or ship part gets when it drops or is crafted: its
  maker and its traits. Rolls are drawn from the run's seed, so the same seed and inputs
  give the same rolls on every device (GEN-2, ARC-2).
- **Maker:** the made-up manufacturer of a weapon or ship part, one of 3 to 5. Each maker
  gives its own kind of random effect.
- **Element:** a property a component carries, one of 4 to 6. Each element gives its own
  random effect to what is crafted from the component.
- **Trait:** a rolled change to one number a weapon or ship part already has.
- **Hold:** the ship's store of spare weapons and parts during a run, apart from the weapon
  and utility slots.

The first slice, seeded modifiers on dropped primary weapons and the cockpit comparison of
a drop with what is fitted, is built beside M6 and nothing in it outlives the run (#1886).
The rest of this group is built after gate G6 (section 9).

| ID | Requirement | P |
| --- | --- | --- |
| LOT-1 | A dropped (SLV-1) or crafted (CRF-3) weapon or ship part carries a roll, so two drops of the same weapon or part can differ. | S |
| LOT-2 | A trait changes only a number the weapon or part already has: fire rate, shot size, damage, shot speed, energy, shield or hull. Makers' and elements' effects are given as traits. New effects (for example burn, chain or slow) are later work, not required here. | S |
| LOT-3 | Components carry an element (CRF-1), whose effect goes into what is crafted from them at the base (CRF-3). | S |
| LOT-4 | During a run the ship carries spare weapons and parts in its hold. In the mine the player puts items in the hold, drops them from it, and compares any of them with what is fitted. Nothing is crafted in the mine; crafting stays at the base (CRF-3). The hold's size is data, 8 items to start. | S |
| LOT-5 | Rolled weapons and parts the ship carries when it escapes a level, fitted or in the hold, are kept, as components are banked (CRF-2), and wait in the base's inventory to be fitted (CRF-4). Those picked up on a level the player does not escape are lost with the ship (RUN-7). | S |
| LOT-6 | Makers, elements, traits, their effects and ranges, the hold's size and the roll tables are data files (ARC-4). Makers and elements have invented names, nothing from the original games (NAM-3), and are renamed in data without code changes. | S |

## 3. Comfort

Four presets; every setting individually adjustable; the game is completable at every step.

| Setting | 1 Anchored | 2 Guided | 3 Pilot | 4 Unrestricted |
| --- | --- | --- | --- | --- |
| Yaw | Snap, 30 or 45 degrees | Smooth, capped | Smooth, full | Smooth, full |
| Pitch | Snap or slow, limited to +-60 degrees | Smooth, capped | Full | Full |
| Roll | Off, auto-level | Off, auto-level | Manual, optional auto-level | Fully manual |
| Vignette | Strong, all motion | Medium, rotation | Light, fast rotation | Off |
| Cockpit | Solid frame, small windows | Solid frame, wide canopy | Open canopy | Minimal glass canopy |
| Acceleration feel | Softened | Softened | Full | Full, with inertia drift |
| Hits | No cockpit shake | Light shake | Full shake | Full shake and spin |
| Refresh rate | 90 Hz | 90 Hz | 90 Hz | 90 Hz, 120 Hz option |
| Look-aim (CMB-6) | On, no module | Pilot's option, no module | Crafted module | Crafted module |
| Aim assist (CMB-7) | Crafted module | Crafted module | Crafted module | Crafted module |

| ID | Requirement | P |
| --- | --- | --- |
| CMF-1 | Four presets as in the table, plus a custom mode exposing every row. | M |
| CMF-2 | Preset 4 applies no comfort intervention of any kind. | M |
| CMF-3 | Preset 1 never produces smooth rotation of the view, including impacts, cutscenes and death. | M |
| CMF-4 | First launch runs a two-minute flight test that recommends a preset; changeable any time, including mid-run. | M |
| CMF-5 | No level, robot or boss requires manual roll or fast rotation to beat. | M |
| CMF-6 | Presets change how motion is shown, not balance: speed, damage and timers are identical for everyone. Look-aim without a module on presets 1 and 2 (CMB-8) keeps that parity: those presets limit how the ship turns, so without it the pilot could not aim, and it has the same cone and gimbal rate as the crafted module. | M |
| CMF-7 | Swivel-chair mode: turning the body in a real chair turns the ship. | S |
| CMF-8 | In the mine the view is never moved by anything other than the ship's simulated motion; menus, deaths and level changes use fades. At the home base the pilot may also move between the stations with the controllers: on preset 1 by fixed hops from station to station with a fade and no smooth motion (CMF-3); on presets 2 to 4 freely across the floor, upright and without flying, under the preset's own turn and vignette settings. While the home base is being made ready on arrival, a docking scene is shown: on presets 2 to 4 it may move the view in a camera flight into the dock; on preset 1 it is shown from a still camera (CMF-3). Nothing else moves the view at the base. | M |
| CMF-9 | In co-op, comfort settings apply only to the player's own view. | M |
| CMF-10 | A "take a break" prompt after 30 minutes on presets 1-3, which can be switched off. | C |
| CMF-11 | Seated play is the default; standing play works with the same settings. | S |

## 4. Multiplayer

| ID | Requirement | P |
| --- | --- | --- |
| MP-1 | 1-4 players share one run: same mine, meltdown timer and alarm level. | M |
| MP-2 | One authoritative simulation decides robots, damage, salvage and mine changes; clients send inputs and predict only their own ship. | M |
| MP-3 | The authoritative simulation runs inside one headset (host) or as a headless Linux server, from the same code. | M |
| MP-4 | Friends join with a short room code; no router configuration. | M |
| MP-5 | Two headsets on one network find each other and play without internet. | S |
| MP-6 | Playable at 150 ms latency and 2% packet loss with no visible rubber-banding of the player's own ship. | M |
| MP-7 | Upstream under 128 kbps per client, under 512 kbps for a hosting headset. | S |
| MP-8 | Rejoin within 5 minutes; host loss pauses and migrates or ends cleanly with progress saved. | S |
| MP-9 | Built-in voice chat with per-player mute. | S |
| MP-10 | Other players' ships, headlights and hand-held maps are visible; head direction shows through the canopy. | S |
| MP-11 | Client and server versions are checked on join. | M |
| COOP-1 | Robot count and health scale with player count. | M |
| COOP-2 | Salvage drops are shared from one pool. | S |
| COOP-3 | A destroyed ship ejects a pod a teammate can tow to a repair point, once per level. | S |
| COOP-4 | The run succeeds if at least one ship escapes; miners count only if their carrier escapes. | M |
| COOP-5 | Crew and unlocks earned in co-op are saved to every participant's profile. | M |
| COOP-6 | Each player's comfort preset is independent. | M |
| COOP-7 | Pilots in one lobby can visit each other's home base through a dock. There they see its crew, ship and logbook and each other, and can talk. A visitor changes nothing there, except at the terminal of COOP-8. | S |
| COOP-8 | At a terminal by the dock, two pilots in one lobby can hand over banked components and miners to each other. Nothing moves until both have approved the same list. | S |
| PUB-1 | Hosted dedicated servers in at least two regions. | C |
| PUB-2 | 8 players per run. | C |
| PUB-3 | Platform friends, invites and join-from-menu through Meta platform services. | C |
| PUB-4 | Public matchmaking with reporting and blocking. | C |

## 5. Platform, graphics, audio, performance

Quest 3: 2064 x 2208 per eye, Snapdragon XR2 Gen 2, 8 GB RAM, 72/90/120 Hz. Frame budgets:
13.9 ms at 72 Hz, 11.1 ms at 90 Hz, 8.3 ms at 120 Hz.

| ID | Requirement | P |
| --- | --- | --- |
| PLT-1 | Runs standalone on Quest 3; solo play needs no internet. | M |
| PLT-2 | OpenXR is the only VR interface. | M |
| PLT-3 | Runs on Quest 3S at automatically reduced resolution. | S |
| PLT-4 | A desktop flat-screen build exists for development, bots and tests. | M |
| PLT-5 | Two control schemes (gripped virtual stick and throttle; thumbsticks only), remappable, left-handed mode. | M |
| PLT-6 | Controller haptics for weapons, impacts, afterburner and the meltdown alarm. | S |
| PLT-7 | Pauses (solo) or shows a safe overlay (co-op) when the headset is removed. | M |
| GFX-1 | Forward mobile renderer, single-pass stereo, 4x MSAA, fixed foveated rendering. | M |
| GFX-2 | Physically based materials on ships, robots and mine modules. | M |
| GFX-3 | Room-and-portal visibility: only the current room and rooms seen through openings are drawn. | M |
| GFX-4 | Up to 8 dynamic lights in view; shadows from the player's headlight only. | M |
| GFX-5 | Baked ambient light per module. | S |
| GFX-6 | Meltdown effects without full-screen passes. | S |
| GFX-7 | Dynamic resolution scaling. | M |
| SKN-1 | Every 3D asset in the game takes its textures and material values from a skin pack, a folder with a manifest and its textures: ship, cockpit, mine themes, home base, robots, reactor, exit iris and exit, weapons and their shots, pickups, hazards, trapped and rescued miners (in their pods in the mine and as crew in the home base) and props. The default look is the pack `default`. | S |
| SKN-2 | A skin changes presentation only. It cannot change simulation state, and hazards, pickups and robots stay readable under every pack. | S |
| SKN-3 | A pack that is broken or over the texture memory budget is refused with the reason, and the default stays. | S |
| SKN-4 | A developer can load a new pack onto the headset without a new build and switch packs from the dev menu. | C |
| SKN-5 | A PC tool previews a pack on the game's own assets and lighting, packs it and sends it to the headset. Images come from a local model on the PC or from files; no service and no key in the repository or the build. | C |
| SKN-6 | Every skinnable asset lays a pack's picture one known way: UVs in the object's own space, in metres, with the direction written in `docs/skins.md` and the asset's prompt file. Text in a picture reads the right way up and not mirrored on every face where the player sees it. | S |
| AUD-1 | Head-tracked spatial audio with reverb that changes with room size. | M |
| AUD-2 | Robots are identifiable by sound before they are seen. | S |
| AUD-3 | Adaptive music that escalates with the alarm and switches at meltdown. | S |
| PRF-1 | 90 Hz default, fallback to 72 Hz, 120 Hz option on preset 4. | M |
| PRF-2 | CPU and GPU frame time each under 11.1 ms at 90 Hz. | M |
| PRF-3 | Under 1% dropped frames in a 25-minute run. | M |
| PRF-4 | About 150 draw calls per frame or fewer. | S |
| PRF-5 | About 600,000 triangles per frame (both eyes) or fewer. | S |
| PRF-6 | Memory under 3.5 GB. | M |
| PRF-7 | Level generation and load under 8 seconds. | S |
| PRF-8 | Stress scene: largest room, 20 robots, 4 player ships, 8 lights, meltdown effects on. | M |
| PRF-9 | A hosting headset meets PRF-1 to PRF-3 while simulating for 4 players. | M |

## 6. Architecture

Engine: Godot 4, GDScript. Layers: simulation core (fixed 60 Hz, deterministic), mine
generator, network layer, presentation, XR and comfort layer, meta-game.

| ID | Requirement | P |
| --- | --- | --- |
| ARC-1 | The simulation core runs with no display, headset or audio device. | M |
| ARC-2 | Same seed and inputs produce identical state hashes on desktop and Quest. | M |
| ARC-3 | Comfort settings are applied only in the XR layer and cannot alter simulation state. A preset only decides whether look-aim is offered (CMB-8); the aim direction is player input to the simulation, never written by the XR layer. | M |
| ARC-4 | Parts, weapons, robots and room modules are data files, addable without code changes. | M |
| ARC-5 | All content and settings are text formats under version control; large binaries use Git LFS. | M |
| ARC-6 | One command builds each target: Quest APK, desktop client, Linux server. | M |

## 7. Development workflow

| ID | Requirement | P |
| --- | --- | --- |
| DEV-1 | Every issue names the requirement IDs it serves and lists acceptance criteria an automated test can check. | M |
| DEV-2 | One issue per Builder run; too-large issues are split. | M |
| DEV-3 | Nothing is pushed to `main` directly; a pull request merges only when CI passes and the Reviewer approves. | M |
| DEV-4 | `CLAUDE.md`, workflows and the requirements file need the owner's approval to change. | M |
| DEV-5 | A Builder run that fails CI twice on the same issue labels it `needs-human`, records why, and stops. | M |
| DEV-6 | Milestone gates are closed only by a person, after a headset session. | M |
| DEV-7 | Playtest feedback is filed as `playtest` issues and outranks new features. | S |
| DEV-8 | Every merged pull request produces downloadable builds: Quest APK, desktop client, Linux server. | S |
| DEV-9 | A weekly run reports usage against plan limits and adjusts the Builder schedule. | S |
| DEV-10 | Secrets live only in GitHub and routine settings, never in the repository. | M |

## 8. QA

Methods: unit tests; deterministic replays; level validators on 1,000 seeds per pull
request and 10,000 nightly; bot pilots flying full runs; comfort limit tests per preset;
network soak (1 server, 4 bot clients, 30 minutes, injected latency and loss, state-hash
desync check); scene budget tests; screenshot comparison; Meta XR Simulator; on-device
benchmark; human playtests.

| Gate | Automated exit criteria | Human exit criteria |
| --- | --- | --- |
| G0 Pipeline | CI builds all three targets; a scheduled Builder run has merged a pull request end to end | APK installs and shows a stereo test scene |
| G1 Flight and comfort | Comfort limit tests pass for all presets; on-device benchmark holds 90 Hz in an empty tunnel | 15 minutes at each preset |
| G2 Combat | Bots beat a hand-built level against 6 robot types; replays stable | Shooting and being hit read clearly |
| G3 Mine and escape | 10,000 seeds pass validators; bots escape 95% of cleared levels | Escape is tense and fair on three unseen seeds; map usable under pressure |
| G4 Roguelike | Bots complete full runs; save and resume survive forced kills | Three runs feel different; a lost run still feels rewarded; a crafted upgrade is felt in the next run |
| G5 Co-op | 30-minute soak at 150 ms and 2% loss, zero desyncs; hosting headset meets PRF-9 | Two headsets at home plus one remote finish a run with voice |
| G6 Look, sound, speed | Stress scene meets PRF-1 to PRF-6 on device; screenshots approved | Quality accepted in the headset; a VR-sensitive tester finishes 10 minutes on preset 1 |
| G7 Content complete | Bot completion rates per theme in band; no `needs-human` issues open | New player completes onboarding unaided |
| G8 Release candidate | 20 hours of bot runs and soak with no crash; every Must traced to a test or signed playtest | Both households install and play the same build |

## 9. Milestones

Milestones keep their numbers, but M6 is worked before M5 (decision record 0008): the
order is M0 to M4, then M6, M4b, M5, M7, M8, M9. Gate G6 is closed before work on M4b and
M5 starts.

- **M0 Pipeline.** Repository, CI for three build targets, scheduled roles, first APK. Gate G0.
- **M1 Flight and comfort.** Flight model, both control schemes, cockpit, four presets, test tunnel, on-device benchmark. Gate G1.
- **M2 Combat.** Weapons, shields, damage, six robots, salvage pickup, two-client network smoke test. Gate G2.
- **M3 Mine and escape.** One theme's module kit, generator, validators, reactor, meltdown, map. Gate G3.
- **M4 Roguelike layer.** Multi-level runs, shaft choice, 30 parts, components, crafting and tech tree, utility slots, miners and crew, hub, profiles, suspend and resume. Gate G4.
- **M4b Random loot.** Worked after gate G6, before M5 (#1886). The rest of the roguelike loot beyond M6's first slice: makers, elements, traits, the hold, rolls kept after an escape (LOT-1 to LOT-6); and hands-on crafting at the Workbench (CRF-8). No gate of its own: the owner checks it in the headset before M5 starts.
- **M5 Co-op.** Worked after M6. Room codes, host and server modes, prediction, voice, pods, rejoin, visits to each other's base (COOP-7) and the terminal there (COOP-8). Gate G5.
- **M6 Look, sound, speed.** Worked before M5. Materials, lighting, effects, audio, music, optimisation, skins (developer feature). Gate G6.
- **M7 Content and balance.** Remaining themes, 12 robots, bosses, onboarding, alarm tuning. Gate G7.
- **M8 Release candidate.** Stability, settings, accessibility, signed build in both households. Gate G8.
- **M9 Publishing.** Title (NAM-2), Meta store checks, hosted servers, invites, 8 players, matchmaking.
