class_name HubDoorMarks
extends Node3D

## What the hangar door's wall shows about itself as a station (#2753, CRW-2,
## GFX-2): the frame round it while it is the station the pilot would choose or
## is using, as a console's screen has, and under its buttons the words for the
## button that confirms and the way back. The consoles said these before they
## went. The words are the station template's (ARC-4), naming the button of the
## hand mode (`ConfirmPrompt`, #1573). Presentation only (ARC-3, MP-2).

const NODE_NAME: String = "Marks"
const CUE_NAME: String = "Cue"

var _bars: Node3D = Node3D.new()
var _cue: Label3D
var _template: Dictionary


## For a wall face of `size` metres, in the door look `look`.
func _init(size: Vector2, look: Dictionary, layers: int, template: Dictionary) -> void:
	name = NODE_NAME
	_template = template
	var wide: float = look["frame_width_m"]
	var half: Vector2 = size * 0.5
	var out: float = look["frame_out_m"]  # In front of the door's posts, which stand out from the wall.
	var color: Color = look["selected_color"]
	for side: float in [-1.0, 1.0]:
		_bars.add_child(HubFlat.box(Vector3(side * (half.x + wide * 0.5), wide * 0.5, out),
			Vector3(wide, size.y + wide, wide * 0.25), color, layers))
	_bars.add_child(HubFlat.box(Vector3(0.0, half.y + wide * 0.5, out), Vector3(size.x, wide, wide * 0.25), color, layers))
	# The door stands on the floor, so its lower bar is on the door.
	_bars.add_child(HubFlat.box(Vector3(0.0, wide * 0.5 - half.y, out), Vector3(size.x, wide, wide * 0.25), color, layers))
	add_child(_bars)
	_cue = HubDoorWords.label(CUE_NAME, look, "note_font_size", look["title_color"], layers)
	_cue.width = size.x / _cue.pixel_size
	_cue.position = Vector3(0.0, float(look["cue_y_m"]), HubDoorPanel.TEXT_Z_M)
	add_child(_cue)
	show_for(false, false, "")


## Framed while `chosen` or `used`; the confirm words for `hand` then, and
## while `used` the way back too.
func show_for(chosen: bool, used: bool, hand: String) -> void:
	_bars.visible = chosen or used
	_cue.visible = _bars.visible
	if not _bars.visible:
		return
	var words: String = HubStationCues.confirm_words(_template, hand)
	if used:
		words += "     " + str(_template["cue_back_text"])
	if _cue.text != words:
		_cue.text = words


func framed() -> bool:
	return _bars.visible


## The cue's words, "" while hidden.
func cue() -> String:
	return _cue.text if _cue.visible else ""


## The cue's box on the wall's face, metres.
func cue_box() -> Rect2:
	var size: Vector2 = Vector2(ShaftPanelWords.width_m(_cue, _cue.text), HubDoorWords.height_m(_cue, _cue.text, _cue.width * _cue.pixel_size))
	return Rect2(Vector2(_cue.position.x, _cue.position.y) - size * 0.5, size)
