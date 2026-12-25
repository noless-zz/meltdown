class_name HubFitDialogLay
extends Node3D

## How the dialog over a pin is laid (#3089, CRF-4, CRW-2, GFX-2), top down: the
## slot's name; what is fitted and, in the next column, its replacement; one row
## a number with both values and a mark for better (up) or worse (down); a note;
## why a press was refused; the button words. The plate is as tall as its words,
## and narrow while there is nothing to compare. In metres at the size of a
## station's screen; `HubFitDialog` stands and grows it.
##
## Every word and mark is made once, for the most rows there are, and then only
## written on, shown or hidden (PRF-1). Presentation only (MP-2, ARC-3).

## The most numbers a gun, module or part is compared by (a test holds it).
const MOST_ROWS: int = 5
const PAD_M: float = 0.01
const GAP_M: float = 0.006
## The columns: a number's name, its value now, its value with the replacement.
const COLUMNS_M: Array[float] = [0.118, 0.092, 0.122]
## The plate's width with nothing to compare.
const NARROW_M: float = 0.21
const FRAME_M: float = 0.003
const MARK_M: float = 0.014
const MARK_Z_M: float = 0.011

## The plate's size now, metres.
var size_m: Vector2 = Vector2.ZERO
## Number row to the mark it wears now: 1 better, -1 worse, 0 none.
var marked: Array[int] = []

var _screen: Dictionary
var _colors: Dictionary[String, Color]
var _plate: MeshInstance3D
var _bars: Array[MeshInstance3D] = []
## Everything laid from the plate's top left corner.
var _content: Node3D
var _title: Label3D
var _now: Label3D
var _next: Label3D
## Per number: its name, its value now, its value then.
var _numbers: Array[Array] = []
var _better: Array[HubIcon] = []
var _worse: Array[HubIcon] = []
var _note: Label3D
var _reason: Label3D
var _cues: Label3D


func _init(screen: Dictionary, layers: int) -> void:
	name = "Lay"
	_screen = screen
	var look: DropCompareLook = DropCompareLook.load_file()
	_colors = look.colors
	_plate = HubFlat.box(Vector3.ZERO, Vector3.ONE, screen["screen_color"], layers, "Back")
	add_child(_plate)
	for i: int in 4:
		_bars.append(HubFlat.box(Vector3.ZERO, Vector3.ONE, screen["frame_color"], layers, "Frame%d" % i))
		add_child(_bars[i])
	_content = Node3D.new()
	_content.name = "Words"
	add_child(_content)
	_title = _word("Title", screen["selected_color"], layers)
	_now = _word("Now", screen["text_color"], layers)
	_next = _word("Next", screen["title_color"], layers)
	for i: int in MOST_ROWS:
		_numbers.append([_word("Name%d" % i, screen["text_color"], layers), _word("Now%d" % i, screen["text_color"], layers),
			_word("Next%d" % i, screen["text_color"], layers)])
		_better.append(_mark("Better%d" % i, look.icons["better_mark"], layers))
		_worse.append(_mark("Worse%d" % i, look.icons["worse_mark"], layers))
	_note = _word("Note", screen["text_color"], layers)
	_reason = _word("Reason", screen["reason_color"], layers)
	_cues = _word("Cues", screen["text_color"], layers)


## Lays `drawing` (`HubFitCompare.drawing`, with "cues") and `reason`.
func show_drawing(drawing: Dictionary, reason: String) -> void:
	for label: Label3D in _all():
		label.visible = false
	for mark: HubIcon in _better + _worse:
		mark.visible = false
	marked.clear()
	var rows: Array = drawing.get("rows", [])
	var compares: bool = str(drawing.get("next", "")) != ""
	var lefts: Array[float] = [PAD_M, PAD_M + COLUMNS_M[0] + GAP_M, PAD_M + COLUMNS_M[0] + COLUMNS_M[1] + GAP_M * 2.0]
	var width: float = lefts[2] + COLUMNS_M[2] + PAD_M if compares else NARROW_M
	var across: float = width - PAD_M * 2.0
	var y: float = -PAD_M
	if compares:  # The slot heads the names' column, and each part its own.
		y -= maxf(_put(_title, drawing["title"], lefts[0], y, COLUMNS_M[0]), maxf(
			_put(_now, drawing["now"], lefts[1], y, COLUMNS_M[1]), _put(_next, drawing["next"], lefts[2], y, COLUMNS_M[2])))
	else:
		y -= _put(_title, drawing.get("title", ""), lefts[0], y, across)
		y -= _put(_now, drawing.get("now", ""), lefts[0], y, across)
	for i: int in mini(rows.size(), MOST_ROWS):
		y -= _put_number(i, rows[i], lefts, y)
	y -= _put(_note, drawing.get("note", ""), lefts[0], y, across)
	y -= _put(_reason, reason, lefts[0], y, across)
	y -= _put(_cues, drawing.get("cues", ""), lefts[0], y, across)
	_frame(Vector2(width, PAD_M - y))


