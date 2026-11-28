extends RefCounted

## The dev menu's highlight follows pointing (#1550, CRW-2, RUN-1, PLT-5,
## ARC-3, MP-2): the row `DevMenuPoint` picks for the aiming hand's scripted
## pose becomes the highlighted row, with the move sound, and the select press
## acts on it; the thumbstick keeps stepping and the last one used wins;
## pointing at no row leaves the highlight alone; left-handed, the left hand
## points; and pointing changes the highlight and nothing else.

const Menu := preload("res://tests/test_dev_menu_wiring.gd")
const RIG_SCENE: String = "res://xr/xr_rig.tscn"
## The head the menu is placed for, and where each hand rests below it.
const HEAD: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.6, 0.0))
const RIGHT_HAND: Vector3 = Vector3(0.2, 1.3, -0.3)
const LEFT_HAND: Vector3 = Vector3(-0.2, 1.3, -0.3)
const A: String = "right_button_lower"


## An aim pose at `origin` looking at `target`.
static func _aim_at(origin: Vector3, target: Vector3) -> Transform3D:
	var along: Vector3 = (target - origin).normalized()
	var up: Vector3 = Vector3.UP if absf(along.dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Transform3D(Basis.looking_at(along, up), origin)


## A plain rig with the open menu under it, placed in front of `HEAD`.
static func _rig_with_menu() -> Node3D:
	var rig: Node3D = Node3D.new()
	var menu: DevMenu = DevMenu.new(DevMenuSpec.load_file(), ["res://data/levels/g2_level.json"])
	rig.add_child(menu)
	menu.place(HEAD)
	menu.open(PanelCorner.DEFAULT_CORNER, "")
	return rig


static func _menu(rig: Node) -> DevMenu:
	return rig.get_node(DevMenu.NODE_NAME) as DevMenu


## A point on shown line `index`, `x` across the menu, in the rig's space.
static func _on_line(menu: DevMenu, index: int, x: float = 0.0) -> Vector3:
	return menu.transform * Vector3(x, menu.shown_rows()[index].position.y, 0.0)


## Scripts `hand` to point at shown line `index` of the rig's menu.
static func _point(rig: Node, index: int, hand: String = AimHand.RIGHT) -> void:
	var from: Vector3 = LEFT_HAND if hand == AimHand.LEFT else RIGHT_HAND
	AimHand.script_pose(rig, hand, _aim_at(from, _on_line(_menu(rig), index)))


## Scripts `hand` to point past the plate's side, at no row.
static func _point_off(rig: Node, hand: String = AimHand.RIGHT) -> void:
	var from: Vector3 = LEFT_HAND if hand == AimHand.LEFT else RIGHT_HAND
	AimHand.script_pose(rig, hand, _aim_at(from, _on_line(_menu(rig), 0, 3.0)))


## One press of `action` on the menu: a frame down, a frame up.
static func _tap(menu: DevMenu, action: String) -> String:
	var result: String = menu.update({action: true})
	menu.update({})
	return result


func test_the_pointed_row_becomes_the_highlighted_row() -> String:
	var rig: Node3D = _rig_with_menu()
	var menu: DevMenu = _menu(rig)
	var rows: Array[int] = menu.model.rows.visible_rows()
	var problem: String = "the open menu shows fewer than three rows" if rows.size() < 3 else ""
	# From the last line up, so the first pick already differs from the opening highlight.
	for step: int in rows.size():
		if problem != "":
			break
		var index: int = rows.size() - 1 - step
		_point(rig, index)
		menu.update({})
		if menu.model.selected != rows[index]:
			problem = "pointing at line %d highlighted row %d, not %d" % [index, menu.model.selected, rows[index]]
		elif not menu.texts()[index].begins_with("> "):
			problem = "line %d is pointed at but not drawn highlighted: %s" % [index, menu.texts()]
		elif menu.pointing.moves != step + 1:
			problem = "%d picks counted %d moves" % [step + 1, menu.pointing.moves]
	rig.free()
	return problem


func test_pointing_at_no_row_leaves_the_highlight_where_it_is() -> String:
	var rig: Node3D = _rig_with_menu()
	var menu: DevMenu = _menu(rig)
	var rows: Array[int] = menu.model.rows.visible_rows()
	_point(rig, 2)
	menu.update({})
	var problem: String = ""
	_point_off(rig)
	menu.update({})
	if menu.model.selected != rows[2]:
		problem = "pointing off the menu moved the highlight to row %d" % menu.model.selected
	AimHand.clear_scripted(rig)  # The hand is not tracked.
	menu.update({})
	if problem == "" and menu.model.selected != rows[2]:
		problem = "an untracked hand moved the highlight to row %d" % menu.model.selected
	if problem == "" and menu.pointing.moves != 1:
		problem = "pointing at no row counted as a move: %d" % menu.pointing.moves
	rig.free()
	return problem


func test_the_stick_keeps_stepping_and_the_last_one_used_wins() -> String:
	var rig: Node3D = _rig_with_menu()
	var menu: DevMenu = _menu(rig)
	var rows: Array[int] = menu.model.rows.visible_rows()
	_point(rig, 1)
	menu.update({})
	var problem: String = ""
	# The hand stays on line 1 while the stick steps down twice.
	_tap(menu, DevMenuModel.DOWN)
	_tap(menu, DevMenuModel.DOWN)
	for frame: int in 10:
		menu.update({})
	if menu.model.selected != rows[3]:
		problem = "two stick steps from line 1 with the hand still left row %d highlighted, not %d" % [menu.model.selected, rows[3]]
	# The hand moves to another row and takes the highlight back.
	_point(rig, 0)
	menu.update({})
	if problem == "" and menu.model.selected != rows[0]:
		problem = "the hand moved to line 0 after the stick but row %d stayed highlighted" % menu.model.selected
	# Off the menu and back onto the row the stick left: pointing was used last.
	_tap(menu, DevMenuModel.DOWN)
	_point_off(rig)
	menu.update({})
	_point(rig, 0)
	menu.update({})
	if problem == "" and menu.model.selected != rows[0]:
		problem = "the hand came back onto line 0 but row %d stayed highlighted" % menu.model.selected
	rig.free()
	return problem


func test_the_select_press_acts_on_the_pointed_row() -> String:
	var rig: Node3D = _rig_with_menu()
	var menu: DevMenu = _menu(rig)
	var rows: Array[int] = menu.model.rows.visible_rows()
	var close_line: int = -1
	var section_line: int = -1
	for index: int in rows.size():
		if rows[index] >= 0 and str(menu.model.spec.entries[rows[index]]["kind"]) == DevMenuSpec.KIND_CLOSE:
			close_line = index
		elif DevMenuRows.section_of(rows[index]) != -1 and index > 0:
			section_line = index
	if close_line == -1 or section_line == -1:
		rig.free()
		return "the top list shows no Close row and second section to point at: %s" % [rows]
	var problem: String = ""
	# Pointing and the press arrive in the same frame: the press is the pointed row's.
	_point(rig, section_line)
	menu.update({DevMenuModel.CONFIRM: true})
	menu.update({})
	if menu.model.rows.section != DevMenuRows.section_of(rows[section_line]):
		problem = "confirm while pointing at section line %d opened section %d" % [section_line, menu.model.rows.section]
	# The list changed under a still hand: the highlight is the row under the dot.
	var inside: Array[int] = menu.model.rows.visible_rows()
	var under: Variant = DevMenuPoint.row_at(menu, AimHand.pose_on(rig)["aim"] as Transform3D)
	if problem == "" and under != null and menu.model.selected != int(under):
		problem = "in the section the dot is on row %s but row %d is highlighted" % [under, menu.model.selected]
	_point(rig, 0)
	if problem == "" and (inside[0] != DevMenuRows.BACK or _tap(menu, DevMenuModel.CONFIRM) != ""
			or menu.model.rows.section != DevMenuRows.TOP):
		problem = "confirm while pointing at the Back row did not return to the top list"
	_point(rig, close_line)
	var result: String = _tap(menu, DevMenuModel.CONFIRM)
	if problem == "" and result != DevMenuModel.CLOSE:
		problem = "confirm while pointing at Close returned '%s'" % result
	rig.free()
	return problem


func test_left_handed_the_left_hand_points_and_the_right_does_not() -> String:
	var rig: Node = (load(RIG_SCENE) as PackedScene).instantiate()
	rig.call("build")
	var mapping: ThumbstickMapping = ThumbstickMapping.new()
	mapping.left_handed = true
	rig.set("mapping", mapping)
	var menu: DevMenu = DevMenu.new()
	rig.add_child(menu)
	menu.place(HEAD)
	menu.open(PanelCorner.DEFAULT_CORNER, "", "", true)
	var rows: Array[int] = menu.model.rows.visible_rows()
	var opened_on: int = menu.model.selected
	var problem: String = ""
	_point_off(rig, AimHand.LEFT)
	_point(rig, 2, AimHand.RIGHT)
	menu.update({})
	if menu.model.selected != opened_on:
		problem = "left-handed, the right hand moved the highlight to row %d" % menu.model.selected
	_point(rig, 1, AimHand.LEFT)
	menu.update({})
	if problem == "" and menu.model.selected != rows[1]:
		problem = "left-handed, the left hand on line 1 highlighted row %d, not %d" % [menu.model.selected, rows[1]]
	# Right-handed again, the same poses pick the right hand's row.
	mapping.left_handed = false
	menu.update({})
	if problem == "" and menu.model.selected != rows[2]:
		problem = "right-handed, the right hand on line 2 highlighted row %d, not %d" % [menu.model.selected, rows[2]]
	rig.free()
	return problem


func test_through_the_wiring_pointing_sounds_the_move_and_a_confirms_it() -> String:
	var rig: Node3D = Node3D.new()
	var level_start: LevelStart = LevelStart.new()
	var wiring: DevMenuWiring = DevMenuWiring.new()
	wiring.corner_store = PanelCorner.new(Menu.scratch("pointing_panel.json"))
	var levels: Array[String] = ["res://data/levels/g2_level.json"]
	wiring.attach(rig, null, level_start, func() -> void: pass, null, null,
		DevMenu.new(DevMenuSpec.load_file(), levels))
	Menu.tap(wiring, 1.0)
	var menu: DevMenu = wiring.menu
	var rows: Array[int] = menu.model.rows.visible_rows()
	var problem: String = "" if wiring.is_open() and rows.size() > 2 else "the tap opened no menu of three rows"
	if problem == "":
		_point(rig, 2)
		wiring.read(Menu.pad_values(), 2.0)
		wiring.read(Menu.pad_values(), 2.0 + Menu.FRAME)  # The hand rests: no second sound.
		if menu.model.selected != rows[2]:
			problem = "through the wiring, pointing at line 2 highlighted row %d" % menu.model.selected
		elif wiring.sounds.requested != (["open", "point"] as Array[String]):
			problem = "pointing at another row requested %s, expected open then point" % [wiring.sounds.requested]
	if problem == "":
		_point(rig, rows.size() - 1)  # The top list ends with Close.
		wiring.read(Menu.pad_values(), 3.0)
		Menu.press(wiring, Menu.pad_values({A: true}), 4.0)
		if wiring.is_open():
			problem = "A while pointing at the last row, Close, left the menu open on row %d" % menu.model.selected
	rig.free()
	return problem


func test_pointing_changes_the_highlight_and_nothing_else() -> String:
	var rig: Node3D = _rig_with_menu()
	var menu: DevMenu = _menu(rig)
	var model: DevMenuModel = menu.model
	var before: Array = [model.rows.section, model.rows.first, model.corner(), model.scheme(), model.hands(),
		model.pitch(), model.comfort_number(), model.break_on, model.levels.choice()]
	var plain: Array[String] = []
	for row: int in model.rows.visible_rows():
		plain.append(DevMenu.row_text(model, row, false))
	for index: int in menu.shown_rows().size():
		_point(rig, index)
		menu.update({})
	var after: Array = [model.rows.section, model.rows.first, model.corner(), model.scheme(), model.hands(),
		model.pitch(), model.comfort_number(), model.break_on, model.levels.choice()]
	var plain_after: Array[String] = []
	for row: int in model.rows.visible_rows():
		plain_after.append(DevMenu.row_text(model, row, false))
	var problem: String = ""
	if before != after or plain != plain_after:
		problem = "pointing changed more than the highlight: %s -> %s" % [before, after]
	rig.free()
	return problem
