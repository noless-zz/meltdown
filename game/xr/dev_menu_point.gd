class_name DevMenuPoint
extends RefCounted

## Which row of the open dev menu an aim pose points at (#1519, CRW-2, RUN-1,
## PLT-5): the row whose band the aim ray crosses on the menu's face, within
## the plate's width. This is the menu's one pick, so the aim ray (`AimTargets`)
## and the menu's highlight, once pointing moves it, agree on the row.
##
## The menu faces the head, so its face is the plane z = 0 in its own space,
## and a row is a band `DevMenu.LINE_PITCH` tall centred on its line. Rows
## touch, so pointing between two lines picks the nearer one; off the plate's
## sides, above or below the rows, or from behind the menu, it picks none.
##
## While the Remarks page stands in the rows' place, the lines are that page's
## rows (#2871), so the ray and its highlight agree too. A remark's picture
## beside the words is no row: pointing at it picks none.
##
## It only reads the menu's nodes; it writes nothing and reads no comfort
## setting (ARC-3, MP-2).

const NONE: int = -1


## The shown line (0 at the top) that `aim` (in the menu's parent's space)
## points at, or `NONE`.
static func line_at(menu: DevMenu, aim: Transform3D) -> int:
	var on_face: Variant = face_point(menu, aim)
	if not on_face is Vector3:
		return NONE
	var at: Vector3 = on_face as Vector3
	if menu.remarks.visible:
		return _line_in(at, menu.remarks.rows_span, menu.remarks.row_heights())
	var plate: MeshInstance3D = menu.get_node_or_null(DevMenu.PLATE_NAME) as MeshInstance3D
	if plate == null or not plate.visible:
		return NONE
	var half_width: float = plate.scale.x * 0.5
	var heights: Array[float] = []
	for row: DevMenuRow in menu.shown_rows():
		heights.append(row.position.y)
	return _line_in(at, Vector2(plate.position.x - half_width, plate.position.x + half_width), heights)


## The line whose band holds `at`, a point on the menu's face: the rows are
## centred on `heights` and reach across `span` (left, right).
static func _line_in(at: Vector3, span: Vector2, heights: Array[float]) -> int:
	if at.x < span.x or at.x > span.y:
		return NONE
	for index: int in heights.size():
		if absf(at.y - heights[index]) <= DevMenu.LINE_PITCH * 0.5:
			return index
	return NONE


## The menu row (`DevMenuRows`: an entry's index, a section row or `BACK`)
## that `aim` points at, or null for none. `BACK` is -1, so none is null.
## None while the Remarks page shows: its rows are not the menu's.
static func row_at(menu: DevMenu, aim: Transform3D) -> Variant:
	var line: int = line_at(menu, aim)
	var rows: Array[int] = menu.model.rows.visible_rows()
	if line == NONE or line >= rows.size() or menu.remarks.visible:
		return null
	return rows[line]


## Where `aim`'s ray meets the picked row, in the menu's parent's space, or
## null when it picks no row.
static func hit(menu: DevMenu, aim: Transform3D) -> Variant:
	if line_at(menu, aim) == NONE:
		return null
	return menu.transform * (face_point(menu, aim) as Vector3)


## Where `aim`'s ray (in the menu's parent's space) crosses the menu's face,
## in the menu's space; null when the menu is hidden, the ray runs along the
## face or the face is behind the aim.
static func face_point(menu: DevMenu, aim: Transform3D) -> Variant:
	if menu == null or not menu.visible:
		return null
	var to_menu: Transform3D = menu.transform.affine_inverse()
	var origin: Vector3 = to_menu * aim.origin
	var direction: Vector3 = to_menu.basis * -aim.basis.z
	if absf(direction.z) < 0.000001:
		return null
	var along: float = -origin.z / direction.z
	if along <= 0.0:
		return null
	return origin + direction * along
