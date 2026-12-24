extends RefCounted

## A host and its clients over real ENet sockets on 127.0.0.1, any of which can
## go quiet without disconnecting (#2928, MP-2, MP-8). The session's time is its
## own: every step is one 60 Hz tick for every end, so ENet itself never times
## out however long a player is quiet.

const SEED: int = 2928
const STEP_MSEC: int = 1000 / 60
## Wall time a step leaves the sockets to deliver while a player is quiet.
const STEP_USEC: int = 300
## Wall time a step may take to deliver everything while none is.
const DRAIN_LIMIT_MSEC: int = 3000
const MAX_STEPS: int = 3000

## How a player goes quiet: the headset froze, so nothing of it runs; or its
## connection hangs, so it flies on, and what it sent arrives late in one burst.
enum Gap { FROZEN, CUT_OFF }

var host: NetHost
var clients: Array[NetClient] = []
## Clients that are quiet now, with how.
var gaps: Dictionary[NetClient, Gap] = {}
## Links into the host and each client, for a session with latency.
var links: Array[NetLink] = []
var now_msec: int = 0
## The longest the host's sim has stood still since `watch_stalls`.
var longest_stall_msec: int = 0
var _stalled_msec: int = 0


func step() -> void:
	now_msec += STEP_MSEC
	for link: NetLink in links:
		link.advance(STEP_MSEC)
	var before: int = host.sim.tick
	host.poll(STEP_MSEC)
	for client: NetClient in clients:
		if not gaps.has(client):
			client.poll()
		if client.prediction != null and gaps.get(client, Gap.CUT_OFF) == Gap.CUT_OFF:
			client.tick_local()
	_deliver()
	_stalled_msec = _stalled_msec + STEP_MSEC if host.sim.tick == before else 0
	longest_stall_msec = maxi(longest_stall_msec, _stalled_msec)


## Waits for the sockets, so no step depends on how fast they are: ENet
## resends by the wall clock, which would look like half a second here.
func _deliver() -> void:
	var deadline: int = Time.get_ticks_msec() + DRAIN_LIMIT_MSEC
	OS.delay_usec(STEP_USEC)
	while gaps.is_empty() and not _delivered() and Time.get_ticks_msec() < deadline:
		host.poll(0)
		for client: NetClient in clients:
			client.poll()
		OS.delay_usec(50)


func _delivered() -> bool:
	var to_clients: int = 0
	var from_clients: int = 0
	for client: NetClient in clients:
		to_clients += client.meter.messages_received
		from_clients += client.meter.messages_sent
	return host.meter.messages_sent == to_clients and host.meter.messages_received == from_clients


## A link that hands packets on one step after they came. Clients without
## prediction answer every tick at once, so without it a step would never
## settle, and how far it got would depend on how fast the sockets are.
func link_by_step() -> NetLink:
	var link: NetLink = NetLink.new(SEED + links.size(), STEP_MSEC)
	links.append(link)
	return link


## Holds every packet back by `latency_msec` and loses `loss` of them.
func condition(latency_msec: int, loss: float) -> void:
	for index: int in clients.size() + 1:
		links.append(NetLink.new(SEED + index, latency_msec, loss))
		if index == 0:
			host.link = links[0]
		else:
			clients[index - 1].link = links[index]
	for count: int in 60:
		step()


func watch_stalls() -> void:
	longest_stall_msec = 0
	_stalled_msec = 0


func run_until(done: Callable) -> bool:
	for count: int in MAX_STEPS:
		if done.call():
			return true
		step()
	return done.call()


func problems() -> String:
	if not host.error.is_empty():
		return "host: %s" % host.error
	for client: NetClient in clients:
		if not client.error.is_empty() or not client.desyncs.is_empty():
			return "client %d: %s %s" % [client.own_ship, client.error, client.desyncs]
	return ""


func stop() -> void:
	for client: NetClient in clients:
		client.stop()
	host.stop()
