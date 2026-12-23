extends RefCounted

## "Send to phone" (#2833, part 4 of #2802, DEV-7, DEV-10, ARC-3, MP-2): the
## headset offers the remark package on the home Wi-Fi. A client on the same
## machine gets the zip byte for byte from `/`; any other path is not found;
## nothing answers before the start, after the time limit or once stopped; an
## address outside the local network is refused; the address shown is the
## headset's own local IPv4, and with none nothing starts. No co-op port is used.

const ROOT: String = "user://test_remark_send"
const REMARKS: String = ROOT + "/remarks"
const PACKAGES: String = ROOT + "/packages"
const BUILD: String = "89abcdef0123456789abcdef0123456789abcdef"
## Wall time a test client waits for its answer.
const WAIT_MSEC: int = 3000


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for sub: String in DirAccess.get_directories_at(folder):
		_clear(folder.path_join(sub))
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## A store with two remarks, each with a clip on disk large enough to take several slices.
func _store() -> RemarkStore:
	_clear(ROOT)
	DirAccess.make_dir_recursive_absolute(REMARKS)
	var store: RemarkStore = RemarkStore.new(REMARKS)
	for index: int in 2:
		var record: RemarkRecord = RemarkRecord.new()
		record.time = "2026-12-21T08:0%d:00Z" % index
		record.place = "base"
		record.build = BUILD
		record.clip = store.next_name(record.time) + RemarkStore.CLIP_EXTENSION
		var noise: RandomNumberGenerator = RandomNumberGenerator.new()
		noise.seed = 2833 + index  # Noise does not shrink in the zip, so the file takes several slices.
		var bytes: PackedByteArray = PackedByteArray()
		bytes.resize(RemarkSendServer.SLICE_BYTES + 1234 * (index + 1))
		for at: int in bytes.size():
			bytes[at] = noise.randi() % 256
		var handle: FileAccess = FileAccess.open(REMARKS.path_join(record.clip), FileAccess.WRITE)
		handle.store_buffer(bytes)
		handle.close()
		store.add(record)
	return store


## The machine's addresses as a headset on home Wi-Fi might list them.
func _home() -> PackedStringArray:
	return PackedStringArray(["127.0.0.1", "169.254.3.4", "192.168.1.23", "10.0.0.7"])


## A sender on any free port that sees the machine at `_home()`.
func _send() -> RemarkSend:
	var send: RemarkSend = RemarkSend.new(RemarkSendRules.new(), RemarkPackage.new(PACKAGES))
	send.rules.port = 0
	send.addresses = func() -> PackedStringArray: return _home()
	return send


## Asks `port` on this machine for `path` while polling `server` at `now`;
## returns everything answered, empty when nothing answered.
func _ask(server: RemarkSendServer, port: int, path: String, now: float = 1.0) -> PackedByteArray:
	var client: StreamPeerTCP = StreamPeerTCP.new()
	var answer: PackedByteArray = PackedByteArray()
	if port <= 0 or client.connect_to_host("127.0.0.1", port) != OK:
		return answer
	var asked: bool = false
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < deadline:
		server.poll(now)
		client.poll()
		var status: StreamPeerTCP.Status = client.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED and not asked:
			client.put_data(("GET %s HTTP/1.1\r\nHost: phone\r\n\r\n" % path).to_ascii_buffer())
			asked = true
		if status == StreamPeerTCP.STATUS_CONNECTED and client.get_available_bytes() > 0:
			var got: Array = client.get_partial_data(client.get_available_bytes())
			var data: PackedByteArray = got[1]
			answer.append_array(data)
		elif status == StreamPeerTCP.STATUS_NONE or status == StreamPeerTCP.STATUS_ERROR:
			break
		OS.delay_msec(1)
	client.disconnect_from_host()
	return answer


## The body of an answer, after its head.
func _body(answer: PackedByteArray) -> PackedByteArray:
	var head: int = answer.get_string_from_ascii().find("\r\n\r\n")
	return answer.slice(head + 4) if head >= 0 else PackedByteArray()


func _head(answer: PackedByteArray) -> String:
	var text: String = answer.slice(0, mini(answer.size(), 1024)).get_string_from_ascii()
	return text.get_slice("\r\n\r\n", 0)


