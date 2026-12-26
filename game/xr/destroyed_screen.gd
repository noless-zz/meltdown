class_name DestroyedScreen
extends Node3D

## The `SHIP DESTROYED` line and the restart prompt under it (#616, RUN-7),
## hung under the rig origin at the head point like the status panel, so the
## head turns while the words stay put in the cockpit. They draw over the
## fade quad, the one thing in view once the fade is dark: no depth test and
## the highest render priority, one step above the fade (`FadeOverlay`).
##
## It only shows what `DestroyedSequence` answers; it never reads the ship.
## Nothing here moves or animates (CMF-3, CMF-8). Under the prompt, in a run,
## it lists what earlier escapes kept and what this level lost (#1376,
## `EndScreenLists`), drawn as icons with counts under their headings (#1810,
## `EndScreenIconRows`). All of it stands on a board in a small lit room
## (#2370, `EndScreenScene`) that comes up with the fade, and a loss that ends
## the run puts the lost banner over the board.

const NODE_NAME: String = "DestroyedScreen"
const LINE_NAME: String = "Line"
const PROMPT_NAME: String = "Prompt"
const LINE_TEXT: String = "SHIP DESTROYED"
const PROMPT_XR: String = "Press {confirm} to restart"
const PROMPT_FLAT: String = "Press Enter to restart"
## In place of the prompt while the pilot's co-op escape pod waits for a tow (#2392).
const WAIT_TEXT: String = "Your escape pod is waiting for a tow"
## The same for a co-op pilot with no pod left, while the team is in the mine (#2998).
const TEAM_TEXT: String = "Your ship is lost. Your team flies on"
## Straight ahead of the eye point, far enough to focus on comfortably. It may
## lie beyond a wall; with no depth test and the view faded, that cannot hide it.
const LINE_POSITION: Vector3 = Vector3(0.0, 0.04, -1.5)
const PROMPT_POSITION: Vector3 = Vector3(0.0, -0.08, -1.5)
## About 10 cm tall at 1.5 m, nearly 4 degrees: read without searching.
const PIXEL_SIZE: float = 0.001
const LINE_FONT: int = 96
const PROMPT_FONT: int = 48
const LINE_COLOR: Color = Color(1.0, 0.2, 0.15)
const PROMPT_COLOR: Color = Color(0.85, 0.95, 1.0)
const RENDER_PRIORITY: int = Material.RENDER_PRIORITY_MAX

var _line: Label3D
var _prompt: Label3D
var _lists: String = ""
var _rows: EndScreenIconRows
var _scene: EndScreenScene


func _init(lists: EndScreenLists = EndScreenLists.new()) -> void:
	name = NODE_NAME
	_scene = EndScreenScene.new(EndScreenSceneLook.load_file())
	add_child(_scene)
	_line = _label(LINE_NAME, LINE_TEXT, LINE_POSITION, LINE_FONT, LINE_COLOR)
	_prompt = _label(PROMPT_NAME, ConfirmPrompt.fill(PROMPT_XR, AimHand.RIGHT), PROMPT_POSITION, PROMPT_FONT, PROMPT_COLOR)
	_rows = lists.make_rows(lists.look["destroyed_position_m"],
		EndScreenIconRows.cap_height_m(LINE_FONT, PIXEL_SIZE), PIXEL_SIZE)
	_rows.stand_on(_scene.board_at(_rows.position.z))
	add_child(_rows)
	visible = false


## Shows the line when `line` is true and the prompt under it when `prompt` is
## true; `xr_running` picks the build, and the rig's hand mode the button the
## headset prompt names. `rows` (`EndScreenLists.destroyed_rows`) are drawn
## under the prompt and `lists` is their wording, and `base_prompt`, when not
## empty, replaces the prompt's words: the press ends the run and opens the
## base (#1376). `waiting` shows `wait_text` where the prompt goes (#2392, #2998).
## `fade` is the end screen's fade this frame, which the room behind the words
## follows; a `base_prompt` means the loss ends the run, so the room shows the
## lost banner (#2370).
func show_state(line: bool, prompt: bool, xr_running: bool, lists: String = "", base_prompt: String = "",
		rows: Array[Dictionary] = [], waiting: bool = false, fade: float = 1.0,
		wait_text: String = WAIT_TEXT) -> void:
	visible = line
	_prompt.visible = line and (prompt or waiting)
	if line:
		_scene.show_scene(banner_for(base_prompt), fade)
	var wanted: String = PROMPT_XR if xr_running else PROMPT_FLAT
	if base_prompt != "":
		wanted = base_prompt
	if waiting:
		wanted = wait_text
	# The rig it hangs under holds the hand mode: A, or X left-handed (#1573).
	wanted = ConfirmPrompt.fill_for_rig(wanted, get_parent())
	if _prompt.text != wanted:
		_prompt.text = wanted
	_lists = lists
	_rows.show_rows(rows)


func line_visible() -> bool:
	return visible and _line.visible


func prompt_visible() -> bool:
	return visible and _prompt.visible


func prompt_text() -> String:
	return _prompt.text


func lists_text() -> String:
	return _lists


func list_rows() -> EndScreenIconRows:
	return _rows


func scene() -> EndScreenScene:
	return _scene


## The banner a loss shows: the lost one when the press ends the run, which
## the screen learns from the base prompt it is handed, else none.
static func banner_for(base_prompt: String) -> String:
	return EndScreenScene.BANNER_LOST if base_prompt != "" else EndScreenScene.BANNER_NONE


func _label(label_name: String, text: String, at: Vector3, font_size: int, color: Color) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = text
	label.position = at
	label.pixel_size = PIXEL_SIZE
	label.font_size = font_size
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.no_depth_test = true
	label.render_priority = RENDER_PRIORITY
	add_child(label)
	return label
