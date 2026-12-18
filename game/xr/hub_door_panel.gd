class_name HubDoorPanel
extends Node3D

## The hangar exit door's three large buttons (#1775, part 8 of #1757; RUN-8,
## CRW-2, ARC-3): it hangs on the room's `hangar_door` prop, on the face
## towards the room, and draws the hub text's `door()` buttons (`HubDoor`) top
## to bottom: Resume while a run waits, as the main button, then Launch, then
## the first mine. The main button has its own colour; the button
## selected at a door station is framed. It shows whatever station is in use,
## like the Logbook's billboard. Under the first mine's shaft (#1920) it adds
## the shaft's risk and reward line in the between-level shaft panel's words
## (`ShaftPanelLook.detail_line`, `shaft_panel.json`, one line per change since
## #2566), so both read alike.
## While the pilot can pick, the first mine's button holds its cards (#2546,
## `HubDoorCards`): the three shafts side by side and Random, which the aim
## picks through `card_at` at a door station.
##
## Presses reach the buttons through the Launch and Resume stations at the
## door, whose rows are the buttons' actions, so a launch from here is the
## Launch station's launch. It draws only: it writes no simulation state
## (MP-2), reads no comfort setting (ARC-3) and moves no camera (CMF-8). Its
## look is `hub_door_panel.json`.

const NODE_NAME: String = "DoorPanel"
const PROP: String = "hangar_door"
const LOOK_FILE: String = "res://xr/hub_door_panel.json"
const BUTTON_PREFIX: String = "Button_"
const PLATE: String = "Plate"
const EDGE: String = "Edge"
const TITLE: String = "Title"
const NOTE: String = "Note"
## Letters stand this far in front of their plate, metres.
const TEXT_Z_M: float = 0.004
const THICK_M: float = 0.01
## The first mine's cards stand this far in front of its plate, metres (#2546),
## so a card's frame shows in front of the button it sits on.
const CARDS_Z_M: float = 0.006

## The face's width and height, metres: the door's side towards the room.
var face_m: Vector2 = Vector2.ZERO
## The `door()` buttons drawn now; [] before the first.
var shown: Array = []

var _look: Dictionary
## The shaft panel's words, for the first mine's risk and reward (#1920).
var _shaft_look: Dictionary = ShaftPanelLook.load_file()
var _screen: Dictionary
var _layers: int


## The panel hung on `room`'s `hangar_door` prop, or null when the room has
## none. `screen` is the stations' look (`HubScreenLook`), for how letters are measured.
static func on(room: HubRoom, screen: Dictionary, look: Dictionary = load_look()) -> HubDoorPanel:
	if room == null or not room.is_built() or look.is_empty():
		return null
	var prop: Node3D = room.get_node_or_null("Prop_%s" % PROP) as Node3D
	var size: Vector3 = Vector3.ZERO
	for each: Dictionary in room.spec.props:
		if each["id"] == PROP:
			size = each["size"]
	if prop == null or size == Vector3.ZERO:
		return null
	var made: HubDoorPanel = HubDoorPanel.new(screen, look, HubRoom.LAYER_BIT)
	made.place(size, prop.transform)
	prop.add_child(made)
	return made


## Draws hub text `hub`'s `door()` on `panel`; nothing when either is missing.
static func draw_from(panel: HubDoorPanel, hub: Object) -> void:
	if panel != null and hub != null and hub.has_method("door"):
		panel.show_buttons(hub.call("door"))


## The look file as a dictionary, colours as `Color`; {} when it cannot be read.
static func load_look(path: String = LOOK_FILE) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var look: Dictionary = data
	for key: String in look:
		if key.ends_with("_color"):
			var rgb: Array = look[key]
			look[key] = Color(float(rgb[0]), float(rgb[1]), float(rgb[2]))
	return look


func _init(screen: Dictionary, look: Dictionary, layers: int) -> void:
	name = NODE_NAME
	_look = look
	_layers = layers
	_screen = screen.duplicate()
	_screen["pixel_size"] = look["pixel_size"]


## Stands on the face of a box of `size` (the prop's, placed at `prop_at` in
## the room) towards the seat. The face's +z points out of the door.
func place(size: Vector3, prop_at: Transform3D) -> void:
	var thin: int = 0 if size.x <= size.z else 2
	var normal: Vector3 = Vector3.RIGHT if thin == 0 else Vector3.BACK
	if (prop_at.basis * normal).dot(-prop_at.origin) < 0.0:
		normal = -normal
	face_m = Vector2(size.z if thin == 0 else size.x, size.y)
	transform = Transform3D(Basis.looking_at(-normal, Vector3.UP),
		normal * (size[thin] * 0.5 + float(_look["lift_m"])))


