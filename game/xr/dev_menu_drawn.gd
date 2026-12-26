class_name DevMenuDrawn
extends DevMenuText

## The development menu's rows and plate as drawn (#1301, #1458): the shown
## list's lines, each with its icon and value drawing (`DevMenuRow`), the
## columns they stand in and the plate behind them (`DevMenuLook`). What the
## rows are is `DevMenuModel`'s; opening, placing and pressing are `DevMenu`'s.
## Presentation only (ARC-3, MP-2).
##
## Split out of `DevMenu` as its base class (#3109), as `DevMenuText` was
## (#2078), so the menu stays short; being a base class, all of it is still
## reached as `DevMenu.<name>` and the rows stay the menu's own children.

const ENTRY_PREFIX: String = "Entry"
const PLATE_NAME: String = "Plate"

var model: DevMenuModel
var icons: HubIcons
## The Remarks page, shown in place of the rows while open (#2831).
var remarks: DevMenuRemarksPage
var _lines: Array[Label3D] = []
var _rows: Array[DevMenuRow] = []
var _plate: MeshInstance3D
## Where each row's icon, label, value drawing and words start (#1458).
var _icon_x: float = 0.0
var _text_x: float = 0.0
var _draw_x: float = 0.0
var _words_x: float = 0.0


## The plate, the row lines and the Remarks page for the lists of `spec`,
## offering the level files at `level_paths`.
func _init(spec: DevMenuSpec, level_paths: Array[String]) -> void:
	model = DevMenuModel.new(spec, level_paths)
	icons = HubIcons.load_file()
	_lay_out(spec)
	_plate = DevMenuLook.rect(Vector2.ONE, Vector3(0.0, 0.0, DevMenuLook.PLATE_Z_M),
		DevMenuLook.PLATE_COLOR, 0, LAYERS)
	_plate.name = PLATE_NAME
	_plate.material_override = DevMenuLook.material(DevMenuLook.PLATE_COLOR, DevMenuLook.PLATE_PRIORITY)
	add_child(_plate)
	for index: int in spec.max_rows_visible:
		var line: Label3D = make_label("%s%d" % [ENTRY_PREFIX, index])
		line.position = Vector3(_text_x, -index * LINE_PITCH, DevMenuLook.TEXT_Z_M)
		add_child(line)
		_lines.append(line)
		var row: DevMenuRow = DevMenuRow.new(index, _icon_x, _draw_x, _words_x, LAYERS)
		add_child(row)
		_rows.append(row)
	remarks = DevMenuRemarksPage.new(spec)
	add_child(remarks)


## The columns: icon, label, value drawing, words. The drawings line up after
## the widest label a value row shows highlighted, and the icons, labels and
## drawings together are centred on the menu's origin, where `place` aimed.
func _lay_out(spec: DevMenuSpec) -> void:
	var widest: float = 0.0
	for index: int in spec.entries.size():
		if model.value(str(spec.entries[index]["kind"])) != null:
			widest = maxf(widest, DevMenuLook.text_width_m("> %s:" % spec.entries[index]["label"], FONT, PIXEL_SIZE))
	for section: Dictionary in spec.sections:
		widest = maxf(widest, DevMenuLook.text_width_m("> %s" % section["label"], FONT, PIXEL_SIZE))
	var gap: float = DevMenuLook.GAP_M
	var body: float = DevMenuLook.ICON_M + gap + widest + gap + DevMenuLook.DRAW_W_M
	var left: float = -body * 0.5
	_icon_x = left + DevMenuLook.ICON_M * 0.5
	_text_x = left + DevMenuLook.ICON_M + gap
	_draw_x = _text_x + widest + gap
	_words_x = _draw_x + DevMenuLook.DRAW_W_M + gap


## The backing plate, for tests and the acceptance step.
func plate() -> MeshInstance3D:
	return _plate


## The text of each shown line, top to bottom, its label and any words after
## its drawing, for tests and logs.
func texts() -> Array[String]:
	var shown: Array[String] = []
	for index: int in _lines.size():
		if _lines[index].visible:
			var words: Label3D = _rows[index].words
			shown.append("%s: %s" % [_lines[index].text, words.text] if words.visible else _lines[index].text)
	return shown


## The row drawings on screen, top to bottom, for tests and the acceptance step.
func shown_rows() -> Array[DevMenuRow]:
	var shown: Array[DevMenuRow] = []
	for index: int in _rows.size():
		if _rows[index].visible:
			shown.append(_rows[index])
	return shown


## The rows on screen fill the lines from the top and sit centred on the
## menu's origin, so the middle row is where `place` aimed.
func _refresh() -> void:
	var info: Node3D = get_node_or_null(DevMenuInfo.NODE_NAME) as Node3D
	if info != null:
		info.visible = not remarks.visible  # The page stands where the rows and Info were.
	var rows: Array[int] = []
	if not remarks.visible:
		rows = model.rows.visible_rows()
	var top: float = (rows.size() - 1) * LINE_PITCH * 0.5
	var right: float = _draw_x + DevMenuLook.DRAW_W_M
	for index: int in _lines.size():
		var line: Label3D = _lines[index]
		line.visible = index < rows.size()
		_rows[index].visible = line.visible
		if not line.visible:
			continue
		var y: float = top - index * LINE_PITCH
		line.position = Vector3(_text_x, y, DevMenuLook.TEXT_Z_M)
		_rows[index].position = Vector3(0.0, y, 0.0)
		var chosen: bool = rows[index] == model.selected
		var parts: Array[String] = row_parts(model, rows[index], chosen)
		var shown: String = "> %s" % parts[0] if chosen else parts[0]
		if line.text != shown:
			line.text = shown  # Label3D rebuilds its glyphs on every assignment.
		var color: Color = SELECTED_COLOR if chosen else TEXT_COLOR
		line.modulate = color
		_rows[index].show_row(icons, DevMenuIcons.name_for(model.spec, rows[index]),
			_value_of(rows[index]), parts[1], color)
		right = maxf(right, _rows[index].right_edge(_text_x + DevMenuLook.text_width_m(shown, FONT, PIXEL_SIZE)))
	_fit_plate(rows.size(), right)


## The plate behind the rows shown and any Info lines under them.
func _fit_plate(count: int, right: float) -> void:
	var info: DevMenuInfo = get_node_or_null(DevMenuInfo.NODE_NAME) as DevMenuInfo
	var below: float = 0.0
	if info != null and info.visible:
		below = LINE_PITCH + DevMenuInfo.LINE_PITCH * (DevMenuInfo.ROWS.size() + 0.5)
	var pad: float = DevMenuLook.PAD_M
	var top: float = (count - 1) * LINE_PITCH * 0.5 + LINE_PITCH * 0.5 + pad
	var bottom: float = -(count - 1) * LINE_PITCH * 0.5 - LINE_PITCH * 0.5 - below - pad
	var left: float = _icon_x - DevMenuLook.ICON_M * 0.5 - pad
	_plate.visible = count > 0
	_plate.scale = Vector3(right + pad - left, top - bottom, 1.0)
	_plate.position = Vector3((left + right + pad) * 0.5, (top + bottom) * 0.5, DevMenuLook.PLATE_Z_M)


## The value helper `row` draws, or null for a section, Back or action row.
func _value_of(row: int) -> DevMenuValue:
	if row < 0:
		return null
	var kind: String = str(model.spec.entries[row]["kind"])
	return DevMenuValueUpdate.of(model) if kind == DevMenuSpec.KIND_UPDATE else model.value(kind)
