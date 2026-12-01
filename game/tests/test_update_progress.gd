extends RefCounted

## The update download's progress model (#1652, DEV-8, PLT-1): with a fake
## downloader in place of GitHub, an advancing download gives a rising share
## and the megabytes, an unknown size gives the moving sign of life, no new
## byte for `stall_seconds` gives stalled and a new byte clears it, a failure
## gives failed with a retry, cancel ends it, and a checked download is done.
## The clock is passed in, so nothing here waits.

const Fx := preload("res://tests/update_download_fixture.gd")
const SIZE: int = 4 * 1048576


static func _running(announce: bool) -> Array:
	var parts: Array = Fx.setup(Fx.apk_bytes(SIZE))
	var fake: FakeUpdateDownloader = parts[0]
	var download: UpdateDownload = parts[1]
	fake.deferred = true
	fake.announce_size = announce
	download.start(Fx.available())
	fake.answer()  # The checksum; the APK is now half written and held.
	return parts


static func _end(download: UpdateDownload) -> void:
	download.cancel()
	Fx.no_files(download)


func test_the_shipped_file_is_read_and_a_bad_one_refused_by_name() -> String:
	var shipped: UpdateProgress = UpdateProgress.load_file()
	if shipped.error != "" or shipped.stall_seconds != 15.0:
		return "shipped: %s s (%s)" % [shipped.stall_seconds, shipped.error]
	var cases: Dictionary = {
		'{"stall_seconds": 1}': "stall_seconds",
		'{"stall_seconds": true}': "stall_seconds",
		'{"stall": 15}': "stall",
		'[15]': "JSON object",
	}
	for text: String in cases:
		var read: UpdateProgress = UpdateProgress.parse_json(text)
		if not read.error.contains(cases[text]) or read.stall_seconds != UpdateProgress.DEFAULT_STALL_SECONDS:
			return "%s gave \"%s\", %s s" % [text, read.error, read.stall_seconds]
	if UpdateProgress.parse_json('{"stall_seconds": 30}').stall_seconds != 30.0:
		return "a good file was not read"
	return ""


func test_nothing_downloading_shows_nothing() -> String:
	var progress: UpdateProgress = UpdateProgress.new()
	progress.observe(null, 0.0)
	if progress.is_active() or progress.line() != "":
		return "no download shows %s: %s" % [progress.state, progress.line()]
	return ""


func test_advancing_gives_a_rising_share_and_the_megabytes() -> String:
	var parts: Array = _running(true)
	var fake: FakeUpdateDownloader = parts[0]
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.new()
	progress.observe(download, 1.0)
	var first: float = progress.share
	var problem: String = ""
	if progress.state != UpdateProgress.STATE_ADVANCING or absf(first - 0.5) > 0.001:
		problem = "half written: %s at %s" % [progress.state, first]
	elif progress.line() != "50%  2.0 of 4.0 MB" or progress.pulse != -1.0:
		problem = "half written reads \"%s\", pulse %s" % [progress.line(), progress.pulse]
	fake.arrive(SIZE * 3 / 4)
	progress.observe(download, 2.0)
	if problem == "" and (progress.share <= first or progress.line() != "75%  3.0 of 4.0 MB"):
		problem = "three quarters reads %s: \"%s\"" % [progress.share, progress.line()]
	_end(download)
	return problem


func test_an_unknown_size_gives_the_moving_sign_of_life() -> String:
	var parts: Array = _running(false)
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.new()
	progress.observe(download, 0.2)
	var at: float = progress.pulse
	var problem: String = ""
	if progress.state != UpdateProgress.STATE_UNKNOWN_SIZE or progress.share != -1.0:
		problem = "unknown size gives %s, share %s" % [progress.state, progress.share]
	elif progress.line() != "2.0 MB" or at < 0.0 or at > 1.0:
		problem = "unknown size reads \"%s\", pulse %s" % [progress.line(), at]
	progress.observe(download, 0.6)
	if problem == "" and is_equal_approx(progress.pulse, at):
		problem = "the sign of life did not move: %s then %s" % [at, progress.pulse]
	_end(download)
	return problem


