extends RefCounted

## Keeps `xr/console_gauges.gd` under 260 lines (#2152), since the hold count
## and loot read-outs join the console (GFX-2, DEV-1), and checks that the face
## maths moved to `ConsoleGaugeFace` is still reached through `ConsoleGauges`.
## A file of its own so `test_console_gauges.gd` keeps its tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://xr/console_gauges.gd"


func test_console_gauges_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_console_gauges_still_answers_for_its_face_maths() -> String:
	var console: ConsoleGauges = ConsoleGauges.new([])
	var is_face: bool = console is ConsoleGaugeFace
	console.free()
	if not is_face:
		return "ConsoleGauges no longer extends ConsoleGaugeFace"
	if not is_equal_approx(ConsoleGauges.contrast(Color.WHITE, Color.BLACK), 21.0):
		return "ConsoleGauges.contrast(white, black) is not 21:1"
	if ConsoleGauges.LABEL_FONT != 32 or not is_equal_approx(ConsoleGauges.MARGIN_M, 0.006):
		return "the caption font or shape margin changed in the move"
	var lifted: Transform3D = ConsoleGauges._flat(Vector2(0.1, 0.2), Vector2.ONE, 0.0)
	if not lifted.origin.is_equal_approx(Vector3(0.1, 0.2, ConsoleGauges.FILL_LIFT_M)):
		return "ConsoleGauges._flat placed a piece at %s" % lifted.origin
	return ""
