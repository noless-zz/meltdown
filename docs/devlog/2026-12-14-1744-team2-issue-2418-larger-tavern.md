# Larger tavern: every rescued miner inside it (#2418, for #2297)

Duet track (decision record 0016). Team A.

## What changed

- The tavern is now 6.0 m deep and 7.0 m wide (was 4.0 by 4.4), running the whole length of the main room's left wall. Its floor area grew to match, from 17.6 to 42 m².
- The bar, its shelves and rail moved 2 m back to the new far wall; the two bar seats moved with them. The three tables stay where they were, so the base walk is unchanged.
- The crowd no longer stands in the main room: the `main_back` standing area is gone from `view/hub_tavern_crowd.json`. The tavern alone offers 218 places (10 seated, 208 standing), and `min_places` is 200.
- The tavern's one practical light moved to the room's middle with a longer range (5.8 m) and a little more energy, so the far corners are lit. No light was added.
- The `tavern_crowd_frames` perf step's profile now has 218 crew, so the headset run times a full tavern rather than 60.

## Draw-call budget

The crowd was already one `MultiMeshInstance3D` with one material, so the number of miners does not change the draw-call count. No prop, light or node was added; a bigger side room is the same walls, floor and ceiling meshes, scaled. A crew larger than 218 shows 218 figures (the cap is the places, as before); the Crew station still lists everyone.

## Known limits

- Vertex cost grows with the crowd (one draw call, up to 218 instances). Whether a full tavern holds frame rate on the Quest is for the `tavern_crowd_frames` step on the device and the headset check.
- The new space in the tavern has no new furniture, to keep the draw calls where they were; standing miners face the nearest table or the bar.

## Tests

- New `tests/test_hub_tavern_larger.gd`: every place is inside the tavern and none in the main room, the tavern holds at least 200, the crowd stands only on tavern floor, and a full tavern costs the room what an empty one does.
- `tests/test_hub_room_layout.gd`: the "area outside its room" case now uses a rect past the larger tavern.
- `tests/test_m6_tavern_crowd_step.gd`: the perf step's profile must fill every place in the tavern (was exactly 60).
- Ran `test_hub`, `test_m6`, `test_acceptance`, `test_base_walk`, `test_g6`, `test_tunnel_markers` and `test_map_fires_sphere` locally; the only failures are the known LFS-pointer PNG ones in `test_skin*`.
