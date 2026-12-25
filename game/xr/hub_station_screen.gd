class_name HubStationScreen
extends Node3D

## One station's screen in the home base room (#1299, #1359, CRW-2): a dark
## face with light words on it, only the station's title while it is not in
## use, or the title, a window of its rows with the selected one marked, and a
## refused press's reason while it is in use. A frame goes round it while it
## is the one the pilot would choose and while it is in use, so the choice is
## marked by a shape and not only by colour. Hung on the room's `Screen` mesh,
## on its face towards the pilot, so it tilts and hides with the room.
##
## The station in use comes towards the eye and grows (`focus_scale`,
## `focus_forward_m`) over `focus_seconds`, so its rows read at the size the
## look file asks for; leaving it sends it back. Only this node moves, never
## the camera (CMF-8). Looks are `HubScreenLook`'s and `HubPanelLook`'s; making
## and measuring the words is `HubScreenWords`'s (#1992).

const NODE_NAME: String = "Words"
## Just in front of the screen box's face (`HubRoomParts.SCREEN_SIZE_M.z` / 2).
const FACE_M: float = 0.017
## The words sit this far in front of the face, the frame half as far.
const TEXT_LIFT_M: float = 0.002
## Lines made up front: five rows and a note; more are made if a window asks.
const LINES_MADE: int = 6
## Words keep this far inside the face's edge.
const MARGIN_M: float = 0.012

var _look: Dictionary
var _screen: Dictionary
var _layers: int
var _title: Label3D
## The opening line under the title (`show_heading`, #2530).
var _heading: Label3D
var _rows: Array[Label3D] = []
var _reason: Label3D
var _frame: Node3D
var _back: Node3D
var _rest: Vector3 = Vector3(0.0, 0.0, FACE_M)
var _towards_eye: Vector3 = Vector3.BACK
## 0 at rest, 1 fully forward; `_focus_target` is where it is heading.
var _focus: float = 0.0
var _focus_target: float = 0.0
var _free_standing: bool = false  # `stand_free`.
## Each row line shown: {"row": index into the rows last given, "y": its first line's middle}.
var _shown: Array[Dictionary] = []
## No row goes below this, so a drawing under the rows keeps its part of the face (#1367).
var text_floor_m: float = -INF
## Where the rows and the reason stand across the face, left and right edges
## in metres: the whole face inside its margins, or a station template's
## picture side (`keep_rows_to`, #1669).
var _row_span: Vector2 = Vector2.ZERO


func _init(look: Dictionary, layers: int, screen: Dictionary = HubScreenLook.load_file()) -> void:
	name = NODE_NAME
	_look = look
	_screen = screen
	_layers = layers
	_row_span = _face_span()
	position = _rest
	add_child(HubScreenFace.face(face_size(), screen["screen_color"], layers))
	_back = HubScreenFace.back(screen["screen_color"], layers)  # Closes the face's inset once forward (#1713).
	add_child(_back)
	_frame = HubScreenFace.frame(screen["frame_color"], float(screen["frame_width_m"]), TEXT_LIFT_M * 0.5, layers)
	add_child(_frame)
	_title = _label("Title", int(screen["title_font_size"]), layers)
	_heading = _label("Heading", int(screen["row_font_size"]), layers)
	_make_lines(LINES_MADE)
	_reason = _wrapping(_label("Reason", int(screen["row_font_size"]), layers))
	_reason.modulate = screen["reason_color"]


## Has the screen stand free with no console (#3039: the Fitting Bay's card): it
## then shows only while it is the one the pilot would choose or the one in use.
func stand_free(p_free: bool) -> void:
	_free_standing = p_free
	visible = not p_free


## Where the eye is in the parent's space, so the station in use comes straight at it.
func set_eye(eye_in_parent: Vector3) -> void:
	var to_eye: Vector3 = eye_in_parent - _rest
	if to_eye.length() > 0.001:
		_towards_eye = to_eye.normalized()


