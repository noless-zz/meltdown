extends RefCounted

## The dev menu's sounds while its Remarks page stands in its place (#2905,
## AUD-1, DEV-7, CRW-2, ARC-3), through the real `DevMenuWiring.read`: a step,
## opening a remark, arming a delete, Back and pointing each request their own
## sound, once; only a press that can change nothing is refused.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const Remarks := preload("res://tests/test_dev_menu_remarks.gd")
const Page := preload("res://tests/test_dev_menu_remarks_pointing.gd")
const Pointing := preload("res://tests/test_dev_menu_pointing.gd")
const UP: String = DevMenuModel.UP
const DOWN: String = DevMenuModel.DOWN
const RIGHT: String = DevMenuModel.RIGHT
const A: String = DevMenuModel.CONFIRM
## The clock's step from one press to the next, longer than every sound's gap.
const GAP: float = 1.0
const PACKAGES: String = "user://test_menu_sounds_remarks_packages"

var _made: RefCounted = Remarks.new()
var _rig: Node3D
var _wiring: DevMenuWiring
var _store: RemarkStore
var _now: float = 1.0


## The menu open on its Remarks row, with nothing heard yet; `store` has three remarks unless given.
func _open_menu(store: RemarkStore = null) -> void:
	_store = store if store != null else _made.call("_store") as RemarkStore
	_rig = Node3D.new()
	var camera: Node3D = Node3D.new()
	camera.name = "Camera"
	camera.transform = Pointing.HEAD
	_rig.add_child(camera)
	_wiring = DevMenuWiring.new()
	_wiring.remarks_of = func() -> RemarkStore: return _store
	_wiring.attach(_rig, null, LevelStart.new(), func() -> void: pass, null, null,
		DevMenu.new(DevMenuSpec.load_file(), []))
	Menu.tap(_wiring, 1.0)
	_now = DevMenuWalk.select_wired(_wiring, DevMenuSpec.KIND_REMARKS, 2.0) + GAP
	_wiring.sounds.requested.clear()


func _open_page(store: RemarkStore = null) -> void:
	_open_menu(store)
	_press(A)
	_wiring.sounds.requested.clear()


func _close() -> void:
	_rig.free()
	_made.call("_clear", Remarks.ROOT)


## What one press of `action` requested: the frame it goes down, the frame it comes up.
func _press(action: String) -> Array[String]:
	var from: int = _wiring.sounds.requested.size()
	DevMenuWalk.press_wired(_wiring, action, _now)
	_now += GAP
	return _wiring.sounds.requested.slice(from)


## What `frames` frames with nothing pressed requested.
func _rest(frames: int = 3) -> Array[String]:
	var from: int = _wiring.sounds.requested.size()
	for frame: int in frames:
		_wiring.read(Menu.pad_values(), _now)
		_now += GAP
	return _wiring.sounds.requested.slice(from)


func _point(line: int) -> void:
	Page._point(_wiring.menu, line)


## Presses each step's action in turn: `steps` holds [action, the one sound expected].
func _walk(steps: Array[Array]) -> String:
	for index: int in steps.size():
		var heard: Array[String] = _press(str(steps[index][0]))
		if heard != [steps[index][1]]:
			return "press %d (%s) requested %s, not %s; the page: %s" % [index + 1, steps[index][0], heard,
				steps[index][1], _wiring.menu.remarks.texts()]
	return ""


func _model() -> DevMenuRemarksModel:
	return _wiring.menu.remarks.model


