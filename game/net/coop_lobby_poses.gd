class_name CoopLobbyPoses
extends RefCounted

## Where the pilots of a co-op lobby stand, look and point (#3296, COOP-7, MP-10,
## MP-7), on this headset. The hub says how its own pilot stands (`stand`) and asks
## for the others in the same base (`present`, `newest`, `before`, `since`).
##
## A pose goes to the host unreliably on a channel of its own, so nothing else in
## the lobby waits for it. The host passes it on to the pilots in the same base.
## Whose base each pilot is in is kept by the host (`CoopLobbyPlayer.base`) and
## goes round with the lobby's state, reliably: so a pilot at home learns of a
## visitor and starts to send, and a lobby where nobody visits sends no pose.
##
## Holds no lobby, as the lobby holds this; reads no clock (`pass_time`, ARC-1).

## Voice's, which the room-code server carries on the lane that is never held
## back (`RelayFrames.lane`). Unsequenced: a pose has its own number, and one
## that comes late must not cost a voice frame its place.
const CHANNEL: int = NetVoice.CHANNEL
const CHANNELS: int = CHANNEL + 1
const FLAGS: int = ENetPacketPeer.FLAG_UNSEQUENCED
## Ten a second at most while a pilot moves, one a second while still.
const MOVING_S: float = 0.1
const STILL_S: float = 1.0
## A pilot not heard for this long is gone from view.
const GONE_S: float = 3.0
## The host passes a pilot's poses on no faster than this, so nobody can have it
## send three times what they flood it with. Below `MOVING_S`, as poses that
## left 0.1 s apart can come a little closer together.
const PASS_S: float = 0.08
## Times are added up frame by frame, so one due now may be a hair short.
const HAIR_S: float = 0.0001

## Poses dropped: late, of or in the base of an unknown player, or outside the room.
var dropped: int = 0

var _now: float = 0.0
var _own: CoopLobbyPose = null
## Whose base this pilot was last put in; 0 for their own.
var _base: int = 0
var _number: int = 0
var _sent: CoopLobbyPose = null
var _sent_at: float = -INF
## Who was in this base when the last pose went out.
var _sent_to: Array[int] = []
var _heard: Dictionary[int, _Heard] = {}


class _Heard:
	var newest: CoopLobbyPose
	var before: CoopLobbyPose
	var base: int = 0
	var number: int = 0
	var at: float = -INF
	## Host: whether the newest still has to be passed on, and when one last was.
	var waiting: bool = false
	var passed_at: float = -INF


## This pilot stands in the base of player `base` (0 for their own) like this, in
## the room's space. Called as often as the hub likes. A pose that is not finite
## or outside the room is dropped and the last good one holds; false then.
func stand(base: int, head: Transform3D, left: Transform3D, right: Transform3D) -> bool:
	if base != _base:
		_base = base
		for heard: _Heard in _heard.values():
			heard.at = -INF  # Whoever is met again there starts afresh, without a slide.
	var pose: CoopLobbyPose = CoopLobbyPose.of(head, left, right)
	if pose == null:
		dropped += 1
		return false
	_own = pose
	return true


## Whose base this pilot is in: their own too when the one they visited has left.
func here(lobby: CoopLobby) -> int:
	return _base if lobby.find(_base) != null else lobby.my_id


## The other players in this pilot's base who were heard within `GONE_S`.
func present(lobby: CoopLobby) -> Array[int]:
	var ids: Array[int] = []
	var base: int = here(lobby)
	for id: int in _company(lobby, base):
		if _heard.has(id) and _heard[id].base == base and since(id) <= GONE_S:
			ids.append(id)
	return ids


## How player `id` of `present` stands; null for one never heard.
func newest(id: int) -> CoopLobbyPose:
	return _heard[id].newest if _heard.has(id) else null


## The pose to blend from towards `newest`, over `MOVING_S` from when that came.
## The newest itself for a pilot who has just come into view, so they never slide in.
func before(id: int) -> CoopLobbyPose:
	return _heard[id].before if _heard.has(id) else null


## Seconds since player `id`'s newest pose came.
func since(id: int) -> float:
	return _now - _heard[id].at if _heard.has(id) else INF


func pass_time(now: float) -> void:
	_now = now


## Takes the POSE `message` of player `id`; false when it is dropped.
func hear(lobby: CoopLobby, id: int, message: Dictionary) -> bool:
	var pose: CoopLobbyPose = message.get("pose")
	if pose == null or not pose.is_inside() or id == lobby.my_id or lobby.find(id) == null \
			or lobby.find(message["base"]) == null:
		dropped += 1
		return false
	var heard: _Heard = _heard.get_or_add(id, _Heard.new())
	var in_view: bool = _now - heard.at <= GONE_S
	if in_view and not VoiceMessages.newer(message["number"], heard.number):
		dropped += 1
		return false
	heard.before = heard.newest if in_view and heard.base == message["base"] else pose
	heard.newest = pose
	heard.base = message["base"]
	heard.number = message["number"]
	heard.at = _now
	heard.waiting = true
	return true


## Forgets everyone who has left the lobby.
func keep_only(lobby: CoopLobby) -> void:
	for id: int in _heard.keys():
		if lobby.find(id) == null:
			_heard.erase(id)


## This pilot's pose when it has to be sent now, else empty: to the others in the
## same base, and until the host knows whose base that is. At once when someone
## new is there, who would otherwise see a still pilot only a second later.
func take_due(lobby: CoopLobby) -> PackedByteArray:
	var me: CoopLobbyPlayer = lobby.find(lobby.my_id)
	if _own == null or me == null or lobby.launched != null:
		return PackedByteArray()
	var base: int = here(lobby)
	var company: Array[int] = _company(lobby, base)
	var unknown: bool = me.base != base
	if company.is_empty() and not unknown:
		_sent_to.clear()
		return PackedByteArray()
	var news: bool = unknown or _own.differs(_sent) if _sent != null else true
	news = news or company.any(func(id: int) -> bool: return not _sent_to.has(id))
	if _now - _sent_at < (MOVING_S if news else STILL_S) - HAIR_S:
		return PackedByteArray()
	_sent = _own
	_sent_at = _now
	_sent_to = company
	_number += 1
	return CoopLobbyPoseMessages.encode(lobby.my_id, base, _number, _own)


## Host: the poses to pass on now by the id of whose they are, this pilot's own
## too. Each is for the others in that player's base.
func take_round(lobby: CoopLobby) -> Dictionary[int, PackedByteArray]:
	var due: Dictionary[int, PackedByteArray] = {}
	if lobby.launched != null:
		return due
	var own: PackedByteArray = take_due(lobby)
	if not own.is_empty():
		due[lobby.my_id] = own
	for id: int in _heard:
		var heard: _Heard = _heard[id]
		if heard.waiting and _now - heard.passed_at >= PASS_S - HAIR_S:
			heard.waiting = false
			heard.passed_at = _now
			due[id] = CoopLobbyPoseMessages.encode(id, heard.base, heard.number, heard.newest)
	return due


## The other players the host says are in player `base`'s base.
func _company(lobby: CoopLobby, base: int) -> Array[int]:
	var ids: Array[int] = []
	for player: CoopLobbyPlayer in lobby.players:
		if player.id != lobby.my_id and player.base == base:
			ids.append(player.id)
	return ids
