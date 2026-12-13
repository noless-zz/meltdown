class_name ChecklistBoardSpec
extends RefCounted

## The checklist board's sizes (#2228, DEV-6, ARC-4), as data
## (`res://xr/checklist_board.json`), so they can be tuned for reading at arm's
## length without a code change, and where each part sits on its face. The
## board stands `distance_m` in front of the head; its face is the plane z = 0
## in its own space, x to the right and y up, centred on its middle:
##
## - up to `rows_shown` rows of the part's steps, `row_pitch_m` apart, at the top;
## - below them the step shown in large words, room for `text_lines` lines;
## - at the bottom the buttons, `button_size_m` each, `buttons_per_line` to a line;
## - along the top edge, above the rows, the bar the pilot grips to move the
##   board, `bar_height_m` tall (#2229), which a drag keeps between
##   `place_near_m` and `place_far_m` from the head (`ChecklistBoardPlace`).
##
## A rejected file names its field and the defaults are used. Layout only: it
## reads no comfort setting and no simulation state (ARC-3, MP-2).

const DEFAULT_FILE: String = "res://xr/checklist_board.json"
const FALLBACK: Dictionary = {
	"distance_m": 0.9, "width_m": 0.98, "pixel_size": 0.0006, "rows_shown": 6, "row_font": 44,
	"row_pitch_m": 0.036, "text_font": 44, "text_lines": 8, "button_font": 40,
	"button_size_m": [0.145, 0.064], "button_gap_m": 0.01, "buttons_per_line": 6,
	"bar_height_m": 0.05, "place_near_m": 0.45, "place_far_m": 2.0,
}
## Keys that hold whole numbers, at least 1.
const COUNTS: Array[String] = ["rows_shown", "row_font", "text_font", "text_lines", "button_font",
	"buttons_per_line"]
## Space around the parts, metres.
const PAD_M: float = 0.03
## A line of large words is this many times its font's height in pixels.
const LINE_HEIGHT: float = 1.3

var distance_m: float = FALLBACK["distance_m"]
var width_m: float = FALLBACK["width_m"]
var pixel_size: float = FALLBACK["pixel_size"]
var rows_shown: int = FALLBACK["rows_shown"]
var row_font: int = FALLBACK["row_font"]
var row_pitch_m: float = FALLBACK["row_pitch_m"]
var text_font: int = FALLBACK["text_font"]
var text_lines: int = FALLBACK["text_lines"]
var button_font: int = FALLBACK["button_font"]
var button_size_m: Vector2 = Vector2(0.145, 0.064)
var button_gap_m: float = FALLBACK["button_gap_m"]
var buttons_per_line: int = FALLBACK["buttons_per_line"]
var bar_height_m: float = FALLBACK["bar_height_m"]
var place_near_m: float = FALLBACK["place_near_m"]
var place_far_m: float = FALLBACK["place_far_m"]
## Why the file was not used, or "".
var error: String = ""


static func load_file(path: String = DEFAULT_FILE) -> ChecklistBoardSpec:
	var spec: ChecklistBoardSpec = ChecklistBoardSpec.new()
	spec.error = spec._read(JSON.parse_string(FileAccess.get_file_as_string(path)), path)
	if spec.error != "":
		push_warning("Meltdown: checklist board: %s; using the defaults" % spec.error)
		spec._apply(FALLBACK)
	return spec


## How tall the words area is, metres.
func text_height_m() -> float:
	return text_lines * text_font * LINE_HEIGHT * pixel_size


## How many lines of buttons `count` buttons take.
func button_lines(count: int) -> int:
	return maxi(1, ceili(float(count) / buttons_per_line))


## The board's size for `count` buttons, metres.
func size_m(count: int) -> Vector2:
	var tall: float = bar_height_m + PAD_M * 3.0 + rows_shown * row_pitch_m + text_height_m() \
		+ button_lines(count) * (button_size_m.y + button_gap_m)
	return Vector2(width_m, tall)


