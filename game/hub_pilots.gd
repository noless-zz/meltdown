class_name HubPilots
extends RefCounted

## Joins the lobby's poses to the bodies drawn in the home base (#3298; COOP-7,
## MP-10, CRW-2): it tells the lobby how this pilot stands and in whose base, and
## hands `BasePilots` how the others in that base stand. Beside `main.gd` because it
## reads the net layer's lobby for the view, which may not. It writes no profile,
## fitting or simulation state (MP-2) and moves nothing of this pilot's own (CMF-8).
##
## A pilot's number is their place in the lobby's list, as on the Co-op board's
## tiles: the host is 1. The base he is in changes with what the room shows, under
## the way's full cover, and not when the hatch is pressed.

const HANDS: Array[String] = [AimHand.LEFT, AimHand.RIGHT]

var view: BasePilots = null
var _camera: Node3D = null
var _rig: Node3D = null
var _base: int = 0
var _card: BaseCard = null


## Makes the bodies in `room`, for the pilot whose head is `camera` under `rig`.
func hang(room: HubRoom, camera: Node3D, rig: Node3D) -> void:
	view = BasePilots.new(room)
	room.add_child(view)
	_camera = camera
	_rig = rig


## One frame of `seconds` at the open base of `hub`, after its hatch and hops.
func follow(hub: HubWiringBase, seconds: float) -> void:
	if view == null or view.look.error != "" or _camera == null:
		return
	var card: BaseCard = hub.visit.card
	if not hub.visit.changing() or card != _card:
		if _base != hub.dock.host_id:
			view.clear()  # Who stood in the base he left is not in this one.
		_base = hub.dock.host_id
	_card = card
	var poses: Dictionary[int, Array] = {}
	var numbers: Dictionary[int, int] = {}
	# Not `room.transform`, which the hub sets later in the frame.
	var to_room: Transform3D = hub.panel.transform.affine_inverse()
	if hub.hop != null:
		to_room = hub.hop.eye() * to_room
	var head: Transform3D = to_room * _camera.transform
	var lobby: CoopLobby = hub.coop.lobby
	if lobby != null:
		lobby.poses.stand(_base, head, to_room * hand(0), to_room * hand(1))
		for place: int in lobby.players.size():
			numbers[lobby.players[place].id] = place + 1
		for id: int in lobby.poses.present(lobby):
			var pose: CoopLobbyPose = lobby.poses.newest(id)
			poses[id] = [pose.at(CoopLobbyPose.HEAD), pose.at(CoopLobbyPose.LEFT), pose.at(CoopLobbyPose.RIGHT)]
	view.show_pilots(poses, numbers, head.origin, seconds)


## The base closes.
func close() -> void:
	_base = 0
	_card = null
	if view != null:
		view.clear()


## Where hand `index` of `HANDS` is in the rig's space: its controller, or at his
## side while that is not tracked, as on the flat build.
func hand(index: int) -> Transform3D:
	var scripted: Variant = AimHand.scripted_pose(_rig, HANDS[index])
	if scripted is Transform3D:
		return scripted
	var controller: XRController3D = _rig.get_node_or_null(AimHand.NODE_NAMES[HANDS[index]]) as XRController3D
	if controller != null and controller.get_is_active():
		return controller.transform
	return BasePilotPose.resting_hand(view.look, _camera.transform, 1.0 if HANDS[index] == AimHand.RIGHT else -1.0)
