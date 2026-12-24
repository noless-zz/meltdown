extends RefCounted

## Local network discovery (#2293, MP-5): the announcement format, and a host
## heard and dropped by a listener over the loopback interface.

const LOOPBACK: String = "127.0.0.1"
## Acceptance criterion 2: heard within two seconds.
const HEARD_WITHIN: float = 2.0


func test_announcement_round_trips() -> String:
	var heard: Dictionary = LanAnnouncement.decode(LanAnnouncement.encode("Noa's room", 24750, 1, 4))
	if heard.is_empty():
		return "a fresh announcement did not decode"
	var expected: Dictionary = {"name": "Noa's room", "port": 24750, "players": 1,
		"max_players": 4, "protocol": NetMessages.PROTOCOL_VERSION, "joinable": true}
	for key: String in expected:
		if heard[key] != expected[key]:
			return "%s decoded as %s, not %s" % [key, heard[key], expected[key]]
	return ""


func test_other_protocol_is_listed_as_not_joinable() -> String:
	var other: int = NetMessages.PROTOCOL_VERSION + 1
	var heard: Dictionary = LanAnnouncement.decode(LanAnnouncement.encode("Old build", 24750, 1, 2, other))
	if heard.is_empty():
		return "a host on another protocol was dropped, not listed"
	if heard["joinable"] or heard["protocol"] != other:
		return "a host on protocol %d was offered as joinable" % other
	return ""


func test_full_host_is_not_joinable() -> String:
	var heard: Dictionary = LanAnnouncement.decode(LanAnnouncement.encode("Full", 24750, 2, 2))
	return "" if not heard.is_empty() and not heard["joinable"] else "a full host was offered as joinable"


func test_long_name_is_cut_between_characters() -> String:
	var name: String = "שלום".repeat(10)
	var heard: Dictionary = LanAnnouncement.decode(LanAnnouncement.encode(name, 24750, 1, 2))
	if heard.is_empty():
		return "a long name made the announcement undecodable"
	var kept: String = heard["name"]
	if kept.to_utf8_buffer().size() > LanAnnouncement.MAX_NAME_BYTES or not name.begins_with(kept):
		return "the name was cut to %s" % kept
	return ""


func test_malformed_packets_decode_to_nothing() -> String:
	var good: PackedByteArray = LanAnnouncement.encode("Host", 24750, 1, 2)
	var bad: Array[PackedByteArray] = [PackedByteArray(), "hello".to_utf8_buffer(), good.slice(0, 11),
		good + PackedByteArray([0]), _with(good, 0, 0x58), _with(good, 4, 9),
		_with(_with(good, 7, 0), 8, 0), _with(good, 10, 0), _with(good, 9, 3), _with(good, 11, 200),
		_named([0xFF]), _named([0x48, 0x00, 0x69]), _named([0x0A]), _named([0xC3]),
		_named([0xC0, 0x80]), _named([0xED, 0xA0, 0x80]), _named([0xF4, 0x90, 0x80, 0x80]),
		_named([0xC2, 0x85])]
	for index: int in bad.size():
		if not LanAnnouncement.decode(bad[index]).is_empty():
			return "malformed packet %d decoded" % index
	return ""


func test_control_characters_are_left_out_of_a_sent_name() -> String:
	var heard: Dictionary = LanAnnouncement.decode(LanAnnouncement.encode("Ro%som%s 1" % [String.chr(27), String.chr(10)], 24750, 1, 2))
	if heard.is_empty():
		return "a name with control characters made the announcement undecodable"
	return "" if heard["name"] == "Room 1" else "the name was sent as '%s'" % heard["name"]


func test_a_flood_of_made_up_hosts_is_capped() -> String:
	var listener: LanListener = LanListener.new()
	for index: int in 200:
		var address: String = "192.168.1.%d" % (index % 50 + 1)
		# Each its own name: one name heard on a new port is a restarted host (#2701).
		listener.hear(LanAnnouncement.encode("Fake %d" % index, 30000 + index, 1, 2), address, 0.0)
	var listed: Array[Dictionary] = listener.hosts()
	if listed.size() != LanListener.MAX_HOSTS:
		return "%d hosts listed after a flood, not %d" % [listed.size(), LanListener.MAX_HOSTS]
	var per_address: Dictionary[String, int] = {}
	for heard: Dictionary in listed:
		per_address[heard["address"]] = per_address.get(heard["address"], 0) + 1
	for address: String in per_address:
		if per_address[address] > LanListener.MAX_PER_ADDRESS:
			return "%s holds %d hosts" % [address, per_address[address]]
	# A listed host keeps being heard, and a new one gets in once the flood stops.
	listener.hear(LanAnnouncement.encode(listed[0]["name"], listed[0]["port"], 1, 2), listed[0]["address"], 1.0)
	listener.hear(LanAnnouncement.encode("Real", 24750, 1, 2), "192.168.1.200", 1.0)
	if listener.hosts().any(func(heard: Dictionary) -> bool: return heard["name"] == "Real"):
		return "a host got past the cap while it was full"
	listener.hear(LanAnnouncement.encode("Real", 24750, 1, 2), "192.168.1.200", 1.0 + LanListener.TIMEOUT)
	var names: Array = listener.hosts().map(func(heard: Dictionary) -> String: return heard["name"])
	if not names.has("Real") or not names.has(listed[0]["name"]):
		return "after the flood timed out the list was %s" % [names]
	return ""