func test_no_new_bytes_for_the_stall_time_stalls_and_a_new_byte_clears_it() -> String:
	var parts: Array = _running(true)
	var fake: FakeUpdateDownloader = parts[0]
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.parse_json('{"stall_seconds": 15}')
	progress.observe(download, 100.0)
	progress.observe(download, 114.9)
	var problem: String = ""
	if progress.state != UpdateProgress.STATE_ADVANCING:
		problem = "stalled early: %s" % progress.state
	progress.observe(download, 115.0)
	if problem == "" and (progress.state != UpdateProgress.STATE_STALLED
			or progress.line() != "No data for 15 s, still trying" or absf(progress.share - 0.5) > 0.001):
		problem = "15 s without a byte: %s \"%s\" at %s" % [progress.state, progress.line(), progress.share]
	fake.arrive(SIZE * 3 / 4)
	progress.observe(download, 116.0)
	if problem == "" and progress.state != UpdateProgress.STATE_ADVANCING:
		problem = "a new byte left it %s" % progress.state
	progress.observe(download, 130.0)
	if problem == "" and progress.state != UpdateProgress.STATE_ADVANCING:
		problem = "14 s after the new byte it is %s" % progress.state
	_end(download)
	return problem


func test_a_failure_gives_failed_with_a_retry_and_a_new_start_clears_it() -> String:
	var parts: Array = _running(true)
	var fake: FakeUpdateDownloader = parts[0]
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.new()
	progress.observe(download, 0.0)
	fake.results[Fx.APK_URL] = HTTPRequest.RESULT_CANT_CONNECT
	fake.answer()
	progress.observe(download, 1.0)
	var problem: String = Fx.no_files(download)
	if problem == "" and (progress.state != UpdateProgress.STATE_FAILED or not progress.can_retry()):
		problem = "a failed download is %s, retry %s" % [progress.state, progress.can_retry()]
	if problem == "" and progress.line() != download.text:
		problem = "failed reads \"%s\", not the reason \"%s\"" % [progress.line(), download.text]
	fake.results.clear()
	download.start(Fx.available())
	progress.observe(download, 2.0)
	if problem == "" and (progress.can_retry() or progress.state != UpdateProgress.STATE_STARTING):
		problem = "the retry is %s" % progress.state
	_end(download)
	return problem


func test_cancel_ends_it() -> String:
	var parts: Array = _running(true)
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.new()
	progress.observe(download, 0.0)
	download.cancel()
	progress.observe(download, 0.1)
	if progress.is_active() or progress.line() != "" or progress.can_retry():
		return "after cancel: %s \"%s\"" % [progress.state, progress.line()]
	return Fx.no_files(download)


func test_a_checked_download_is_verifying_then_done() -> String:
	var parts: Array = _running(true)
	var fake: FakeUpdateDownloader = parts[0]
	var download: UpdateDownload = parts[1]
	var progress: UpdateProgress = UpdateProgress.new()
	fake.answer()
	progress.observe(download, 0.0)
	var problem: String = ""
	if progress.state != UpdateProgress.STATE_VERIFYING or progress.share != 1.0:
		problem = "the hash runs as %s at %s" % [progress.state, progress.share]
	progress.observe(download, 60.0)
	if problem == "" and progress.state != UpdateProgress.STATE_VERIFYING:
		problem = "a long hash reads %s; it is not a stalled download" % progress.state
	Fx.run_steps(download, 100)
	progress.observe(download, 61.0)
	if problem == "" and (progress.state != UpdateProgress.STATE_DONE or progress.line() != UpdateDownload.TEXT_VERIFIED):
		problem = "a checked download reads %s \"%s\"" % [progress.state, progress.line()]
	DirAccess.remove_absolute(download.apk_path())
	return problem
