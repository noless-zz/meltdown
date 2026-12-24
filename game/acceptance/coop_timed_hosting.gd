class_name CoopTimedHosting
extends HostedCoop

## The game's own hosted session (`HostedCoop`) with a clock round each end's
## work (#2703, PRF-9, PRF-2), so the m5 `coop_host` step can say where a
## hosting headset's frame goes. The clock lives here because net/ reads none
## (ARC-1). Nothing about the session changes: every end is polled by
## `HostedCoop`'s own code, in its own order.

## `NetHost.poll`: the authoritative tick and everything it sends.
const HOST: String = "host"
## `NetClient.poll`: the agreed step, the copy of it and the replay on top.
const OWN_CLIENT: String = "own_client"
## `NetClient.tick_local`: the own ship flown one more tick ahead.
const NEXT_TICK: String = "own_next_tick"
const BOTS: String = "bots"
const PARTS: Array[String] = [HOST, OWN_CLIENT, NEXT_TICK, BOTS]

## Microseconds by part since the last `take`.
var _usec: Dictionary[String, int] = {}


func tick() -> bool:
	var polled_before: int = _total()
	var begun: int = Time.get_ticks_usec()
	var flown: bool = super.tick()
	# What a tick does outside its polls is flying the own ship ahead.
	_add(NEXT_TICK, Time.get_ticks_usec() - begun - (_total() - polled_before))
	return flown


## Microseconds by part since the last call, every part named.
func take() -> Dictionary[String, int]:
	var taken: Dictionary[String, int] = {}
	for part: String in PARTS:
		taken[part] = _usec.get(part, 0)
	_usec.clear()
	return taken


## Polls the ends one at a time through `HostedCoop._poll`, which passes over
## an end that is not there. Its order is host, bots, client.
func _poll(elapsed_msec: int = 0) -> void:
	var all_bots: Array[NetBot] = bots
	var own: NetClient = client
	var hosting: NetHost = host
	bots = []
	client = null
	_timed_poll(HOST, elapsed_msec)
	host = null
	bots = all_bots
	_timed_poll(BOTS, 0)
	bots = []
	client = own
	_timed_poll(OWN_CLIENT, 0)
	bots = all_bots
	host = hosting


func _timed_poll(part: String, elapsed_msec: int) -> void:
	var begun: int = Time.get_ticks_usec()
	super._poll(elapsed_msec)
	_add(part, Time.get_ticks_usec() - begun)


func _add(part: String, usec: int) -> void:
	_usec[part] = _usec.get(part, 0) + usec


func _total() -> int:
	var total: int = 0
	for part: String in _usec:
		total += _usec[part]
	return total
