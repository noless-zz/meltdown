extends RefCounted

## The co-op flow checker's local discovery flows for #2701 (MP-5): hosts and
## listeners over the loopback interface, as headsets on one Wi-Fi find each
## other. Each live host is listed once within a couple of announcements, a
## stopped one goes, a restarted one is not listed twice, a listener that
## starts late still hears, announcements that queued while nobody listened are
## not taken as fresh, and a refused port is tried again.

const LOOPBACK: String = "127.0.0.1"
## Two announcements and a little.
const HEARD_WITHIN: float = 2.5


static func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0


## Polls `beacons` and `listener` for up to `limit` seconds, until `done`
## (called with the listener) is true. Returns whether it became true.
static func _run(listener: LanListener, beacons: Array[LanBeacon], limit: float, done: Callable) -> bool:
	var start: float = _seconds()
	while _seconds() - start < limit:
		for beacon: LanBeacon in beacons:
			beacon.poll(_seconds())
		listener.poll(_seconds())
		if done.call(listener):
			return true
		OS.delay_msec(5)
	return false


static func _beacon(host_name: String, game_port: int, listener_port: int) -> LanBeacon:
	var beacon: LanBeacon = LanBeacon.new()
	beacon.start(LanAnnouncement.encode(host_name, game_port, 1, 4), LOOPBACK, listener_port)
	return beacon


func test_two_hosts_at_once_are_each_listed_once() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var beacons: Array[LanBeacon] = [_beacon("Tal", 24751, listener.port()), _beacon("Ori", 24752, listener.port())]
	_run(listener, beacons, HEARD_WITHIN, func(heard: LanListener) -> bool: return heard.hosts().size() >= 2)
	# Another announcement from each changes nothing.
	_run(listener, beacons, 1.2, func(_heard: LanListener) -> bool: return false)
	var names: Array = listener.hosts().map(func(host: Dictionary) -> String: return host["name"])
	for beacon: LanBeacon in beacons:
		beacon.stop()
	listener.stop()
	names.sort()
	return "" if names == ["Ori", "Tal"] else "two hosts listed as %s" % [names]


func test_a_restarted_host_is_listed_once_at_its_new_port() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var first: LanBeacon = _beacon("Room", 24751, listener.port())
	var heard: bool = _run(listener, [first] as Array[LanBeacon], HEARD_WITHIN,
		func(on: LanListener) -> bool: return on.hosts().size() == 1)
	first.stop()
	var again: LanBeacon = _beacon("Room", 24760, listener.port())
	_run(listener, [again] as Array[LanBeacon], HEARD_WITHIN,
		func(on: LanListener) -> bool: return on.hosts().any(func(host: Dictionary) -> bool: return host["port"] == 24760))
	var listed: Array[Dictionary] = listener.hosts()
	again.stop()
	listener.stop()
	if not heard:
		return "the host was not heard before its restart"
	if listed.size() != 1 or listed[0]["port"] != 24760:
		return "after the restart the list holds %d entries, first on port %s" % [listed.size(),
			listed[0]["port"] if not listed.is_empty() else "none"]
	return ""


func test_a_listener_that_starts_after_the_host_hears_it() -> String:
	var probe: LanListener = LanListener.new()
	if probe.start(0, LOOPBACK) != OK:
		return probe.error
	var port: int = probe.port()
	probe.stop()  # The host announces to a port nobody listens on yet.
	var beacon: LanBeacon = _beacon("Early", 24751, port)
	var start: float = _seconds()
	while _seconds() - start < 1.2:
		beacon.poll(_seconds())
		OS.delay_msec(5)
	var listener: LanListener = LanListener.new()
	if listener.start(port, LOOPBACK) != OK:
		beacon.stop()
		return listener.error
	var heard: bool = _run(listener, [beacon] as Array[LanBeacon], HEARD_WITHIN,
		func(on: LanListener) -> bool: return on.hosts().size() == 1)
	beacon.stop()
	listener.stop()
	return "" if heard else "a listener started after the host did not hear it within %.1f s" % HEARD_WITHIN


