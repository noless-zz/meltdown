class_name HubDoorCards
extends Node3D

## The first mine's cards on the hangar door (#2546, RUN-8, CRW-2, ARC-3): the
## three offered shafts side by side, each a plate with its short name and
## what it changes, one line each, worded as the between-level shaft panel's
## cards word them (`ShaftPanelLook.detail_line`, #2566), then "Random" across
## their width below. The rest of the shaft's label ("few robots, jumpy
## alarm") is left off the card, as the shaft panel's card leaves it off: it
## said less than the lines, sometimes the opposite, and three lines plus it
## ran past the door. The card selected at a door station is framed; the shaft the door
## names now (picked, or the seed's once revealed) has its own plate colour.
## Split from `HubDoorPanel` to keep that file short. It draws only: it writes
## no simulation state (MP-2) and reads no comfort setting (ARC-3).

const NODE_NAME: String = "Cards"
const CARD_PREFIX: String = "Card_"

## The cards drawn now (`HubDoor.cards`), in order; [] before the first.
var shown: Array = []

var _look: Dictionary
var _shaft_look: Dictionary
var _layers: int
var _make_label: Callable
var _measure: Callable


## `make_label(part, font_size, color, width)` makes a label as the panel's
## own; `measure(label, width)` gives its wrapped height in metres.
func _init(look: Dictionary, shaft_look: Dictionary, layers: int, make_label: Callable, measure: Callable) -> void:
	name = NODE_NAME
	_look = look
	_shaft_look = shaft_look
	_layers = layers
	_make_label = make_label
	_measure = measure


## Lays `cards` out `width` metres wide from this node's origin down; their
## height in metres, 0 for none.
func show_cards(cards: Array, width: float) -> float:
	shown = cards.duplicate(true)
	visible = not cards.is_empty()
	for child: Node in get_children():
		(child as Node3D).visible = false
	if cards.is_empty():
		return 0.0
	var gap: float = float(_look["card_gap_m"])
	var shafts: int = cards.size() - 1
	var card_w: float = (width - gap * float(shafts - 1)) / float(maxi(shafts, 1))
	var row_h: float = 0.0
	for i: int in shafts:
		row_h = maxf(row_h, _fill(_card(cards[i]), cards[i], card_w))
	for i: int in shafts:
		var made: Node3D = card(str(cards[i]["id"]))
		_size(made, card_w, row_h)
		made.position = Vector3(-width * 0.5 + card_w * 0.5 + (card_w + gap) * float(i), -row_h * 0.5, 0.0)
	var last: Dictionary = cards[shafts]
	var random: Node3D = _card(last)
	var random_h: float = _fill(random, last, width)
	_size(random, width, random_h)
	random.position = Vector3(0.0, -row_h - gap - random_h * 0.5, 0.0)
	return row_h + gap + random_h


## Card `id` drawn now, or null.
func card(id: String) -> Node3D:
	var found: Node3D = get_node_or_null(NodePath(CARD_PREFIX + id)) as Node3D
	return found if found != null and found.visible else null


## The id of the card under `at`, a point in this node's parent's plane
## (x right, y up), or "".
func card_at(at: Vector2) -> String:
	for data: Dictionary in shown:
		var made: Node3D = card(str(data["id"]))
		if made == null:
			continue
		var plate: Node3D = made.get_node(HubDoorPanel.PLATE) as Node3D
		var centre: Vector2 = Vector2(position.x + made.position.x, position.y + made.position.y)
		var half: Vector2 = Vector2(plate.scale.x, plate.scale.y) * 0.5
		if Rect2(centre - half, half * 2.0).has_point(at):
			return str(data["id"])
	return ""


## The id of the card the ray from `origin` along `direction` (in the space
## of `room`) passes through, or "": the ray meets the door's face, whose +z
## points into the room, and the point is looked up on the cards.
func along(room: Node, origin: Vector3, direction: Vector3) -> String:
	var button: Node3D = get_parent() as Node3D
	var face: Node3D = button.get_parent() as Node3D if button != null else null
	if face == null:
		return ""
	var to_face: Transform3D = HubScreenMeasure.in_space_of(face, room).affine_inverse()
	var from: Vector3 = to_face * origin
	var way: Vector3 = to_face.basis * direction
	if absf(way.z) < 0.000001 or -from.z / way.z <= 0.0:
		return ""
	var hit: Vector3 = from + way * (-from.z / way.z)
	return card_at(Vector2(hit.x - button.position.x, hit.y - button.position.y))


## The action of card `id` as drawn, or {}.
func action_of(id: String) -> Dictionary:
	for data: Dictionary in shown:
		if str(data["id"]) == id:
			return (data["action"] as Dictionary).duplicate()
	return {}


