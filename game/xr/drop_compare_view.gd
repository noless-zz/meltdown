class_name DropCompareView
extends Node3D

## Draws `DropCompare` on the cockpit console (#1919, SLV-1, CMB-1, CMF-4):
## a dark plate at the look's yaw and pitch, `lift_m` nearer than the console
## read-outs, so it sits over the console of every preset and moves only with the
## cockpit frame (CMF-8). From the top: the drop's name, its roll's tag and
## the slot compared with, in words at the read-outs' caption size; then one
## row per changed number at their value size, the larger: a better or worse
## mark (a shape, not only a colour), the number's name, and "before > after"
## in the better or worse colour. Words wrap at the look's `text_limit`, so no
## line is longer. Hidden while the pop-up is closed. View only (ARC-3).

const NODE_NAME: String = "DropCompare"
const PLATE_COLOR: Color = ConsoleReadouts.PLATE_COLOR
const MARGIN_SHARE: float = 0.6
const LINE_SHARE: float = 1.45
const DEFAULT_DISTANCE_M: float = 0.4

var look: DropCompareLook
var distance_m: float = DEFAULT_DISTANCE_M
## Each drawn text line, top to bottom; tests read them.
var drawn_lines: Array[String] = []
## The plate's size, metres.
var plate_size: Vector2 = Vector2.ZERO
## The marks drawn, top to bottom: true for better.
var drawn_marks: Array[bool] = []
## Times the contents were rebuilt; read by tests only.
var rebuilds: int = 0

var _key: String = "-"
var _plate: MeshInstance3D = null
var _content: Node3D = null


func _init(p_look: DropCompareLook, p_distance_m: float = DEFAULT_DISTANCE_M) -> void:
	name = NODE_NAME
	look = p_look
	distance_m = p_distance_m
	transform = Transform3D(CockpitGeometry.facing_basis(look.numbers["yaw_deg"], look.numbers["pitch_deg"]),
		CockpitGeometry.direction(look.numbers["yaw_deg"], look.numbers["pitch_deg"]) * distance_m)
	_plate = MeshInstance3D.new()
	_plate.name = "Plate"
	_plate.mesh = BoxMesh.new()
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = PLATE_COLOR
	_plate.material_override = material
	_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_plate)
	visible = false


## The pop-up under `frame` (built on first use, at its read-outs' distance)
## showing `compare`; nothing without a frame.
static func feed(frame: Node3D, compare: DropCompare) -> DropCompareView:
	if frame == null or compare == null:
		return null
	var view: DropCompareView = frame.get_node_or_null(NODE_NAME) as DropCompareView
	if view == null:
		var readouts: ConsoleReadouts = ConsoleReadouts.of_frame(frame)
		var distance: float = (readouts.readouts[0].distance_m \
			if readouts != null and not readouts.readouts.is_empty() else DEFAULT_DISTANCE_M) - compare.look.numbers["lift_m"]
		view = DropCompareView.new(compare.look, distance)
		frame.add_child(view)
	view.show_compare(compare)
	return view


func show_compare(compare: DropCompare) -> void:
	visible = compare.is_open
	var key: String = "|".join(PackedStringArray(compare.lines()))
	if key == _key:
		return
	_key = key
	_build(compare)


## `text` broken at spaces into lines of at most `limit` characters; a longer
## word is cut.
static func wrapped(text: String, limit: int) -> Array[String]:
	var out: Array[String] = []
	var line: String = ""
	for word: String in text.split(" ", false):
		var piece: String = word.substr(0, limit)
		if line == "":
			line = piece
		elif line.length() + 1 + piece.length() <= limit:
			line += " " + piece
		else:
			out.append(line)
			line = piece
	if line != "":
		out.append(line)
	return out


func _build(compare: DropCompare) -> void:
	rebuilds += 1
	if _content != null:
		remove_child(_content)
		_content.free()
	_content = Node3D.new()
	_content.name = "Content"
	add_child(_content)
	drawn_lines.clear()
	drawn_marks.clear()
	if not compare.is_open:
		plate_size = Vector2.ZERO
		return
	var limit: int = look.text_limit()
	var word_size: float = ConsoleFaceView.size_for(ConsoleReadouts.LABEL_DEG, distance_m)
	var value_size: float = ConsoleFaceView.size_for(ConsoleReadouts.VALUE_DEG, distance_m)
	var width: float = look.numbers["width_m"]
	var margin: float = value_size * MARGIN_SHARE
	var left: float = -width * 0.5 + margin
	var right: float = width * 0.5 - margin
	# Each line: [text, text height, colour, mark (0 none, 1 better, -1 worse), number text].
	var lines: Array[Array] = []
	var heading: Array[String] = wrapped(compare.title, limit)
	if compare.tag != "":
		heading.append_array(wrapped(compare.tag, limit))
	heading.append(look.texts["slot_text"].replace("{slot}", str(compare.slot + 1)).substr(0, limit))
	for text: String in heading:
		lines.append([text, word_size, look.colors["text_color"], 0, ""])
	for row: Dictionary in compare.rows:
		if row["key"] == "":
			lines.append([str(row["label"]).substr(0, limit), value_size, look.colors["text_color"], 0, ""])
			continue
		var color: Color = look.colors["better_color" if row["better"] else "worse_color"]
		lines.append([row["label"], value_size, color, 1 if row["better"] else -1, "%s > %s" % [row["before"], row["after"]]])
	var height: float = margin * 2.0
	for line: Array in lines:
		height += float(line[1]) * LINE_SHARE
	plate_size = Vector2(width, height)
	_plate.transform = Transform3D(Basis.from_scale(Vector3(width, height, ConsoleReadouts.PLATE_DEPTH_M)),
		Vector3(0.0, 0.0, -ConsoleReadouts.PLATE_DEPTH_M * 0.5))
	var y: float = height * 0.5 - margin
	for line: Array in lines:
		var step: float = float(line[1]) * LINE_SHARE
		var middle: float = y - step * 0.5
		var x: float = left
		if int(line[3]) != 0:
			var mark: HubIcon = HubIcon.new(look.icons["better_mark" if int(line[3]) > 0 else "worse_mark"], value_size)
			mark.name = "Mark%d" % drawn_marks.size()
			mark.position = Vector3(left + value_size * 0.5, middle, ConsoleReadouts.TEXT_LIFT_M)
			_content.add_child(mark)
			drawn_marks.append(int(line[3]) > 0)
			x += value_size * 1.3
		_content.add_child(_label(line[0], float(line[1]), line[2], Vector3(x, middle, ConsoleReadouts.TEXT_LIFT_M),
			HORIZONTAL_ALIGNMENT_LEFT))
		drawn_lines.append(line[0])
		if line[4] != "":
			_content.add_child(_label(line[4], float(line[1]), line[2],
				Vector3(right, middle, ConsoleReadouts.TEXT_LIFT_M), HORIZONTAL_ALIGNMENT_RIGHT))
			drawn_lines.append(line[4])
		y -= step


func _label(text: String, size: float, color: Color, at: Vector3, align: HorizontalAlignment) -> Label3D:
	var label: Label3D = Label3D.new()
	label.text = text
	label.font_size = ConsoleReadouts.FONT_SIZE
	label.pixel_size = size / float(ConsoleReadouts.FONT_SIZE)
	label.horizontal_alignment = align
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.modulate = color
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	label.position = at
	return label