## The centre of row `index` (0 at the top) on a board for `count` buttons.
func row_centre(index: int, count: int) -> Vector2:
	var top: float = size_m(count).y * 0.5 - bar_height_m
	return Vector2(-width_m * 0.5 + PAD_M, top - (index + 0.5) * row_pitch_m)


## The top left corner of the words area on a board for `count` buttons.
func text_corner(count: int) -> Vector2:
	var top: float = size_m(count).y * 0.5 - bar_height_m - PAD_M - rows_shown * row_pitch_m
	return Vector2(-width_m * 0.5 + PAD_M, top)


## The centre of button `index` of `count`, left to right then line by line.
func button_centre(index: int, count: int) -> Vector2:
	var line: int = index / buttons_per_line
	var column: int = index % buttons_per_line
	var on_line: int = mini(buttons_per_line, count - line * buttons_per_line)
	var step: float = button_size_m.x + button_gap_m
	var left: float = -(on_line * step - button_gap_m) * 0.5 + button_size_m.x * 0.5
	var bottom: float = -size_m(count).y * 0.5 + PAD_M + button_size_m.y * 0.5
	var lines: int = button_lines(count)
	return Vector2(left + column * step, bottom + (lines - 1 - line) * (button_size_m.y + button_gap_m))


## The button of `count` whose face holds `at` (a point on the board's face),
## or -1 for none.
func button_at(at: Vector2, count: int) -> int:
	var half: Vector2 = button_size_m * 0.5
	for index: int in count:
		var off: Vector2 = (at - button_centre(index, count)).abs()
		if off.x <= half.x and off.y <= half.y:
			return index
	return -1


## True when `at` (a point on the face of a board for `count` buttons) is on the top bar.
func on_bar(at: Vector2, count: int) -> bool:
	var top: float = size_m(count).y * 0.5
	return absf(at.x) <= width_m * 0.5 and at.y <= top and at.y >= top - bar_height_m


## The centre of the top bar on a board for `count` buttons.
func bar_centre(count: int) -> Vector2:
	return Vector2(0.0, size_m(count).y * 0.5 - bar_height_m * 0.5)


func _read(parsed: Variant, path: String) -> String:
	if not parsed is Dictionary:
		return "%s: not a JSON object" % path
	var data: Dictionary = parsed
	for key: String in data:
		if not FALLBACK.has(key):
			return "%s.%s: not a known key" % [path, key]
	for key: String in FALLBACK:
		if not data.has(key):
			return "%s.%s: missing" % [path, key]
		if key == "button_size_m":
			var size: Variant = data[key]
			if not size is Array or (size as Array).size() != 2 or not _positive(size[0]) or not _positive(size[1]):
				return "%s.%s: two numbers above 0" % [path, key]
		elif not _positive(data[key]):
			return "%s.%s: a number above 0" % [path, key]
		elif COUNTS.has(key) and float(data[key]) != floorf(float(data[key])):
			return "%s.%s: a whole number" % [path, key]
	if float(data["place_near_m"]) >= float(data["place_far_m"]):
		return "%s.place_near_m: below place_far_m" % path
	_apply(data)
	return ""


func _apply(data: Dictionary) -> void:
	distance_m = float(data["distance_m"])
	width_m = float(data["width_m"])
	pixel_size = float(data["pixel_size"])
	rows_shown = int(data["rows_shown"])
	row_font = int(data["row_font"])
	row_pitch_m = float(data["row_pitch_m"])
	text_font = int(data["text_font"])
	text_lines = int(data["text_lines"])
	button_font = int(data["button_font"])
	button_size_m = Vector2(float(data["button_size_m"][0]), float(data["button_size_m"][1]))
	button_gap_m = float(data["button_gap_m"])
	buttons_per_line = int(data["buttons_per_line"])
	bar_height_m = float(data["bar_height_m"])
	place_near_m = float(data["place_near_m"])
	place_far_m = float(data["place_far_m"])


static func _positive(value: Variant) -> bool:
	return (value is float or value is int) and float(value) > 0.0