## Whether card `id` is framed as selected.
func is_selected(id: String) -> bool:
	return card(id) != null and (card(id).get_node(HubDoorPanel.EDGE) as Node3D).visible


## The texts drawn on card `id`: its title, then the lines under it.
func texts(id: String) -> PackedStringArray:
	if card(id) == null:
		return PackedStringArray()
	return PackedStringArray([(card(id).get_node(HubDoorPanel.TITLE) as Label3D).text,
		(card(id).get_node(HubDoorPanel.NOTE) as Label3D).text])


func _card(data: Dictionary) -> Node3D:
	var id: String = str(data["id"])
	var made: Node3D = get_node_or_null(NodePath(CARD_PREFIX + id)) as Node3D
	if made == null:
		made = Node3D.new()
		made.name = CARD_PREFIX + id
		made.add_child(HubFlat.box(Vector3(0.0, 0.0, -HubDoorPanel.THICK_M * 0.25), Vector3.ONE, _look["button_color"],
			_layers, HubDoorPanel.PLATE))
		made.add_child(HubFlat.box(Vector3(0.0, 0.0, -HubDoorPanel.THICK_M * 0.5), Vector3.ONE, _look["selected_color"],
			_layers, HubDoorPanel.EDGE))
		made.add_child(_make_label.call(HubDoorPanel.TITLE, int(_look["card_title_font_size"]), _look["title_color"], 1.0))
		made.add_child(_make_label.call(HubDoorPanel.NOTE, int(_look["card_note_font_size"]), _look["note_color"], 1.0))
		add_child(made)
	made.visible = true
	return made


## Fills `made` from `data` wrapped to `width` metres; its height in metres.
func _fill(made: Node3D, data: Dictionary, width: float) -> float:
	var pad: float = float(_look["card_pad_m"])
	var inner: float = width - pad * 2.0
	var title: Label3D = made.get_node(HubDoorPanel.TITLE) as Label3D
	var note: Label3D = made.get_node(HubDoorPanel.NOTE) as Label3D
	var notes: String = "\n".join(card_notes(data, _shaft_look))
	for each: Array in [[title, str(data["text"])], [note, notes]]:
		var label: Label3D = each[0]
		label.width = inner / label.pixel_size
		if label.text != str(each[1]):
			label.text = str(each[1])  # Label3D rebuilds its glyphs on every assignment.
	var title_h: float = _measure.call(title, inner)
	var note_h: float = _measure.call(note, inner) if notes != "" else 0.0
	note.visible = notes != ""
	made.set_meta("title_h", title_h)
	made.set_meta("note_h", note_h)
	var plate: MeshInstance3D = made.get_node(HubDoorPanel.PLATE) as MeshInstance3D
	plate.material_override = HubFlat.material(_look["card_picked_color"] if data.get("picked", false) else _look["card_color"])
	(made.get_node(HubDoorPanel.EDGE) as Node3D).visible = bool(data["selected"])
	return pad * 2.0 + title_h + (note_h + pad * 0.5 if notes != "" else 0.0)


## The lines under card `data`: a shaft's changes alone (#2566), or the
## Random card's notes.
static func card_notes(data: Dictionary, shaft_look: Dictionary) -> Array[String]:
	var risk: Dictionary = data.get("risk", {})
	if str(data.get("kind", "")) == "" or risk.is_empty() or not shaft_look.has("lines"):
		return HubDoorPanel.notes_of(data, shaft_look)
	var out: Array[String] = [ShaftPanelLook.detail_line(shaft_look, risk, data.get("reward", []))]
	return out


## Sizes `made`'s plate and frame to `width` by `height` and sets its words from the top.
func _size(made: Node3D, width: float, height: float) -> void:
	var pad: float = float(_look["card_pad_m"])
	var title_h: float = made.get_meta("title_h")
	var note_h: float = made.get_meta("note_h")
	var top: float = height * 0.5 - pad
	(made.get_node(HubDoorPanel.TITLE) as Node3D).position = Vector3(0.0, top - title_h * 0.5, HubDoorPanel.TEXT_Z_M)
	(made.get_node(HubDoorPanel.NOTE) as Node3D).position = Vector3(0.0, top - title_h - pad * 0.5 - note_h * 0.5,
		HubDoorPanel.TEXT_Z_M)
	(made.get_node(HubDoorPanel.PLATE) as Node3D).scale = Vector3(width, height, HubDoorPanel.THICK_M * 0.5)
	var edge_m: float = float(_look["edge_m"]) * 0.6
	(made.get_node(HubDoorPanel.EDGE) as Node3D).scale = Vector3(width + edge_m * 2.0, height + edge_m * 2.0,
		HubDoorPanel.THICK_M * 0.25)
