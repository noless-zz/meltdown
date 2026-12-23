extends RefCounted

## The Remarks page's WhatsApp row (#2904, part 4 of #2888, DEV-7, PLT-5,
## ARC-3): there with at least one remark, above "Send to phone"; a press packs
## once and hands over exactly that package, and the page says so without saying
## it was sent, or says why not; nothing else on the page changes and no remark is
## lost. `AcceptanceShareStandIn` stands where Android is.

const Remarks := preload("res://tests/test_dev_menu_remarks.gd")
const Page := preload("res://tests/test_dev_menu_remarks_pointing.gd")
const PACKAGES: String = "user://test_dev_menu_remarks_share"
const ROW: String = "Send by WhatsApp"
const HANDED: String = "> Handed to WhatsApp"
const REFUSED: String = "> No app took the remarks"

var _made: RefCounted = Remarks.new()
var _store: RemarkStore
var _page: DevMenuRemarksPage
var _android: AcceptanceShareStandIn


## An open page on three remarks with the WhatsApp row highlighted.
func _open() -> void:
	_store = _made.call("_store")
	_page = DevMenuRemarksPage.new(DevMenuSpec.load_file())
	_page.store_of = func() -> RemarkStore: return _store
	_android = _ready_to_share(_page)
	_page.open()
	_to_row()


static func _ready_to_share(page: DevMenuRemarksPage) -> AcceptanceShareStandIn:
	var android: AcceptanceShareStandIn = AcceptanceShareStandIn.new()
	page.model.share.share.android = android
	page.send.package = RemarkPackage.new(PACKAGES)
	return android


func _to_row() -> void:
	_page.model.selected = _page.model.rows().find(DevMenuRemarksModel.ROW_SHARE)


func _done() -> void:
	_page.close()
	_page.free()
	_clear()


func _clear() -> void:
	_made.call("_clear", Remarks.ROOT)
	_made.call("_clear", PACKAGES)


func _tap(action: String) -> void:
	_page.update({action: true})
	_page.update({})


func test_the_row_is_above_send_to_phone_and_only_with_a_remark() -> String:
	_open()
	var rows: Array[int] = _page.model.rows()
	var text: String = _page.model.row_text(DevMenuRemarksModel.ROW_SHARE)
	_store.delete_all()
	var empty: Array[int] = _page.model.rows()
	_done()
	if rows.find(DevMenuRemarksModel.ROW_SHARE) != 3 or rows.find(DevMenuRemarksModel.ROW_SEND) != 4 or text != ROW:
		return "the rows are %s, the row reads '%s'" % [rows, text]
	return "" if empty == [DevMenuRemarksModel.ROW_BACK] else "without a remark the rows are %s" % [empty]


func test_a_press_packs_once_hands_over_that_package_and_says_so() -> String:
	_open()
	var before: String = FileAccess.get_file_as_string(_store.list_path())
	_page.update({DevMenuNames.CONFIRM: true})
	for frame: int in 30:  # Held, then let go: one press.
		_page.update({DevMenuNames.CONFIRM: true} if frame < 15 else {})
	var texts: Array[String] = _page.texts()
	var package: String = _page.send.package.path
	var on_disk: PackedStringArray = DirAccess.get_files_at(PACKAGES)
	var same: bool = FileAccess.get_file_as_bytes(package) == _android.bytes and not _android.bytes.is_empty()
	var packed: int = _page.send.package.packed.size()
	var files: int = _store.files_in_folder().size()
	var after: String = FileAccess.get_file_as_string(_store.list_path())
	_done()
	if _android.prepared != PackedStringArray([ProjectSettings.globalize_path(package)]) \
			or _android.asked != PackedStringArray(["com.whatsapp"]):
		return "one press handed over %s to %s" % [_android.prepared, _android.asked]
	if on_disk.size() != 1 or not same or packed != files + 1:
		return "on disk %s, the same file %s, %d files packed of %d" % [on_disk, same, packed, files + 1]
	if texts.size() != 7 or texts[0] != "Remarks (3)" or texts[4] != HANDED or texts[5] != "Send to phone":
		return "after the hand-over the page shows %s" % [texts]
	return "" if after == before and files == 5 else "the remarks changed: %d files" % files


func test_no_app_to_take_it_says_why_and_send_to_phone_is_still_there() -> String:
	_open()
	_android.takes = false
	var heights: Array[float] = _page.row_heights()
	_tap(DevMenuNames.CONFIRM)
	var texts: Array[String] = _page.texts()
	var moved: bool = _page.row_heights() != heights
	_tap(DevMenuNames.DOWN)
	_tap(DevMenuNames.CONFIRM)
	var sending: bool = _page.model.sending
	_tap(DevMenuNames.CONFIRM)  # Back.
	var later: Array[String] = _page.texts()
	_done()
	if _android.asked != PackedStringArray(["com.whatsapp", "Share remarks"]):
		return "asked %s" % [_android.asked]
	if texts.slice(1, 3) != ["Not shared: WhatsApp: no such app; the share", "sheet: no such app"] \
			or not texts.has(REFUSED) or not texts.has("Send to phone"):
		return "refused, the page shows %s" % [texts]
	if moved:
		return "the lines under the title moved the rows under a still hand"
	if not sending or later[1].contains("Not shared"):
		return "Send to phone after it: sending %s, then %s" % [sending, later]
	return ""