func test_opening_the_page_and_leaving_it_play_one_sound_each() -> String:
	_open_menu()
	var problem: String = _walk([[A, "confirm"]])
	if problem == "" and not _wiring.menu.remarks.visible:
		problem = "the page did not open"
	if problem == "":
		problem = _walk([[DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [A, "back"]])
	if problem == "" and (_wiring.menu.remarks.visible or not _wiring.is_open()):
		problem = "Back did not return to the menu"
	if problem == "" and not _rest().is_empty():
		problem = "the menu made a sound of its own after the page"
	if problem == "":  # The menu's own rows sound as before.
		problem = _walk([[RIGHT, "refused"], [UP, "point"]])
	_close()
	return problem


func test_a_remark_opens_with_confirm_and_goes_back_with_back() -> String:
	_open_page()
	var problem: String = _walk([[DOWN, "point"], [A, "confirm"]])
	if problem == "" and _model().showing < 0:
		problem = "no remark is shown"
	if problem == "":
		problem = _walk([[DOWN, "point"], [A, "back"]])
	if problem == "" and _model().showing >= 0:
		problem = "the remark is still shown"
	_close()
	return problem


func test_a_delete_asks_and_deletes_with_confirm() -> String:
	_open_page()
	# A remark, Delete twice: the page goes back to its list, which is no Back.
	var problem: String = _walk([[A, "confirm"], [A, "confirm"], [A, "confirm"]])
	if problem == "" and _store.records.size() != 2:
		problem = "%d remarks after deleting one of three" % _store.records.size()
	# Down past the two left and both ways to send, onto Delete all.
	if problem == "":
		problem = _walk([[DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [DOWN, "point"], [A, "confirm"], [A, "confirm"]])
	if problem == "" and not _store.records.is_empty():
		problem = "%d remarks after Delete all" % _store.records.size()
	_close()
	return problem


func test_a_delete_that_fails_is_refused() -> String:
	_open_page()
	_store.remover = func(_path: String) -> void: pass  # Every file stays.
	var problem: String = _walk([[A, "confirm"], [A, "confirm"], [A, "refused"]])
	if problem == "" and (_store.records.size() != 3 or _model().error == ""):
		problem = "the delete left %d remarks: '%s'" % [_store.records.size(), _model().error]
	if problem == "":  # The next press is judged by itself again.
		problem = _walk([[A, "confirm"], [DOWN, "point"], [A, "back"]])
	_close()
	return problem


func test_a_press_that_changes_nothing_is_refused() -> String:
	_open_page()
	var problem: String = _walk([[UP, "refused"], [RIGHT, "refused"]])
	_model().selected = _model().rows().size() - 1
	if problem == "":
		problem = _walk([[DOWN, "refused"]])
	_close()
	if problem != "":
		return problem
	_open_page(RemarkStore.new(Remarks.ROOT))  # No remarks: Back is the only row.
	problem = _walk([[DOWN, "refused"], [A, "back"]])
	_close()
	return problem


func test_sending_starts_with_confirm_and_stops_with_back() -> String:
	_open_page()
	_model().selected = _model().rows().find(DevMenuRemarksModel.ROW_SEND)
	var problem: String = _walk([[A, "confirm"]])
	if problem == "" and not _model().sending:
		problem = "the page is not sending"
	if problem == "" and not _rest().is_empty():
		problem = "the sending lines made a sound"
	if problem == "":
		problem = _walk([[DOWN, "refused"], [A, "back"]])
	_wiring.menu.remarks.send.stop()
	_close()
	return problem


func test_handing_over_sounds_as_confirm_each_time_and_a_refusal_as_refused() -> String:
	_open_page()
	var android: AcceptanceShareStandIn = AcceptanceShareStandIn.new()
	_model().share.share.android = android
	_wiring.menu.remarks.send.package = RemarkPackage.new(PACKAGES)
	_model().selected = _model().rows().find(DevMenuRemarksModel.ROW_SHARE)
	var problem: String = _walk([[A, "confirm"], [A, "confirm"]])
	android.takes = false
	if problem == "":
		problem = _walk([[A, "refused"], [A, "refused"], [DOWN, "point"]])
	_close()
	_made.call("_clear", PACKAGES)
	return problem


func test_pointing_plays_point_once_and_never_a_second_sound() -> String:
	_open_page()
	var problem: String = ""
	for line: int in [2, 4, 0]:
		_point(line)
		var heard: Array[String] = _rest()
		if problem == "" and (heard != ["point"] or _model().selected != line):
			problem = "pointing at line %d requested %s and highlighted line %d" % [line, heard, _model().selected]
	# The hand moves and presses in one frame: the press is what sounds.
	_point(1)
	if problem == "":
		problem = _walk([[A, "confirm"]])
	if problem == "" and _model().showing != 1:
		problem = "the pointed remark is not shown, but %d" % _model().showing
	_close()
	return problem


func test_a_remark_arriving_while_the_page_is_open_is_silent() -> String:
	_open_page()
	var record: RemarkRecord = RemarkRecord.new()
	record.time = "2026-12-21T09:00:00Z"
	record.place = "mine"
	_store.add(record)
	var heard: Array[String] = _rest()
	_close()
	return "" if heard.is_empty() else "a new remark on the list requested %s" % [heard]