## The shown words, top down.
func shown() -> Array[Label3D]:
	return _all().filter(func(label: Label3D) -> bool: return label.visible)


func texts() -> Array[String]:
	var out: Array[String] = []
	for label: Label3D in shown():
		out.append(label.text)
	return out


## What is wrong with the shown words on the plate, or "": one past the plate's
## edge, or a word wider than its column, which would break inside itself.
func problem() -> String:
	for label: Label3D in shown():
		var wide: float = label.width * float(_screen["pixel_size"])
		var tall: float = HubCardWords.height_of(label.text, wide, _screen, label.font_size)
		if label.position.x + wide > size_m.x or label.position.y > 0.0 or label.position.y - tall < -size_m.y:
			return "\"%s\" runs off the dialog of %s" % [label.text, size_m]
		if HubCardWords.span(label.text.replace("\n", " "), label.font_size).y > label.width:
			return "\"%s\" has a word wider than its column" % label.text
	return ""


## One number: its name, both values, and its mark before the second.
func _put_number(i: int, row: Dictionary, lefts: Array[float], top: float) -> float:
	var better: int = row["better"]
	marked.append(better)
	var after: Label3D = _numbers[i][2]
	after.modulate = _screen["text_color"] if better == 0 else _colors["better_color" if better > 0 else "worse_color"]
	var tall: float = maxf(_put(_numbers[i][0], row["label"], lefts[0], top, COLUMNS_M[0]),
		maxf(_put(_numbers[i][1], row["now"], lefts[1], top, COLUMNS_M[1]),
		_put(after, row["next"], lefts[2] + MARK_M + GAP_M, top, COLUMNS_M[2] - MARK_M - GAP_M)))
	if better != 0:
		var mark: HubIcon = _better[i] if better > 0 else _worse[i]
		mark.visible = true
		mark.position = Vector3(lefts[2] + MARK_M * 0.5, top - HubCardWords.line_m(_screen, after.font_size) * 0.5, MARK_Z_M)
	return tall


## Writes `text` on `label`; the height it takes, none for no text.
func _put(label: Label3D, text: String, left: float, top: float, width: float) -> float:
	return HubCardWords.wrapped(label, text, left, top, width, _screen) if text != "" else 0.0


## Fits the plate and its frame to `size`, the words in their place on it.
func _frame(size: Vector2) -> void:
	size_m = size
	_content.position = Vector3(-size.x * 0.5, size.y * 0.5, 0.0)
	_plate.scale = Vector3(size.x, size.y, HubIcon.THICK_M)
	for i: int in 4:
		var side: float = -1.0 if i % 2 == 0 else 1.0
		if i < 2:
			_bars[i].position = Vector3(0.0, (size.y + FRAME_M) * 0.5 * side, 0.0)
			_bars[i].scale = Vector3(size.x + FRAME_M * 2.0, FRAME_M, HubIcon.THICK_M)
		else:
			_bars[i].position = Vector3((size.x + FRAME_M) * 0.5 * side, 0.0, 0.0)
			_bars[i].scale = Vector3(FRAME_M, size.y, HubIcon.THICK_M)


func _all() -> Array[Label3D]:
	var out: Array[Label3D] = [_title, _now, _next]
	for row: Array in _numbers:
		for label: Label3D in row:
			out.append(label)
	out.append_array([_note, _reason, _cues])
	return out


func _word(part: String, color: Color, layers: int) -> Label3D:
	var made: Label3D = HubCardWords.label(part, color, true, _screen, int(_screen["row_font_size"]), layers)
	made.set_meta(HubScreenMeasure.OWN_SPOT, true)  # Read from the bay's place (`HubFitDialog.problem`), never the seat.
	_content.add_child(made)
	return made


func _mark(part: String, icon: Dictionary, layers: int) -> HubIcon:
	var made: HubIcon = HubIcon.new(icon, MARK_M, layers)
	made.name = part
	made.visible = false
	_content.add_child(made)
	return made
