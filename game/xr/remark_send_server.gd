class_name RemarkSendServer
extends RefCounted

## The headset's small web server for the remark package (#2833, part 4 of
## #2802, DEV-7). It answers one thing: `GET /` gives the package as a
## download under its own file name; anything else gets "not found". The
## owner's phone, on the same Wi-Fi, opens the address and the zip downloads;
## from the phone he sends it on by WhatsApp or mail. No secret, no account and
## no outside service (DEV-10).
##
## It takes connections only while started, for at most `max_seconds` by the
## caller's clock, and a connection from outside the local network (`is_local`)
## is closed unanswered. At the limit it stops listening, but a download already
## under way is finished, for up to `grace_seconds` more (#2870): a slow phone
## on Wi-Fi would otherwise be left with half a zip. `stop` still ends everything
## at once. It is polled once a frame and never blocks: a request is read and
## the file written a slice at a time. Everything it does goes to `send_log` (#2903),
## and so does a gap between two polls longer than `gap_seconds`: the game stood
## still, as when the headset is taken off, and nobody was answered meanwhile.
## It knows nothing of the simulation (ARC-3, MP-2).

const NOT_FOUND_BODY: String = "not found"
## Bytes handed to one connection in one poll: tens of MB a second at 72 Hz.
const SLICE_BYTES: int = 262144
## A request longer than this is not a browser asking for `/`.
const REQUEST_LIMIT_BYTES: int = 8192
## A connection that sends no whole request in this long is closed.
const IDLE_SECONDS: float = 10.0
## Reasons the server itself stops for, as the log has them.
const TIME_UP: String = "time is up"
const STOPPED: String = "stopped by the game"
const NOT_POLLED: float = -INF

## The port answered on, once started.
var port: int = 0
## Whole package downloads handed over, and connections refused as not local.
var downloads: int = 0
var refused: int = 0
## Requests answered "not found".
var not_found: int = 0
## Decides whether a peer's address may be answered; unset, `is_local`. A test sets it.
var allowed: Callable = Callable()
var send_log: RemarkSendLog = RemarkSendLog.new()
## The longest time between two polls that still counts as the game running.
var gap_seconds: float = INF

var _tcp: TCPServer = null
var _file_name: String = ""
var _file: PackedByteArray = PackedByteArray()
var _until: float = 0.0
var _grace: float = 0.0
var _clients: Array[Dictionary] = []
## The clock at the last poll since the start, or `NOT_POLLED`.
var _polled: float = NOT_POLLED
## True from the start until the stop is in the log.
var _open: bool = false


## Starts answering with the file at `path` on `wanted_port` (0: any free one)
## until `max_seconds` after `now`, finishing replies under way for up to
## `grace_seconds` after that. Returns "" or why it could not start.
func start(path: String, now: float, wanted_port: int, max_seconds: float, grace_seconds: float = 0.0,
		bind: String = "*") -> String:
	stop()
	downloads = 0
	refused = 0
	not_found = 0
	send_log.clear()
	_polled = NOT_POLLED
	if not FileAccess.file_exists(path):
		return "no package at %s" % path
	_file = FileAccess.get_file_as_bytes(path)
	_file_name = path.get_file()
	_tcp = TCPServer.new()
	if _tcp.listen(wanted_port, bind) != OK:
		_tcp = null
		return "port %d is in use" % wanted_port
	port = _tcp.get_local_port()
	_until = now + max_seconds
	_grace = maxf(grace_seconds, 0.0)
	_open = true
	return ""


## True while it takes connections or still finishes a download.
func running() -> bool:
	return _tcp != null or not _clients.is_empty()


## True while it takes new connections: from the start to the time limit.
func listening() -> bool:
	return _tcp != null


## Downloads handed over in part and not yet finished.
func under_way() -> int:
	var count: int = 0
	for client: Dictionary in _clients:
		if not (client["reply"] as PackedByteArray).is_empty():
			count += 1
	return count


## Whole seconds left to take connections, 0 once it no longer listens.
func seconds_left(now: float) -> int:
	return maxi(ceili(_until - now), 0) if listening() else 0


func file_size() -> int:
	return _file.size()


## Stops answering and closes every connection, for `reason`.
func stop(reason: String = STOPPED) -> void:
	for client: Dictionary in _clients:
		_drop(client)
	_clients.clear()
	if _tcp != null:
		_tcp.stop()
	_tcp = null
	if _open:
		_open = false
		send_log.stopped(reason)


## One frame: stops listening at the time limit and everything at the limit
## plus the grace, takes new connections and moves each on.
func poll(now: float) -> void:
	if not running():
		return
	# From the first poll, not the start: packing the remarks takes a while itself.
	if now - _polled > gap_seconds and _polled != NOT_POLLED:
		send_log.gap(now - _polled)
	_polled = now
	if now >= _until + _grace:
		stop(TIME_UP)
		return
	if now >= _until and _tcp != null:
		_close_listener()
	while _tcp != null and _tcp.is_connection_available():
		var peer: StreamPeerTCP = _tcp.take_connection()
		var host: String = peer.get_connected_host()
		if not (bool(allowed.call(host)) if allowed.is_valid() else is_local(host)):
			refused += 1
			send_log.connection(RemarkSendLog.REFUSED)
			peer.disconnect_from_host()
			continue
		_clients.append({"peer": peer, "request": PackedByteArray(), "reply": PackedByteArray(),
				"at": 0, "file": false, "since": now, "done": false})
	var kept: Array[Dictionary] = []
	for client: Dictionary in _clients:
		if _step(client, now):
			kept.append(client)
		else:
			_drop(client)
	_clients = kept
	if not running():
		stop(TIME_UP)  # The last download under way at the limit has ended.


