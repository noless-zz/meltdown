extends RefCounted

## The dev menu's Remarks page (#2831, part 2 of #2802, DEV-7, ARC-3): the
## remarks newest first with time, place, clip or not and the count; one shown
## with its picture large and its clip played, or the reason there is no clip;
## Delete and Delete all each asking once more; Back to the menu. It writes no
## simulation state and never reads the remark chord.

const ROOT: String = "user://test_dev_menu_remarks"
const FRAME: float = 1.0 / 72.0


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


## A store with three remarks, a minute apart: the middle one kept no clip.
func _store() -> RemarkStore:
	_clear(ROOT)
	DirAccess.make_dir_recursive_absolute(ROOT)
	var store: RemarkStore = RemarkStore.new(ROOT)
	var places: Array[String] = ["mine", "base", "shaft"]
	for index: int in 3:
		var record: RemarkRecord = RemarkRecord.new()
		record.time = "2026-12-21T07:0%d:30Z" % index
		record.place = places[index]
		record.level = "level %d of 3" % (index + 1)
		var base: String = store.next_name(record.time)
		if index == 1:
			record.clip_note = "microphone not allowed"
		else:
			record.clip = base + RemarkStore.CLIP_EXTENSION
			var clip: AudioStreamWAV = AudioStreamWAV.new()
			clip.format = AudioStreamWAV.FORMAT_16_BITS
			clip.mix_rate = 16000
			var data: PackedByteArray = PackedByteArray()
			data.resize(3200)
			clip.data = data
			clip.save_to_wav(ROOT.path_join(record.clip))
		record.picture = base + RemarkStore.PICTURE_EXTENSION
		Image.create(32, 18, false, Image.FORMAT_RGB8).save_png(ROOT.path_join(record.picture))
		store.add(record)
	return store


func _model(store: RemarkStore) -> DevMenuRemarksModel:
	var model: DevMenuRemarksModel = DevMenuRemarksModel.new(DevMenuSpec.load_file())
	model.bias_minutes = 0
	model.open(store)
	return model


func _tap(model: DevMenuRemarksModel, action: String) -> String:
	var result: String = model.press({action: true})
	model.press({})
	return result


func _row_texts(model: DevMenuRemarksModel) -> Array[String]:
	var texts: Array[String] = []
	for row_id: int in model.rows():
		texts.append(model.row_text(row_id))
	return texts


func test_the_list_is_newest_first_with_time_place_clip_and_the_count() -> String:
	var model: DevMenuRemarksModel = _model(_store())
	var title: String = model.title()
	var rows: Array[String] = _row_texts(model)
	_clear(ROOT)
	if title != "Remarks (3)":
		return "the title is '%s'" % title
	var want: Array[String] = ["12-21 07:02:30 shaft clip", "12-21 07:01:30 base no clip",
		"12-21 07:00:30 mine clip", "Send by WhatsApp", "Send to phone", "Delete all", "Back"]
	if rows != want:
		return "the rows are %s" % [rows]
	for line: String in rows:
		if line.length() > DevMenuSpec.load_file().max_row_chars:
			return "'%s' is longer than a menu row" % line
	return ""


func test_an_empty_list_says_so_and_offers_only_back() -> String:
	_clear(ROOT)
	var model: DevMenuRemarksModel = _model(RemarkStore.new(ROOT))
	if model.title() != "No remarks yet" or _row_texts(model) != ["Back"]:
		return "an empty list shows '%s' %s" % [model.title(), _row_texts(model)]
	if _tap(model, DevMenuNames.CONFIRM) != DevMenuRemarksModel.LEAVE:
		return "Back did not leave the page"
	return ""


func test_a_remark_without_a_clip_says_why() -> String:
	var model: DevMenuRemarksModel = _model(_store())
	_tap(model, DevMenuNames.DOWN)
	var result: String = _tap(model, DevMenuNames.CONFIRM)
	var lines: Array[String] = model.detail_lines()
	var title: String = model.title()
	var rows: Array[String] = _row_texts(model)
	_clear(ROOT)
	if result != DevMenuRemarksModel.SHOW or title != "12-21 07:01:30":
		return "confirming the second row gave '%s' showing '%s'" % [result, title]
	if lines != ["base, level 2 of 3", "No clip: microphone not allowed"]:
		return "the remark's lines are %s" % [lines]
	if rows != ["Delete", "Back"]:
		return "the remark's rows are %s" % [rows]
	return ""


