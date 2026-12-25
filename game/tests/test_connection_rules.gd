extends RefCounted

## The data file behind every game connection's patience (#3005, MP-8), and that
## it fits the waits the pilots and the host have.

const CutRelay := preload("res://tests/udp_cut_relay.gd")
## Far below the five seconds ENet waits at least when nobody tells it otherwise.
const SHORT_MSEC: int = 500
const SHORT_LIMIT_MSEC: int = 3000


func test_the_shipped_file_is_read_and_a_bad_one_keeps_the_defaults() -> String:
	var text: String = FileAccess.get_file_as_string(ConnectionRules.FILE)
	var values: Dictionary[String, int] = ConnectionRules.parse(text)
	var shipped: ConnectionRules = ConnectionRules.new()
	for key: String in ConnectionRules.DEFAULTS:
		if values.get(key, -1) != shipped.get(key):
			return "%s: the file says %s, the game uses %s" % [key, values.get(key), shipped.get(key)]
	var good: Dictionary = JSON.parse_string(text)
	var bad: Array[String] = ["", "[]", "{}"]
	for key: String in good:
		for wrong: Variant in [0, 1.5, true, "9", 60001, null]:
			var changed: Dictionary = good.duplicate()
			changed[key] = wrong
			bad.append(JSON.stringify(changed))
		var short: Dictionary = good.duplicate()
		short.erase(key)
		bad.append(JSON.stringify(short))
	var more: Dictionary = good.merged({"more": 1})
	bad.append(JSON.stringify(more))
	bad.append(JSON.stringify(good.merged({"timeout_min_msec": 10001}, true)))
	for wrong_text: String in bad:
		if not ConnectionRules.parse(wrong_text).is_empty():
			return "%s was accepted" % wrong_text
	var path: String = "user://test_connection_rules.json"
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	var fallen_back: ConnectionRules = ConnectionRules.new(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for key: String in ConnectionRules.DEFAULTS:
		if fallen_back.get(key) != ConnectionRules.DEFAULTS[key]:
			return "after a bad file %s is %s" % [key, fallen_back.get(key)]
	return ""


## The joiner's own watch must end the level, not ENet, and within ten seconds;
## the sign and the host's wait come before the first request.
func test_the_waits_come_in_the_right_order() -> String:
	var rules: ConnectionRules = ConnectionRules.new()
	var silence: HostSilence = HostSilence.new()
	var waits: Array[int] = [silence.sign_msec, QuietPlayers.new().quiet_msec, rules.ask_after_msec,
			silence.lost_msec, rules.timeout_min_msec, rules.timeout_max_msec]
	var sorted: Array[int] = waits.duplicate()
	sorted.sort()
	if waits != sorted or silence.lost_msec == rules.timeout_min_msec or silence.lost_msec > 10000:
		return "sign, host's wait, request, lost, ENet's least and most: %s" % [waits]
	return ""


## With short times on both ends, both give up soon after a cut that never ends.
func test_both_ends_of_a_connection_get_the_times() -> String:
	var host: NetHost = NetHost.new(Sim.new(3005, 1))
	var client: NetClient = NetClient.new(Sim.new(3005, 1))
	for rules: ConnectionRules in [host.rules, client.catch_up.rules]:
		rules.timeout_min_msec = SHORT_MSEC
		rules.timeout_max_msec = SHORT_MSEC
	var relay: CutRelay = CutRelay.new()
	var problem: String = ""
	if host.start() != OK or relay.start(host.port, 5) != OK or client.connect_to(relay.port) != OK:
		problem = "the host, the relay or the client could not start"
	elif not _poll_until(host, client, relay, func() -> bool: return client.sim.tick >= 10):
		problem = "the game never started"
	relay.cut = true
	if problem == "" and not _poll_until(host, client, relay, func() -> bool:
			return client.disconnected and host.client_count() == 0):
		problem = "after %d ms the client is %s and the host has %d clients" % [SHORT_LIMIT_MSEC,
				"gone" if client.disconnected else "still waiting", host.client_count()]
	client.stop()
	host.stop()
	relay.stop()
	return problem


static func _poll_until(host: NetHost, client: NetClient, relay: CutRelay, done: Callable) -> bool:
	var limit: int = Time.get_ticks_msec() + SHORT_LIMIT_MSEC
	while not done.call():
		if Time.get_ticks_msec() > limit:
			return false
		host.poll(1)
		client.poll()
		relay.poll()
		OS.delay_msec(1)
	return true