func test_off_android_the_row_says_so_and_nothing_is_packed() -> String:
	_open()
	_page.model.share.share.android = null
	_tap(DevMenuNames.CONFIRM)
	var texts: Array[String] = _page.texts()
	var packed: bool = DirAccess.dir_exists_absolute(PACKAGES)
	var rows: int = _page.model.rows().size()
	_done()
	if not texts.has("> WhatsApp: headset only") or packed or rows != 7 or _store.records.size() != 3:
		return "off Android the page shows %s, packed %s" % [texts, packed]
	return ""


func test_a_package_that_cannot_be_made_is_said_and_no_app_is_asked() -> String:
	_open()
	DirAccess.remove_absolute(_store.list_path())
	_tap(DevMenuNames.CONFIRM)
	var texts: Array[String] = _page.texts()
	_done()
	if not _android.asked.is_empty() or not texts.has("> The remarks were not packed") or texts[1] != RemarkPackage.NO_REMARKS:
		return "asked %s, the page shows %s" % [_android.asked, texts]
	return ""


func test_the_words_last_until_the_remarks_change_or_another_page_opens() -> String:
	var problem: String = ""
	for change: String in ["another row", "a remark", "a delete", "a remark opened", "the page opened again"]:
		_open()
		_tap(DevMenuNames.CONFIRM)
		match change:
			"another row":
				_tap(DevMenuNames.DOWN)
			"a remark":
				var record: RemarkRecord = RemarkRecord.new()
				record.time = "2026-12-21T09:00:00Z"
				_store.add(record)
			"a delete":
				_store.delete_one(0)
			"a remark opened":
				_page.model.selected = 0
				_tap(DevMenuNames.CONFIRM)
			"the page opened again":
				_page.close()
				_page.open()
		_page.update({})
		var words: String = _page.model.row_text(DevMenuRemarksModel.ROW_SHARE)
		var want: String = "Handed to WhatsApp" if change == "another row" else ROW
		_done()
		if problem == "" and words != want:
			problem = "after %s the row reads '%s'" % [change, words]
	return problem


func test_the_pointing_hand_presses_the_row_and_stays_on_it() -> String:
	var rig: Node3D = Node3D.new()
	var store: RemarkStore = _made.call("_store")
	var menu: DevMenu = Page._open_on(rig, store)
	var android: AcceptanceShareStandIn = _ready_to_share(menu.remarks)
	android.takes = false  # The page then has two more lines.
	Page._point(menu, 3)
	Page._tap(menu, DevMenuNames.CONFIRM)
	for frame: int in 5:
		menu.update({})
	var row: int = menu.remarks.model.row()
	rig.free()
	_clear()
	if android.prepared.size() != 1 or row != DevMenuRemarksModel.ROW_SHARE:
		return "pointed at and pressed: %d packages, then row %d is highlighted" % [android.prepared.size(), row]
	return ""


func test_every_word_fits_the_page() -> String:
	var spec: DevMenuSpec = DevMenuSpec.load_file()
	var rules: RemarkShareRules = RemarkShareRules.new()
	var texts: Array[String] = [spec.remarks_share_text, spec.remarks_share_refused_text,
		spec.remarks_share_unpacked_text, spec.remarks_share_off_text,
		spec.remarks_shared_text.replace("{app}", rules.text("sheet_name"))]
	for app: Dictionary in rules.apps():
		texts.append(spec.remarks_shared_text.replace("{app}", app["name"]))
	for text: String in texts:
		if text.length() > spec.max_row_chars or text.to_lower().contains("sent"):
			return "'%s' is too long for a row, or says it was sent" % text
	var java: String = "Not shared: WhatsApp: startActivity threw android.content.ActivityNotFoundException: No Activity found to handle Intent"
	if DevMenuRemarksShare.wrapped(java) != ["Not shared: WhatsApp: startActivity threw", "android.content.ActivityNotFoundException..."]:
		return "a long reason reads %s" % [DevMenuRemarksShare.wrapped(java)]
	for text: String in ["x".repeat(100), "a %s b" % "x".repeat(100), java]:
		var lines: Array[String] = DevMenuRemarksShare.wrapped(text)
		if lines.size() > DevMenuRemarksShare.NOTE_LINES or lines.any(func(line: String) -> bool:
				return line.length() > DevMenuRemarksShare.NOTE_CHARS or line == ""):
			return "'%s' is broken into %s" % [text, lines]
	return ""


func test_the_row_touches_no_simulation_and_uploads_nothing() -> String:
	var source: String = FileAccess.get_file_as_string("res://xr/dev_menu_remarks_share.gd")
	for word: String in ["Sim.", "Simulation", "LocalSession", "ShipState", "session", "HTTP", "StreamPeer", "OS.shell"]:
		if source.contains(word):
			return "dev_menu_remarks_share.gd uses %s" % word
	return ""
