class_name VoiceAtBase
extends RefCounted

## The lobby's side of the talk microphone and the voices (#3299; MP-9, MP-10, CRW-2,
## COOP-7): which lobby the pilot at an open base talks in, and where each teammate is
## heard. One in the same base is heard from their head as it is drawn, any other on the
## radio, as a pilot who is out of the mine is (#3240). `VoiceWiring` owns it, records
## and plays. It writes no profile, fitting or simulation state (MP-2), and reads
## no comfort setting (ARC-3).

## The scene's base; null in tests without one.
var hub: HubWiringBase = null
## Lobby id -> where that teammate's voice sits in the room's space, and which of them
## are on the radio, as of the last `follow`. One this pilot muted is in neither.
var places: Dictionary[int, Vector3] = {}
var on_radio: Array[int] = []


func is_open() -> bool:
	return hub != null and hub.is_open()


## The lobby to talk in, or null: not at the base, nobody else there to hear it, or
## the run was launched.
func team() -> CoopLobby:
	if not is_open() or hub.coop == null:
		return null
	var lobby: CoopLobby = hub.coop.lobby
	if lobby == null or lobby.my_id == 0 or lobby.players.size() < 2 or lobby.launched != null:
		return null
	return lobby


## What the voices hang under, as the walk and the hops move the room around the pilot;
## null for a base without a room.
func room() -> Node3D:
	return hub.room if hub != null else null


## Sends one Opus frame of this pilot's voice to the lobby; false when it did not leave.
func speak(opus: PackedByteArray) -> bool:
	if hub.coop.lobby_host != null:
		return hub.coop.lobby_host.speak(opus)
	return hub.coop.guest != null and hub.coop.guest.speak(opus)


## Works out `places` and `on_radio` for this frame of `lobby`.
func follow(lobby: CoopLobby) -> void:
	places.clear()
	on_radio = []
	var here: Array[int] = lobby.poses.present(lobby)
	for player: CoopLobbyPlayer in lobby.players:
		if player.id == lobby.my_id or lobby.voice.inbox.is_muted(player.id):
			continue
		if here.has(player.id):
			places[player.id] = _head_of(lobby, player.id)
		else:
			places[player.id] = hub.room.pilot_eye.origin if hub.room != null else Vector3.ZERO
			on_radio.append(player.id)


## The drawn head, which glides between two poses; the newest pose while no body is drawn.
func _head_of(lobby: CoopLobby, id: int) -> Vector3:
	var body: BasePilot = hub.pilots.view.body_of(id) if hub.pilots.view != null else null
	if body != null and not body.drawn.is_empty():
		return body.drawn[CoopLobbyPose.HEAD].origin
	return lobby.poses.newest(id).places[CoopLobbyPose.HEAD]
