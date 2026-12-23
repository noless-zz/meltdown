extends RefCounted

## "Send to phone" says why it stopped (#2903, part 3 of #2888, DEV-7, ARC-4):
## the page asks to keep the headset on and, after a gap in the polls on a test
## clock, says it was asleep; a download broken off shows as broken; and the log
## has one line for the start, each connection, each download, each gap and the
## stop with its reason.

const SEND_TESTS: GDScript = preload("res://tests/test_remark_send.gd")
const GRACE_TESTS: GDScript = preload("res://tests/test_remark_send_grace.gd")
const ROOT: String = "user://test_remark_send_log"
const KEEP_ON: String = "Keep the headset on until it says Downloaded"
const ASLEEP: String = "Headset was asleep: phone got no answer"
const BROKEN: String = "Download broke off part way"
const WAIT_MSEC: int = 3000

var _helper: RefCounted = SEND_TESTS.new()
var _grace_helper: RefCounted = GRACE_TESTS.new()


## A sender started at 0 on a free port with the shipped rules.
func _started() -> RemarkSend:
	var send: RemarkSend = _helper._send()
	send.start(_helper._store(), SEND_TESTS.BUILD, 0.0)
	return send


func _finish(send: RemarkSend) -> void:
	send.stop()
	_helper._clear(SEND_TESTS.ROOT)


## The log's lines without their prefix, or one saying which line lacks it.
func _said(send: RemarkSend) -> Array[String]:
	var said: Array[String] = []
	for line: String in send.server.send_log.lines:
		if not line.begins_with(RemarkSendLog.PREFIX):
			return ["no prefix: %s" % line]
		said.append(line.trim_prefix(RemarkSendLog.PREFIX))
	return said


## Polls `send` at `now` until its log has `count` lines of `kind`; false when it never does.
func _poll_until(send: RemarkSend, now: float, kind: String, count: int = 1) -> bool:
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	while Time.get_ticks_msec() < deadline:
		send.update(now)
		if send.server.send_log.count(kind) >= count:
			return true
		OS.delay_msec(1)
	return false


## A client connected to `send` that has asked for nothing.
func _silent_client(send: RemarkSend) -> StreamPeerTCP:
	var client: StreamPeerTCP = StreamPeerTCP.new()
	client.connect_to_host("127.0.0.1", send.server.port)
	var deadline: int = Time.get_ticks_msec() + WAIT_MSEC
	while client.get_status() == StreamPeerTCP.STATUS_CONNECTING and Time.get_ticks_msec() < deadline:
		client.poll()
		OS.delay_msec(1)
	return client


func test_the_page_asks_to_keep_the_headset_on_until_it_says_downloaded() -> String:
	var send: RemarkSend = _started()
	send.update(0.0)
	var waiting: Array[String] = send.lines(0.0)
	_helper._ask(send.server, send.server.port, "/")
	var done: Array[String] = send.lines(1.0)
	_finish(send)
	if waiting.size() != 4 or waiting[3] != KEEP_ON:
		return "while it waits the page shows %s" % [waiting]
	if done.size() != 3 or done[2] != "Downloaded":
		return "after the download the page shows %s" % [done]
	return ""


func test_every_line_fits_the_page_at_its_fullest() -> String:
	var store: RemarkStore = _helper._store()
	var page: DevMenuRemarksPage = DevMenuRemarksPage.new(DevMenuSpec.load_file())
	var now: Array[float] = [0.0]
	page.store_of = func() -> RemarkStore: return store
	page.send = _helper._send()
	page.clock = func() -> float: return now[0]
	page.open()
	for press: String in [DevMenuNames.DOWN, DevMenuNames.DOWN, DevMenuNames.DOWN, DevMenuNames.CONFIRM]:
		_helper._tap(page, press)
	now[0] = 60.0
	page.update({})  # The headset slept for a minute.
	page.send.server.send_log.download(1, 2)
	page.update({})
	var texts: Array[String] = page.texts()
	page.close()
	page.free()
	_helper._clear(SEND_TESTS.ROOT)
	if texts.size() != 7 or texts.slice(3) != [BROKEN, ASLEEP, KEEP_ON, "> Back"]:
		return "at its fullest the page shows %s" % [texts]
	# The address is the widest line the page had before, at a home address's longest.
	var widest: float = _width("On the phone open http://192.168.100.100:8765")
	for key: String in ["keep_on_text", "asleep_text", "broken_text"]:
		var text: String = RemarkSendRules.new().text(key)
		if _width(text) > widest:
			return "'%s' is %.3f m wide, the address line %.3f" % [text, _width(text), widest]
	return ""