## The station not in use: its title alone, framed when `highlighted`.
func show_title(title: String, highlighted: bool) -> void:
	visible = highlighted or not _free_standing
	HubScreenWords.put(_title, (_look["mark_text"] + title) if highlighted else title,
		_screen["selected_color"] if highlighted else _screen["title_color"])
	_title.font_size = int(_screen["title_font_size"])
	_title.position = Vector3(0.0, 0.0, TEXT_LIFT_M)
	_heading.visible = false
	for row: Label3D in _rows:
		row.visible = false
	_reason.visible = false
	_shown.clear()
	_frame.visible = highlighted
	_focus_target = 0.0


## The station in use: `title`, the hub text's window of `rows` (#1300) with
## row `selected` (-1 for none) marked, `note` on the line under it when it is
## not "", and `reason` when it is not "". A line too wide for the face wraps
## onto a second line rather than run off it; if the lines then overflow the
## face, the ones furthest from the selected row are left off (#1359: fewer
## rows, not smaller words), so the selected row and its note always show.
func show_rows(title: String, rows: Array[String], selected: int, note: String, reason: String) -> void:
	visible = true
	HubScreenWords.put(_title, title, _screen["title_color"])
	_title.font_size = int(_screen["open_title_font_size"])
	_title.position = Vector3(0.0, float(_screen["title_y_m"]), TEXT_LIFT_M)
	_heading.visible = false
	_reason.text = reason
	_reason.visible = reason != ""
	var bottom: float = maxf(-face_size().y * 0.5 + MARGIN_M, text_floor_m)
	if _reason.visible:
		bottom += _height(_reason) + float(_screen["row_step_m"]) - _line_m()
	var texts: Array[String] = []
	var colors: Array[Color] = []
	var origin: Array[int] = []  # Each text's row, -1 for the note.
	var keep: int = -1  # The last line that must show: the selected row or its note.
	for i: int in rows.size():
		var chosen: bool = i == selected
		texts.append((_look["mark_text"] + rows[i]) if chosen else rows[i])
		colors.append(_screen["selected_color"] if chosen else _screen["text_color"])
		origin.append(i)
		if chosen:
			keep = texts.size() - 1
			if note != "":
				texts.append(note)
				origin.append(-1)
				colors.append(_screen["text_color"])
				keep += 1
	_make_lines(texts.size())
	var start: int = 0
	while keep > start and HubScreenWords.fits(_screen, _rows[0], texts, start, keep + 1, bottom) <= keep - start:
		start += 1  # Wrapped lines above push the selected one off the face.
	var count: int = HubScreenWords.fits(_screen, _rows[0], texts, start, texts.size(), bottom)
	var top: float = HubScreenWords.first_top(_screen)
	_shown.clear()
	for i: int in _rows.size():
		var index: int = start + i
		_rows[i].visible = i < count
		if not _rows[i].visible:
			continue
		HubScreenWords.put(_rows[i], texts[index], colors[index])
		_rows[i].position = Vector3(_row_middle(), top, TEXT_LIFT_M)
		if origin[index] >= 0:
			_shown.append({"row": origin[index], "y": top - _line_m() * 0.5})
		top -= _height(_rows[i]) + float(_screen["row_step_m"]) - _line_m()
	_reason.position = Vector3(_row_middle(), top, TEXT_LIFT_M)
	_frame.visible = true
	_focus_target = 1.0


## Shows `text` on the open title's line, to the right of the title, at the
## rows' size, for a station whose picture hides its rows but whose opening
## line must still be read (#2530: the Crew Quarters' "Rescued 37, 4 roles,
## boosts"). The title keeps naming the station, and the picture under the
## title's line keeps all its room. The two share one baseline, centred
## together across the face. `show_rows` and `show_title` take it away again.
func show_heading(text: String) -> void:
	HubScreenWords.put(_heading, text, _screen["text_color"])
	var font: Font = HubScreenWords.font()
	var px: float = float(_screen["pixel_size"])
	var title_w: float = width_m(_title.text, _title.font_size)
	var gap: float = HubScreenWords.line_m(_screen)
	var whole: float = title_w + gap + width_m(text, _heading.font_size)
	var y: float = float(_screen["title_y_m"])
	_title.position.x = -whole * 0.5 + title_w * 0.5
	var title_base: float = font.get_descent(_title.font_size) - font.get_ascent(_title.font_size)
	var line_base: float = font.get_descent(_heading.font_size) - font.get_ascent(_heading.font_size)
	_heading.position = Vector3(whole * 0.5 - width_m(text, _heading.font_size) * 0.5,
		y + (title_base - line_base) * 0.5 * px, TEXT_LIFT_M)