func test_one_address_cannot_fill_the_list_over_the_network() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var sender: PacketPeerUDP = PacketPeerUDP.new()
	sender.set_dest_address(LOOPBACK, listener.port())
	for index: int in 50:
		sender.put_packet(LanAnnouncement.encode("Fake %d" % index, 30000 + index, 1, 2))
	var start: float = _seconds()
	while _seconds() - start < HEARD_WITHIN and listener.hosts().size() + listener.ignored < 50:
		listener.poll(_seconds())
		OS.delay_msec(5)
	var listed: int = listener.hosts().size()
	sender.close()
	listener.stop()
	return "" if listed == LanListener.MAX_PER_ADDRESS else "one address listed %d hosts" % listed


func test_host_is_heard_on_loopback_and_dropped_after_it_stops() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var beacon: LanBeacon = LanBeacon.new()
	if beacon.start(LanAnnouncement.encode("Loopback", 24750, 1, 2), LOOPBACK, listener.port()) != OK:
		listener.stop()
		return beacon.error
	var start: float = _seconds()
	var heard_at: float = -1.0
	while _seconds() - start < HEARD_WITHIN and heard_at < 0.0:
		beacon.poll(_seconds())
		listener.poll(_seconds())
		if listener.hosts().size() == 1:
			heard_at = _seconds() - start
		OS.delay_msec(5)
	beacon.stop()
	if heard_at < 0.0:
		listener.stop()
		return "the host was not listed within %.1f s" % HEARD_WITHIN
	var host: Dictionary = listener.hosts()[0]
	if host["name"] != "Loopback" or host["address"] != LOOPBACK or host["port"] != 24750:
		listener.stop()
		return "the host was listed as %s" % host
	# The listener's clock moves on with no more announcements: the host goes.
	var last: float = _seconds()
	listener.poll(last + LanListener.TIMEOUT * 0.5)
	var still_listed: bool = listener.hosts().size() == 1
	listener.poll(last + LanListener.TIMEOUT + 0.5)
	var gone: bool = listener.hosts().is_empty()
	listener.stop()
	if not still_listed:
		return "the host dropped before %.1f s of silence" % LanListener.TIMEOUT
	return "" if gone else "the host was still listed after it stopped"


func test_listener_ignores_junk_without_an_error() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var sender: PacketPeerUDP = PacketPeerUDP.new()
	sender.set_dest_address(LOOPBACK, listener.port())
	sender.put_packet("not an announcement".to_utf8_buffer())
	sender.put_packet(PackedByteArray([0x4D, 0x4C, 0x54, 0x44, 1]))
	sender.put_packet(LanAnnouncement.encode("Real", 24750, 0, 2))
	var start: float = _seconds()
	while _seconds() - start < HEARD_WITHIN and listener.hosts().is_empty():
		listener.poll(_seconds())
		OS.delay_msec(5)
	listener.poll(_seconds())
	sender.close()
	var ignored: int = listener.ignored
	var hosts: int = listener.hosts().size()
	var error: String = listener.error
	listener.stop()
	if hosts != 1:
		return "%d hosts were listed from one announcement and two junk packets" % hosts
	if ignored != 2 or not error.is_empty():
		return "junk counted %d ignored with error \"%s\"" % [ignored, error]
	return ""


func test_joinable_hosts_list_first() -> String:
	var listener: LanListener = LanListener.new()
	if listener.start(0, LOOPBACK) != OK:
		return listener.error
	var sender: PacketPeerUDP = PacketPeerUDP.new()
	sender.set_dest_address(LOOPBACK, listener.port())
	sender.put_packet(LanAnnouncement.encode("A old", 24751, 1, 2, NetMessages.PROTOCOL_VERSION - 1))
	sender.put_packet(LanAnnouncement.encode("B current", 24752, 1, 2))
	var start: float = _seconds()
	while _seconds() - start < HEARD_WITHIN and listener.hosts().size() < 2:
		listener.poll(_seconds())
		OS.delay_msec(5)
	var names: Array[String] = []
	for host: Dictionary in listener.hosts():
		names.append(host["name"])
	sender.close()
	listener.stop()
	return "" if names == ["B current", "A old"] else "the hosts listed as %s" % [names]


func _with(bytes: PackedByteArray, index: int, value: int) -> PackedByteArray:
	var changed: PackedByteArray = bytes.duplicate()
	changed[index] = value
	return changed


## The good announcement with its name bytes replaced by `name`.
func _named(name: Array) -> PackedByteArray:
	var bytes: PackedByteArray = LanAnnouncement.encode("", 24750, 1, 2)
	bytes[LanAnnouncement.HEADER_SIZE - 1] = name.size()
	bytes.append_array(PackedByteArray(name))
	return bytes


func _seconds() -> float:
	return Time.get_ticks_msec() / 1000.0
