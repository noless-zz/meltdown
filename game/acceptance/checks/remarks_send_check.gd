extends RefCounted

## The `remarks_send` acceptance check (#2833, part 4 of #2802, DEV-7, DEV-10,
## ARC-3), lane-b's. In `suites/m6/base.json`:
##
##     {"id": "remarks_send", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "remarks_send"]}
##
## The remarks are made at the home base exactly as for `remarks_page` (its
## frame work, into its own folder, so the owner's remarks are never touched).
## Then, through the scene's own controls, the dev menu's Remarks page is opened,
## the stick walks to "Send to phone" and A presses it. The package goes to a
## folder of the step's own. A client downloads `/` from the address the page
## shows, the headset's own local IPv4, while the scene runs its frames, and the
## zip must hold `remarks.json` byte for byte and every file it lists. Back must
## stop the sending. The step reports the counts of the sending's log lines
## (#2903), which must have the start, the finished download and the stop.
##
## A machine with no local network address (no Wi-Fi) cannot be downloaded
## from: there the page must say so and start nothing, and the step reports that
## it checked that instead (decision record 0005).

const CHECK: String = "remarks_send"
const PAGE_CHECK: GDScript = preload("res://acceptance/checks/remarks_page_check.gd")
const BASE_CHECK: GDScript = preload("res://acceptance/checks/checklist_at_base_check.gd")
## The step's own package folder, so the owner's newest package is never replaced.
const PACKAGES: String = "user://acceptance/remarks_send_packages"
const DOWNLOAD: String = "user://acceptance/remarks_send_download.zip"
const DOWN_STICK: Vector2 = Vector2(0.0, -1.0)
## Wall time the download may take, frames running.
const MAX_WAIT_MSEC: int = 10000


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## The remarks are made as for `remarks_page`.
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	PAGE_CHECK._start(step, runner, frames)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	var hook: AcceptanceFrameHook = runner.frame_hook()
	if not runner.flown() or hook == null or not hook.results.has(PAGE_CHECK.CHECK):
		return [AcceptanceReport.RESULT_FAIL, "the check's frame work did not run"]
	var opened: AcceptanceDrawnBase = hook.results[PAGE_CHECK.CHECK]
	if opened.problem != "":
		return [AcceptanceReport.RESULT_FAIL, opened.problem]
	var made: Variant = hook.results.get(PAGE_CHECK.MADE_KEY, "the remarks were never made")
	if not made is int or int(made) != PAGE_CHECK.REMARKS:
		return [AcceptanceReport.RESULT_FAIL, "made %s remarks, not %d" % [made, PAGE_CHECK.REMARKS]]
	var main: Node = runner.main
	var menu: DevMenuWiring = main.get("dev_menu") as DevMenuWiring
	BASE_CHECK.dismiss_break_prompt(main)
	var page: DevMenuRemarksPage = _open_page(main, menu)
	if page == null:
		return [AcceptanceReport.RESULT_FAIL, "the dev menu's Remarks page did not open with the controls"]
	var kept_package: RemarkPackage = page.send.package
	empty_packages()
	page.send.package = RemarkPackage.new(PACKAGES)
	var verdict: Array = _send(main, page, measurements)
	page.send.package = kept_package
	empty_packages()
	if menu.is_open():
		PAGE_CHECK._frame(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})
		PAGE_CHECK._frame(main, {})
	if verdict[0] == AcceptanceReport.RESULT_PASS and page.send.sending():
		return [AcceptanceReport.RESULT_FAIL, "closing the menu did not stop the sending"]
	return verdict


static func _open_page(main: Node, menu: DevMenuWiring) -> DevMenuRemarksPage:
	PAGE_CHECK._frame(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})
	PAGE_CHECK._frame(main, {})
	if menu == null or not menu.is_open():
		return null
	for press: int in 32:  # The entry is on the top list: down until it is highlighted.
		if menu.menu.model.kind() == DevMenuSpec.KIND_REMARKS:
			break
		PAGE_CHECK._frame(main, {"right_stick": DOWN_STICK})
		PAGE_CHECK._frame(main, {})
	PAGE_CHECK._press(main)
	return menu.menu.remarks if menu.menu.remarks.visible else null


