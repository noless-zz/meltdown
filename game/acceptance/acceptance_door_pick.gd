class_name AcceptanceDoorPick
extends RefCounted

## Presses on the hangar door's wall as the pilot does since #2752 (CRW-2,
## RUN-8, PLT-5, DEV-6): the aim, scripted on the aiming hand (`AimHand.
## script_pose`, read on the headset too, #1854), points at Resume, Launch, a
## shaft card or Random (`HubDoorAim` ids) from the pilot's eye, through the
## scene's own frames, then A. The Launch or Resume station must be in use.

const Helper: GDScript = preload("res://acceptance/acceptance_craft_and_fit_check.gd")
## Frames the smoothed aim is given to settle on a choice.
const AIM_FRAMES: int = 30


## Points the aim at choice `id` until its action is the selected one; false
## when the door does not draw it or the aim does not select it. The hand
## points at nothing afterwards, so the selection stays.
static func point_at(main: Node, hub: HubWiring, id: String) -> bool:
	if hub.stations == null or hub.stations.door == null or not HubDoorAim.choices(hub.stations.door).has(id):
		return false
	var door: HubDoorPanel = hub.stations.door
	var want: Dictionary = HubDoorAim.action_of(door, id)
	Helper.aim_away(main, hub)  # A choice is selected when the aim newly reaches it (#1854).
	var to_rig: Transform3D = hub.room.transform
	var eye: Vector3 = hub.room.pilot_eye.origin
	var along: Vector3 = to_rig.basis * (HubDoorAim.place(door, hub.room, id) - eye)
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), Transform3D(Basis.looking_at(along), to_rig * eye), true)
	for i: int in AIM_FRAMES:
		Helper._frame(main, {}, Vector2.ZERO)
		if hub.stations.aim_point.pointed == id:
			break
	AimHand.clear_scripted(hub.aiming.rig)
	Helper._frame(main, {}, Vector2.ZERO)
	return hub.text.selected() == want


## Points at choice `id` and presses A on it; with `finish`, flies on until a
## launch it began has left the base. False when it cannot be selected.
static func press(main: Node, hub: HubWiring, id: String, finish: bool = true) -> bool:
	if not point_at(main, hub, id):
		return false
	Helper._tap(main, Helper.A, Vector2.ZERO)
	if finish:
		Helper._finish_launch(main, hub)
	return true