## Closes `client`'s connection and logs how it ended, where that is not yet known.
func _drop(client: Dictionary) -> void:
	(client["peer"] as StreamPeerTCP).disconnect_from_host()
	var reply: PackedByteArray = client["reply"]
	if reply.is_empty():
		send_log.connection(RemarkSendLog.NO_REQUEST)
	elif bool(client["file"]) and not bool(client["done"]):
		send_log.download(maxi(int(client["at"]) - (reply.size() - _file.size()), 0), _file.size())


## At the limit: no new connection, and one still asking gets no answer; only
## replies already being handed over go on.
func _close_listener() -> void:
	_tcp.stop()
	_tcp = null
	var kept: Array[Dictionary] = []
	for client: Dictionary in _clients:
		if (client["reply"] as PackedByteArray).is_empty():
			_drop(client)
		else:
			kept.append(client)
	_clients = kept


## Moves one connection on; false once it is done with.
func _step(client: Dictionary, now: float) -> bool:
	var peer: StreamPeerTCP = client["peer"]
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return false
	var reply: PackedByteArray = client["reply"]
	if reply.is_empty():
		return _read(client, peer, now)
	var at: int = client["at"]
	var got: Array = peer.put_partial_data(reply.slice(at, at + SLICE_BYTES))
	if int(got[0]) != OK:
		return false
	at += int(got[1])
	client["at"] = at
	if at < reply.size():
		return true
	if bool(client["file"]):
		downloads += 1
		client["done"] = true
		send_log.download(_file.size(), _file.size())
	return false  # All handed over: closing lets the phone's browser finish the file.


func _read(client: Dictionary, peer: StreamPeerTCP, now: float) -> bool:
	var waiting: int = peer.get_available_bytes()
	if waiting > 0:
		var got: Array = peer.get_partial_data(waiting)
		if int(got[0]) != OK:
			return false
		var request: PackedByteArray = client["request"]
		var data: PackedByteArray = got[1]
		request.append_array(data)
		client["request"] = request
		client["since"] = now
	var text: String = (client["request"] as PackedByteArray).get_string_from_ascii()
	if not text.contains("\r\n\r\n"):
		return (client["request"] as PackedByteArray).size() <= REQUEST_LIMIT_BYTES \
				and now - float(client["since"]) < IDLE_SECONDS
	var asks_for_file: bool = is_file_request(text.get_slice("\r\n", 0))
	client["file"] = asks_for_file
	client["reply"] = _file_reply() if asks_for_file else _not_found_reply()
	send_log.connection(RemarkSendLog.FILE if asks_for_file else RemarkSendLog.NOT_FOUND)
	if not asks_for_file:
		not_found += 1
	return true


## True for the one request answered with the file: `GET /`.
static func is_file_request(line: String) -> bool:
	var parts: PackedStringArray = line.split(" ", false)
	return parts.size() == 3 and parts[0] == "GET" and parts[1] == "/" and parts[2].begins_with("HTTP/1.")


func _file_reply() -> PackedByteArray:
	var head: String = "HTTP/1.1 200 OK\r\nContent-Type: application/zip\r\nContent-Length: %d\r\n" % _file.size() \
			+ "Content-Disposition: attachment; filename=\"%s\"\r\n" % _file_name \
			+ "Cache-Control: no-store\r\nConnection: close\r\n\r\n"
	var reply: PackedByteArray = head.to_ascii_buffer()
	reply.append_array(_file)
	return reply


func _not_found_reply() -> PackedByteArray:
	return ("HTTP/1.1 404 Not Found\r\nContent-Type: text/plain\r\nContent-Length: %d\r\n" % NOT_FOUND_BODY.length()
			+ "Connection: close\r\n\r\n" + NOT_FOUND_BODY).to_ascii_buffer()


## True for an address on the local network: the private IPv4 ranges, the
## machine itself and link-local, in IPv4 or IPv6 form.
static func is_local(address: String) -> bool:
	var lower: String = address.to_lower()
	if lower.begins_with("::ffff:") and lower.count(".") == 3:
		lower = lower.trim_prefix("::ffff:")
	if lower.is_valid_ip_address() and lower.count(".") == 3:
		var parts: PackedStringArray = lower.split(".")
		var first: int = parts[0].to_int()
		var second: int = parts[1].to_int()
		return first == 10 or first == 127 or (first == 192 and second == 168) \
				or (first == 172 and second >= 16 and second <= 31) or (first == 169 and second == 254)
	if lower.is_valid_ip_address():
		return lower == "::1" or lower.begins_with("fe8") or lower.begins_with("fe9") \
				or lower.begins_with("fea") or lower.begins_with("feb") or lower.begins_with("fc") \
				or lower.begins_with("fd")
	return false
