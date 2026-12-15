class_name ChecklistBoard
extends Node3D

## The test checklist's board (#2228, DEV-6, DEV-7): a flat panel in front of
## the head with the part's steps as rows, each with its mark as a box (open
## is an empty dim box, pass green, fail red, TBD amber) and a small square
## when it has a spoken note, the shown step's row lit; the step in large
## words below; and the buttons along the bottom, the highlighted one lit and
## a disabled one dimmed with its reason under its words. Sizes come from
## `ChecklistBoardSpec` (ARC-4).
##
## It is handed plain words by `ChecklistWiring` (`ChecklistBoardModel.view`),
## so it knows nothing of the checklist file or the simulation (MP-2, ARC-3).
## It draws as the dev menu does (unshaded, no depth test, the base too) and
## moves no view (CMF-8). `button_at` is its one pick for the aim, as
## `DevMenuPoint` is the menu's.
##
## Along its top runs the bar the pilot grips to move it (#2229, `on_bar`);
## where it goes is `ChecklistBoardPlace`'s.

const NODE_NAME: String = "ChecklistBoard"
const PLATE_NAME: String = "Plate"
const TEXT_NAME: String = "Text"
const ROW_PREFIX: String = "Row"
const BUTTON_PREFIX: String = "Button"
const BAR_NAME: String = "Bar"
## The bar's words: what the grip does there.
const BAR_WORDS: String = "Hold grip here to move the board"
## The most buttons a step shows: the board's seven, its remark, its action,
## pin and close, the switch to another gate's checklist (#2389) and the board's pin.
const MAX_BUTTONS: int = 13
const OPEN: String = "open"
const STATE_COLORS: Dictionary = {
	"open": Color(0.36, 0.4, 0.45),
	"pass": Color(0.3, 0.75, 0.4),
	"fail": Color(0.9, 0.3, 0.28),
	"tbd": Color(0.95, 0.72, 0.25),
}
const NOTE_COLOR: Color = Color(0.45, 0.8, 0.95)
const ROW_LIT_COLOR: Color = Color(0.1, 0.16, 0.22)
const BUTTON_COLOR: Color = Color(0.08, 0.12, 0.17)
const BUTTON_LIT_COLOR: Color = Color(0.32, 0.27, 0.08)
const BAR_COLOR: Color = Color(0.14, 0.2, 0.27)
const BOX_FRACTION: float = 0.6
const OPEN_INSET: float = 0.7

var spec: ChecklistBoardSpec
var text_label: Label3D
## The names of the buttons drawn, left to right, as `draw` was handed them.
var button_names: Array[String] = []

var _plate: MeshInstance3D
var _row_lit: MeshInstance3D
var _bar: MeshInstance3D
var _bar_label: Label3D
var _rows: Array[Dictionary] = []  # {"label", "box", "hole", "note"} per row shown.
var _buttons: Array[Dictionary] = []  # {"face", "label"} per button.
var _view: Dictionary = {}