func test_a_client_gets_the_zip_byte_for_byte_from_the_root() -> String:
	var send: RemarkSend = _send()
	var started: bool = send.start(_store(), BUILD, 0.0)
	var answer: PackedByteArray = _ask(send.server, send.server.port, "/")
	var zip: PackedByteArray = FileAccess.get_file_as_bytes(send.package.path)
	var name: String = send.package.path.get_file()
	var downloads: int = send.server.downloads
	var lines: Array[String] = send.lines(1.0)
	send.stop()
	_clear(ROOT)
	if not started:
		return "it did not start: %s" % send.problem
	var head: String = _head(answer)
	if not head.begins_with("HTTP/1.1 200") or not head.contains("filename=\"%s\"" % name) \
			or not head.contains("Content-Length: %d" % zip.size()):
		return "the answer's head is '%s'" % head
	if zip.size() < RemarkSendServer.SLICE_BYTES or _body(answer) != zip:
		return "the body is %d bytes, the package %d" % [_body(answer).size(), zip.size()]
	if downloads != 1 or lines.size() != 3 or lines[2] != "Downloaded":
		return "after the download: %d downloads, lines %s" % [downloads, lines]
	return ""


func test_another_path_gets_not_found() -> String:
	var send: RemarkSend = _send()
	send.start(_store(), BUILD, 0.0)
	var answers: Array[String] = []
	for path: String in ["/favicon.ico", "/remarks.json", "/../remarks", "/?all"]:
		answers.append(_head(_ask(send.server, send.server.port, path)).get_slice("\r\n", 0))
	var counted: int = send.server.not_found
	var downloads: int = send.server.downloads
	send.stop()
	_clear(ROOT)
	for answer: String in answers:
		if answer != "HTTP/1.1 404 Not Found":
			return "another path was answered '%s'" % answer
	if counted != 4 or downloads != 0:
		return "%d not found and %d downloads" % [counted, downloads]
	if RemarkSendServer.is_file_request("POST / HTTP/1.1") or not RemarkSendServer.is_file_request("GET / HTTP/1.1"):
		return "only GET / is the file"
	return ""


func test_nothing_answers_before_the_start_after_the_time_limit_or_once_stopped() -> String:
	var send: RemarkSend = _send()
	var before: bool = send.sending() or not send.lines(0.0).is_empty()
	var store: RemarkStore = _store()
	send.start(store, BUILD, 100.0)
	var port: int = send.server.port
	var left: int = send.server.seconds_left(100.0)
	var during: PackedByteArray = _ask(send.server, port, "/", 699.0)
	send.update(700.0)  # Exactly max_seconds later.
	var after_time: PackedByteArray = _ask(send.server, port, "/", 701.0)
	var timed_lines: Array[String] = send.lines(701.0)
	send.start(store, BUILD, 0.0)
	port = send.server.port
	send.stop()
	var after_stop: PackedByteArray = _ask(send.server, port, "/")
	_clear(ROOT)
	if before:
		return "a sender answered before Send to phone"
	if left != 600 or during.is_empty():
		return "%d s left at the start; just before the limit it answered %d bytes" % [left, during.size()]
	if send.sending() or not after_time.is_empty() or after_stop.size() != 0:
		return "after the limit %d bytes, after stop %d bytes" % [after_time.size(), after_stop.size()]
	if timed_lines.is_empty() or timed_lines[0] != "Stopped: time is up":
		return "after the limit the page shows %s" % [timed_lines]
	return ""


func test_an_address_outside_the_local_network_is_refused() -> String:
	for address: String in ["8.8.8.8", "172.32.0.1", "192.169.1.1", "2001:db8::1", "::ffff:8.8.8.8", "phone", ""]:
		if RemarkSendServer.is_local(address):
			return "%s counts as local" % address
	for address: String in ["10.1.2.3", "172.16.0.1", "172.31.255.1", "192.168.0.9", "127.0.0.1", "::1",
			"fe80::1", "fd12::3", "::ffff:192.168.1.5"]:
		if not RemarkSendServer.is_local(address):
			return "%s does not count as local" % address
	var send: RemarkSend = _send()
	send.start(_store(), BUILD, 0.0)
	send.server.allowed = func(_address: String) -> bool: return false  # As if the phone were outside.
	var answer: PackedByteArray = _ask(send.server, send.server.port, "/")
	var refused: int = send.server.refused
	send.stop()
	_clear(ROOT)
	if not answer.is_empty() or refused != 1:
		return "an outside address got %d bytes, %d refused" % [answer.size(), refused]
	return ""