## Draws `buttons` (`HubDoor.buttons`); the same buttons again draw nothing
## new. Each button is made the first time its id is shown and then only
## refilled, hidden while absent, so walking the stations makes nothing (#1537).
func show_buttons(buttons: Array) -> void:
	if buttons == shown:
		return
	shown = buttons.duplicate(true)
	var drawn: Array[String] = []
	var top: float = face_m.y * 0.5 - float(_look["top_m"])
	for data: Dictionary in buttons:
		var id: String = str(data["id"])
		var made: Node3D = button(id)
		if made == null:
			made = _make(id)
		var height: float = _fill(made, data)
		made.position = Vector3(0.0, top - height * 0.5, 0.0)
		made.visible = true
		drawn.append(id)
		top -= height + float(_look["gap_m"])
	for child: Node in get_children():
		if not drawn.has(child.name.trim_prefix(BUTTON_PREFIX)):
			(child as Node3D).visible = false


## The button `id` drawn now, or null.
func button(id: String) -> Node3D:
	return get_node_or_null(NodePath(BUTTON_PREFIX + id)) as Node3D


## The ids of the buttons drawn now, top to bottom.
func ids() -> Array[String]:
	var out: Array[String] = []
	for data: Dictionary in shown:
		out.append(str(data["id"]))
	return out


## Whether button `id` is framed as selected.
func is_selected(id: String) -> bool:
	return button(id) != null and button(id).visible and (button(id).get_node(EDGE) as Node3D).visible


## Every visible label with how it reads from `eye` (room space), measured as
## #1359's screens are: {"text", "deg", "px"}.
func label_sizes(room: HubRoom, eye: Vector3) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for child: Node in find_children("*", "Label3D", true, false):
		var label: Label3D = child as Label3D
		if not label.is_visible_in_tree() or label.text.strip_edges() == "":
			continue
		var cap: float = HubScreenMeasure.cap_height_m(label.font_size, label.pixel_size, _screen["cap_height_ratio"])
		var distance: float = (HubScreenMeasure.in_space_of(label, room).origin - eye).length()
		found.append({"text": label.text, "deg": HubScreenMeasure.angle_deg(cap, distance),
			"px": HubScreenMeasure.pixels(cap, distance, _screen["vertical_fov_deg"], _screen["eye_height_px"])})
	return found


## What is wrong with the door read from `eye` (room space), or "": a label
## under #1359's least angle or pixels, or a button past the door's face.
func problem(room: HubRoom, eye: Vector3) -> String:
	for size: Dictionary in label_sizes(room, eye):
		if float(size["deg"]) < float(_screen["min_text_deg"]) or float(size["px"]) < float(_screen["min_text_px"]):
			return "\"%s\" reads %.2f° and %.1f px from %s; #1359 asks %.2f° and %d px" % [size["text"], size["deg"],
				size["px"], eye, _screen["min_text_deg"], int(_screen["min_text_px"])]
	var inside: Rect2 = Rect2(-face_m * 0.5, face_m).grow(0.0001)
	for id: String in ids():
		var edge: Node3D = button(id).get_node(EDGE) as Node3D
		var half: Vector2 = Vector2(edge.scale.x, edge.scale.y) * 0.5
		var at: Vector2 = Vector2(button(id).position.x, button(id).position.y)
		if not inside.encloses(Rect2(at - half, half * 2.0)):
			return "button %s runs past the door's %.2f by %.2f m face" % [id, face_m.x, face_m.y]
	return ""


## Button `id`'s nodes, empty: its plate, its frame, its text and the lines under it.
func _make(id: String) -> Node3D:
	var made: Node3D = Node3D.new()
	made.name = BUTTON_PREFIX + id
	var inner: float = float(_look["width_m"]) - float(_look["pad_m"]) * 2.0
	made.add_child(HubFlat.box(Vector3(0.0, 0.0, -THICK_M * 0.5), Vector3.ONE, _look["button_color"], _layers, PLATE))
	made.add_child(HubFlat.box(Vector3(0.0, 0.0, -THICK_M), Vector3.ONE, _look["selected_color"], _layers, EDGE))
	made.add_child(_label(TITLE, int(_look["title_font_size"]), _look["title_color"], inner))
	made.add_child(_label(NOTE, int(_look["note_font_size"]), _look["note_color"], inner))
	add_child(made)
	return made