func _init(p_spec: ChecklistBoardSpec = ChecklistBoardSpec.load_file()) -> void:
	spec = p_spec
	name = NODE_NAME
	_plate = DevMenuLook.rect(Vector2.ONE, Vector3(0.0, 0.0, DevMenuLook.PLATE_Z_M), DevMenuLook.PLATE_COLOR, 0,
		DevMenu.LAYERS)
	_plate.name = PLATE_NAME
	_plate.material_override = DevMenuLook.material(DevMenuLook.PLATE_COLOR, DevMenuLook.PLATE_PRIORITY)
	add_child(_plate)
	_row_lit = DevMenuLook.rect(Vector2(spec.width_m - ChecklistBoardSpec.PAD_M, spec.row_pitch_m), Vector3.ZERO,
		ROW_LIT_COLOR, 0, DevMenu.LAYERS)
	add_child(_row_lit)
	_bar = DevMenuLook.rect(Vector2(spec.width_m, spec.bar_height_m), Vector3.ZERO, BAR_COLOR, 0, DevMenu.LAYERS)
	_bar.name = BAR_NAME
	add_child(_bar)
	_bar_label = _label(BAR_NAME + "Text", spec.button_font, HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_CENTER)
	_bar_label.width = spec.width_m / spec.pixel_size
	_bar_label.modulate = DevMenuLook.DIM_COLOR
	_put_text(_bar_label, BAR_WORDS)
	for index: int in spec.rows_shown:
		_rows.append(_make_row(index))
	text_label = _label(TEXT_NAME, spec.text_font, HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	text_label.width = (spec.width_m - ChecklistBoardSpec.PAD_M * 2.0) / spec.pixel_size
	for index: int in MAX_BUTTONS:
		var face: MeshInstance3D = DevMenuLook.rect(spec.button_size_m, Vector3.ZERO, BUTTON_COLOR, 0, DevMenu.LAYERS)
		face.name = "%s%dFace" % [BUTTON_PREFIX, index]
		add_child(face)
		var words: Label3D = _label("%s%d" % [BUTTON_PREFIX, index], spec.button_font, HORIZONTAL_ALIGNMENT_CENTER,
			VERTICAL_ALIGNMENT_CENTER)
		words.width = spec.button_size_m.x / spec.pixel_size
		_buttons.append({"face": face, "label": words})
	visible = false


## Draws `view` (`ChecklistBoardModel.view`): its rows, words and buttons.
func draw(view: Dictionary) -> void:
	_view = view
	var listed: Array = view.get("buttons", [])
	var count: int = mini(listed.size(), MAX_BUTTONS)
	var size: Vector2 = spec.size_m(count)
	_plate.scale = Vector3(size.x, size.y, 1.0)
	var bar: Vector2 = spec.bar_centre(count)
	_bar.position = Vector3(bar.x, bar.y, 0.0)
	_bar_label.position = Vector3(bar.x, bar.y, DevMenuLook.TEXT_Z_M)
	var rows: Array = view.get("rows", [])
	_row_lit.visible = false
	for index: int in _rows.size():
		_draw_row(index, rows[index] if index < rows.size() else {}, count)
	var corner: Vector2 = spec.text_corner(count)
	text_label.position = Vector3(corner.x, corner.y, DevMenuLook.TEXT_Z_M)
	_put_text(text_label, str(view.get("text", "")))
	button_names.clear()
	for index: int in _buttons.size():
		var shown: bool = index < count
		var face: MeshInstance3D = _buttons[index]["face"]
		var words: Label3D = _buttons[index]["label"]
		face.visible = shown
		words.visible = shown
		if not shown:
			continue
		var button: Dictionary = listed[index]
		button_names.append(str(button["name"]))
		var at: Vector2 = spec.button_centre(index, count)
		face.position = Vector3(at.x, at.y, 0.0)
		words.position = Vector3(at.x, at.y, DevMenuLook.TEXT_Z_M)
		var lit: bool = bool(button.get("lit", false))
		face.material_override = DevMenuLook.material(BUTTON_LIT_COLOR if lit else BUTTON_COLOR,
			DevMenuLook.shape_priority(0))
		var why: String = str(button.get("short", button.get("disabled", "")))
		words.modulate = DevMenuLook.DIM_COLOR if why != "" else (DevMenu.SELECTED_COLOR if lit else DevMenuLook.LIT_COLOR)
		_put_text(words, str(button["text"]) + ("\n(%s)" % why if why != "" else ""))


## The button `aim` (a pose in the board's parent's space) points at, or "".
func button_at(aim: Transform3D) -> String:
	var hit: Dictionary = face_hit(aim)
	if hit.is_empty():
		return ""
	var on_face: Vector3 = hit["on_face"]
	var index: int = spec.button_at(Vector2(on_face.x, on_face.y), button_names.size())
	return button_names[index] if index >= 0 else ""


## Whether `aim` (a pose in the board's parent's space) points at the top bar.
func on_bar(aim: Transform3D) -> bool:
	var hit: Dictionary = face_hit(aim)
	return not hit.is_empty() and spec.on_bar(Vector2(hit["on_face"].x, hit["on_face"].y), button_names.size())


## Where `aim` (a pose in the board's parent's space) meets the board's face
## plane in front of it: {"on_face": board space, "point": the parent's
## space}; empty when hidden, parallel or behind.
func face_hit(aim: Transform3D) -> Dictionary:
	if not visible:
		return {}
	var to_board: Transform3D = transform.affine_inverse()
	var origin: Vector3 = to_board * aim.origin
	var direction: Vector3 = to_board.basis * -aim.basis.z
	if absf(direction.z) < 0.000001:
		return {}
	var along: float = -origin.z / direction.z
	if along <= 0.0:
		return {}
	var on_face: Vector3 = origin + direction * along
	return {"on_face": on_face, "point": transform * on_face}


## Every word the board shows: the large words, then each row and each button.
func text() -> String:
	var lines: Array[String] = [text_label.text]
	for row: Dictionary in _rows:
		if (row["label"] as Label3D).visible:
			lines.append((row["label"] as Label3D).text)
	for button: Dictionary in _buttons:
		if (button["label"] as Label3D).visible:
			lines.append((button["label"] as Label3D).text)
	return "\n".join(lines)


## `words` cut to about `room` letters with an ellipsis, so a long step stays on its row.
static func clipped(words: String, room: float) -> String:
	var most: int = maxi(1, int(room))
	return words if words.length() <= most else words.left(most - 1).strip_edges() + "…"


## The view last drawn, for checks and tests.
func shown_view() -> Dictionary:
	return _view


func _make_row(index: int) -> Dictionary:
	var side: float = spec.row_pitch_m * BOX_FRACTION
	var box: MeshInstance3D = DevMenuLook.rect(Vector2(side, side), Vector3.ZERO, STATE_COLORS[OPEN], 1, DevMenu.LAYERS)
	var hole: MeshInstance3D = DevMenuLook.rect(Vector2(side, side) * OPEN_INSET, Vector3.ZERO, DevMenuLook.PLATE_COLOR,
		2, DevMenu.LAYERS)
	var note: MeshInstance3D = DevMenuLook.rect(Vector2(side, side) * 0.5, Vector3.ZERO, NOTE_COLOR, 1, DevMenu.LAYERS)
	for part: MeshInstance3D in [box, hole, note]:
		add_child(part)
	var words: Label3D = _label("%s%d" % [ROW_PREFIX, index], spec.row_font, HORIZONTAL_ALIGNMENT_LEFT,
		VERTICAL_ALIGNMENT_CENTER)
	words.autowrap_mode = TextServer.AUTOWRAP_OFF
	words.width = (spec.width_m - ChecklistBoardSpec.PAD_M * 2.0 - spec.row_pitch_m * 2.0) / spec.pixel_size
	return {"label": words, "box": box, "hole": hole, "note": note}


func _draw_row(index: int, row: Dictionary, count: int) -> void:
	var parts: Dictionary = _rows[index]
	var shown: bool = not row.is_empty()
	for key: String in ["label", "box", "hole", "note"]:
		(parts[key] as Node3D).visible = shown
	if not shown:
		return
	var at: Vector2 = spec.row_centre(index, count)
	var box_x: float = at.x + spec.row_pitch_m * 0.5
	var state: String = str(row.get("state", OPEN))
	var box: MeshInstance3D = parts["box"]
	box.position = Vector3(box_x, at.y, 0.0)
	box.material_override = DevMenuLook.material(STATE_COLORS.get(state, STATE_COLORS[OPEN]),
		DevMenuLook.shape_priority(1))
	(parts["hole"] as Node3D).position = Vector3(box_x, at.y, 0.0)
	(parts["hole"] as Node3D).visible = state == OPEN  # An open step's box is empty.
	(parts["note"] as Node3D).position = Vector3(box_x + spec.row_pitch_m, at.y, 0.0)
	(parts["note"] as Node3D).visible = bool(row.get("noted", false))
	var words: Label3D = parts["label"]
	words.position = Vector3(at.x + spec.row_pitch_m * 2.0, at.y, DevMenuLook.TEXT_Z_M)
	var current: bool = bool(row.get("current", false))
	words.modulate = DevMenu.SELECTED_COLOR if current else DevMenuLook.LIT_COLOR
	_put_text(words, clipped(str(row.get("text", "")), words.width / (spec.row_font * DevMenuLook.GLYPH_WIDTH)))
	if current:
		_row_lit.visible = true
		_row_lit.position = Vector3(0.0, at.y, DevMenuLook.PLATE_Z_M * 0.5)


func _label(label_name: String, font: int, across: HorizontalAlignment, down: VerticalAlignment) -> Label3D:
	var words: Label3D = DevMenuText.make_label(label_name)
	words.pixel_size = spec.pixel_size
	words.font_size = font
	words.horizontal_alignment = across
	words.vertical_alignment = down
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(words)
	return words


func _put_text(words: Label3D, value: String) -> void:
	if words.text != value:
		words.text = value  # Label3D rebuilds its glyphs on every assignment.