## Presses "Send to phone", downloads from the address shown and checks the zip; then Back.
static func _send(main: Node, page: DevMenuRemarksPage, measurements: Dictionary) -> Array:
	for press: int in 8:
		if page.model.row() == DevMenuRemarksModel.ROW_SEND:
			break
		PAGE_CHECK._frame(main, {"right_stick": DOWN_STICK})
		PAGE_CHECK._frame(main, {})
	if page.model.row() != DevMenuRemarksModel.ROW_SEND:
		return [AcceptanceReport.RESULT_FAIL, "the page has no Send to phone row: %s" % page.texts()]
	PAGE_CHECK._press(main)
	measurements["remarks_send_page"] = page.texts()
	var sent: RemarkSendLog = page.send.server.send_log
	var own: String = RemarkSend.pick_address(IP.get_local_addresses())
	if own == "":
		measurements["remarks_send_log"] = sent.counts.duplicate()
		var no_wifi: String = page.send.rules.text("no_network_text")
		if page.send.sending() or not page.texts().has(no_wifi) or DirAccess.dir_exists_absolute(PACKAGES):
			return [AcceptanceReport.RESULT_FAIL, "with no local network the page shows %s and sending is %s" %
				[page.texts(), page.send.sending()]]
		PAGE_CHECK._press(main)  # Back.
		return [AcceptanceReport.RESULT_PASS, "this machine has no local network address: the page said '%s' and started nothing" % no_wifi]
	if not page.send.sending():
		return [AcceptanceReport.RESULT_FAIL, "Send to phone started nothing: %s" % page.texts()]
	if page.send.host != own or not page.texts()[1].contains(page.send.address()):
		return [AcceptanceReport.RESULT_FAIL, "the page shows %s, the headset's address is %s" % [page.texts(), own]]
	var answer: PackedByteArray = _download(main, own, page.send.server.port)
	measurements["remarks_send_bytes"] = answer.size()
	var problem: String = _zip_problem(answer, page.send.package.path)
	if problem == "" and not page.texts().has(page.send.rules.text("downloaded_text")):
		problem = "after the download the page shows %s" % [page.texts()]
	measurements["remarks_send_done"] = page.texts()
	PAGE_CHECK._press(main)  # Back, the only row while sending.
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	if page.send.sending():
		return [AcceptanceReport.RESULT_FAIL, "Back did not stop the sending"]
	measurements["remarks_send_log"] = sent.counts.duplicate()
	for kind: String in [RemarkSendLog.START, RemarkSendLog.FILE, RemarkSendLog.FINISHED, RemarkSendLog.STOP]:
		if sent.count(kind) == 0:
			return [AcceptanceReport.RESULT_FAIL, "the log has no '%s' line: %s" % [kind, sent.lines]]
	return [AcceptanceReport.RESULT_PASS, "Send to phone offered %s; %d bytes downloaded from it hold remarks.json byte for byte and every file it lists; Back stopped it" %
		[page.send.address(), answer.size()]]


## Downloads `/` from `host`:`port` while the scene runs its frames.
static func _download(main: Node, host: String, port: int) -> PackedByteArray:
	var client: StreamPeerTCP = StreamPeerTCP.new()
	var answer: PackedByteArray = PackedByteArray()
	if client.connect_to_host(host, port) != OK:
		return answer
	var asked: bool = false
	var deadline: int = Time.get_ticks_msec() + MAX_WAIT_MSEC
	while Time.get_ticks_msec() < deadline:
		PAGE_CHECK._frame(main, {})
		client.poll()
		var status: StreamPeerTCP.Status = client.get_status()
		if status == StreamPeerTCP.STATUS_CONNECTED and not asked:
			client.put_data("GET / HTTP/1.1\r\nHost: headset\r\n\r\n".to_ascii_buffer())
			asked = true
		if status == StreamPeerTCP.STATUS_CONNECTED and client.get_available_bytes() > 0:
			var got: Array = client.get_partial_data(client.get_available_bytes())
			var data: PackedByteArray = got[1]
			answer.append_array(data)
		elif status == StreamPeerTCP.STATUS_NONE or status == StreamPeerTCP.STATUS_ERROR:
			break
	client.disconnect_from_host()
	return answer


## What is wrong with the downloaded `answer` against the package at `package`, or "".
static func _zip_problem(answer: PackedByteArray, package: String) -> String:
	var head: int = answer.get_string_from_ascii().find("\r\n\r\n")
	if head < 0 or not answer.get_string_from_ascii().begins_with("HTTP/1.1 200"):
		return "the headset answered %d bytes, no file" % answer.size()
	var body: PackedByteArray = answer.slice(head + 4)
	if body != FileAccess.get_file_as_bytes(package):
		return "the download (%d bytes) is not the package (%s)" % [body.size(), package]
	DirAccess.make_dir_recursive_absolute(DOWNLOAD.get_base_dir())
	var handle: FileAccess = FileAccess.open(DOWNLOAD, FileAccess.WRITE)
	handle.store_buffer(body)
	handle.close()
	var problem: String = package_problem(DOWNLOAD)
	DirAccess.remove_absolute(DOWNLOAD)
	return problem


## What is wrong with the package at `path` against the step's remarks, or "":
## it must hold their list byte for byte and every file the list names.
static func package_problem(path: String) -> String:
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(path) != OK:
		return "%s is not a zip" % path
	var files: PackedStringArray = reader.get_files()
	var list: PackedByteArray = reader.read_file(RemarkStore.LIST_FILE) if files.has(RemarkStore.LIST_FILE) else PackedByteArray()
	reader.close()
	if list != FileAccess.get_file_as_bytes(PAGE_CHECK.FOLDER.path_join(RemarkStore.LIST_FILE)):
		return "the zip's %s is not the list on the headset" % RemarkStore.LIST_FILE
	var saved: RemarkStore = RemarkStore.new(PAGE_CHECK.FOLDER)
	saved.load_list()
	for record: RemarkRecord in saved.records:
		for file: String in [record.clip, record.picture]:
			if file != "" and not files.has(file):
				return "the zip lacks %s, which the list names" % file
	return ""


## Removes the step's package folder.
static func empty_packages() -> void:
	if DirAccess.dir_exists_absolute(PACKAGES):
		for file: String in DirAccess.get_files_at(PACKAGES):
			DirAccess.remove_absolute(PACKAGES.path_join(file))
		DirAccess.remove_absolute(PACKAGES)