## How wide `text` is on the face at `font_size`, metres.
func width_m(text: String, font_size: int) -> float:
	return HubScreenWords.font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x \
		* float(_screen["pixel_size"])


## Rows and the reason from now on wrap between `left` and `right` (metres
## across the face, inside its margins), centred there: a list on the station
## template keeps to its picture side, clear of the card (#1669).
func keep_rows_to(left: float, right: float) -> void:
	var face: Vector2 = _face_span()
	var span: Vector2 = Vector2(maxf(left, face.x), minf(right, face.y))
	if span == _row_span:
		return
	_row_span = span
	for label: Label3D in _rows + [_reason]:
		_wrapping(label)


## Rows from now on use the whole face again.
func keep_rows_to_face() -> void:
	var face: Vector2 = _face_span()
	keep_rows_to(face.x, face.y)


## The rows' left and right edges on the face, metres.
func row_span() -> Vector2:
	return _row_span


## From one row's top to the next's, metres on the face.
func row_step_m() -> float:
	return float(_screen["row_step_m"])


## The whole face's span inside its margins.
func _face_span() -> Vector2:
	var half: float = face_size().x * 0.5 - MARGIN_M
	return Vector2(-half, half)


## No rows, for a picture that says them (#1556); a refusal takes the title's line.
func quiet_rows() -> void:
	show_rows(_title.text, [], -1, "", _reason.text)
	_title.visible = not _reason.visible
	_reason.position = _title.position


## Moves the screen `seconds` on towards where it is heading.
func advance(seconds: float) -> void:
	if _focus == _focus_target:
		return
	_focus = move_toward(_focus, _focus_target, seconds / float(_screen["focus_seconds"]))
	_back.visible = _focus > 0.0
	var eased: float = smoothstep(0.0, 1.0, _focus)
	position = _rest + _towards_eye * float(_screen["focus_forward_m"]) * eased
	scale = Vector3.ONE * lerpf(1.0, float(_screen["focus_scale"]), eased)


## Where each row line sits on the face, top first: {"row", "y"} (notes left out).
func shown_rows() -> Array[Dictionary]:
	return _shown.duplicate()


## 0 at rest to 1 fully forward.
func focus() -> float:
	return _focus


func framed() -> bool:
	return _frame.visible


## The shown lines, top first.
func texts() -> Array[String]:
	var shown: Array[String] = []
	var labels: Array[Label3D] = [_title, _heading]
	labels.append_array(_rows)
	labels.append(_reason)
	for label: Label3D in labels:
		if label.visible:
			shown.append(label.text)
	return shown


## The face's size: the screen box's front, less the inset on each side.
func face_size() -> Vector2:
	var box: Vector3 = HubRoomParts.SCREEN_SIZE_M
	var inset: float = float(_screen["face_inset_m"]) * 2.0
	return Vector2(box.x - inset, box.y - inset)


func _make_lines(count: int) -> void:
	while _rows.size() < count:
		_rows.append(_wrapping(_label("Row%d" % _rows.size(), int(_screen["row_font_size"]), _layers)))


## One line of a row's font, in metres.
func _line_m() -> float:
	return HubScreenWords.line_m(_screen)


func _height(label: Label3D) -> float:
	return HubScreenWords.lines(label.text, label) * _line_m()


func _row_middle() -> float:
	return (_row_span.x + _row_span.y) * 0.5


## A row label that wraps at the rows' width and hangs from its top.
func _wrapping(label: Label3D) -> Label3D:
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.width = (_row_span.y - _row_span.x) / float(_screen["pixel_size"])
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	return label


func _label(label_name: String, font_size: int, layers: int) -> Label3D:
	var label: Label3D = HubScreenWords.label(label_name, font_size, layers, _screen)
	add_child(label)
	return label
