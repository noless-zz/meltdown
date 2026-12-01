class_name UpdateProgress
extends RefCounted

## How a running update download is going, for whatever draws it (#1652,
## DEV-8, PLT-1): the share done, the megabytes, a moving sign of life while
## the size is unknown, a stalled line when no byte has come for
## `stall_seconds`, and the failure with a retry. The owner's playtest: "its
## hard to know if its working or stuck". One model; the update sign at the
## base and the menu's update entry both draw from it, so there is no second
## copy of the logic in `xr/`.
##
## `observe` is called once a frame with the download and a steady clock in
## seconds; the clock is passed in so tests and the acceptance step can stall
## a download without waiting. It reads the download and writes nothing to it.
## `stall_seconds` is data (`res://data/update_progress.json`, ARC-4).

const DEFAULT_FILE: String = "res://data/update_progress.json"
const KEY_STALL: String = "stall_seconds"
const DEFAULT_STALL_SECONDS: float = 15.0
## Inclusive range of `stall_seconds`: under 2 s flickers on any Wi-Fi hiccup,
## over 2 minutes leaves the pilot guessing, as the playtest did.
const MIN_STALL_SECONDS: float = 2.0
const MAX_STALL_SECONDS: float = 120.0
## One sweep of the sign of life across the bar and back.
const PULSE_PERIOD_SECONDS: float = 1.6
const MEGABYTE: float = 1048576.0

const STATE_IDLE: String = "idle"
## Fetching the checksum before the APK: no size yet.
const STATE_STARTING: String = "starting"
const STATE_ADVANCING: String = "advancing"
const STATE_UNKNOWN_SIZE: String = "unknown_size"
const STATE_STALLED: String = "stalled"
const STATE_VERIFYING: String = "verifying"
const STATE_DONE: String = "done"
const STATE_FAILED: String = "failed"
## States in which the sign of life moves.
const PULSING: Array[String] = [STATE_STARTING, STATE_UNKNOWN_SIZE]

const TEXT_KNOWN: String = "%d%%  %.1f of %.1f MB"
const TEXT_UNKNOWN: String = "%.1f MB"
const TEXT_STALLED: String = "No data for %d s, still trying"

var stall_seconds: float = DEFAULT_STALL_SECONDS
## Why the data file was refused, or "".
var error: String = ""

var state: String = STATE_IDLE
## 0..1 of the APK, or -1 while the size is unknown.
var share: float = -1.0
var downloaded: int = 0
## The announced APK size, or -1.
var total: int = -1
## 0..1 where the sign of life stands on the bar, or -1 when it does not move.
var pulse: float = -1.0
## The download's own outcome line, for the failed and done states.
var outcome: String = ""

var _busy_status: String = ""
var _last_bytes: int = -1
var _last_change: float = 0.0


static func load_file(path: String = DEFAULT_FILE) -> UpdateProgress:
	if not FileAccess.file_exists(path):
		return _refused("file %s not found" % path)
	return parse_json(FileAccess.get_file_as_string(path))


## Reads `{"stall_seconds": 15}`; a refused text keeps the default with `error` set.
static func parse_json(text: String) -> UpdateProgress:
	var data: Variant = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return _refused("not a JSON object")
	for key: Variant in data:
		if str(key) != KEY_STALL:
			return _refused("unknown key \"%s\"" % str(key))
	var read: UpdateProgress = UpdateProgress.new()
	if data.has(KEY_STALL):
		var value: Variant = data[KEY_STALL]
		if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
			return _refused("\"%s\" must be a number" % KEY_STALL)
		if float(value) < MIN_STALL_SECONDS or float(value) > MAX_STALL_SECONDS:
			return _refused("\"%s\" is %s, must be within %s..%s" % [KEY_STALL, value,
				MIN_STALL_SECONDS, MAX_STALL_SECONDS])
		read.stall_seconds = float(value)
	return read


## Whether there is anything to draw.
func is_active() -> bool:
	return state != STATE_IDLE


## Whether the menu's update entry now retries.
func can_retry() -> bool:
	return state == STATE_FAILED


## Once a frame: reads `download` (null for none) at steady time `now`.
func observe(download: UpdateDownload, now: float) -> void:
	var status: String = download.status if download != null else UpdateDownload.STATUS_IDLE
	if not UpdateDownload.BUSY.has(status):
		_busy_status = ""
		_last_bytes = -1
		pulse = -1.0
		_end(download, status)
		return
	var bytes: int = download.downloader.downloaded_bytes()
	if status != _busy_status or bytes != _last_bytes:
		_last_change = now  # A new phase or a new byte: alive.
	_busy_status = status
	_last_bytes = bytes
	outcome = ""
	match status:
		UpdateDownload.STATUS_CHECKSUM:
			_set_size(0, -1)
			state = STATE_STARTING
		UpdateDownload.STATUS_VERIFYING:
			share = 1.0  # Every byte is in; the hash runs.
			state = STATE_VERIFYING
		_:
			_set_size(bytes, download.downloader.total_bytes())
			state = STATE_ADVANCING if total > 0 else STATE_UNKNOWN_SIZE
	if status != UpdateDownload.STATUS_VERIFYING and now - _last_change >= stall_seconds:
		state = STATE_STALLED
	pulse = pulse_at(now) if PULSING.has(state) else -1.0


## The one line under the bar.
func line() -> String:
	match state:
		STATE_IDLE: return ""
		STATE_STALLED: return TEXT_STALLED % int(round(stall_seconds))
		STATE_VERIFYING: return UpdateDownload.TEXT_VERIFYING
		STATE_DONE, STATE_FAILED: return outcome
		STATE_STARTING: return UpdateDownload.TEXT_STARTING
	if total > 0:
		return TEXT_KNOWN % [int(floor(share * 100.0)), downloaded / MEGABYTE, total / MEGABYTE]
	return TEXT_UNKNOWN % (downloaded / MEGABYTE)


## A triangle wave 0..1..0 over `PULSE_PERIOD_SECONDS`.
static func pulse_at(now: float) -> float:
	var phase: float = fposmod(now, PULSE_PERIOD_SECONDS) / PULSE_PERIOD_SECONDS
	return 1.0 - absf(phase * 2.0 - 1.0)


func _set_size(bytes: int, size: int) -> void:
	downloaded = maxi(bytes, 0)
	total = size
	share = clampf(float(downloaded) / float(total), 0.0, 1.0) if total > 0 else -1.0


## A finished download: done or failed stays up until the next start, a
## cancelled or never-started one shows nothing.
func _end(download: UpdateDownload, status: String) -> void:
	match status:
		UpdateDownload.STATUS_VERIFIED:
			state = STATE_DONE
			share = 1.0
		UpdateDownload.STATUS_FAILED, UpdateDownload.STATUS_DAMAGED:
			state = STATE_FAILED
		_:
			state = STATE_IDLE
			share = -1.0
			downloaded = 0
			total = -1
	outcome = download.text if download != null and state != STATE_IDLE else ""


static func _refused(problem: String) -> UpdateProgress:
	var progress: UpdateProgress = UpdateProgress.new()
	progress.error = problem
	return progress
