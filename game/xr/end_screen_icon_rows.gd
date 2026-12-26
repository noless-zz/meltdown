class_name EndScreenIconRows
extends Node3D

## The end screens' kept, lost, banked and brought-out lists drawn as rows of
## icons with counts under their headings (#1810, RUN-7, CRW-2, DEV-1; the
## owner's note in #1547 that the "SHIP DESTROYED" screen's lines were tiny).
## Each row is a heading, then its entries side by side and centred, each the
## home base's icon for the kind (`HubIcon`) with its count to the right, and
## after the miners brought out the rank they get (`EndScreenRankMark`, #2729).
## Rows that would hang below the board (`stand_on`) are drawn one to a line, the
## heading beside its icons instead of above them (`EndScreenRowTable`, #3078).
##
## The counts' digits are `count_height_m` tall: the screen title's cap height
## times the look's `icon_cap_factor`, so they grow with the title they sit
## under. The icons' boxes are `ICON_BOX` times that, because a drawing fills
## only about the middle 70% of its box and should look as tall as its digits.
## Like the screen's words they draw over the fade quad: no depth test and the
## screen's render priority, on alpha materials so they sort with the fade
## instead of drawing before it as opaque meshes would. It only shows the rows
## it is handed (`EndScreenLists`); nothing here reads the session (MP-2), and
## nothing moves (CMF-3, CMF-8).

const NODE_NAME: String = "ListIcons"
const HEADING_NAME: String = "Heading"
const ENTRY_NAME: String = "Entry"
const COUNT_NAME: String = "Count"
const NONE_NAME: String = "None"
const RANK_NAME: String = "Rank"
## Cap height and digit advance of Godot's default font (Open Sans), as shares
## of the font size: 1462 and 1171 of 2048 units. A Label3D's glyphs are
## `font_size * pixel_size` metres to the em.
const CAP_RATIO: float = 0.714
const DIGIT_RATIO: float = 0.572
## A heading's line, top to baseline and the gap under it, as a share of the em.
const LINE_RATIO: float = 1.5
const ICON_BOX: float = 1.4
## The gap between an icon and its count, as a share of the icon.
const COUNT_GAP_SHARE: float = 0.1
## The gap between a count and the rank mark after it, as a share of the icon.
const RANK_GAP_SHARE: float = 0.3
## A hair in front of the icon's parts, as the hub's counts are (`HubIconCount`).
const COUNT_Z_M: float = 0.004

static var _materials: Dictionary[Color, StandardMaterial3D] = {}

var count_height_m: float = 0.0
var icon_size_m: float = 0.0
var count_font_size: int = 0
var _lists: EndScreenLists
## The sizes of stacked rows, which `show_rows` starts from.
var _full_count_m: float = 0.0
## The board behind the rows, in their own plane; empty when they stand on none.
var _board: Rect2 = Rect2()
var _pixel_size: float = 0.0
var _gap_m: float = 0.0
var _rows: Array[Dictionary] = []
## Per row drawn: {"heading": Label3D, "icons": Array[HubIcon], "counts": Array[Label3D],
## "marks": Array[EndScreenRankMark]}.
var _drawn: Array[Dictionary] = []


func _init(lists: EndScreenLists, at: Vector3, title_cap_m: float, pixel_size: float) -> void:
	name = NODE_NAME
	position = at
	_lists = lists
	_pixel_size = pixel_size
	_full_count_m = title_cap_m * float(lists.look["icon_cap_factor"])
	_size_by(1.0)


## Keeps the rows on `board`, given in the screen's own coordinates at the
## rows' depth (`EndScreenScene.board_at`).
func stand_on(board: Rect2) -> void:
	_board = Rect2(board.position - Vector2(position.x, position.y), board.size)


## The cap height in metres of a label at `font_size` and `pixel_size`.
static func cap_height_m(font_size: float, pixel_size: float) -> float:
	return font_size * pixel_size * CAP_RATIO