## Fills `made` from `data`: the plate in the main, plain or information
## colour, the frame when selected, the text and the lines under it wrapped to
## the button's width. Returns the button's height.
func _fill(made: Node3D, data: Dictionary) -> float:
	var width: float = _look["width_m"]
	var pad: float = _look["pad_m"]
	var inner: float = width - pad * 2.0
	var title: Label3D = made.get_node(TITLE) as Label3D
	var note: Label3D = made.get_node(NOTE) as Label3D
	var with_cards: bool = data.has("cards") and not (data["cards"] as Array).is_empty()
	# The picked card already shows its shaft's lines (#2566); twice ran past the door.
	var notes: String = "\n".join(PackedStringArray(data.get("notes", [])) if with_cards else notes_of(data, _shaft_look))
	if title.text != str(data["text"]):
		title.text = str(data["text"])  # Label3D rebuilds its glyphs on every assignment.
	if note.text != notes:
		note.text = notes
	var title_h: float = _height(title, inner)
	var note_h: float = _height(note, inner) if notes != "" else 0.0
	var words_h: float = title_h + (note_h + pad * 0.5 if notes != "" else 0.0)
	var cards: HubDoorCards = _cards(made, with_cards)
	var cards_h: float = cards.show_cards(data["cards"], inner) if cards != null else 0.0
	var height: float = pad * 2.0 + words_h + (cards_h + pad if cards_h > 0.0 else 0.0)
	var top: float = height * 0.5 - pad
	title.position = Vector3(0.0, top - title_h * 0.5, TEXT_Z_M)
	note.position = Vector3(0.0, top - title_h - pad * 0.5 - note_h * 0.5, TEXT_Z_M)
	if cards != null:
		cards.position = Vector3(0.0, top - words_h - pad, CARDS_Z_M)
	note.visible = notes != ""
	var color: Color = _look["main_color"] if data["main"] else (_look["button_color"] if data["selectable"] else _look["info_color"])
	var plate: MeshInstance3D = made.get_node(PLATE) as MeshInstance3D
	plate.material_override = HubFlat.material(color)
	plate.scale = Vector3(width, height, THICK_M)
	var edge_m: float = _look["edge_m"]
	var edge: MeshInstance3D = made.get_node(EDGE) as MeshInstance3D
	edge.scale = Vector3(width + edge_m * 2.0, height + edge_m * 2.0, THICK_M * 0.5)
	edge.visible = bool(data["selected"])
	return height


## The cards of button `made` (#2546), made the first time `wanted`; null
## when it has none and none are wanted, hidden when not wanted.
func _cards(made: Node3D, wanted: bool) -> HubDoorCards:
	var found: HubDoorCards = made.get_node_or_null(HubDoorCards.NODE_NAME) as HubDoorCards
	if found == null and wanted:
		found = HubDoorCards.new(_look, _shaft_look, _layers, _label, _height)
		made.add_child(found)
	if found != null and not wanted:
		found.show_cards([], 0.0)
		return null
	return found


## The first mine's cards drawn now (#2546), or null.
func cards() -> HubDoorCards:
	var mine: Node3D = button(HubDoor.FIRST_MINE)
	var found: HubDoorCards = mine.get_node_or_null(HubDoorCards.NODE_NAME) as HubDoorCards if mine != null else null
	return found if found != null and found.visible and mine.visible else null


## The id of the first mine's card the ray from `origin` along `direction`
## (room space) passes through, or "" (#2546).
func card_at(room: Node, origin: Vector3, direction: Vector3) -> String:
	var drawn: HubDoorCards = cards()
	return drawn.along(room, origin, direction) if drawn != null else ""


## The lines under button `data`: its notes, then for a shaft (the first mine,
## #1920) its risk and reward worded as the shaft panel words them.
static func notes_of(data: Dictionary, shaft_look: Dictionary) -> Array[String]:
	var out: Array[String] = []
	out.assign(data.get("notes", []))
	var risk: Dictionary = data.get("risk", {})
	if str(data.get("kind", "")) != "" and not risk.is_empty() and shaft_look.has("lines"):
		out.append(ShaftPanelLook.detail_line(shaft_look, risk, data.get("reward", [])))
	return out


func _label(part: String, font_size: int, color: Color, width: float) -> Label3D:
	var made: Label3D = Label3D.new()
	made.name = part
	made.pixel_size = float(_look["pixel_size"])
	made.font_size = font_size
	made.outline_size = 0
	made.shaded = false
	made.double_sided = false
	made.modulate = color
	made.layers = _layers
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	made.width = width / made.pixel_size
	made.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	made.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	made.set_meta(HubScreenMeasure.OWN_SPOT, true)  # Read from the door's spot (`problem`), not the seat.
	return made


## How tall `label`'s words stand wrapped to `width` metres, one line at least.
func _height(label: Label3D, width: float) -> float:
	var font: Font = ThemeDB.fallback_font
	var size: Vector2 = font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, width / label.pixel_size,
		label.font_size, -1, HubCardWords.WRAP_FLAGS)
	return maxf(size.y, font.get_height(label.font_size)) * label.pixel_size
