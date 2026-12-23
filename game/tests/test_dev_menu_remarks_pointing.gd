extends RefCounted

## The Remarks page follows the aiming hand like the dev menu's other lists
## (#2871, part of #2802, DEV-7, PLT-5, CRW-2, ARC-3): the row `DevMenuPoint`
## picks for the hand's scripted pose becomes the page's highlighted row, the aim
## ray ends on it and the select press acts on it (play, delete once, delete
## twice); a stick step takes the highlight back; left-handed, the left hand
## points; and a list longer than the page keeps the highlight in view.

const Remarks := preload("res://tests/test_dev_menu_remarks.gd")
const Pointing := preload("res://tests/test_dev_menu_pointing.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
const EPSILON: float = 0.0005

var _made: RefCounted = Remarks.new()


## `rig` with a menu under it whose Remarks page is open on `store`.
static func _open_on(rig: Node, store: RemarkStore) -> DevMenu:
	var menu: DevMenu = DevMenu.new(DevMenuSpec.load_file(), [])
	rig.add_child(menu)
	menu.remarks.store_of = func() -> RemarkStore: return store
	menu.place(Pointing.HEAD)
	menu.open("")
	DevMenuWalk.select(menu.model, DevMenuSpec.KIND_REMARKS, func(action: String) -> void:
		_tap(menu, action))
	_tap(menu, DevMenuNames.CONFIRM)
	return menu


static func _tap(menu: DevMenu, action: String) -> void:
	menu.update({action: true})
	menu.update({})


## A point on the page's shown row `line`, `x` from the words' left end, in the rig's space.
static func _on_line(menu: DevMenu, line: int, x: float = 0.05) -> Vector3:
	return menu.transform * Vector3(DevMenuRemarksPage.TEXT_X_M + x, menu.remarks.row_heights()[line], 0.0)


static func _aim(menu: DevMenu, line: int, hand: String = AimHand.RIGHT, x: float = 0.05) -> Transform3D:
	var from: Vector3 = Pointing.LEFT_HAND if hand == AimHand.LEFT else Pointing.RIGHT_HAND
	return Pointing._aim_at(from, _on_line(menu, line, x))


static func _point(menu: DevMenu, line: int, hand: String = AimHand.RIGHT) -> void:
	AimHand.script_pose(menu.get_parent(), hand, _aim(menu, line, hand))


func _done(rig: Node) -> void:
	rig.free()
	_made.call("_clear", Remarks.ROOT)


func test_each_pointed_row_is_highlighted_and_the_ray_ends_on_it() -> String:
	var rig: Node3D = Node3D.new()
	var store: RemarkStore = _made.call("_store")
	store.delete_one(0)  # Two remarks and the four rows under them all fit on the page.
	var menu: DevMenu = _open_on(rig, store)
	var model: DevMenuRemarksModel = menu.remarks.model
	var targets: AimTargets = AimTargets.new()
	var rows: Array[int] = model.rows()
	var problem: String = "" if menu.remarks.visible and rows.size() == 6 else "the page shows rows %s" % [rows]
	for step: int in rows.size():
		if problem != "":
			break
		var line: int = rows.size() - 1 - step
		_point(menu, line)
		var moves: int = menu.pointing.moves
		menu.update({})
		var hit: Variant = targets.find(rig, _aim(menu, line))["hit"]
		if DevMenuPoint.line_at(menu, _aim(menu, line)) != line:
			problem = "aiming at row %d picks line %d" % [line, DevMenuPoint.line_at(menu, _aim(menu, line))]
		elif model.row() != rows[line] or menu.pointing.moves != moves + 1:
			problem = "pointing at line %d highlighted row %d in %d moves" % [line, model.row(), menu.pointing.moves - moves]
		elif not menu.remarks.texts()[line + 1].begins_with("> "):
			problem = "line %d is not drawn highlighted: %s" % [line, menu.remarks.texts()]
		elif not hit is Vector3 or (hit as Vector3).distance_to(_on_line(menu, line)) > EPSILON:
			problem = "the ray ends at %s, not on line %d" % [hit, line]
		elif DevMenuPoint.row_at(menu, _aim(menu, line)) != null:
			problem = "the page's line %d was taken for a row of the menu" % line
	_done(rig)
	return problem


func test_select_acts_on_the_pointed_row_play_delete_once_delete_twice() -> String:
	var rig: Node3D = Node3D.new()
	var store: RemarkStore = _made.call("_store")
	var menu: DevMenu = _open_on(rig, store)
	var page: DevMenuRemarksPage = menu.remarks
	var oldest: String = store.records[0].time
	var problem: String = ""
	# The pose and the press arrive in one frame: the oldest remark, on the third line.
	_point(menu, 2)
	_tap(menu, DevMenuNames.CONFIRM)
	if page.model.showing != 0 or page.clip_path != Remarks.ROOT.path_join(store.records[0].clip):
		problem = "select on the third line showed remark %d and played '%s'" % [page.model.showing, page.clip_path]
	# The picture beside the words is no row.
	if problem == "" and DevMenuPoint.line_at(menu, _aim(menu, 0, AimHand.RIGHT,
			page.rows_span.y - DevMenuRemarksPage.TEXT_X_M + 0.1)) != DevMenuPoint.NONE:
		problem = "pointing at the picture picked a row"
	_point(menu, 1)
	menu.update({})
	if problem == "" and page.model.row() != DevMenuRemarksModel.ROW_BACK:
		problem = "pointing at Back highlighted row %d" % page.model.row()
	_point(menu, 0)
	_tap(menu, DevMenuNames.CONFIRM)
	if problem == "" and (not page.model.armed or store.records.size() != 3):
		problem = "one press on the pointed Delete: armed %s, %d remarks" % [page.model.armed, store.records.size()]
	# Onto Back and away again: the armed delete is dropped, as by a stick step.
	_point(menu, 1)
	menu.update({})
	if problem == "" and page.model.armed:
		problem = "pointing at another row left Delete armed"
	_point(menu, 0)
	_tap(menu, DevMenuNames.CONFIRM)
	_tap(menu, DevMenuNames.CONFIRM)
	if problem == "" and (store.records.size() != 2 or store.records[0].time == oldest or page.model.showing != -1):
		problem = "two presses on the pointed Delete left %d remarks" % store.records.size()
	# Delete all, then the Back row, both pointed at.
	if problem == "":
		_point(menu, page.model.rows().find(DevMenuRemarksModel.ROW_DELETE_ALL))
		_tap(menu, DevMenuNames.CONFIRM)
		var once: int = store.records.size()
		_tap(menu, DevMenuNames.CONFIRM)
		if once != 2 or not store.records.is_empty():
			problem = "Delete all pointed at: %d after one press, %d after two" % [once, store.records.size()]
	if problem == "":
		_point(menu, 0)
		_tap(menu, DevMenuNames.CONFIRM)
		if page.visible or not menu.visible:
			problem = "select on the pointed Back did not return to the menu"
	_done(rig)
	return problem


func test_a_stick_step_takes_the_highlight_back_and_keeps_it() -> String:
	var rig: Node3D = Node3D.new()
	var menu: DevMenu = _open_on(rig, _made.call("_store"))
	var model: DevMenuRemarksModel = menu.remarks.model
	_point(menu, 1)
	menu.update({})
	_tap(menu, DevMenuNames.DOWN)
	_tap(menu, DevMenuNames.DOWN)
	for frame: int in 10:
		menu.update({})
	var problem: String = ""
	if model.selected != 3:
		problem = "two steps down from line 1 with the hand still left line %d highlighted" % model.selected
	_point(menu, 0)
	menu.update({})
	if problem == "" and model.selected != 0:
		problem = "the hand moved to line 0 but line %d stayed highlighted" % model.selected
	AimHand.clear_scripted(rig)  # The hand is not tracked.
	menu.update({})
	if problem == "" and model.selected != 0:
		problem = "an untracked hand moved the highlight to line %d" % model.selected
	_done(rig)
	return problem


func test_left_handed_the_left_hand_points_on_the_page() -> String:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	rig.set("mapping", mapping)
	var menu: DevMenu = _open_on(rig, _made.call("_store"))
	var model: DevMenuRemarksModel = menu.remarks.model
	var problem: String = ""
	_point(menu, 2, AimHand.RIGHT)
	menu.update({})
	if model.selected != 0:
		problem = "left-handed, the right hand moved the highlight to line %d" % model.selected
	_point(menu, 1, AimHand.LEFT)
	menu.update({})
	if problem == "" and model.selected != 1:
		problem = "left-handed, the left hand on line 1 left line %d highlighted" % model.selected
	_done(rig)
	return problem


func test_a_list_longer_than_the_page_scrolls_with_the_highlight_in_view() -> String:
	var rig: Node3D = Node3D.new()
	var store: RemarkStore = _made.call("_store")
	for index: int in 5:
		var record: RemarkRecord = RemarkRecord.new()
		record.time = "2026-12-21T08:0%d:30Z" % index
		record.place = "mine"
		store.add(record)
	var menu: DevMenu = _open_on(rig, store)
	var page: DevMenuRemarksPage = menu.remarks
	var last: int = page.model.rows().size() - 1
	var problem: String = "" if page.row_heights().size() <= last else "every row fits: nothing scrolls"
	_point(menu, 0)  # A still hand must not hold the list back.
	menu.update({})
	for step: int in last:
		_tap(menu, DevMenuNames.DOWN)
		var lit: int = page.texts().filter(func(line: String) -> bool: return line.begins_with("> ")).size()
		if problem == "" and (page.model.selected != step + 1 or lit != 1):
			problem = "after %d steps row %d is highlighted and %d lines are lit" % [step + 1, page.model.selected, lit]
	# Scrolled to the end, a line is the row drawn on it, not the list's own.
	var line: int = page.row_heights().size() - 2
	_point(menu, line)
	menu.update({})
	if problem == "" and page.model.row() != DevMenuRemarksModel.ROW_DELETE_ALL:
		problem = "on the scrolled list the line above Back is row %d" % page.model.row()
	_done(rig)
	return problem
