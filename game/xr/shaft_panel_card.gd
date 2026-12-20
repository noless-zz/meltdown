class_name ShaftPanelCard
extends Node3D

## One offered shaft on the shaft panel (#1320, RUN-2, GFX-2, ARC-5): a plate,
## the shaft's look as a small object of primitives, its short label, and a
## gauge per thing it changes, all from `ShaftPanelShapes`. A shaft with no
## look shows its full label and risk lines as text instead.
##
## Over each gauge stands what it means in words (#2566): "more robots +30%",
## "faster alarm +50%", from `ShaftPanelLines`, and a small square before the
## gauge, both coloured worse, better or usual, so the cost and the gain read
## without reading. The words replaced the gauge's name ("Robots") and its
## "x1.3" value; a gauge with no line keeps its name.
##
## The words take the card's whole width, and the square stands on the gauge's
## row where the name was, so the letters can be large enough to read from the
## seat (#2785, #1359). Each line sits just over its gauge and its mark, with
## its height measured from the font, so no line touches the gauge above.
##
## Everything draws unshaded over the fade quad without depth test, like the
## panel's words. Without depth test the order comes from `sorting_offset`:
## the plate first, then the look's parts in file order, then the gauges, then
## the words (`ShaftPanelWords`, which also keeps the name on one line, #2724).
##
## Only the look's own parts move, and only while the card is the pointed one
## and `play` is called (#2656, `ShaftPanelMotion`): the same nodes are placed
## again, so a moving card draws no more than a still one. A card that loses
## the pointer stops where it is and goes on from there, so nothing jumps. The
## plate, the gauges and the words never move (CMF-3, CMF-8).

const PART_OFFSET: float = 0.1
const PART_OFFSET_STEP: float = 0.005
const GAUGE_OFFSET: float = 0.4
const GAUGE_LABEL_PAD_M: float = 0.02
const MARK_WIDTH_M: float = 0.004
## The square before a gauge, on its row.
const ICON_M: float = 0.016
## Gap between the plate's edge and a gauge's words or square.
const LINE_INSET_M: float = 0.008
## Gap between a gauge's words and the gauge's mark under them.
const LINE_GAP_M: float = 0.003
## A gauge with words sits this much lower, into the room under the last
## gauge, so the first words clear the look's label.
const LINE_ROOM_M: float = 0.0135
## The gauge's mark stands this many times the gauge's height.
const MARK_HEIGHT: float = 1.5

var _shapes: ShaftPanelShapes
var _look: Dictionary
var _plate: MeshInstance3D
var _object: Node3D
var _look_key: String = "-"
var _lit: bool = false
## Seconds the look has moved.
var _played: float = 0.0
var _label: Label3D
var _detail: Label3D
var _gauge_nodes: Array[Dictionary] = []


func _init(shapes: ShaftPanelShapes, look: Dictionary) -> void:
	_shapes = shapes
	_look = look
	var plate_at: Vector3 = Vector3(0.0, -_shapes.lengths["plate_drop_m"], -0.01)
	_plate = _box("Plate", Vector3(shapes.plate_size_m.x, shapes.plate_size_m.y, 0.002), plate_at,
		shapes.colors["plate_color"], 0.0)
	_object = Node3D.new()
	_object.name = "Look"
	_object.position = Vector3(0.0, -_shapes.lengths["object_drop_m"], 0.0)
	add_child(_object)
	_label = _word("Label", shapes.name_font_size, HORIZONTAL_ALIGNMENT_CENTER)
	_detail = _word("Detail", look["detail_font_size"], HORIZONTAL_ALIGNMENT_CENTER)
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.width = shapes.plate_size_m.x * 0.9 / float(look["pixel_size"])
	_label.width = _detail.width