## Draws `rows` (`EndScreenLists.escape_rows` or `destroyed_rows`), or nothing
## when empty. Rebuilds only when the rows change: the screens call it every frame.
func show_rows(rows: Array[Dictionary]) -> void:
	if rows == _rows:
		return
	_rows = rows.duplicate(true)
	for child: Node in get_children():
		remove_child(child)
		child.free()
	_drawn.clear()
	_size_by(1.0)
	if is_table():
		_draw_table()
		return
	var top: float = 0.0
	for row: Dictionary in _rows:
		top = _draw_row(row, top)


func row_count() -> int:
	return _drawn.size()


func heading_text(row: int) -> String:
	return (_drawn[row]["heading"] as Label3D).text


## "group/id" of each icon in `row`, left to right.
func icon_keys(row: int) -> Array[String]:
	var keys: Array[String] = []
	for entry: Dictionary in _rows[row]["entries"]:
		keys.append("%s/%s" % [entry["group"], entry["id"]])
	return keys


func icons_in(row: int) -> Array[HubIcon]:
	var found: Array[HubIcon] = []
	found.assign(_drawn[row]["icons"])
	return found


func counts_in(row: int) -> Array[Label3D]:
	var found: Array[Label3D] = []
	found.assign(_drawn[row]["counts"])
	return found


func heading_in(row: int) -> Label3D:
	return _drawn[row]["heading"]


## The rank marks in `row`: one after the miners when they get a rank, else none.
func rank_marks_in(row: int) -> Array[EndScreenRankMark]:
	var found: Array[EndScreenRankMark] = []
	found.assign(_drawn[row]["marks"])
	return found


## Sizes the icons, counts and gaps `scale` times as large as in stacked rows.
func _size_by(scale: float) -> void:
	_gap_m = float(_lists.look["icon_gap_m"]) * scale
	count_height_m = _full_count_m * scale
	icon_size_m = count_height_m * ICON_BOX
	count_font_size = ceili(count_height_m / (_pixel_size * CAP_RATIO))


## Whether the rows are drawn one to a line, as stacked they would hang below the board.
func is_table() -> bool:
	if not _board.has_area():
		return false
	var row_m: float = _heading_line_m() + _full_count_m * ICON_BOX
	return _rows.size() * row_m + (_rows.size() - 1) * float(_lists.look["row_gap_m"]) > -_board.position.y


func _heading_size() -> int:
	return roundi(float(_lists.look["font_size"]))


func _heading_line_m() -> float:
	return _heading_size() * _pixel_size * LINE_RATIO


