class_name EscapeScreen
extends Node3D

## The end screen of an escaped run (#751, RUN-3, RUN-7): `ESCAPED`, the
## meltdown time that was left, and the prompt to fly the level again. Hung
## under the rig origin at the head point like `DestroyedScreen`, so the head
## turns while the words stay put, and drawn over the fade quad the same way:
## no depth test and the highest render priority.
##
## It only shows what it is handed; it never reads the session. Nothing here
## moves or animates (CMF-3, CMF-8). Words, colours, sizes and placement come
## from `EscapeScreenLook` (ARC-4). Under the prompt, in a run, it lists what
## the level banked and the miners brought out (#1376, `EndScreenLists`),
## drawn as icons with counts under their headings (#1810, `EndScreenIconRows`).
## All of it stands on a board in a small lit room (#2370, `EndScreenScene`)
## that comes up with the fade, and the escape that wins the run puts the
## won banner over the board.

const NODE_NAME: String = "EscapeScreen"
const LINE_NAME: String = "Line"
const TIME_NAME: String = "Time"
const PROMPT_NAME: String = "Prompt"

var _look: Dictionary
var _line: Label3D
var _time: Label3D
var _prompt: Label3D
var _lists: String = ""
var _rows: EndScreenIconRows
var _scene: EndScreenScene


func _init(look: Dictionary = EscapeScreenLook.FALLBACK, lists: EndScreenLists = EndScreenLists.new()) -> void:
	name = NODE_NAME
	_look = look
	_scene = EndScreenScene.new(EndScreenSceneLook.load_file())
	add_child(_scene)
	_line = _label(LINE_NAME, look["line_text"], look["line_position_m"], look["line_font_size"], look["line_color"])
	_time = _label(TIME_NAME, "", look["time_position_m"], look["time_font_size"], look["time_color"])
	_prompt = _label(PROMPT_NAME, ConfirmPrompt.fill(look["prompt_xr"], AimHand.RIGHT), look["prompt_position_m"],
		look["prompt_font_size"], look["prompt_color"])
	_rows = lists.make_rows(lists.look["escape_position_m"],
		EndScreenIconRows.cap_height_m(look["line_font_size"], look["pixel_size"]), look["pixel_size"])
	_rows.stand_on(_scene.board_at(_rows.position.z))
	add_child(_rows)
	visible = false


## Shows the line and the time line with `seconds_left` when `line` is true,
## and the prompt under them when `prompt` is true; `xr_running` picks the
## button the prompt names. `won` shows the run's won line in place of the
## escape's (#989). `rows` (`EndScreenLists.escape_rows`) are drawn under the
## prompt and `lists` is their wording, and `next_prompt`, when not empty,
## replaces the prompt's words with where the press leads (#1376, #3114). `fade` is the end screen's fade this
## frame, which the room behind the words follows (#2370).
func show_state(line: bool, prompt: bool, seconds_left: float, xr_running: bool, won: bool = false,
		lists: String = "", next_prompt: String = "", rows: Array[Dictionary] = [], fade: float = 1.0) -> void:
	visible = line
	_prompt.visible = line and prompt
	if not line:
		return
	_scene.show_scene(EndScreenScene.BANNER_WON if won else EndScreenScene.BANNER_NONE, fade)
	var line_text: String = _look["won_text"] if won else _look["line_text"]
	if _line.text != line_text:
		_line.text = line_text
	# Label3D rebuilds its glyphs on every assignment; most frames change nothing.
	var time: String = EscapeScreenLook.time_line(_look, seconds_left)
	if _time.text != time:
		_time.text = time
	var wanted: String = _look["prompt_xr"] if xr_running else _look["prompt_flat"]
	if next_prompt != "":
		wanted = next_prompt
	# The rig it hangs under holds the hand mode: A, or X left-handed (#1573).
	wanted = ConfirmPrompt.fill_for_rig(wanted, get_parent())
	if _prompt.text != wanted:
		_prompt.text = wanted
	_lists = lists
	_rows.show_rows(rows)


## Draws the prompt's letters at `font_size`, or at the look's own size when 0:
## two lines (`EscapeScreenTeam`) are drawn smaller, to stand between the time and the lists.
func size_prompt(font_size: float) -> void:
	var wanted: int = roundi(font_size if font_size > 0.0 else float(_look["prompt_font_size"]))
	if _prompt.font_size != wanted:
		_prompt.font_size = wanted


func line_visible() -> bool:
	return visible and _line.visible


func prompt_visible() -> bool:
	return visible and _prompt.visible


func line_text() -> String:
	return _line.text


func time_text() -> String:
	return _time.text


func prompt_text() -> String:
	return _prompt.text


func lists_text() -> String:
	return _lists


func list_rows() -> EndScreenIconRows:
	return _rows


func scene() -> EndScreenScene:
	return _scene


func _label(label_name: String, text: String, at: Vector3, font_size: float, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.position = at
	label.pixel_size = _look["pixel_size"]
	label.font_size = roundi(font_size)
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = DestroyedScreen.RENDER_PRIORITY
	add_child(label)
	return label
