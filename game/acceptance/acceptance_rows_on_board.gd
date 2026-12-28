class_name AcceptanceRowsOnBoard
extends RefCounted

## Measures an end screen's icon rows against the board behind them, as seen from
## the eye (#3078, COOP-5, CMF-8): every heading, icon, count and rank mark must
## lie in front of the board and no lower than `LOWEST_DEGREES`, and none may lie
## over another. Read from the nodes drawn, for the unit tests and the m5 check
## `coop_escape_board`.

const LOWEST_DEGREES: float = 20.0
const EPSILON: float = 0.0001
## The empty share of a line above its letters and below them.
const LINE_AIR: float = 0.15


## What of `rows` leaves the board of `scene` as seen from the eye, or lies too low, or overlaps.
static func problem(rows: EndScreenIconRows, scene: EndScreenScene) -> String:
	var board: Rect2 = Rect2()
	var board_z: float = 0.0
	for piece: MeshInstance3D in scene.pieces():
		if piece.name.begins_with(EndScreenScene.BOARD_NAME):
			var size: Vector3 = (piece.mesh as BoxMesh).size
			board = Rect2(piece.position.x - size.x * 0.5, piece.position.y - size.y * 0.5, size.x, size.y)
			board_z = piece.position.z
	var last_low: float = INF
	for row: int in rows.row_count():
		var boxes: Array[Rect2] = [_label_box(rows.heading_in(row))]
		for icon: HubIcon in rows.icons_in(row):
			boxes.append(_box(icon.position, icon.size_m, icon.size_m))
		for count: Label3D in rows.counts_in(row):
			boxes.append(_label_box(count))
		for mark: EndScreenRankMark in rows.rank_marks_in(row):
			boxes.append(_box(mark.position, mark.width_m, rows.icon_size_m))
		var row_box: Rect2 = boxes[0]
		for i: int in boxes.size():
			row_box = row_box.merge(boxes[i])
			for j: int in i:
				if boxes[i].grow(-EPSILON).intersects(boxes[j]) and _cap_box(boxes[i]).intersects(_cap_box(boxes[j])):
					return "in row %d \"%s\" two things overlap" % [row, rows.heading_text(row)]
		var seen: Rect2 = Rect2(row_box.position + Vector2(rows.position.x, rows.position.y), row_box.size)
		var out: float = board_z / rows.position.z
		if not board.grow(EPSILON).encloses(Rect2(seen.position * out, seen.size * out)):
			return "row %d \"%s\" at %s leaves the board %s" % [row, rows.heading_text(row), seen, board]
		var down: float = rad_to_deg(atan2(-seen.position.y, -rows.position.z))
		if down > LOWEST_DEGREES:
			return "row %d reaches %.1f degrees down" % [row, down]
		if _cap_box(row_box).end.y > last_low:
			return "row %d overlaps the row above" % row
		last_low = _cap_box(row_box).position.y
	return ""


## What is wrong with where the prompt of `screen` stands, one line or two (#3156):
## it must lie on the board, narrower than it, below the time and above the rows.
static func prompt_problem(screen: EscapeScreen) -> String:
	var prompt: Label3D = screen.get_node(EscapeScreen.PROMPT_NAME) as Label3D
	var time: Rect2 = _cap_box(_label_box(screen.get_node(EscapeScreen.TIME_NAME) as Label3D))
	var box: Rect2 = _label_box(prompt)
	var board: Rect2 = screen.scene().board_at(prompt.position.z)
	if not board.encloses(box):
		return "the prompt \"%s\" at %s leaves the board %s" % [prompt.text, box, board]
	if box.end.y > time.position.y:
		return "the prompt \"%s\" reaches %.3f m, into the time at %.3f m" % [prompt.text, box.end.y, time.position.y]
	var rows: EndScreenIconRows = screen.list_rows()
	if rows.row_count() == 0:
		return ""
	var heading: Rect2 = _label_box(rows.heading_in(0))
	if box.position.y < rows.position.y + heading.end.y:
		return "the prompt \"%s\" reaches down to %.3f m, into the rows at %.3f m" % [prompt.text, box.position.y,
			rows.position.y + heading.end.y]
	return ""


static func _label_box(label: Label3D) -> Rect2:
	var size: Vector2 = ThemeDB.fallback_font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size) \
		* label.pixel_size
	var x: float = label.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x -= size.x * 0.5
	var low: float = label.position.y - size.y * (1.0 if label.vertical_alignment == VERTICAL_ALIGNMENT_TOP else 0.5)
	return Rect2(x, low, size.x, size.y)


static func _box(at: Vector3, width: float, height: float) -> Rect2:
	return Rect2(at.x - width * 0.5, at.y - height * 0.5, width, height)


## A line's box without the empty space a font keeps above and below its letters.
static func _cap_box(box: Rect2) -> Rect2:
	return box.grow_individual(0.0, -box.size.y * LINE_AIR, 0.0, -box.size.y * LINE_AIR)