func test_announcements_queued_while_nobody_listened_are_not_fresh() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var t0: float = _seconds()
	listener.poll(t0)
	var beacon: LanBeacon = _beacon("Gone", 24751, listener.port())
	beacon.poll(t0)  # One announcement queues; then the host stops while nobody polls.
	beacon.stop()
	OS.delay_msec(50)
	listener.poll(t0 + LanListener.TIMEOUT + 1.0)
	var listed: int = listener.hosts().size()
	var dropped: int = listener.dropped
	var back: LanBeacon = _beacon("Back", 24752, listener.port())
	var heard_back: bool = false
	var start: float = _seconds()
	while _seconds() - start < HEARD_WITHIN and not heard_back:
		back.poll(_seconds())
		OS.delay_msec(5)
		listener.poll(t0 + LanListener.TIMEOUT + 1.0 + (_seconds() - start))
		heard_back = listener.hosts().size() == 1
	back.stop()
	listener.stop()
	if listed != 0 or dropped == 0:
		return "a host gone while nobody listened was listed (%d listed, %d dropped)" % [listed, dropped]
	return "" if heard_back else "a live host was not heard after the stale packets were dropped"


## A listener whose port is taken until `refuse` is cleared, as when another
## app or a station not yet let go holds it.
class TakenPort extends LanListener:
	var refuse: bool = true
	var tries: int = 0

	func listen_again() -> Error:
		tries += 1
		if refuse:
			error = "port taken"
			return ERR_ALREADY_IN_USE
		return start(0, "127.0.0.1")


func test_a_refused_port_is_tried_again() -> String:
	var listener: TakenPort = TakenPort.new()
	var watch: CoopStationLan = CoopStationLan.new()
	watch.poll(listener, true, 0.0)
	watch.poll(listener, true, CoopStationLan.RETRY_SECONDS * 0.5)
	var tries_while_waiting: int = listener.tries
	listener.refuse = false
	watch.poll(listener, true, CoopStationLan.RETRY_SECONDS * 0.9)
	var waited: bool = not listener.bound()
	watch.poll(listener, true, CoopStationLan.RETRY_SECONDS + 0.1)
	var bound: bool = listener.bound()
	var tries: int = listener.tries
	watch.poll(listener, false, CoopStationLan.RETRY_SECONDS * 3.0)
	listener.stop()
	if tries_while_waiting != 1 or not waited:
		return "the station tried %d times within %.1f s" % [tries_while_waiting, CoopStationLan.RETRY_SECONDS]
	if not bound or tries != 2:
		return "the port was not tried again once free (%d tries)" % tries
	return ""


func test_a_broadcast_also_goes_to_each_private_subnet() -> String:
	var found: Array[String] = LanBeacon.subnet_broadcasts(["192.168.1.20", "10.0.0.5", "8.8.8.8", "127.0.0.1",
		"fe80::1", "172.20.3.4", "172.32.0.1", "192.168.1.30"])
	var want: Array[String] = ["192.168.1.255", "10.0.0.255", "172.20.3.255"]
	if found != want:
		return "subnet broadcasts %s, not %s" % [found, want]
	var beacon: LanBeacon = LanBeacon.new()
	beacon.start(LanAnnouncement.encode("Host", 24751, 1, 2), LOOPBACK, 24770)
	var targets: Array[String] = beacon.targets()
	beacon.stop()
	var only: Array[String] = [LOOPBACK]
	return "" if targets == only else "an announcement to one address went to %s" % [targets]


func test_a_beacon_on_broadcast_also_sends_to_each_local_subnet() -> String:
	var beacon: LanBeacon = LanBeacon.new()
	if beacon.start(LanAnnouncement.encode("Host", 24751, 1, 2)) != OK:
		return "the beacon could not start on the broadcast address: %s" % beacon.error
	var targets: Array[String] = beacon.targets()
	beacon.stop()
	var want: Array[String] = [LanBeacon.BROADCAST]
	want.append_array(LanBeacon.subnet_broadcasts(IP.get_local_addresses()))
	return "" if targets == want else "a broadcast beacon sends to %s, not %s" % [targets, want]


func test_every_target_hears_each_announcement() -> String:
	var first: LanListener = LanListener.new()
	if first.start(0, LOOPBACK) != OK:
		return first.error
	var second: LanListener = LanListener.new()
	if second.start(first.port(), "127.0.0.2") != OK:
		first.stop()
		return "a second loopback listener could not bind: %s" % second.error
	var beacon: LanBeacon = _beacon("Both", 24751, first.port())
	beacon.also_to("127.0.0.2")
	var heard: bool = false
	var start: float = _seconds()
	while _seconds() - start < HEARD_WITHIN and not heard:
		beacon.poll(_seconds())
		first.poll(_seconds())
		second.poll(_seconds())
		heard = first.hosts().size() == 1 and second.hosts().size() == 1
		OS.delay_msec(5)
	beacon.stop()
	first.stop()
	second.stop()
	return "" if heard else "one announcement did not reach both targets"