## Shows entry `index` of `model`, lit when it is the highlighted one.
func show_entry(model: ShaftPanelModel, index: int, lit: bool) -> void:
	var key: String = model.looks[index]
	_lit = lit
	var color: Color = _look["highlight_color"] if lit else _look["text_color"]
	_set_color(_plate, _shapes.colors["plate_lit_color"] if lit else _shapes.colors["plate_color"])
	if key != _look_key:
		_build_look(key)
	var drop: float = _shapes.lengths["object_drop_m"]
	var mark: String = _look["mark_text"] if lit else ""
	var words_at: Vector3 = Vector3(0.0, -drop - _shapes.lengths["label_drop_m"], 0.0)
	_detail.visible = key == ""
	if key != "":
		ShaftPanelWords.put_name(_label, mark, _shapes.looks[key]["label"], words_at, color)
	else:
		# The shaft's full label, a sentence, stands where the look would.
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ShaftPanelWords.put(_label, mark + model.labels[index], Vector3(0.0, -drop, 0.0), color)
		ShaftPanelWords.put(_detail, model.details[index], words_at, color)
	var gauges: Array = model.gauges[index]
	for i: int in _gauge_nodes.size():
		var shown: bool = i < gauges.size()
		for node: Node3D in (_gauge_nodes[i].values() as Array):
			node.visible = shown
		if shown:
			_show_gauge(i, gauges[i], color)


## Moves the look on by `seconds` while this is the pointed card; any other card holds still.
func play(seconds: float) -> void:
	if not _lit or seconds <= 0.0 or not _shapes.looks.has(_look_key):
		return
	_played += seconds
	_place_parts()


## Puts the look back as the file has it, for the next time the panel opens.
func rest() -> void:
	if _played == 0.0:
		return
	_played = 0.0
	_place_parts()


## Where each part of the look is now, in the card's look space, for tests and checks.
func part_places() -> Array[Transform3D]:
	var places: Array[Transform3D] = []
	for part: Node in _object.get_children():
		places.append((part as Node3D).transform)
	return places


## The look's label and each gauge's words, for tests: "label", then per
## gauge its line, or its name when it has none.
func texts() -> PackedStringArray:
	var shown: PackedStringArray = PackedStringArray([_label.text])
	if _detail.visible:
		shown.append(_detail.text)
	for nodes: Dictionary in _gauge_nodes:
		for part: String in ["line", "label"]:
			if (nodes[part] as Label3D).visible:
				shown.append((nodes[part] as Label3D).text)
	return shown


## Each shown gauge's words and their colour, then the square's colour, for
## tests: [[text, Color, Color], ...].
func lines_shown() -> Array[Array]:
	var shown: Array[Array] = []
	for nodes: Dictionary in _gauge_nodes:
		var line: Label3D = nodes["line"]
		if line.visible:
			var icon: MeshInstance3D = nodes["icon"]
			shown.append([line.text, line.modulate, (icon.material_override as StandardMaterial3D).albedo_color])
	return shown


## The fill length of each shown gauge, in metres, for tests.
func fill_lengths() -> Array[float]:
	var lengths: Array[float] = []
	for nodes: Dictionary in _gauge_nodes:
		var fill: MeshInstance3D = nodes["fill"]
		if fill.visible:
			lengths.append((fill.mesh as BoxMesh).size.x)
	return lengths


## The number of parts drawn for the look, 0 for a text row.
func part_count() -> int:
	return _object.get_child_count()


func _build_look(key: String) -> void:
	for child: Node in _object.get_children():
		_object.remove_child(child)
		child.free()
	_look_key = key
	_played = 0.0
	if key == "":
		return
	var parts: Array = _shapes.looks[key]["parts"]
	for i: int in parts.size():
		var part: Dictionary = parts[i]
		var instance: MeshInstance3D = MeshInstance3D.new()
		instance.name = "Part%d" % i
		instance.mesh = HubRoomParts.mesh(part["shape"], part["size"])
		instance.transform = part["at"]
		instance.material_override = flat_material(part["color"])
		instance.sorting_offset = PART_OFFSET + PART_OFFSET_STEP * i
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_object.add_child(instance)
	while _gauge_nodes.size() < _shapes.gauges.size():
		_gauge_nodes.append(_new_gauge(_gauge_nodes.size()))


func _place_parts() -> void:
	var parts: Array = _shapes.looks[_look_key]["parts"]
	for i: int in parts.size():
		var part: Dictionary = parts[i]
		if not (part["move"] as Dictionary).is_empty():
			(_object.get_child(i) as Node3D).transform = ShaftPanelMotion.at(part["at"], part["size"], part["move"], _played)