func _width(text: String) -> float:
	return DevMenuLook.text_width_m(text, DevMenuText.FONT, DevMenuText.PIXEL_SIZE)


func test_a_gap_in_the_polls_shows_as_asleep_and_normal_frames_never_do() -> String:
	var send: RemarkSend = _started()
	var now: float = 7.0  # Packing took 7 s: no gap, the first poll comes after it.
	for frame: int in 72 * 60:
		send.update(now)
		now += 1.0 / 72.0
	send.update(now)
	send.update(now + 2.0)  # A long hitch, exactly the shipped limit.
	var awake: Array[String] = send.lines(now + 2.0)
	var none: int = send.server.send_log.count(RemarkSendLog.GAP)
	send.update(now + 2.0 + 41.5)
	var asleep: Array[String] = send.lines(now + 43.5)
	var said: Array[String] = _said(send)
	_helper._ask(send.server, send.server.port, "/", now + 44.0)
	var done: Array[String] = send.lines(now + 44.0)
	_finish(send)
	if none != 0 or awake.has(ASLEEP):
		return "normal frames logged %d gaps and showed %s" % [none, awake]
	if not asleep.has(ASLEEP) or said.back() != "nothing answered for 41.5 s: the headset was probably asleep":
		return "after a gap the page shows %s, the log %s" % [asleep, said]
	if done.has(ASLEEP) or not done.has("Downloaded"):
		return "after a gap and then a download the page shows %s" % [done]
	return ""


func test_a_gap_past_the_time_limit_says_both() -> String:
	var send: RemarkSend = _started()
	send.update(1.0)
	send.update(2000.0)
	var lines: Array[String] = send.lines(2000.0)
	var said: Array[String] = _said(send)
	_finish(send)
	if lines != ["Stopped: time is up", "Phone on the same Wi-Fi", ASLEEP]:
		return "the page shows %s" % [lines]
	if said.slice(1) != ["nothing answered for 1999.0 s: the headset was probably asleep", "stopped: time is up"]:
		return "the log says %s" % [said]
	return ""


func test_the_log_has_the_start_each_answer_the_finished_download_and_one_stop() -> String:
	var send: RemarkSend = _started()
	var port: int = send.server.port
	var size: int = send.server.file_size()
	_helper._ask(send.server, port, "/favicon.ico")
	_helper._ask(send.server, port, "/")
	send.server.allowed = func(_address: String) -> bool: return false
	_helper._ask(send.server, port, "/")
	send.server.allowed = Callable()
	var silent: StreamPeerTCP = _silent_client(send)
	send.update(1.0)
	silent.disconnect_from_host()
	var closed: bool = _poll_until(send, 1.0, RemarkSendLog.NO_REQUEST)
	send.stop("Back")
	send.stop("the page closed")  # Already stopped: no second line.
	var said: Array[String] = _said(send)
	_finish(send)
	var expected: Array[String] = ["started at http://192.168.1.23:%d, %d bytes" % [port, size],
		"connection: not found", "connection: the file", "download finished: %d of %d bytes" % [size, size],
		"connection: refused, not on the local network", "connection: closed with no request", "stopped: Back"]
	if not closed or said != expected:
		return "the log says %s" % [said]
	return ""


