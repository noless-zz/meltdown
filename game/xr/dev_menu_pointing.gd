class_name DevMenuPointing
extends RefCounted

## Moves the open dev menu's highlight to the row the aiming hand points at
## (#1550, CRW-2, RUN-1, PLT-5): the row is `DevMenuPoint`'s pick for
## `AimHand`'s pose, the same pick the aim ray ends on (#1519), so the ray's
## dot and the highlight agree and the select press acts on the pointed row.
## The hand is the left one in left-handed mode.
##
## The thumbstick keeps stepping the highlight, and the last one used wins:
## pointing takes the highlight when the hand moves onto another row, and
## keeps it while the list changes under a still hand (a section opening);
## an up or down step takes it back, and the highlight then stays where the
## stick put it until the hand moves to another row. Pointing at no row
## leaves the highlight where it is. The Remarks page follows the hand by the
## same rules while it stands in the rows' place (#2871).
##
## Menu state only: it reads the hand's pose and the menu's nodes and writes
## the menu's highlight. It reads no comfort setting and never touches the
## simulation (ARC-3, MP-2).

## How often pointing has moved the highlight; the menu's sounds play the
## move sound when it grows (`MenuSoundTable.event`).
var moves: int = 0

## The shown line pointed at last frame, or `DevMenuPoint.NONE`.
var _line: int = DevMenuPoint.NONE
## Whether pointing moved the highlight last, not the stick.
var _leads: bool = false


## Forgets the hand, as the menu opens: the row it points at then counts as moved onto.
func reset() -> void:
	_line = DevMenuPoint.NONE
	_leads = false


## One frame: `held` is the frame's named actions (`DevMenuModel.ACTIONS`).
## True when the highlight moved to the pointed row.
func follow(menu: DevMenu, held: Dictionary = {}) -> bool:
	if bool(held.get(DevMenuModel.UP, false)) or bool(held.get(DevMenuModel.DOWN, false)):
		_leads = false
	var line: int = pointed_line(menu)
	if line != DevMenuPoint.NONE and line != _line:
		_leads = true
	_line = line
	var rows: Array[int] = menu.model.rows.visible_rows()
	if not _leads or line == DevMenuPoint.NONE:
		return false
	if menu.remarks.visible:
		if not menu.remarks.model.point_at(line):
			return false
		moves += 1
		return true
	if line >= rows.size():
		return false
	if rows[line] == menu.model.selected:
		return false
	menu.model.selected = rows[line]
	menu.model.return_armed = false  # As a stick step does: another row cancels the confirm step.
	moves += 1
	return true


## The shown line the aiming hand of the menu's rig points at, or
## `DevMenuPoint.NONE`: untracked, no rig, or pointing at no row.
static func pointed_line(menu: DevMenu) -> int:
	var held: Dictionary = AimHand.pose_on(menu.get_parent())
	if not bool(held["tracked"]):
		return DevMenuPoint.NONE
	return DevMenuPoint.line_at(menu, held["aim"] as Transform3D)
