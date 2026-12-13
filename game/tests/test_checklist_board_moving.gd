extends RefCounted

## Moving and pinning the board in the wiring (#2229, DEV-6, CMF-8, ARC-3,
## MP-2): grip held with the aim on the top bar drags the board and letting go
## leaves it there; grip on a button drags nothing; the board's pin button
## pins and unpins it; a closed and reopened board comes back where it was
## put; and none of it moves the rig or the session.

const Board := preload("res://tests/test_checklist_board_wiring.gd")
const Menu := preload("res://tests/test_dev_menu_wiring.gd")


static func grip(down: bool) -> Dictionary:
	var values: Dictionary = Menu.pad_values()
	values["right_grip"] = 1.0 if down else 0.0
	return values


## Scripts the aim from a hand below the head at the board's bar, shifted on the face by `shift`.
static func aim_at_bar(checklist: ChecklistWiring, shift: Vector2 = Vector2.ZERO) -> void:
	var board: ChecklistBoard = checklist.page.board
	var bar: Vector2 = board.spec.bar_centre(board.button_names.size()) + shift
	var target: Vector3 = checklist.page.transform * board.transform * Vector3(bar.x, bar.y, 0.0)
	var from: Vector3 = Vector3(0.05, -0.2, 0.1)
	AimHand.script_pose(checklist.page.get_parent(), AimHand.RIGHT,
		Transform3D.IDENTITY.translated(from).looking_at(target))


## Grips the bar, turns the aim `turn_deg` to the right about the hand, and lets go.
static func drag(checklist: ChecklistWiring, turn_deg: float) -> void:
	aim_at_bar(checklist)
	checklist.read(grip(false))
	checklist.read(grip(true))
	var rig: Node3D = checklist.page.get_parent() as Node3D
	var aim: Transform3D = (AimHand.pose_on(rig)["aim"] as Transform3D)
	var turned: Transform3D = Transform3D(Basis(Vector3.UP, deg_to_rad(-turn_deg)) * aim.basis, aim.origin)
	AimHand.script_pose(rig, AimHand.RIGHT, turned)
	checklist.read(grip(true))
	checklist.read(grip(false))


func test_grip_on_the_bar_drags_the_board_and_letting_go_leaves_it() -> String:
	var trio: Array = Board.wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var before: Transform3D = checklist.page.transform
	drag(checklist, 30.0)
	var after: Transform3D = checklist.page.transform
	checklist.read(Menu.pad_values())
	var problem: String = ""
	if after.origin.x < before.origin.x + 0.2:
		problem = "dragged right, the board went from %s to %s" % [before.origin, after.origin]
	elif not checklist.page.transform.is_equal_approx(after) or checklist.moving.place.dragging():
		problem = "let go, the board kept moving"
	elif after.basis.y.distance_to(Vector3.UP) > 0.0001:
		problem = "the dragged board leans: up %s" % after.basis.y
	elif (trio[2] as Node3D).transform != Transform3D.IDENTITY or not checklist.session.marks.is_empty():
		problem = "the drag moved the rig or marked a step"
	Board.done(trio)
	return problem


func test_grip_on_a_button_drags_nothing() -> String:
	var trio: Array = Board.wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var before: Transform3D = checklist.page.transform
	Board.aim_at(checklist, ChecklistPageModel.PASS)
	checklist.read(grip(false))
	checklist.read(grip(true))
	var problem: String = ""
	if checklist.moving.place.dragging() or not checklist.page.transform.is_equal_approx(before):
		problem = "grip on a button started a drag"
	Board.done(trio)
	return problem


func test_the_pin_button_pins_and_unpins_and_says_which() -> String:
	var trio: Array = Board.wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var words: String = checklist.board.button_text(ChecklistBoardModel.STAY)
	Board.press_on(checklist, ChecklistBoardModel.STAY)
	var pinned: bool = checklist.moving.place.pinned
	var pinned_words: String = checklist.page.text()
	Board.press_on(checklist, ChecklistBoardModel.STAY)
	var problem: String = ""
	if words != ChecklistBoardModel.STAY_WORDS or not pinned or not pinned_words.contains(ChecklistBoardModel.UNSTAY_WORDS):
		problem = "before \"%s\", pinned %s, showing unpin %s" % [words, pinned,
			pinned_words.contains(ChecklistBoardModel.UNSTAY_WORDS)]
	elif checklist.moving.place.pinned or not checklist.is_open():
		problem = "a second press left it pinned %s, open %s" % [checklist.moving.place.pinned, checklist.is_open()]
	Board.done(trio)
	return problem


func test_placement_and_pin_survive_closing_and_reopening() -> String:
	var trio: Array = Board.wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var opened_at: Transform3D = checklist.page.transform
	drag(checklist, -25.0)
	Board.press_on(checklist, ChecklistBoardModel.STAY)
	var placed: Transform3D = checklist.page.transform
	Board.press_on(checklist, ChecklistPageModel.CLOSE)
	checklist.open()
	checklist.read(Menu.pad_values())
	var problem: String = ""
	if placed.is_equal_approx(opened_at):
		problem = "the drag did not move the board"
	elif not checklist.page.transform.is_equal_approx(placed) or not checklist.moving.place.pinned:
		problem = "reopened at %s pinned %s, was placed at %s" % [checklist.page.transform.origin,
			checklist.moving.place.pinned, placed.origin]
	Board.done(trio)
	return problem


func test_an_unplaced_board_still_opens_in_front_of_the_head() -> String:
	var trio: Array = Board.wired(ChecklistFakeRecorder.new())
	var checklist: ChecklistWiring = trio[1]
	var problem: String = ""
	if checklist.moving.place.placed:
		problem = "opening placed the board"
	elif not checklist.page.transform.is_equal_approx(DevMenu.placement(DevMenu.DEFAULT_HEAD,
			checklist.page.board.spec.distance_m, Vector2.ZERO)):
		problem = "the board opened at %s" % checklist.page.transform.origin
	Board.done(trio)
	return problem