func _new_gauge(index: int) -> Dictionary:
	var length: float = _shapes.lengths["gauge_length_m"]
	var height: float = _shapes.lengths["gauge_height_m"]
	var nodes: Dictionary = {
		"back": _box("GaugeBack%d" % index, Vector3(length, height, 0.002), Vector3.ZERO,
			_shapes.colors["gauge_back_color"], GAUGE_OFFSET),
		"fill": _box("GaugeFill%d" % index, Vector3(length, height, 0.002), Vector3.ZERO, Color.WHITE,
			GAUGE_OFFSET + 0.05),
		"mark": _box("GaugeMark%d" % index, Vector3(MARK_WIDTH_M, height * MARK_HEIGHT, 0.002), Vector3.ZERO,
			_shapes.colors["mark_color"], GAUGE_OFFSET + 0.1),
		"label": _word("GaugeLabel%d" % index, _look["detail_font_size"], HORIZONTAL_ALIGNMENT_RIGHT),
		"icon": _box("GaugeIcon%d" % index, Vector3(ICON_M, ICON_M, 0.002), Vector3.ZERO, Color.WHITE,
			GAUGE_OFFSET + 0.1),
		"line": _word("GaugeLine%d" % index, _line_font_size(), HORIZONTAL_ALIGNMENT_LEFT),
	}
	return nodes


func _line_font_size() -> float:
	var lines: Variant = _look.get("lines")
	return float((lines as Dictionary)["font_size"]) if lines is Dictionary else ShaftPanelLines.FALLBACK["font_size"]


func _show_gauge(index: int, gauge: Dictionary, word_color: Color) -> void:
	var nodes: Dictionary = _gauge_nodes[index]
	var length: float = _shapes.lengths["gauge_length_m"]
	var left: float = _shapes.lengths["gauge_x_m"] - length * 0.5
	var y: float = -_shapes.lengths["object_drop_m"] - _shapes.lengths["gauge_drop_m"] \
		- _shapes.lengths["gauge_step_m"] * index
	var line: Dictionary = gauge["line"]
	if not line.is_empty():
		y -= LINE_ROOM_M
	(nodes["back"] as Node3D).position = Vector3(_shapes.lengths["gauge_x_m"], y, 0.0)
	var fill: MeshInstance3D = nodes["fill"]
	var fill_length: float = maxf(length * float(gauge["fill"]), 0.001)
	(fill.mesh as BoxMesh).size.x = fill_length
	fill.position = Vector3(left + fill_length * 0.5, y, 0.0)
	_set_color(fill, gauge["color"])
	(nodes["mark"] as Node3D).position = Vector3(left + length * float(gauge["mark"]), y, 0.0)
	var line_node: Label3D = nodes["line"]
	var icon: MeshInstance3D = nodes["icon"]
	icon.visible = not line.is_empty()
	line_node.visible = not line.is_empty()
	if line.is_empty():
		ShaftPanelWords.put(nodes["label"], gauge["label"], Vector3(left - GAUGE_LABEL_PAD_M, y, 0.0), word_color)
		return
	(nodes["label"] as Node3D).visible = false
	var line_y: float = y + _shapes.lengths["gauge_height_m"] * MARK_HEIGHT * 0.5 + LINE_GAP_M \
		+ ShaftPanelWords.height_m(line_node) * 0.5
	var edge: float = -_shapes.plate_size_m.x * 0.5 + LINE_INSET_M
	icon.position = Vector3(edge + ICON_M * 0.5, y, 0.0)
	_set_color(icon, line["color"])
	ShaftPanelWords.put(line_node, line["text"], Vector3(edge, line_y, 0.0), line["color"])


## An unshaded colour drawn over the fade quad, as the panel's words are.
static func flat_material(color: Color) -> StandardMaterial3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	made.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	made.no_depth_test = true
	made.render_priority = DestroyedScreen.RENDER_PRIORITY
	return made


static func _set_color(instance: MeshInstance3D, color: Color) -> void:
	(instance.material_override as StandardMaterial3D).albedo_color = color


func _box(box_name: String, size: Vector3, at: Vector3, color: Color, offset: float) -> MeshInstance3D:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = box_name
	instance.mesh = box
	instance.position = at
	instance.material_override = flat_material(color)
	instance.sorting_offset = offset
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _word(word_name: String, font_size: float, align: HorizontalAlignment) -> Label3D:
	var label: Label3D = ShaftPanelWords.label(word_name, font_size, _look["pixel_size"], align)
	add_child(label)
	return label