func test_delete_asks_once_more_and_moving_away_disarms_it() -> String:
	var store: RemarkStore = _store()
	var model: DevMenuRemarksModel = _model(store)
	_tap(model, DevMenuNames.CONFIRM)  # The newest remark.
	var gone: String = store.records[2].time
	if _tap(model, DevMenuNames.CONFIRM) != "" or store.records.size() != 3:
		return "the first press on Delete deleted"
	if model.row_text(model.row()) != "Press again to delete":
		return "the armed row reads '%s'" % model.row_text(model.row())
	_tap(model, DevMenuNames.DOWN)
	_tap(model, DevMenuNames.UP)
	if model.armed or _tap(model, DevMenuNames.CONFIRM) != "" or store.records.size() != 3:
		return "moving away did not disarm Delete"
	var result: String = _tap(model, DevMenuNames.CONFIRM)
	var times: Array[String] = []
	for record: RemarkRecord in store.records:
		times.append(record.time)
	var files: int = store.files_in_folder().size()
	var showing: int = model.showing
	_clear(ROOT)
	if result != DevMenuRemarksModel.DELETED or times.has(gone) or times.size() != 2:
		return "the second press gave '%s' and left %s" % [result, times]
	if files != 3 or showing != -1:
		return "after the delete %d files are left and the page shows %d" % [files, showing]
	return ""


func test_delete_all_asks_once_more_and_empties_the_list() -> String:
	var store: RemarkStore = _store()
	var model: DevMenuRemarksModel = _model(store)
	for step: int in 5:
		_tap(model, DevMenuNames.DOWN)
	if model.row() != DevMenuRemarksModel.ROW_DELETE_ALL:
		return "five downs reached row %d" % model.row()
	_tap(model, DevMenuNames.CONFIRM)
	var armed_count: int = store.records.size()
	var result: String = _tap(model, DevMenuNames.CONFIRM)
	var left: int = store.files_in_folder().size()
	_clear(ROOT)
	if armed_count != 3 or result != DevMenuRemarksModel.DELETED or not store.records.is_empty() or left != 0:
		return "delete all: %d after one press, '%s', %d listed and %d files after two" % [
			armed_count, result, store.records.size(), left]
	if model.title() != "No remarks yet" or _row_texts(model) != ["Back"]:
		return "after delete all the page shows '%s' %s" % [model.title(), _row_texts(model)]
	return ""


func test_the_page_shows_the_picture_large_and_plays_the_clip() -> String:
	var store: RemarkStore = _store()
	var page: DevMenuRemarksPage = DevMenuRemarksPage.new(DevMenuSpec.load_file())
	page.model.bias_minutes = 0
	page.store_of = func() -> RemarkStore: return store
	page.open()
	page.update({DevMenuNames.CONFIRM: true})
	var picture: String = page.picture_path
	var clip: String = page.clip_path
	var once: bool = page.clip() != null and page.clip().loop_mode == AudioStreamWAV.LOOP_DISABLED
	var shown: MeshInstance3D = page.get_node(DevMenuRemarksPage.PICTURE_NAME) as MeshInstance3D
	var large: bool = shown.visible and (shown.mesh as QuadMesh).size.x >= 0.3
	page.update({})
	page.update({DevMenuNames.DOWN: true})
	page.update({})
	page.update({DevMenuNames.CONFIRM: true})  # Back to the list.
	var hidden: bool = not shown.visible and page.clip_path == ""
	page.update({})
	var left: bool = page.update({DevMenuNames.DOWN: true}) or page.update({}) \
		or page.update({DevMenuNames.DOWN: true}) or page.update({}) \
		or page.update({DevMenuNames.DOWN: true}) or page.update({}) \
		or page.update({DevMenuNames.DOWN: true}) or page.update({}) \
		or page.update({DevMenuNames.DOWN: true}) or page.update({}) \
		or page.update({DevMenuNames.DOWN: true}) or page.update({})  # Past both ways to send (#2833, #2904).
	var leaves: bool = page.update({DevMenuNames.CONFIRM: true})
	var gone: bool = not page.visible
	page.free()
	_clear(ROOT)
	if picture != ROOT.path_join(store.records[2].picture) or not large:
		return "the newest remark's picture was not shown large: '%s'" % picture
	if clip != ROOT.path_join(store.records[2].clip) or not once:
		return "the newest remark's clip was not played: '%s'" % clip
	if not hidden:
		return "back on the list the picture or clip stayed"
	if left or not leaves or not gone:
		return "Back on the list did not leave the page"
	return ""


