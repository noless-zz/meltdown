extends RefCounted

## The `update_progress` check (#1652, DEV-8, PLT-1, decision record 0005),
## lane-c's file under `acceptance/checks/`. In `suites/m6/menu.json`:
##
##     {"id": "update_progress", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "update_progress"]}
##
## The ship is lost and restart pressed, so the hub opens in the room
## (`hub_room_check.gd`). The scene's update wiring is then swapped for one
## with a fake downloader in place of GitHub and a clock the check moves, and
## scripted frames go through the scene's own `apply_controls` and
## `advance_frame`. The download is driven through advancing (the sign's bar at
## half with the megabytes, and a tap opens the menu whose Update entry shows
## the same line), stalled (no byte for `stall_seconds`: the sign says so),
## advancing again on a new byte, and done once the APK is checked. Whether the
## bar reads at a glance, and a real Wi-Fi drop, stay headset checks (gate #1304).

const CHECK: String = "update_progress"
const HubRoomCheck := preload("res://acceptance/checks/hub_room_check.gd")
const MenuAtBase := preload("res://acceptance/checks/menu_at_base_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_update_progress_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_update_progress_fitting.json"
const DIR: String = "user://meltdown_acceptance_update_progress"
const APK_URL: String = "https://example.invalid/meltdown-quest-debug.apk"
const SHA_URL: String = APK_URL + ".sha256"
const APK_SIZE: int = 2 * 1048576
const HASH_FRAMES: int = 200


## Serves one APK and its checksum from memory; each fetch writes half its body
## and waits for `answer`, so the check sets how far the download has come.
class HeldDownloader:
	extends UpdateDownloader

	var bodies: Dictionary = {}
	var _done: Callable = Callable()
	var _url: String = ""
	var _path: String = ""
	var _written: int = 0

	func fetch(url: String, path: String, _timeout_seconds: float, done: Callable) -> int:
		_url = url
		_path = path
		_done = done
		arrive((bodies[url] as PackedByteArray).size() / 2)
		return OK

	func arrive(size: int) -> void:
		var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
		file.store_buffer((bodies[_url] as PackedByteArray).slice(0, size))
		file.close()
		_written = size

	func answer() -> void:
		var done: Callable = _done
		_done = Callable()
		arrive((bodies[_url] as PackedByteArray).size())
		done.call(HTTPRequest.RESULT_SUCCESS, 200)

	func downloaded_bytes() -> int:
		return _written

	func total_bytes() -> int:
		return (bodies[_url] as PackedByteArray).size()

	func cancel() -> void:
		_done = Callable()


## An update wiring with a waiting build, the held downloader and a clock the
## check moves instead of the wall clock.
class FakeUpdate:
	extends UpdateWiring

	var clock: float = 0.0

	func waiting_version() -> String:
		return "a1b2c3d"  # MenuAtBase.FAKE_VERSION; an inner class reads no outer constant here.

	func step(_now: float = 0.0) -> void:
		super.step(clock)


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	var hub: HubWiring = main.get("hub") as HubWiring
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if menu == null or hub == null or level_start == null or level_start.run == null:
		return [AcceptanceReport.RESULT_FAIL, "the scene has no dev menu, hub or run"]
	_remove_scratch()
	level_start.run.store = ProfileStore.new(PROFILE_FILE)
	level_start.run.ship.fittings = FittingStore.new(FITTING_FILE)
	var verdict: Array = HubRoomCheck.judge_open_room(main, hub, measurements)
	if verdict[0] == AcceptanceReport.RESULT_PASS and menu.where.sign == null:
		verdict = [AcceptanceReport.RESULT_FAIL, "the base has no update sign"]
	if verdict[0] == AcceptanceReport.RESULT_PASS:
		var kept: UpdateWiring = menu._update
		var fake: FakeUpdate = _fake_update()
		menu._update = fake
		verdict = judge_download(main, menu, fake, measurements)
		if menu.is_open():
			menu.menu.close()
		fake.download.cancel()
		menu._update = kept
		MenuAtBase.frame(main, {})
	hub.close()
	_remove_scratch()
	return verdict


static func _fake_update() -> FakeUpdate:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var apk: PackedByteArray = PackedByteArray()
	apk.resize(APK_SIZE)
	for i: int in APK_SIZE:
		apk[i] = (i * 31 + 7) % 251
	var context: HashingContext = HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(apk)
	var held: HeldDownloader = HeldDownloader.new()
	held.bodies[APK_URL] = apk
	held.bodies[SHA_URL] = ("%s  meltdown-quest-debug.apk\n" % context.finish().hex_encode()).to_utf8_buffer()
	var fake: FakeUpdate = FakeUpdate.new()
	fake.request = UpdateRequest.new(UpdateSettings.new(), UpdateTransport.new(), BuildInfo.new(), false)
	fake.download = UpdateDownload.new(held, ProjectSettings.globalize_path(DIR))
	return fake


## With the hub open and `fake` in the scene: drives the download and reads the
## sign and the menu after each stage.
static func judge_download(main: Node, menu: DevMenuWiring, fake: FakeUpdate, measurements: Dictionary) -> Array:
	var held: HeldDownloader = fake.download.downloader as HeldDownloader
	var sign: UpdateSign = menu.where.sign
	fake.download.start({"status": UpdateCheck.STATUS_UPDATE_AVAILABLE, "commit": MenuAtBase.FAKE_VERSION,
		"apk_url": APK_URL, "sha256_url": SHA_URL})
	held.answer()  # The checksum; the APK is now half in.
	MenuAtBase.frame(main, {})
	measurements["advancing"] = " / ".join(sign.texts())
	if fake.progress.state != UpdateProgress.STATE_ADVANCING or absf(sign.progress_bar.shown_fill() - 0.5) > 0.01:
		return [AcceptanceReport.RESULT_FAIL, "half the APK in: %s, the sign's bar at %s" %
			[fake.progress.state, sign.progress_bar.shown_fill()]]
	if not sign.texts().has(fake.progress.line()):
		return [AcceptanceReport.RESULT_FAIL, "the sign does not say \"%s\": %s" % [fake.progress.line(), sign.texts()]]
	MenuAtBase.tap(main)
	var rows: String = " | ".join(menu.menu.texts()) if menu.is_open() else ""
	measurements["menu_rows"] = rows
	if not rows.contains(fake.progress.line()):
		return [AcceptanceReport.RESULT_FAIL, "the menu's Update entry does not show \"%s\": %s" % [fake.progress.line(), rows]]
	MenuAtBase.tap(main)
	fake.clock += fake.progress.stall_seconds
	MenuAtBase.frame(main, {})
	measurements["stalled"] = " / ".join(sign.texts())
	if fake.progress.state != UpdateProgress.STATE_STALLED or not sign.texts().has(fake.progress.line()):
		return [AcceptanceReport.RESULT_FAIL, "%s s without a byte: %s, the sign says %s" %
			[fake.progress.stall_seconds, fake.progress.state, sign.texts()]]
	held.arrive(APK_SIZE * 3 / 4)
	fake.clock += 1.0
	MenuAtBase.frame(main, {})
	if fake.progress.state != UpdateProgress.STATE_ADVANCING or sign.progress_bar.shown_fill() < 0.74:
		return [AcceptanceReport.RESULT_FAIL, "a new byte left it %s at %s" %
			[fake.progress.state, sign.progress_bar.shown_fill()]]
	held.answer()
	var frames: int = 0
	while fake.progress.state != UpdateProgress.STATE_DONE and frames < HASH_FRAMES:
		MenuAtBase.frame(main, {})
		frames += 1
	measurements["done"] = " / ".join(sign.texts())
	if fake.progress.state != UpdateProgress.STATE_DONE or not sign.texts().has(UpdateDownload.TEXT_VERIFIED):
		return [AcceptanceReport.RESULT_FAIL, "the checked download is %s; the sign says %s" %
			[fake.progress.state, sign.texts()]]
	return [AcceptanceReport.RESULT_PASS, "the sign and the menu followed the download: %s; stalled: %s; done: %s" %
		[measurements["advancing"], measurements["stalled"], measurements["done"]]]


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
	for name: String in [UpdateDownload.APK_NAME, UpdateDownload.CHECKSUM_NAME]:
		var path: String = ProjectSettings.globalize_path(DIR).path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
