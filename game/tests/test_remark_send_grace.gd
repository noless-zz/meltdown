extends RefCounted

## "Send to phone" finishes a download under way at the time limit (#2870, part
## of #2802, DEV-7, ARC-4, ARC-3). On a test clock: a reply still being handed
## over at the limit completes byte for byte while a connection after the limit
## is refused; one unfinished at the limit plus the grace is dropped and the
## server stops; Back stops a reply at once; the grace is data, refused when
## negative or longer than the limit.

const SEND_TESTS: GDScript = preload("res://tests/test_remark_send.gd")
const ROOT: String = "user://test_remark_send_grace"
## Test clock: started at 0, the limit at 10, the grace 5.
const LIMIT_S: int = 10
const GRACE_S: int = 5
## Wall time a test client waits for its bytes.
const WAIT_MSEC: int = 3000

var _helper: RefCounted = SEND_TESTS.new()


## A sender started at 0 on a free port with the test limit and grace.
func _started() -> RemarkSend:
	var send: RemarkSend = _helper._send()
	send.rules.max_seconds = LIMIT_S
	send.rules.grace_seconds = GRACE_S
	send.rules.gap_seconds = LIMIT_S + GRACE_S  # The test clock jumps; that is no sleep here.
	send.start(_helper._store(), SEND_TESTS.BUILD, 0.0)
	return send


## A client connected to `send` that has asked for `/`, its request read and its
## first slice handed over at `now`, so the download is under way and unfinished.
func _client_under_way(send: RemarkSend, now: float) -> StreamPeerTCP:
	var client: StreamPeerTCP = StreamPeerTCP.new()
	if client.connect_to_host("127.0.0.1", send.server.port) != OK:
		return null
	var asked: bool = false
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < deadline and send.server.under_way() == 0:
		send.update(now)
		client.poll()
		if client.get_status() == StreamPeerTCP.STATUS_CONNECTED and not asked:
			client.put_data("GET / HTTP/1.1\r\nHost: phone\r\n\r\n".to_ascii_buffer())
			asked = true
		OS.delay_msec(1)
	send.update(now)  # One slice, less than the package.
	return client if send.server.under_way() == 1 else null


## Reads `client` while polling `send` at `now` until it closes or the wait runs out.
func _read_all(send: RemarkSend, client: StreamPeerTCP, now: float, so_far: PackedByteArray) -> PackedByteArray:
	var answer: PackedByteArray = so_far
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < deadline:
		send.update(now)
		client.poll()
		var status: StreamPeerTCP.Status = client.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED and client.get_available_bytes() > 0:
			var got: Array = client.get_partial_data(client.get_available_bytes())
			var data: PackedByteArray = got[1]
			answer.append_array(data)
		elif status != StreamPeerTCP.STATUS_CONNECTED:
			break
		OS.delay_msec(1)
	client.disconnect_from_host()
	return answer


## True when a new client at `port` gets connected and answered while `send` is polled at `now`.
func _late_client_answered(send: RemarkSend, port: int, now: float) -> bool:
	var late: StreamPeerTCP = StreamPeerTCP.new()
	if late.connect_to_host("127.0.0.1", port) != OK:
		return false
	var deadline: int = Time.get_ticks_msec() + 500
	var asked: bool = false
	var answered: bool = false
	while Time.get_ticks_msec() < deadline and not answered:
		send.update(now)
		late.poll()
		var status: StreamPeerTCP.Status = late.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED and not asked:
			late.put_data("GET / HTTP/1.1\r\nHost: late\r\n\r\n".to_ascii_buffer())
			asked = true
		elif status == StreamPeerTCP.STATUS_CONNECTED and late.get_available_bytes() > 0:
			answered = true
		elif status == StreamPeerTCP.STATUS_ERROR or (asked and status == StreamPeerTCP.STATUS_NONE):
			break
		OS.delay_msec(1)
	late.disconnect_from_host()
	return answered


func _finish(send: RemarkSend) -> void:
	send.stop()
	_helper._clear(SEND_TESTS.ROOT)


func test_a_download_under_way_at_the_limit_completes_and_a_later_connection_is_refused() -> String:
	var send: RemarkSend = _started()
	var port: int = send.server.port
	var client: StreamPeerTCP = _client_under_way(send, 1.0)
	if client == null:
		_finish(send)
		return "no download was under way before the limit"
	send.update(float(LIMIT_S))  # The limit, the reply still going.
	var still: bool = send.server.running() and not send.server.listening() and send.server.under_way() == 1
	var timed_lines: Array[String] = send.lines(float(LIMIT_S))
	var late: bool = _late_client_answered(send, port, float(LIMIT_S) + 1.0)
	var answer: PackedByteArray = _read_all(send, client, float(LIMIT_S) + 2.0, PackedByteArray())
	send.update(float(LIMIT_S) + 2.0)
	var zip: PackedByteArray = FileAccess.get_file_as_bytes(send.package.path)
	var downloads: int = send.server.downloads
	var running: bool = send.server.running()
	var lines: Array[String] = send.lines(float(LIMIT_S) + 2.0)
	_finish(send)
	if not still:
		return "at the limit: running %s, listening %s, %d under way" % [send.server.running(),
			send.server.listening(), send.server.under_way()]
	if timed_lines.is_empty() or timed_lines[0] != "Stopped: time is up":
		return "at the limit the page shows %s" % [timed_lines]
	if late:
		return "a connection after the limit was answered"
	if zip.size() < 2 * RemarkSendServer.SLICE_BYTES or _helper._body(answer) != zip:
		return "the download is %d bytes, the package %d" % [_helper._body(answer).size(), zip.size()]
	if downloads != 1 or running or lines != ["Stopped: time is up", "Downloaded"]:
		return "after it: %d downloads, running %s, lines %s" % [downloads, running, lines]
	return ""