func test_a_connection_still_silent_at_the_stop_or_too_long_is_logged() -> String:
	for late: bool in [false, true]:
		var send: RemarkSend = _started()
		send.server.gap_seconds = INF
		var silent: StreamPeerTCP = _silent_client(send)
		send.update(1.0)
		if late:
			send.update(1.0 + RemarkSendServer.IDLE_SECONDS)
		else:
			send.stop("Back")
		var count: int = send.server.send_log.count(RemarkSendLog.NO_REQUEST)
		silent.disconnect_from_host()
		_finish(send)
		if count != 1:
			return "%s: %d lines for the silent connection" % ["idle" if late else "stopped", count]
	return ""


func test_a_download_the_phone_breaks_off_shows_as_broken_with_the_bytes_handed_over() -> String:
	var send: RemarkSend = _started()
	var size: int = send.server.file_size()
	var client: StreamPeerTCP = _grace_helper._client_under_way(send, 1.0)
	if client == null:
		_finish(send)
		return "no download was under way"
	client.disconnect_from_host()  # The phone gives up, most of the file still to come.
	var seen: bool = _poll_until(send, 1.0, RemarkSendLog.BROKEN)
	var broken: Array[String] = send.lines(1.0)
	var line: String = _said(send).back()
	_helper._ask(send.server, send.server.port, "/")
	var retried: Array[String] = send.lines(1.0)
	_finish(send)
	if not seen or not broken.has(BROKEN) or broken.has("Phone on the same Wi-Fi") or not broken.has(KEEP_ON):
		return "after a broken download the page shows %s" % [broken]
	var handed: int = line.get_slice(" ", 3).to_int()
	if line != "download broken off: %d of %d bytes" % [handed, size] or handed <= 0 or handed >= size:
		return "the log says '%s'" % line
	if retried.has(BROKEN) or not retried.has("Downloaded"):
		return "after a whole second download the page shows %s" % [retried]
	return ""


func test_back_and_the_grace_running_out_log_the_broken_download_before_the_stop() -> String:
	for reason: String in ["Back", RemarkSendServer.TIME_UP]:
		var send: RemarkSend = _started()
		send.server.gap_seconds = INF
		if _grace_helper._client_under_way(send, 1.0) == null:
			_finish(send)
			return "no download was under way"
		if reason == "Back":
			send.stop(reason)
		else:
			send.update(float(send.rules.max_seconds))
			send.update(float(send.rules.max_seconds + send.rules.grace_seconds))
		var said: Array[String] = _said(send)
		_finish(send)
		if said.size() != 4 or not said[2].begins_with("download broken off: ") or said[3] != "stopped: %s" % reason:
			return "%s: the log says %s" % [reason, said]
	return ""


func test_a_start_that_fails_is_logged_with_its_reason() -> String:
	var send: RemarkSend = _helper._send()
	send.addresses = func() -> PackedStringArray: return PackedStringArray(["127.0.0.1"])
	send.start(_helper._store(), SEND_TESTS.BUILD, 0.0)
	var said: Array[String] = _said(send)
	_finish(send)
	return "" if said == ["not started: no local network address"] else "the log says %s" % [said]


func test_the_gap_is_data_and_refused_out_of_range() -> String:
	if RemarkSendRules.new().gap_seconds != 2:
		return "the shipped gap is %d s" % RemarkSendRules.new().gap_seconds
	DirAccess.make_dir_recursive_absolute(ROOT)
	var problem: String = ""
	var cases: Dictionary = {1: true, 30: true, 0: false, 31: false, 1.5: false}
	for gap: Variant in cases:
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RemarkSendRules.DEFAULT_FILE))
		data["gap_seconds"] = gap
		var path: String = ROOT.path_join("remark_send.json")
		var handle: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		handle.store_string(JSON.stringify(data))
		handle.close()
		var read: RemarkSendRules = RemarkSendRules.new(path)
		var good: bool = cases[gap]
		if good != (read.error == "") or (good and read.gap_seconds != int(gap)) \
				or (not good and not read.error.contains("gap_seconds: a whole number from 1 to 30")):
			problem = "a gap of %s gave %d s and '%s'" % [gap, read.gap_seconds, read.error]
	_helper._clear(ROOT)
	return problem