func test_the_menu_entry_opens_the_page_in_place_of_the_rows_and_back_returns() -> String:
	var store: RemarkStore = _store()
	var menu: DevMenu = DevMenu.new(DevMenuSpec.load_file(), [])
	menu.remarks.store_of = func() -> RemarkStore: return store
	menu.open("")
	var model: DevMenuModel = menu.model
	var walked: bool = DevMenuWalk.select(model, DevMenuSpec.KIND_REMARKS, func(action: String) -> void:
		menu.update({action: true})
		menu.update({}))
	var result: String = menu.update({DevMenuNames.CONFIRM: true})
	var page_open: bool = menu.remarks.visible
	var rows_hidden: bool = menu.texts().is_empty() and not menu.plate().visible
	var page_lines: Array[String] = menu.remarks.texts()
	menu.update({})
	for step: int in 6:  # Three remarks, WhatsApp, Send to phone, Delete all, to Back.
		menu.update({DevMenuNames.DOWN: true})
		menu.update({})
	var back: String = menu.update({DevMenuNames.CONFIRM: true})
	var page_closed: bool = not menu.remarks.visible and menu.visible
	var lines: Array[String] = menu.texts()
	var again: String = menu.update({DevMenuNames.CONFIRM: true})  # Still held: not a new press.
	menu.update({})
	var reopened: String = menu.update({DevMenuNames.CONFIRM: true})
	var still: bool = menu.remarks.visible
	menu.close()
	var closed: bool = not menu.remarks.visible
	menu.free()
	_clear(ROOT)
	if not walked or result != DevMenuModel.REMARKS:
		return "the Remarks entry confirmed '%s'" % result
	if not page_open or not rows_hidden or page_lines.is_empty() or page_lines[0] != "Remarks (3)":
		return "the page did not take the rows' place: %s" % [page_lines]
	if back != "" or not page_closed or not lines.has("> Remarks"):
		return "Back left the menu showing %s (result '%s')" % [lines, back]
	if again != "" or reopened != DevMenuModel.REMARKS or not still:
		return "after Back the entry gave '%s' then '%s'" % [again, reopened]
	if not closed:
		return "closing the menu left the page open"
	return ""


func test_the_page_writes_no_simulation_state_and_reads_no_chord() -> String:
	for path: String in ["res://xr/dev_menu_remarks_model.gd", "res://xr/dev_menu_remarks_page.gd"]:
		var source: String = FileAccess.get_file_as_string(path)
		for word: String in ["Sim.", "Simulation", "LocalSession", "ShipState", "session", "stick_click",
				"RemarkHold", "Input.", "HTTP", "StreamPeer"]:
			if source.contains(word):
				return "%s uses %s" % [path.get_file(), word]
	# The page reads only the menu's actions; the chord's clicks press none of them.
	var values: Dictionary = ControllerSampler.idle_values()
	var buttons: Dictionary = (values.get("buttons", {}) as Dictionary).duplicate()
	for button: String in RemarkRules.new().chord:
		buttons[button] = true
	values["buttons"] = buttons
	var held: Dictionary = DevMenuInput.actions(values, AimHand.RIGHT)
	for action: String in held:
		if bool(held[action]):
			return "the remark chord presses the page's %s" % action
	return ""