func test_a_reply_unfinished_at_the_limit_plus_the_grace_is_dropped_and_the_server_stops() -> String:
	var send: RemarkSend = _started()
	var client: StreamPeerTCP = _client_under_way(send, 1.0)
	if client == null:
		_finish(send)
		return "no download was under way before the limit"
	send.update(float(LIMIT_S))
	var during: bool = send.server.running()
	send.update(float(LIMIT_S + GRACE_S))  # The client has not read on: still unfinished.
	var after: bool = send.server.running()
	var downloads: int = send.server.downloads
	var lines: Array[String] = send.lines(float(LIMIT_S + GRACE_S))
	var answer: PackedByteArray = _read_all(send, client, float(LIMIT_S + GRACE_S) + 1.0, PackedByteArray())
	var zip_size: int = FileAccess.get_file_as_bytes(send.package.path).size()
	_finish(send)
	if not during or after:
		return "running in the grace %s, after it %s" % [during, after]
	if downloads != 0 or lines != ["Stopped: time is up", "Download broke off part way"]:
		return "%d downloads, the page shows %s" % [downloads, lines]
	if _helper._body(answer).size() >= zip_size:
		return "the dropped reply still handed over %d of %d bytes" % [_helper._body(answer).size(), zip_size]
	return ""


func test_back_during_a_reply_stops_at_once() -> String:
	for when: float in [1.0, float(LIMIT_S) + 1.0]:  # Before the limit, and in the grace.
		var send: RemarkSend = _started()
		var client: StreamPeerTCP = _client_under_way(send, 1.0)
		if client == null:
			_finish(send)
			return "no download was under way before the limit"
		send.update(when)
		var going: bool = send.server.under_way() == 1
		send.stop()
		var stopped: bool = not send.sending() and send.server.under_way() == 0
		var answer: PackedByteArray = _read_all(send, client, when, PackedByteArray())
		var zip_size: int = FileAccess.get_file_as_bytes(send.package.path).size()
		var downloads: int = send.server.downloads
		_finish(send)
		if not going or not stopped:
			return "at %s s: under way %s, stopped %s" % [when, going, stopped]
		if downloads != 0 or _helper._body(answer).size() >= zip_size:
			return "at %s s Back still handed over %d of %d bytes" % [when, _helper._body(answer).size(), zip_size]
	return ""


func test_the_grace_is_data_and_refused_out_of_range_with_the_reason() -> String:
	var shipped: RemarkSendRules = RemarkSendRules.new()
	if shipped.error != "" or shipped.grace_seconds != 120:
		return "the shipped file gives %d s: %s" % [shipped.grace_seconds, shipped.error]
	DirAccess.make_dir_recursive_absolute(ROOT)
	var base: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RemarkSendRules.DEFAULT_FILE))
	var cases: Dictionary = {0: "", 600: "", 45: "", -1: "grace_seconds", 601: "grace_seconds", 2.5: "grace_seconds"}
	for grace: Variant in cases:
		var data: Dictionary = base.duplicate()
		data["grace_seconds"] = grace
		var read: RemarkSendRules = _rules_from(data)
		var expected: String = cases[grace]
		if expected == "" and (read.error != "" or read.grace_seconds != int(grace)):
			return "grace %s was refused: %s" % [grace, read.error]
		if expected != "" and (not read.error.contains("grace_seconds: a whole number from 0 to max_seconds (600)")
				or read.grace_seconds != 120):
			return "grace %s gave '%s' and %d s" % [grace, read.error, read.grace_seconds]
	var shorter: Dictionary = base.duplicate()
	shorter["max_seconds"] = 60
	shorter["grace_seconds"] = 61
	var longer_than_limit: RemarkSendRules = _rules_from(shorter)
	var missing: Dictionary = base.duplicate()
	missing.erase("grace_seconds")
	var without: RemarkSendRules = _rules_from(missing)
	_helper._clear(ROOT)
	if not longer_than_limit.error.contains("max_seconds (60)") or longer_than_limit.max_seconds != 600:
		return "a grace past a 60 s limit gave '%s'" % longer_than_limit.error
	if not without.error.contains("grace_seconds: missing"):
		return "a file without the grace gave '%s'" % without.error
	return ""


func _rules_from(data: Dictionary) -> RemarkSendRules:
	var path: String = ROOT.path_join("remark_send.json")
	var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	handle.store_string(JSON.stringify(data))
	handle.close()
	return RemarkSendRules.new(path)
