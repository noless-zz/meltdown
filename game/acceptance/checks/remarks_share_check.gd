extends RefCounted

## The `remarks_share` acceptance check (#2904, part 4 of #2888, DEV-7, DEV-6,
## ARC-3), lane-b's. In `suites/m6/base.json`:
##
##     {"id": "remarks_share", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "remarks_share"]}
##
## The remarks are made at the home base as for `remarks_page`, into its own
## folder, so the owner's are never touched. Then, through the scene's own controls, the
## dev menu's Remarks page is opened, the stick walks to the WhatsApp row, which
## must come before "Send to phone", and A presses it. `AcceptanceShareStandIn`
## stands where the Android calls are, on the headset too, so no other app opens
## during a device run. It must be handed one package, once, holding
## `remarks.json` byte for byte and every file it lists. The page must then say it
## was handed over, and still say so after the headset's focus was lost and came
## back, as with WhatsApp in front, with the package on disk and every remark
## kept. A second press with no app to take it must say why.

const CHECK: String = "remarks_share"
const PAGE_CHECK: GDScript = preload("res://acceptance/checks/remarks_page_check.gd")
const SEND_CHECK: GDScript = preload("res://acceptance/checks/remarks_send_check.gd")
const BASE_CHECK: GDScript = preload("res://acceptance/checks/checklist_at_base_check.gd")
## Frames run after the hand-over, as when the pilot comes back from the other app.
const FRAMES_AFTER: int = 10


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
	var page: DevMenuRemarksPage = SEND_CHECK._open_page(main, menu)
	if page == null:
		return [AcceptanceReport.RESULT_FAIL, "the dev menu's Remarks page did not open with the controls"]
	var share: RemarkShare = page.model.share.share
	var kept_android: RemarkShareAndroid = share.android
	var kept_package: RemarkPackage = page.send.package
	var stand_in: AcceptanceShareStandIn = AcceptanceShareStandIn.new()
	SEND_CHECK.empty_packages()
	share.android = stand_in
	page.send.package = RemarkPackage.new(SEND_CHECK.PACKAGES)
	var problem: String = _share(main, page, stand_in, measurements)
	share.android = kept_android
	page.send.package = kept_package
	SEND_CHECK.empty_packages()
	if menu.is_open():
		PAGE_CHECK._frame(main, {"buttons": {ControllerSampler.MENU_BUTTON: true}})
		PAGE_CHECK._frame(main, {})
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "one press handed one package of %d bytes to a stand-in for %s; it holds remarks.json byte for byte and every file it lists; no other app was opened" %
		[stand_in.bytes.size(), stand_in.asked[0]]]


## Presses the WhatsApp row, once taken and once refused; what is wrong, or "".
static func _share(main: Node, page: DevMenuRemarksPage, stand_in: AcceptanceShareStandIn,
		measurements: Dictionary) -> String:
	for press: int in PAGE_CHECK.REMARKS:  # Right under the remarks, so before "Send to phone".
		PAGE_CHECK._frame(main, {"right_stick": SEND_CHECK.DOWN_STICK})
		PAGE_CHECK._frame(main, {})
	if page.model.row() != DevMenuRemarksModel.ROW_SHARE:
		return "the row under the remarks is not the WhatsApp row: %s" % [page.texts()]
	PAGE_CHECK._press(main)
	main.call("on_session_visible")  # The other app is in front, and then the pilot comes back.
	PAGE_CHECK._frame(main, {})
	main.call("on_session_focussed")
	for frame: int in FRAMES_AFTER:
		PAGE_CHECK._frame(main, {})
	measurements["remarks_share_page"] = page.texts()
	measurements["remarks_share_bytes"] = stand_in.bytes.size()
	var path: String = page.send.package.path
	if stand_in.prepared != PackedStringArray([ProjectSettings.globalize_path(path)]) or stand_in.asked.size() != 1:
		return "one press handed over %s to %s, the package is '%s'" % [stand_in.prepared, stand_in.asked, path]
	if stand_in.bytes.is_empty() or FileAccess.get_file_as_bytes(path) != stand_in.bytes:
		return "the package handed over is not on disk any more"
	var problem: String = SEND_CHECK.package_problem(path)
	if problem != "":
		return problem
	var spec: DevMenuSpec = page.model.spec
	var handed: String = "> " + spec.remarks_shared_text.replace("{app}", page.model.share.share.taken_by)
	if not page.visible or not page.texts().has(handed) or page.model.count() != PAGE_CHECK.REMARKS:
		return "after the hand-over the page shows %s" % [page.texts()]
	stand_in.takes = false
	PAGE_CHECK._press(main)
	measurements["remarks_share_refused"] = page.texts()
	if not page.texts().has("> " + spec.remarks_share_refused_text) or page.model.detail_lines().is_empty() \
			or not page.texts().has(page.send.rules.text("send_text")):
		return "with no app to take it the page shows %s" % [page.texts()]
	return PAGE_CHECK.disagreement(PAGE_CHECK.FOLDER)
