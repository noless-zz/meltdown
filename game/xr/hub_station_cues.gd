class_name HubStationCues
extends Node3D

## The confirm and back cues on a home base station in use (#1663, part of
## playtest #1641, CRW-2, CRF-3, ARC-4): in the one place the station template
## gives (`HubStationTemplate.cue_rect`), the same on the Workbench, Parts
## Locker and Crew Quarters (the Fitting Bay's dialog has them at its foot, #3089), so the pilot learns once where
## to look. The confirm cue names the button the hand mode confirms with
## (`ConfirmPrompt`, #1573: A, or X left-handed); the back cue (stick left)
## is on the line under it.
## The words are the template's (ARC-4); nothing here names a station.
##
## Since #1709 the cues sit on the add-on panel under the screen, beside the
## card's top, and carry that panel (`HubCardPanel`): both show exactly while
## the station is in use.
##
## Hung on each station's screen, so it comes forward and grows with it. Each
## word stands on a plate of the screen's colour (`HubCardWords`, #1556).
## Presentation only: it reads the hand mode it is given, writes no simulation
## state (MP-2) and keeps no comfort setting of its own (ARC-3, CMF-6).

const NODE_NAME: String = "Cues"
const CONFIRM_NAME: String = "Confirm"
const BACK_NAME: String = "Back"

## The hand the cues were last drawn for, or "" while hidden.
var hand: String = ""

var _template: Dictionary
var _screen: Dictionary
var _confirm: Label3D
var _back: Label3D


func _init(template: Dictionary, screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	_template = template
	_screen = screen
	visible = false
	var size: int = int(template["cue_font_size"])
	_confirm = HubCardWords.label(CONFIRM_NAME, screen["text_color"], false, screen, size, layers)
	_back = HubCardWords.label(BACK_NAME, screen["text_color"], false, screen, size, layers)
	add_child(_confirm)
	add_child(_back)
	add_child(HubCardPanel.new(template, screen, layers))  # The card's add-on panel shows while the cues do (#1709).


## The cues hung on `screen`, made the first time.
static func on(screen: HubStationScreen, template: Dictionary, look: Dictionary, layers: int) -> HubStationCues:
	var found: HubStationCues = screen.get_node_or_null(NODE_NAME) as HubStationCues
	if found == null:
		found = HubStationCues.new(template, look, layers)
		screen.add_child(found)
	return found


## The cues hung on `screen`, or null before its first use.
static func of(screen: HubStationScreen) -> HubStationCues:
	return screen.get_node_or_null(NODE_NAME) as HubStationCues if screen != null else null


## The confirm cue's words for `p_hand` under `template`.
static func confirm_words(template: Dictionary, p_hand: String) -> String:
	return ConfirmPrompt.fill(str(template["cue_confirm_text"]), p_hand)


## Shows both cues in the template's cue box, the confirm cue naming `p_hand`'s button.
func show_for(p_hand: String) -> void:
	visible = true
	hand = p_hand
	var box: Rect2 = HubStationTemplate.cue_rect(_template)
	var line: float = HubCardWords.line_m(_screen, _confirm.font_size)
	HubCardWords.put(_confirm, confirm_words(_template, p_hand), box.position.x, box.end.y - line * 0.5, _screen)
	HubCardWords.put(_back, str(_template["cue_back_text"]), box.position.x, box.end.y - line * 1.5, _screen)


func hide_cues() -> void:
	visible = false
	hand = ""


## The cues' words, confirm first; none while hidden.
func words() -> Array[String]:
	var out: Array[String] = []
	if visible:
		out.append_array([_confirm.text, _back.text])
	return out


## Each cue's box on the face, confirm first, in the screen's metres; none while hidden.
func boxes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if not visible:
		return out
	for label: Label3D in [_confirm, _back]:
		var across: float = HubCardWords.width(label.text, _screen, label.font_size)
		var tall: float = HubCardWords.line_m(_screen, label.font_size)
		var middle: Vector3 = position + label.position
		out.append(Rect2(Vector2(middle.x - across * 0.5, middle.y - tall * 0.5), Vector2(across, tall)))
	return out
