class_name ChecklistPage
extends Node3D

## The in-headset test checklist's page (#1325, DEV-6), drawn as the dev menu
## is (unshaded, no depth test, just under the fade quad), and handed what it
## shows by `ChecklistWiring`, so it knows nothing of the checklist file or the
## simulation (MP-2, ARC-3).
##
## Open, it shows the board (`ChecklistBoard`, #2228: rows, the step in large
## words and buttons to point at) in front of the head where it opened, like
## the dev menu (`DevMenu.placement`), at the board file's distance. Pinned,
## it shrinks to one line, the next step, up and to the left of the view, and stays there in the cockpit while
## the pilot flies. It appears and goes without a fade and moves no view
## (CMF-8), so it works the same at every comfort preset.
##
## Once the pilot has placed or pinned the board (#2229, `ChecklistBoardPlace`)
## it opens where he put it (`show_board_at`) and follows a drag (`place`).

const NODE_NAME: String = "ChecklistPage"
const LABEL_NAME: String = "Text"
const PINNED_DISTANCE_M: float = 0.9
## Up and left of the view centre, clear of the dev menu where it opens.
const PINNED_OFFSET_M: Vector2 = Vector2(-0.3, 0.24)
const PINNED_PIXEL_SIZE: float = 0.0005
const PINNED_WIDTH_PX: float = 700.0
const FONT: int = 56
const TEXT_COLOR: Color = DevMenu.TEXT_COLOR
const PINNED_COLOR: Color = DevMenu.SELECTED_COLOR

var label: Label3D = null
## The open page's board (#2228); the label alone shows the pinned line.
var board: ChecklistBoard = null
## Whether the page shows as one pinned line rather than the whole step.
var pinned: bool = false


func _init() -> void:
	name = NODE_NAME
	label = Label3D.new()
	label.name = LABEL_NAME
	label.font_size = FONT
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = DevMenu.RENDER_PRIORITY
	label.layers = DevMenu.LAYERS  # Drawn at the home base too (#1450).
	add_child(label)
	board = ChecklistBoard.new()
	add_child(board)
	visible = false


## Shows the board drawing `view` (`ChecklistBoardModel.view`) in front of
## `head` (a pose in the parent's space).
func show_board(view: Dictionary, head: Transform3D) -> void:
	show_board_at(view, DevMenu.placement(head, board.spec.distance_m, Vector2.ZERO))


## Shows the board drawing `view` at `pose` (in the parent's space).
func show_board_at(view: Dictionary, pose: Transform3D) -> void:
	pinned = false
	transform = pose
	label.visible = false
	board.visible = true
	board.draw(view)
	visible = true


## Redraws the open board with `view` where it is.
func refresh(view: Dictionary) -> void:
	board.draw(view)


## The board button `aim` (a pose in the parent's space) points at, or "".
func button_at(aim: Transform3D) -> String:
	if not visible or pinned:
		return ""
	return board.button_at(transform.affine_inverse() * aim)  # The board hangs at the page's origin.


## Where `aim` (a pose in the parent's space) meets the face of the board
## button it points at, in the parent's space, or null when it points at none
## (#2260): the aim ray ends there, so ray and highlight agree.
func button_point(aim: Transform3D) -> Variant:
	if button_at(aim) == "":
		return null
	return transform * (board.face_hit(transform.affine_inverse() * aim)["point"] as Vector3)


## Moves the open board to `pose` (in the parent's space), as a drag does.
func place(pose: Transform3D) -> void:
	transform = pose


## Where `aim` (a pose in the parent's space) meets the open board's top bar,
## in the parent's space, or null when it does not.
func bar_point(aim: Transform3D) -> Variant:
	if not visible or pinned:
		return null
	var local: Transform3D = transform.affine_inverse() * aim
	if not board.on_bar(local):
		return null
	return transform * (board.face_hit(local)["point"] as Vector3)


## Shows only `line`, small, up and to the left of `head`'s view.
func show_pinned(line: String, head: Transform3D) -> void:
	pinned = true
	transform = DevMenu.placement(head, PINNED_DISTANCE_M, PINNED_OFFSET_M)
	board.visible = false
	label.visible = true
	label.pixel_size = PINNED_PIXEL_SIZE
	label.width = PINNED_WIDTH_PX
	label.modulate = PINNED_COLOR
	_set_text(line)
	visible = true


func hide_page() -> void:
	pinned = false
	visible = false


## What the page shows: the pinned line, or every word on the board.
func text() -> String:
	return board.text() if board.visible else label.text


func _set_text(words: String) -> void:
	if label.text != words:
		label.text = words  # Label3D rebuilds its glyphs on every assignment.
