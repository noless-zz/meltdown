class_name NetHistory
extends RefCounted

## The host's half of `NetCatchUp` (#3005, MP-8): the ticks it sent lately, to
## send again to a player whose copies are stuck behind a cut, and the channel
## each player's messages go on since.

## Between two answers to one player: requests that waited in a buffer arrive
## together, and one answer serves them all.
const ANSWER_EVERY_MSEC: int = 1000

## `[tick, bytes]` of every message all players got, oldest first.
var _sent: Array[Array] = []
var _keep_ticks: int = 0
var _now_msec: int = 0
## Per player answered before: `[attempt, when]`.
var _answered: Dictionary[Object, Array] = {}


## Keeps what a connection can miss before it is given up.
func _init(rules: ConnectionRules) -> void:
	_keep_ticks = rules.timeout_max_msec * NetMeter.TICKS_PER_SECOND / 1000


func pass_time(elapsed_msec: int) -> void:
	_now_msec += maxi(elapsed_msec, 0)


## Every player is being sent `bytes`, which a client at `tick` still needs.
func keep(tick: int, bytes: PackedByteArray) -> void:
	_sent.append([tick, bytes])
	# Cut in blocks: taking one off the front moves all the others.
	if tick - int(_sent[0][0]) > 2 * _keep_ticks:
		_sent = _sent.filter(func(entry: Array) -> bool: return int(entry[0]) >= tick - _keep_ticks)


## The channel `peer`'s game messages go on.
func channel_of(peer: Object) -> int:
	return NetCatchUp.channel_of(_answered[peer][0]) if _answered.has(peer) else NetHost.CHANNEL


## `peer` stands still at `from_tick` and asks for the rest; the host is at
## `now_tick`. What to send it, on `channel_of(peer)` from now on; empty when it
## lacks nothing, was answered already, or lacks more than is kept.
func answer(peer: Object, attempt: int, from_tick: int, now_tick: int) -> Array[PackedByteArray]:
	var messages: Array[PackedByteArray] = []
	if from_tick >= now_tick or _sent.is_empty() or int(_sent[0][0]) > from_tick:
		return messages
	if _answered.has(peer) and (attempt <= int(_answered[peer][0]) or _now_msec - int(_answered[peer][1]) < ANSWER_EVERY_MSEC):
		return messages
	_answered[peer] = [attempt, _now_msec]
	messages.append(NetSessionMessages.encode_catch_up(attempt, now_tick))
	for entry: Array in _sent:
		if int(entry[0]) >= from_tick:
			messages.append(entry[1])
	return messages


## `peer` is gone.
func forget(peer: Object) -> void:
	_answered.erase(peer)
