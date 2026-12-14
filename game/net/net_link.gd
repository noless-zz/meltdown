class_name NetLink
extends RefCounted

## A link conditioner for tests (#2286): it sits on the receiving side of a
## `NetHost` or `NetClient` and holds each packet back for a latency, a jitter
## and, when the packet is "lost", the time a resend takes, before handing it
## on. A link on both ends conditions both directions.
##
## It runs on its own clock, `now_msec`, which only `advance` moves, so a test
## decides how fast time passes and the wall clock never matters (ARC-1). What
## happens to a packet depends only on `link_seed`, the stream it came on and its
## place in that stream (`fate`), never on when it arrived, so the same seed
## drops and delays the same packets in every run and a failing soak replays.
##
## Every message goes over ENet's reliable channel, so a lost packet is sent
## again after `resend_msec` and arrives late, and the packets behind it on its
## stream wait for it (one channel delivers in order). With `resend` off a lost
## packet is gone for good, as on a link that never resends: the soak test uses
## that to prove the loss is really applied.

## Milliseconds every packet is held back.
var latency_msec: int = 0
## Up to this many milliseconds more, picked per packet.
var jitter_msec: int = 0
## Share of sends that are lost, 0 to 1.
var loss: float = 0.0
## Milliseconds until a lost send is tried again.
var resend_msec: int = 0
## Whether a lost send is tried again; false drops it for good.
var resend: bool = true
var link_seed: int = 0
## This link's clock.
var now_msec: int = 0
## Packets handed in, packets lost at least once, resends and packets dropped.
var packets: int = 0
var lost: int = 0
var resends: int = 0
var dropped: int = 0

## Streams numbered in the order their first packet came, and per stream the
## packets seen and the time its last packet is released.
var _streams: Dictionary[Object, int] = {}
var _sequence: Array[int] = []
var _last_release: Array[int] = []
## Held packets in the order they came: `{"at", "peer", "bytes"}`.
var _held: Array[Dictionary] = []


func _init(p_seed: int = 0, p_latency_msec: int = 0, p_loss: float = 0.0,
		p_jitter_msec: int = 0, p_resend_msec: int = -1) -> void:
	link_seed = p_seed
	latency_msec = p_latency_msec
	loss = p_loss
	jitter_msec = p_jitter_msec
	# ENet resends after about a round trip; both directions see this latency.
	resend_msec = p_resend_msec if p_resend_msec >= 0 else 2 * p_latency_msec + p_jitter_msec


## What happens to packet `sequence` of `stream`: `{"delay_msec", "tries"}`.
## `tries` is how many sends it took, 1 when nothing was lost; with `resend`
## off a lost packet has `tries` 0 and is dropped.
func fate(stream: int, sequence: int) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([link_seed, stream, sequence])
	var delay: int = latency_msec + (rng.randi_range(0, jitter_msec) if jitter_msec > 0 else 0)
	var tries: int = 1
	while rng.randf() < loss:
		if not resend:
			return {"delay_msec": delay, "tries": 0}
		tries += 1
		delay += resend_msec
	return {"delay_msec": delay, "tries": tries}


## A packet arrived from `peer`; it is held until its fate releases it.
func push(peer: Object, bytes: PackedByteArray) -> void:
	if not _streams.has(peer):
		_streams[peer] = _sequence.size()
		_sequence.append(0)
		_last_release.append(0)
	var stream: int = _streams[peer]
	var outcome: Dictionary = fate(stream, _sequence[stream])
	_sequence[stream] += 1
	packets += 1
	var tries: int = outcome["tries"]
	if tries != 1:
		lost += 1
	if tries == 0:
		dropped += 1
		return
	resends += tries - 1
	var at: int = maxi(now_msec + int(outcome["delay_msec"]), _last_release[stream])
	_last_release[stream] = at
	_held.append({"at": at, "peer": peer, "bytes": bytes})


## Moves this link's clock on by `msec`.
func advance(msec: int) -> void:
	now_msec += msec


## The held packets due by now, in the order each stream sent them, as
## `{"peer", "bytes"}`; they are no longer held.
func take_due() -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	var kept: Array[Dictionary] = []
	for packet: Dictionary in _held:
		if int(packet["at"]) <= now_msec:
			due.append({"peer": packet["peer"], "bytes": packet["bytes"]})
		else:
			kept.append(packet)
	_held = kept
	return due


## Packets still held back.
func held() -> int:
	return _held.size()
