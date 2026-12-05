class_name AcceptanceBenchPick
extends RefCounted

## Selects at the Workbench as the pilot does since #1771 (CRW-2, CRF-3,
## PLT-5, DEV-6): the right stick flips its pages (the tree's branches, then
## the Parts Locker) and the aim, scripted on the aiming hand (`AimHand.
## script_pose`, read on the headset too, #1854), points at the node or tile,
## through the scene's own frames.
## The stick's up and down do nothing there, so the acceptance checks that
## used to step down the rows go through here.

const Helper: GDScript = preload("res://acceptance/acceptance_craft_and_fit_check.gd")
## Frames the smoothed aim is given to settle on a node or tile.
const AIM_FRAMES: int = 30


## Whether the station in use flips pages with the stick (the Workbench).
static func applies(hub: HubWiring) -> bool:
	return hub.stations != null and hub.stations.in_use != "" and hub.text != null and hub.text.flips_pages()


## Flips to node or tile `id` with the stick and points the aim at it; true
## when it is then selected. The scripted aim is dropped again afterwards,
## so the hand points at nothing and the selection stays.
static func point_at(main: Node, hub: HubWiring, id: String) -> bool:
	if not applies(hub):
		return false
	for i: int in HubStationSelect.FLIPS_MOST:
		if not HubStationSelect.aim_for(hub.stations, id).is_empty() or hub.text.page_shown() <= 0:
			break
		Helper._tap(main, {}, Helper.STICK_LEFT)
	for i: int in HubStationSelect.FLIPS_MOST:
		if not HubStationSelect.aim_for(hub.stations, id).is_empty():
			break
		var page: int = hub.text.page_shown()
		Helper._tap(main, {}, Helper.STICK_RIGHT)
		if hub.text.page_shown() == page:
			break
	if HubStationSelect.aim_for(hub.stations, id).is_empty():
		return false
	Helper.aim_away(main, hub)  # The node is chosen when the aim newly reaches it (#1854).
	for i: int in AIM_FRAMES:  # Aimed afresh each frame: the screen may still be coming forward.
		var ray: Array[Vector3] = HubStationSelect.aim_for(hub.stations, id)
		if ray.is_empty():
			break
		var to_rig: Transform3D = hub.room.transform
		var along: Vector3 = to_rig.basis * ray[1]
		AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), Transform3D(Basis.looking_at(along), to_rig * ray[0]), true)
		Helper._frame(main, {}, Vector2.ZERO)
		if selected(hub) == id:
			break
	AimHand.clear_scripted(hub.aiming.rig)
	Helper._frame(main, {}, Vector2.ZERO)
	return selected(hub) == id


## Flips to the Workbench face of `face` with the stick (the Parts Locker is
## after the last branch); true once it shows.
static func turn_to_face(main: Node, hub: HubWiring, face: String) -> bool:
	var stick: Vector2 = Helper.STICK_RIGHT if face == HubLocker.LOCKER else Helper.STICK_LEFT
	for i: int in HubStationSelect.FLIPS_MOST:
		if not applies(hub) or hub.text.face == face or (stick == Helper.STICK_LEFT and hub.text.page_shown() <= 0):
			break
		Helper._tap(main, {}, stick)
	return applies(hub) and hub.text.face == face


## What the Workbench selects as `want` asks: a craft row's node by the aim,
## or a face switch by flipping; then A, as `press_in_station` would. False
## when it cannot be selected.
static func press(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	match str(want.get("action", "")):
		HubText.ACTION_FACE:
			return turn_to_face(main, hub, str(want["face"]))
		HubText.ACTION_CRAFT:
			if not point_at(main, hub, str(want["id"])) or hub.text.selected() != want:
				return false
			Helper._tap(main, Helper.A, Vector2.ZERO)
			return true
	return false


## The node or Locker item selected at the Workbench, or "".
static func selected(hub: HubWiring) -> String:
	return HubBoard.item_of(hub.text.selected_row()) if hub.text != null else ""
