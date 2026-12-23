class_name RemarkSend
extends RefCounted

## "Send to phone" on the Remarks page (#2833, part 4 of #2802, DEV-7): packs
## every remark (`RemarkPackage`, #2832) and offers the zip on the home Wi-Fi
## (`RemarkSendServer`) at the headset's own local IPv4 address, which the page
## shows with the package's size, a countdown and "downloaded" once a whole
## copy has gone out; the phone sends it on. WhatsApp runs on a Quest and can be
## handed the package without a plugin (`RemarkShare`, #2902); this is the
## second way, for when that fails.
##
## The headset answers only while the game runs, and taking it off probably stops
## the game (not yet seen on a device). So the page asks to keep it on, and says
## so on return when it slept (#2903). What happened is in the log as well
## (`RemarkSendLog`).
##
## With no local network address (no Wi-Fi) it says so and starts nothing, not
## even the package. It answers until `stop` (the page closing or Back) or the
## rules' time limit by the caller's clock; a download under way at the limit is
## finished within the rules' grace, while the page already says time is up. It reads the remarks folder only and
## knows nothing of the simulation (ARC-3, MP-2).

var rules: RemarkSendRules
var package: RemarkPackage
var server: RemarkSendServer = RemarkSendServer.new()
## Lists the machine's addresses; unset, `IP.get_local_addresses`. A test sets it.
## (No lambda as a member's default: a leaked one crashed the engine at exit.)
var addresses: Callable = Callable()
## The headset's local IPv4 address while sending, or "".
var host: String = ""
## Why nothing is being sent, or "".
var problem: String = ""
## True once "Send to phone" started the server, until the next start.
var started: bool = false


func _init(p_rules: RemarkSendRules = null, p_package: RemarkPackage = null) -> void:
	rules = p_rules if p_rules != null else RemarkSendRules.new()
	package = p_package if p_package != null else RemarkPackage.new()


## Packs the remarks of `store`, named for `build`, and starts answering at
## `now`. Returns false with `problem` set when nothing could be offered.
func start(store: RemarkStore, build: String, now: float) -> bool:
	stop("sent again")
	server.send_log.clear()
	started = false
	problem = ""
	var listed: PackedStringArray = addresses.call() if addresses.is_valid() else IP.get_local_addresses()
	host = pick_address(listed)
	if host == "":
		return _not_started(rules.text("no_network_text"), "no local network address")
	var path: String = package.make(store, build)
	if path == "":
		return _not_started(rules.text("failed_text").replace("{reason}", package.reason), package.reason)
	server.gap_seconds = rules.gap_seconds
	var failure: String = server.start(path, now, rules.port, rules.max_seconds, rules.grace_seconds)
	if failure != "":
		return _not_started(rules.text("failed_text").replace("{reason}", failure), failure)
	started = true
	server.send_log.started(address(), server.file_size())
	return true


func _not_started(shown: String, reason: String) -> bool:
	problem = shown
	host = ""
	server.send_log.not_started(reason)
	return false


## One frame of the server.
func update(now: float) -> void:
	server.poll(now)


## Stops sending; `reason` is for the log.
func stop(reason: String = RemarkSendServer.STOPPED) -> void:
	server.stop(reason)


func sending() -> bool:
	return server.running()


## The address the phone opens.
func address() -> String:
	return "http://%s:%d" % [host, server.port] if host != "" else ""


## What the page shows under its title at `now`, at most five lines.
func lines(now: float) -> Array[String]:
	var shown: Array[String] = []
	if problem != "":
		shown.append(problem)
		return shown
	if not started:
		return shown
	if server.listening():
		shown.append(rules.text("address_text").replace("{address}", address()))
		shown.append(rules.text("size_text").replace("{size}", size_text(server.file_size()))
				.replace("{left}", clock_text(server.seconds_left(now))))
	else:
		shown.append(rules.text("stopped_text"))
	if server.downloads > 0:
		shown.append(rules.text("downloaded_text"))
		return shown
	shown.append(rules.text("broken_text" if server.send_log.count(RemarkSendLog.BROKEN) > 0 else "waiting_text"))
	if server.send_log.count(RemarkSendLog.GAP) > 0:
		shown.append(rules.text("asleep_text"))
	if server.running():
		shown.append(rules.text("keep_on_text"))
	return shown


## The first IPv4 address in `list` on the local network that a phone could
## reach: not the machine itself and not link-local (no DHCP answer), or "".
static func pick_address(list: PackedStringArray) -> String:
	for candidate: String in list:
		if candidate.count(".") != 3 or not RemarkSendServer.is_local(candidate):
			continue
		if candidate.begins_with("127.") or candidate.begins_with("169.254."):
			continue
		return candidate
	return ""


## `bytes` as the page shows it: "840 KB" or "12.4 MB".
static func size_text(bytes: int) -> String:
	if bytes < 1000 * 1000:
		return "%d KB" % maxi(ceili(bytes / 1000.0), 1)
	return "%.1f MB" % (bytes / 1000000.0)


## `seconds` as minutes and seconds: "9:58".
static func clock_text(seconds: int) -> String:
	return "%d:%02d" % [seconds / 60, seconds % 60]
