class_name ShaftPanelVotes
extends Node3D

## The team's votes on the shaft panel (#3155, decision record 0024, RUN-1, MP-1):
## on each shaft's card a small plate per pilot who voted for it, "P2", counted
## from the host's 1 as in the lobby, and beside the title the whole seconds left.
## This pilot's own plate has the other colours, and `ShaftPanelPicks` writes
## "Your vote" over its card, so it is not told by colour alone.
##
## The plates stand in a column in the room left of the shaft's object, so a
## card keeps its places. The seconds are aligned left: the number changes where
## it stands, without a blink or a shift (CMF-3).
##
## It shows what the `ShaftPanelModel` holds (`votes`, `own_ship`,
## `seconds_left`) and reads no run. Nothing is made before there is a vote to
## show, so a solo panel draws what it did. Words, sizes, colours and places are
## data (ARC-4), checked by `ShaftPanelPicks.parse`.

## Over the gauges, under the words.
const CHIP_OFFSET: float = 0.5

var _look: Dictionary
var _pixel_size: float
var _plates: Array[MeshInstance3D] = []
var _names: Array[Label3D] = []
## The card each used plate stands on.
var _card_of: Array[int] = []
var _seconds: Label3D = null


## `look` as `ShaftPanelPicks.parse` gives it.
func _init(look: Dictionary, pixel_size: float) -> void:
	name = "Votes"
	_look = look
	_pixel_size = pixel_size


## Shows `model`'s votes on the cards whose top edges' middles are `card_tops`
## (none when the shafts are text rows), and the seconds left.
func show_votes(model: ShaftPanelModel, card_tops: Array[Vector3]) -> void:
	_card_of.clear()
	for card: int in card_tops.size():
		var ships: Array[int] = model.voters(card)
		for place: int in ships.size():
			_show_chip(card, card_tops[card], place, ships[place], ships[place] == model.own_ship)
	for i: int in _plates.size():
		_plates[i].visible = i < _card_of.size()
		_names[i].visible = i < _card_of.size()
	if model.seconds_left >= 0:
		if _seconds == null:
			_seconds = ShaftPanelWords.label("Seconds", float(_look["seconds_font_size"]), _pixel_size,
				HORIZONTAL_ALIGNMENT_LEFT)
			add_child(_seconds)
		ShaftPanelWords.put(_seconds, str(_look["seconds_text"]).replace(ShaftPanelPicks.SECONDS, str(model.seconds_left)),
			_look["seconds_position_m"], _look["seconds_color"])
	elif _seconds != null:
		_seconds.visible = false


## What the plates on card `index` say, top to bottom, for tests and checks.
func texts_on(index: int) -> PackedStringArray:
	var texts: PackedStringArray = PackedStringArray()
	for i: int in _card_of.size():
		if _card_of[i] == index:
			texts.append(_names[i].text)
	return texts


## The seconds as shown, "" while hidden, for tests and checks.
func seconds_text() -> String:
	return _seconds.text if _seconds != null and _seconds.visible else ""


## The seconds' label, or null before any was shown, for tests.
func seconds_label() -> Label3D:
	return _seconds


## The plates on card `index` as [plate, name], top to bottom, for tests.
func chips_on(index: int) -> Array[Array]:
	var chips: Array[Array] = []
	for i: int in _card_of.size():
		if _card_of[i] == index:
			chips.append([_plates[i], _names[i]])
	return chips


## What a text row says after its label: who voted for entry `index`, then the
## model's note; "" for neither.
static func row_words(look: Dictionary, model: ShaftPanelModel, index: int) -> String:
	var said: String = ""
	var pilots: PackedStringArray = PackedStringArray()
	for ship: int in model.voters(index):
		pilots.append(pilot_name(look, ship))
	if not pilots.is_empty():
		said = " - " + str(look["row_text"]).replace(ShaftPanelPicks.PILOTS, ", ".join(pilots))
	return said + (" - " + model.note if index == model.noted else "")


static func pilot_name(look: Dictionary, ship: int) -> String:
	return str(look["chip_text"]).replace(ShaftPanelPicks.NUMBER, str(ship + 1))


func _show_chip(card: int, top: Vector3, place: int, ship: int, own: bool) -> void:
	var index: int = _card_of.size()
	if index == _plates.size():
		_add_chip()
	_card_of.append(card)
	var from_top: Vector2 = _look["chip_position_m"]
	var at: Vector3 = top + Vector3(from_top.x, from_top.y - float(_look["chip_step_m"]) * place, 0.0)
	_plates[index].position = at
	(_plates[index].material_override as StandardMaterial3D).albedo_color = _look["own_chip_color" if own else "chip_color"]
	ShaftPanelWords.put(_names[index], pilot_name(_look, ship), at, _look["own_chip_text_color" if own else "chip_text_color"])


func _add_chip() -> void:
	var size: Vector2 = _look["chip_size_m"]
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(size.x, size.y, 0.002)
	var plate: MeshInstance3D = MeshInstance3D.new()
	plate.name = "Chip%d" % _plates.size()
	plate.mesh = box
	plate.material_override = ShaftPanelCard.flat_material(_look["chip_color"])
	plate.sorting_offset = CHIP_OFFSET
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate)
	_plates.append(plate)
	var words: Label3D = ShaftPanelWords.label("ChipName%d" % _names.size(), float(_look["chip_font_size"]), _pixel_size,
		HORIZONTAL_ALIGNMENT_CENTER)
	add_child(words)
	_names.append(words)
