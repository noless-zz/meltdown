class_name HubDoorWords
extends RefCounted

## The words on the hangar door's wall (#2752, #1775; CRW-2, GFX-2): making
## a label, writing it wrapped to its plate, and judging from the door's spot
## that each is large enough (#1359) and that nothing is cut off. Split from
## `HubDoorPanel` to keep that file short. Presentation only (ARC-3, MP-2).

## Slack for sizes added up in floats, metres.
const SLACK_M: float = 0.0001


## An empty label named `part` in look `look`'s size `size_key`.
static func label(part: String, look: Dictionary, size_key: String, color: Color, layers: int) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = part
	made.pixel_size = float(look["pixel_size"])
	made.font_size = int(look[size_key])
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.modulate = color
	made.layers = layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.set_meta(HubScreenMeasure.OWN_SPOT, true)  # Read from the door's spot (`problem`), not the seat.
	return made


## Writes `text` on `on` wrapped to `width` metres; how tall it stands, 0 for no words.
static func put(on: Label3D, text: String, width: float) -> float:
	on.width = width / on.pixel_size
	if on.text != text:
		on.text = text  # Label3D rebuilds its glyphs on every assignment.
	return height_m(on, text, width) if text != "" else 0.0


## How tall `text` would stand on `on` wrapped to `width` metres, one line at least.
static func height_m(on: Label3D, text: String, width: float) -> float:
	var font: Font = ThemeDB.fallback_font
	var size: Vector2 = font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, width / on.pixel_size,
		on.font_size, -1, HubCardWords.WRAP_FLAGS)
	return maxf(size.y, font.get_height(on.font_size)) * on.pixel_size


## What is wrong with `panel` read from `eye` (room space), or "": letters
## under #1359's least angle or pixels (`screen`), a button past the door's
## face, a card past its button, or words past their plate.
static func problem(panel: HubDoorPanel, screen: Dictionary, room: HubRoom, eye: Vector3) -> String:
	for size: Dictionary in label_sizes(panel, screen, room, eye):
		if float(size["deg"]) < float(screen["min_text_deg"]) or float(size["px"]) < float(screen["min_text_px"]):
			return "\"%s\" reads %.2f° and %.1f px from %s; #1359 asks %.2f° and %d px" % [size["text"], size["deg"],
				size["px"], eye, screen["min_text_deg"], int(screen["min_text_px"])]
	var inside: Rect2 = Rect2(-panel.face_m * 0.5, panel.face_m).grow(SLACK_M)
	for id: String in panel.ids():
		var button: Node3D = panel.button(id)
		if not inside.encloses(_box(button, HubDoorPanel.EDGE)):
			return "button %s runs past the door's %.2f by %.2f m face" % [id, panel.face_m.x, panel.face_m.y]
		var said: String = cut_off(button)
		if said != "":
			return "button %s: %s" % [id, said]
	if panel.cards() == null:
		return ""
	var heading: Rect2 = HubDoorAim.rect_of(panel, HubDoor.FIRST_MINE).grow(SLACK_M)
	for data: Dictionary in panel.cards().shown:
		var id: String = str(data["id"])
		if not heading.encloses(HubDoorAim.rect_of(panel, id)):
			return "card %s runs past the first mine's plate" % id
		var said: String = cut_off(panel.cards().card(id))
		if said != "":
			return "card %s: %s" % [id, said]
	return ""


## The first words on `made` (a button or a card) that run past its plate,
## break inside a word or lie over its other words, or "".
static func cut_off(made: Node3D) -> String:
	var plate: Rect2 = _box(made, HubDoorPanel.PLATE).grow(SLACK_M)
	for part: String in [HubDoorPanel.TITLE, HubDoorPanel.NOTE]:
		var words: Label3D = made.get_node(part) as Label3D
		if not words.visible or words.text == "":
			continue
		var box: Rect2 = ShaftPanelWords.box(words)
		if not Rect2(plate.position - made_at(made), plate.size).encloses(box):
			return "\"%s\" runs past its plate" % words.text
		for word: String in words.text.replace("\n", " ").split(" ", false):
			if ShaftPanelWords.width_m(words, word) > words.width * words.pixel_size + SLACK_M:
				return "\"%s\" is wider than its plate" % word
	return ShaftPanelWords.overlap(made)


static func made_at(made: Node3D) -> Vector2:
	return Vector2(made.position.x, made.position.y)


## Every visible label with how it reads from `eye` (room space), measured as
## #1359's screens are: {"text", "deg", "px"}.
static func label_sizes(panel: HubDoorPanel, screen: Dictionary, room: HubRoom, eye: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for child: Node in panel.find_children("*", "Label3D", true, false):
		var words: Label3D = child as Label3D
		if not HubScreenMeasure.shown_under(words, panel) or words.text.strip_edges() == "":
			continue
		var cap: float = HubScreenMeasure.cap_height_m(words.font_size, words.pixel_size, screen["cap_height_ratio"])
		var distance: float = (HubScreenMeasure.in_space_of(words, room).origin - eye).length()
		found.append({"text": words.text, "deg": HubScreenMeasure.angle_deg(cap, distance),
			"px": HubScreenMeasure.pixels(cap, distance, screen["vertical_fov_deg"], screen["eye_height_px"])})
	return found


## `made`'s box `part` (its plate or frame) in its parent's plane.
static func _box(made: Node3D, part: String) -> Rect2:
	var scaled: Vector3 = (made.get_node(part) as Node3D).scale
	var size: Vector2 = Vector2(scaled.x, scaled.y)
	return Rect2(made_at(made) - size * 0.5, size)