## Draws every row on a line of its own.
func _draw_table() -> void:
	var headings_m: float = 0.0
	var entries_m: float = 0.0
	for row: Dictionary in _rows:
		headings_m = maxf(headings_m, _text_width(row["heading"], _heading_size()))
		entries_m = maxf(entries_m, _row_width(row["entries"]))
	var table: EndScreenRowTable = EndScreenRowTable.new(_rows.size(), _board, headings_m, entries_m, icon_size_m,
		cap_height_m(_heading_size(), _pixel_size) / _full_count_m)
	_size_by(table.scale)
	for i: int in _rows.size():
		var middle: float = table.middle_m(i)
		var heading: Label3D = _label(HEADING_NAME, _rows[i]["heading"], Vector3(table.left_m, middle, 0.0),
			_heading_size(), HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
		var drawn: Dictionary = _start_row(heading)
		if (_rows[i]["entries"] as Array).is_empty():
			_draw_none(table.column_m, middle, HORIZONTAL_ALIGNMENT_LEFT)
		else:
			_draw_entries(_rows[i]["entries"], table.column_m, middle, drawn)


## Draws `row` with its heading's top at `top`; returns the next row's top.
func _draw_row(row: Dictionary, top: float) -> float:
	var heading: Label3D = _label(HEADING_NAME, row["heading"], Vector3(0.0, top, 0.0), _heading_size(),
		HORIZONTAL_ALIGNMENT_CENTER, VERTICAL_ALIGNMENT_TOP)
	var middle: float = top - _heading_line_m() - icon_size_m * 0.5
	var drawn: Dictionary = _start_row(heading)
	if (row["entries"] as Array).is_empty():
		_draw_none(0.0, middle, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_draw_entries(row["entries"], -_row_width(row["entries"]) * 0.5, middle, drawn)
	return middle - icon_size_m * 0.5 - float(_lists.look["row_gap_m"])


func _start_row(heading: Label3D) -> Dictionary:
	var drawn: Dictionary = {"heading": heading, "icons": [], "counts": [], "marks": []}
	_drawn.append(drawn)
	return drawn


## The look's word for a row with nothing in it.
func _draw_none(x: float, middle: float, align: HorizontalAlignment) -> void:
	_label(NONE_NAME, _lists.look["none_text"], Vector3(x, middle, 0.0), count_font_size, align,
		VERTICAL_ALIGNMENT_CENTER)


## Draws `entries` side by side from `x` and notes their nodes in `drawn`.
func _draw_entries(entries: Array, x: float, middle: float, drawn: Dictionary) -> void:
	for i: int in entries.size():
		var entry: Dictionary = entries[i]
		var icon: HubIcon = HubIcon.new(_lists.icons.icon(entry["group"], entry["id"]), icon_size_m)
		icon.name = "%s%d" % [ENTRY_NAME, i]
		icon.position = Vector3(x + icon_size_m * 0.5, middle, 0.0)
		_over_fade(icon)
		add_child(icon)
		var count: Label3D = _label("%s%d" % [COUNT_NAME, i], str(entry["count"]),
			Vector3(x + icon_size_m * (1.0 + COUNT_GAP_SHARE), middle, COUNT_Z_M), count_font_size,
			HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_CENTER)
		(drawn["icons"] as Array).append(icon)
		(drawn["counts"] as Array).append(count)
		if entry.has(EndScreenLists.RANK):
			var mark: EndScreenRankMark = EndScreenRankMark.new(entry[EndScreenLists.RANK], icon_size_m, _lists.crowd,
				_lists.look["color"])
			mark.name = RANK_NAME
			mark.position = Vector3(x + _entry_width(entry) - mark.width_m * 0.5, middle, 0.0)
			add_child(mark)
			(drawn["marks"] as Array).append(mark)
		x += _entry_width(entry) + _gap_m


func _entry_width(entry: Dictionary) -> float:
	var digits: int = str(entry["count"]).length()
	var width: float = icon_size_m * (1.0 + COUNT_GAP_SHARE) + digits * count_font_size * _pixel_size * DIGIT_RATIO
	if entry.has(EndScreenLists.RANK):
		width += icon_size_m * RANK_GAP_SHARE + EndScreenRankMark.width_for(icon_size_m, _lists.crowd)
	return width


func _row_width(entries: Array) -> float:
	if entries.is_empty():
		return _text_width(_lists.look["none_text"], count_font_size)
	var width: float = _gap_m * (entries.size() - 1)
	for entry: Dictionary in entries:
		width += _entry_width(entry)
	return width


## The width of `text` as a Label3D without a font of its own draws it.
func _text_width(text: String, font_size: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x * _pixel_size


## Gives the icon's parts copies of their colours that draw over the fade.
func _over_fade(icon: HubIcon) -> void:
	for child: Node in icon.get_children():
		var mesh: MeshInstance3D = child as MeshInstance3D
		if mesh != null:
			mesh.material_override = over_fade_material((mesh.material_override as StandardMaterial3D).albedo_color)


## The one unshaded material of `color` that draws over the fade.
static func over_fade_material(color: Color) -> StandardMaterial3D:
	if _materials.has(color):
		return _materials[color]
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = DestroyedScreen.RENDER_PRIORITY
	_materials[color] = material
	return material


func _label(label_name: String, text: String, at: Vector3, font_size: int, h_align: HorizontalAlignment,
		v_align: VerticalAlignment) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.position = at
	label.pixel_size = _pixel_size
	label.font_size = font_size
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = h_align
	label.vertical_alignment = v_align
	label.modulate = _lists.look["color"]
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = DestroyedScreen.RENDER_PRIORITY
	add_child(label)
	return label