func test_the_address_is_the_headsets_own_local_ipv4_and_without_one_nothing_starts() -> String:
	if RemarkSend.pick_address(_home()) != "192.168.1.23":
		return "picked %s from %s" % [RemarkSend.pick_address(_home()), _home()]
	if RemarkSend.pick_address(PackedStringArray(["fe80::1", "127.0.0.1", "169.254.1.1", "203.0.113.9"])) != "":
		return "an address was picked with no Wi-Fi"
	var send: RemarkSend = _send()
	send.start(_store(), BUILD, 0.0)
	var shown: Array[String] = send.lines(0.0)
	var address: String = send.address()
	send.stop()
	if address != "http://192.168.1.23:%d" % send.server.port or not shown[0].contains(address):
		return "the address is %s, shown %s" % [address, shown]
	var offline: RemarkSend = _send()
	offline.addresses = func() -> PackedStringArray: return PackedStringArray(["127.0.0.1", "::1"])
	_clear(PACKAGES)
	var started: bool = offline.start(_store(), BUILD, 0.0)
	var packages: bool = DirAccess.dir_exists_absolute(PACKAGES)
	var lines: Array[String] = offline.lines(0.0)
	_clear(ROOT)
	if started or offline.sending() or packages or lines != ["No Wi-Fi: nothing sent"]:
		return "with no Wi-Fi: started %s, sending %s, package made %s, lines %s" % [
			started, offline.sending(), packages, lines]
	return ""


func test_the_port_is_no_coop_port_and_the_rules_file_is_read() -> String:
	var rules: RemarkSendRules = RemarkSendRules.new()
	if rules.error != "" or rules.port != 8765 or rules.max_seconds != 600:
		return "the rules read port %d, %d s: %s" % [rules.port, rules.max_seconds, rules.error]
	if [ServerOptions.DEFAULT_PORT, ServerOptions.DEFAULT_ROOMS_PORT, LanListener.PORT].has(rules.port):
		return "port %d is a co-op port" % rules.port
	if RemarkSend.size_text(840000) != "840 KB" or RemarkSend.size_text(12_400_000) != "12.4 MB" \
			or RemarkSend.clock_text(598) != "9:58":
		return "sizes and times read %s %s %s" % [RemarkSend.size_text(840000), RemarkSend.size_text(12_400_000),
			RemarkSend.clock_text(598)]
	return ""


func test_the_page_sends_from_its_row_and_back_or_closing_stops_it() -> String:
	var store: RemarkStore = _store()
	var page: DevMenuRemarksPage = DevMenuRemarksPage.new(DevMenuSpec.load_file())
	page.store_of = func() -> RemarkStore: return store
	page.send = _send()
	page.clock = func() -> float: return 5.0
	page.open()
	for step: int in 3:  # Past the two remarks and WhatsApp to Send to phone.
		_tap(page, DevMenuNames.DOWN)
	var row: String = page.model.row_text(page.model.row())
	_tap(page, DevMenuNames.CONFIRM)
	var sending: bool = page.send.sending()
	var texts: Array[String] = page.texts()
	_tap(page, DevMenuNames.CONFIRM)  # Back, the only row.
	var after_back: bool = page.send.sending()
	var listed: Array[String] = page.texts()
	_tap(page, DevMenuNames.CONFIRM)  # Send to phone again, highlighted on return.
	var again: bool = page.send.sending()
	page.close()
	var after_close: bool = page.send.sending()
	page.free()
	_clear(ROOT)
	if row != "Send to phone" or not sending:
		return "the row '%s' started nothing" % row
	if texts.size() != 6 or texts[0] != "Send to phone" or not texts[1].contains("http://192.168.1.23:") \
			or not texts[2].contains("stops in 10:00") or texts[4] != "Keep the headset on until it says Downloaded" or texts[5] != "> Back":
		return "while sending the page shows %s" % [texts]
	if after_back or listed[0] != "Remarks (2)" or not again or after_close:
		return "Back stopped %s (%s), again %s, closing stopped %s" % [not after_back, listed, again, not after_close]
	return ""


func test_sending_touches_no_simulation_and_no_coop_code() -> String:
	for path: String in ["res://xr/remark_send.gd", "res://xr/remark_send_server.gd", "res://xr/remark_send_rules.gd",
			"res://xr/remark_send_log.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for word: String in ["Sim.", "Simulation", "LocalSession", "ShipState", "session", "ENetMultiplayer",
				"multiplayer", "ServerOptions", "LanListener", "OS.shell", "HTTPRequest"]:
			if source.contains(word):
				return "%s uses %s" % [path.get_file(), word]
	return ""


func _tap(page: DevMenuRemarksPage, action: String) -> void:
	page.update({action: true})
	page.update({})
