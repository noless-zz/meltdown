class_name RemarkSend
extends RefCounted

## "Send to phone" on the Remarks page (#2833, part 4 of #2802, DEV-7): packs
## every remark (`RemarkPackage`, #2832) and offers the zip on the home Wi-Fi
## (`RemarkSendServer`) at the headset's own local IPv4 address, which the page
## shows with the package's size, a countdown and "downloaded" once a whole
## copy has gone out. A Quest has no WhatsApp or mail app and Godot no share
## sheet without a plugin, so the phone downloads it and sends it on.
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
	stop()
	started = false
	problem = ""
	var listed: PackedStringArray = addresses.call() if addresses.is_valid() else IP.get_local_addresses()
	host = pick_address(listed)
	if host == "":
		problem = rules.text("no_network_text")
		return false
	var path: String = package.make(store, build)
	if path == "":
		problem = rules.text("failed_text").replace("{reason}", package.reason)
		host = ""
		return false
	var failure: String = server.start(path, now, rules.port, rules.max_seconds, rules.grace_seconds)
	if failure != "":
		problem = rules.text("failed_text").replace("{reason}", failure)
		host = ""
		return false
	started = true
	return true


## One frame of the server.
func update(now: float) -> void:
	server.poll(now)


func stop() -> void:
	server.stop()


func sending() -> bool:
	return server.running()


## The address the phone opens.
func address() -> String:
	return "http://%s:%d" % [host, server.port] if host != "" else ""


## What the page shows under its title at `now`, at most three lines.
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
	shown.append(rules.text("downloaded_text") if server.downloads > 0 else rules.text("waiting_text"))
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
