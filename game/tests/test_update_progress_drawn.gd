extends RefCounted

## The update download's progress drawn in both places from one model (#1652,
## DEV-8): the sign at the home base and the menu's update entry show the same
## share, the same moving sign of life and the same line for one
## `UpdateProgress`, the failure turns both into a retry, and nothing is drawn
## while nothing downloads.

const VERSION: String = "a1b2c3d"


static func _progress(state: String, share: float, pulse: float, total: int = 4 * 1048576) -> UpdateProgress:
	var progress: UpdateProgress = UpdateProgress.new()
	progress.state = state
	progress.share = share
	progress.pulse = pulse
	progress.total = total if share >= 0.0 else -1
	progress.downloaded = int(maxf(share, 0.0) * total) if share >= 0.0 else 3 * 1048576
	return progress


## The menu's update row as drawn: [label, words, the bar's fill, its pulse, its part names].
static func _menu_row(menu: DevMenu) -> Array:
	var model: DevMenuModel = menu.model
	for row: int in model.spec.entries.size():
		if str(model.spec.entries[row]["kind"]) != DevMenuSpec.KIND_UPDATE:
			continue
		var parts: Array[String] = DevMenu.row_parts(model, row, false)
		var drawing: DevMenuValueDrawing = DevMenuValueDrawing.new()
		var value: DevMenuValueUpdate = DevMenuValueUpdate.of(model)
		drawing.show_value(value)
		var names: Array[String] = []
		for child: Node in drawing.get_children():
			names.append(str(child.name))
		drawing.free()
		return [parts[0], parts[1], value.fill() if value != null else -1.0,
			value.pulse() if value != null else -1.0, names]
	return []


static func _both(progress: UpdateProgress) -> Array:
	var sign: UpdateSign = UpdateSign.new()
	sign.show_version(VERSION)
	sign.show_progress(progress)
	var menu: DevMenu = DevMenu.new()
	menu.set_update(VERSION, progress != null and progress.state in
		[UpdateProgress.STATE_ADVANCING, UpdateProgress.STATE_UNKNOWN_SIZE, UpdateProgress.STATE_STALLED], progress)
	var drawn: Array = [sign.progress_bar.visible, sign.progress_bar.shown_fill(), sign.progress_bar.shown_pulse(),
		sign.texts(), _menu_row(menu)]
	sign.free()
	menu.free()
	return drawn


func test_an_advancing_download_draws_the_same_share_and_line_in_both() -> String:
	var progress: UpdateProgress = _progress(UpdateProgress.STATE_ADVANCING, 0.5, -1.0)
	var drawn: Array = _both(progress)
	var row: Array = drawn[4]
	if not drawn[0] or absf(drawn[1] - 0.5) > 0.001 or drawn[2] != -1.0:
		return "the sign's bar: shown %s, fill %s, pulse %s" % [drawn[0], drawn[1], drawn[2]]
	if absf(row[2] - 0.5) > 0.001 or not (row[4] as Array).has("Fill") or (row[4] as Array).has("Pulse"):
		return "the menu's bar: fill %s, parts %s" % [row[2], row[4]]
	if not (drawn[3] as Array).has(progress.line()) or row[1] != progress.line():
		return "the line \"%s\" is not in both: sign %s, menu \"%s\"" % [progress.line(), drawn[3], row[1]]
	if not str(row[0]).begins_with("Cancel update to %s" % VERSION):
		return "a running download's entry reads \"%s\"" % row[0]
	return ""


func test_an_unknown_size_draws_the_same_sign_of_life_in_both() -> String:
	var progress: UpdateProgress = _progress(UpdateProgress.STATE_UNKNOWN_SIZE, -1.0, 0.4)
	var drawn: Array = _both(progress)
	var row: Array = drawn[4]
	if not drawn[0] or drawn[1] != 0.0 or absf(drawn[2] - 0.4) > 0.001:
		return "the sign's bar: shown %s, fill %s, pulse %s" % [drawn[0], drawn[1], drawn[2]]
	if absf(row[3] - 0.4) > 0.001 or not (row[4] as Array).has("Pulse"):
		return "the menu's bar: pulse %s, parts %s" % [row[3], row[4]]
	return "" if row[1] == "3.0 MB" and (drawn[3] as Array).has("3.0 MB") else "lines %s / %s" % [drawn[3], row[1]]


func test_a_stall_shows_its_line_in_both() -> String:
	var progress: UpdateProgress = _progress(UpdateProgress.STATE_STALLED, 0.25, -1.0)
	var drawn: Array = _both(progress)
	var stalled: String = "No data for 15 s, still trying"
	if not (drawn[3] as Array).has(stalled) or (drawn[4] as Array)[1] != stalled:
		return "stalled lines: sign %s, menu \"%s\"" % [drawn[3], (drawn[4] as Array)[1]]
	return "" if absf(drawn[1] - 0.25) < 0.001 else "a stall dropped the share: %s" % drawn[1]


func test_a_failure_offers_the_retry_in_both() -> String:
	var progress: UpdateProgress = _progress(UpdateProgress.STATE_FAILED, -1.0, -1.0)
	progress.outcome = "Download failed: HTTP 404"
	var drawn: Array = _both(progress)
	var texts: Array = drawn[3]
	var row: Array = drawn[4]
	if not texts.has("Retry: open the menu") or not texts.has(progress.outcome):
		return "the failed sign says %s" % [texts]
	if row[0] != "Retry update to %s" % VERSION or row[1] != progress.outcome:
		return "the failed entry reads \"%s\" / \"%s\"" % [row[0], row[1]]
	return ""


func test_nothing_downloading_draws_no_bar_in_either() -> String:
	for progress: UpdateProgress in [null, UpdateProgress.new()]:
		var drawn: Array = _both(progress)
		var row: Array = drawn[4]
		if drawn[0] or (drawn[3] as Array).size() != 2:
			return "the sign shows a bar or extra lines: %s" % [drawn[3]]
		if row[1] != "" or not (row[4] as Array).is_empty() or row[0] != "Update to %s" % VERSION:
			return "the entry draws %s" % [row]
	return ""


func test_the_sign_hides_its_bar_when_no_build_waits() -> String:
	var sign: UpdateSign = UpdateSign.new()
	sign.show_version("")
	sign.show_progress(_progress(UpdateProgress.STATE_ADVANCING, 0.5, -1.0))
	var shown: bool = sign.progress_bar.visible
	sign.free()
	return "" if not shown else "the bar showed with the sign hidden"
