class_name NetVoice
extends RefCounted

## Voice chat on the game connection (MP-9, #2310): Opus frames go from a
## client to the host and the host passes each one to every other player, on
## ENet channel `CHANNEL`, unreliable. The game's own messages use channel 0
## and are reliable, so a voice frame never waits behind them or holds them
## up, and a lost frame is a short gap rather than a resend. Nothing here
## reads or writes the `Sim` or its hash (MP-2).
##
## The host replaces the speaker byte with the sender's real ship, as it does
## for inputs and heads, so no one can speak as another ship. A frame that is
## not a voice frame is counted and dropped, never treated as a game error.

## The voice channel, and how many channels each end opens: the game's, voice,
## and those the game moves to after a cut (`NetCatchUp`).
const CHANNEL: int = 1
const CHANNELS: int = NetCatchUp.FIRST_SPARE + NetCatchUp.SPARES
## Unreliable and sequenced within the channel: ENet drops a frame that
## arrives after a newer one, which a listener would drop anyway.
const FLAGS: int = 0
## Each speaker's frames the host passes on, by the time the host was given
## (`pass_time`): one talker's real rate, plus a short burst for frames that
## arrive bunched up. The host fans every frame out to three players, so a
## flooding peer would otherwise multiply its own traffic by three against
## MP-7's host limit. Not by sim ticks: the sim stands still in the lobby and
## while lockstep waits for a late input, and players still talk then.
const BURST_FRAMES: int = 10
## A speaker earns `FRAMES_PER_SECOND` credit a millisecond and spends this a frame.
const CREDIT_PER_FRAME: int = 1000
const CREDIT_LIMIT: int = BURST_FRAMES * CREDIT_PER_FRAME

## What this end received to play (clients only).
var inbox: VoiceInbox = VoiceInbox.new()
## Frames this end sent: its own on a client, passed on by the host.
var sent: int = 0
## Frames dropped because they were not voice frames.
var refused: int = 0
## Frames dropped because their speaker was over budget.
var over_budget: int = 0

var _sequence: int = 0
## Host: milliseconds passed, as told by `pass_time`.
var _now_msec: int = 0
## Host: each ship's unspent credit, and the time it was last topped up.
var _credit: Dictionary[int, int] = {}
var _credit_msec: Dictionary[int, int] = {}


## Client: sends one Opus frame of this player's voice to the host. Returns
## false when `opus` is not a voice frame.
func speak(host: ENetPacketPeer, meter: NetMeter, opus: PackedByteArray) -> bool:
	if opus.is_empty() or opus.size() > VoiceMessages.MAX_OPUS_BYTES:
		return false
	var bytes: PackedByteArray = VoiceMessages.encode(0, _sequence, opus)
	_sequence = (_sequence + 1) % VoiceMessages.SEQUENCE_RANGE
	_send(host, meter, bytes)
	return true


## Client: a frame the host passed on, for `own_ship`'s listener.
func hear(bytes: PackedByteArray, own_ship: int) -> void:
	inbox.own_ship = own_ship
	inbox.take(bytes)


## Host: `msec` more milliseconds have passed (ARC-1: net reads no clock).
func pass_time(msec: int) -> void:
	_now_msec += maxi(msec, 0)


## Host: passes a frame from `ship`'s player at `from` to every other player,
## if that ship is within its budget.
func relay(from: ENetPacketPeer, ship: int, clients: Array[ENetPacketPeer], meter: NetMeter,
		bytes: PackedByteArray) -> void:
	if VoiceMessages.decode(bytes).has("error"):
		refused += 1
		return
	if not _spend(ship):
		over_budget += 1
		return
	var labelled: PackedByteArray = VoiceMessages.from_ship(bytes, ship)
	for peer: ENetPacketPeer in clients:
		if peer != null and peer != from:
			_send(peer, meter, labelled)


func _spend(ship: int) -> bool:
	var credit: int = _credit.get(ship, CREDIT_LIMIT)
	var since: int = _now_msec - _credit_msec.get(ship, _now_msec)
	credit = mini(CREDIT_LIMIT, credit + since * VoiceMessages.FRAMES_PER_SECOND)
	_credit_msec[ship] = _now_msec
	if credit < CREDIT_PER_FRAME:
		_credit[ship] = credit
		return false
	_credit[ship] = credit - CREDIT_PER_FRAME
	return true


func _send(peer: ENetPacketPeer, meter: NetMeter, bytes: PackedByteArray) -> void:
	meter.sent(peer, bytes.size())
	peer.send(CHANNEL, bytes, FLAGS)
	sent += 1
