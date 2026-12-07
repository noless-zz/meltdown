extends RefCounted

## The drop comparison as drawn on the console (#1919, SLV-1, CMB-1, CMF-4):
## on all four cockpits it sits on the console clear of every read-out, gauge,
## the map and the climb view, and in front of any dash fitting it covers; its words are no smaller than the
## read-outs' captions and its numbers as large as their values; no line is
## longer than the look's text limit and every row's name and numbers fit the
## plate, even for the longest shipped name with four modifiers; better and
## worse differ in shape; and it hides when the pop-up closes.

const COCKPITS: Array[String] = ["anchored", "guided", "open", "glass"]
## Clear space kept around the pop-up, degrees.
const GAP_DEG: float = 0.5
## How far in front of a console fitting the plate must hang to cover it, metres.
const FRONT_M: float = 0.005


static func _path(cockpit: String) -> String:
	return "res://xr/cockpits/%s.json" % cockpit


## The widest content the shipped data can give: the longest weapon name,
## four modifiers' tags and every row, before and after at their widest.
static func _widest(look: DropCompareLook) -> DropCompare:
	var compare: DropCompare = DropCompare.new(look)
	var longest: String = ""
	for file: String in DirAccess.get_files_at("res://data/weapons"):
		if file.ends_with(".json"):
			var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons".path_join(file)))
			if data is Dictionary and str((data as Dictionary).get("name", "")).length() > longest.length():
				longest = str(data["name"])
	var tags: PackedStringArray = []
	var rolls: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/loot/primary_rolls.json"))
	for modifier: Dictionary in rolls["modifiers"]:
		tags.append(str(modifier["tag"]))
	compare.is_open = true
	compare.title = longest
	compare.tag = " ".join(tags.slice(0, 4))
	compare.slot = 1
	for index: int in look.rows.size():
		var row: Dictionary = look.rows[index]
		compare.rows.append({"key": row["key"], "label": row["label"], "before": "88.8", "after": "888.8",
			"better": index % 2 == 0, "had": true})
	return compare


## The frame of `cockpit`'s console read-outs, as the cockpit frame holds them.
static func _frame(cockpit: String) -> Node3D:
	var frame: Node3D = Node3D.new()
	frame.add_child(ConsoleReadouts.new(CockpitSpec.load_file(_path(cockpit)).readouts))
	return frame


## [yaw, pitch] centre and half sizes, degrees, of a flat piece `size` across at `distance`.
static func _box(yaw: float, pitch: float, size: Vector2, distance: float) -> Rect2:
	var half: Vector2 = Vector2(rad_to_deg(atan(size.x * 0.5 / distance)), rad_to_deg(atan(size.y * 0.5 / distance)))
	return Rect2(Vector2(yaw, pitch) - half, half * 2.0)


func test_it_hides_until_open_and_after_closing() -> String:
	var frame: Node3D = _frame("glass")
	var compare: DropCompare = DropCompare.new()
	var view: DropCompareView = DropCompareView.feed(frame, compare)
	var problem: String = ""
	if view == null or view.visible:
		problem = "the closed pop-up is drawn"
	compare = _widest(compare.look)
	view = DropCompareView.feed(frame, compare)
	if problem == "" and (not view.visible or view.drawn_lines.is_empty()):
		problem = "the open pop-up is not drawn"
	if problem == "" and frame.get_children().filter(func(n: Node) -> bool: return n is DropCompareView).size() != 1:
		problem = "a second pop-up was built"
	compare.is_open = false
	DropCompareView.feed(frame, compare)
	if problem == "" and view.visible:
		problem = "the pop-up stayed after closing"
	frame.free()
	return problem


func test_every_line_fits_and_reads_on_every_cockpit() -> String:
	var font: Font = ThemeDB.fallback_font
	for cockpit: String in COCKPITS:
		var frame: Node3D = _frame(cockpit)
		var compare: DropCompare = _widest(DropCompareLook.load_file())
		var view: DropCompareView = DropCompareView.feed(frame, compare)
		var problem: String = _fits(view, font)
		frame.free()
		if problem != "":
			return "%s: %s" % [cockpit, problem]
	return ""


static func _fits(view: DropCompareView, font: Font) -> String:
	var limit: int = view.look.text_limit()
	for line: String in view.drawn_lines:
		if line.length() > limit:
			return "\"%s\" is longer than %d characters" % [line, limit]
	var content: Node3D = view.get_node("Content")
	var half_width: float = view.plate_size.x * 0.5
	var spans: Dictionary[float, Array] = {}
	for child: Node in content.get_children():
		if child is Label3D:
			var label: Label3D = child
			var angle: float = ConsoleReadouts.text_angle_deg(label, view.distance_m)
			if angle < ConsoleReadouts.LABEL_DEG - 0.01:
				return "\"%s\" is %.2f degrees tall, under the captions' %.2f" % [label.text, angle, ConsoleReadouts.LABEL_DEG]
			var width: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x * label.pixel_size
			var from: float = label.position.x if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT else label.position.x - width
			if from < -half_width or from + width > half_width:
				return "\"%s\" runs off the plate" % label.text
			var row: float = snappedf(label.position.y, 0.0001)
			for other: Vector2 in spans.get(row, []):
				if from < other.y and other.x < from + width:
					return "\"%s\" meets another text on its row" % label.text
			if not spans.has(row):
				spans[row] = []
			spans[row].append(Vector2(from, from + width))
	if not view.drawn_marks.has(true) or not view.drawn_marks.has(false):
		return "better and worse were not both marked: %s" % [view.drawn_marks]
	var better: Dictionary = view.look.icons["better_mark"]
	var worse: Dictionary = view.look.icons["worse_mark"]
	var shapes: Array[String] = []
	for icon: Dictionary in [better, worse]:
		var shape: String = ""
		for part: Dictionary in icon["parts"]:
			shape += "%s %s %s %s;" % [part["shape"], part["size"], part["at"], part["turn_deg"]]
		shapes.append(shape)
	if shapes[0] == shapes[1]:
		return "better and worse marks differ only in colour"
	return ""


func test_it_sits_clear_of_everything_on_the_console() -> String:
	var look: DropCompareLook = DropCompareLook.load_file()
	for cockpit: String in COCKPITS:
		var frame: Node3D = _frame(cockpit)
		var view: DropCompareView = DropCompareView.feed(frame, _widest(look))
		var view_distance: float = view.distance_m
		var mine: Rect2 = _box(look.numbers["yaw_deg"], look.numbers["pitch_deg"], view.plate_size, view.distance_m) \
			.grow(GAP_DEG)
		frame.free()
		var spec: CockpitSpec = CockpitSpec.load_file(_path(cockpit))
		var others: Dictionary[String, Rect2] = {}
		for readout: CockpitReadout in spec.readouts:
			others["read-out " + readout.id] = _box(readout.yaw_deg, readout.pitch_deg, readout.size_m, readout.distance_m)
		for gauge: CockpitInstrument in spec.instruments:
			others["gauge " + gauge.id] = _box(gauge.yaw_deg, gauge.pitch_deg, gauge.size_m, gauge.distance_m)
		for index: int in spec.dash.size():
			var piece: CockpitDashPiece = spec.dash[index]
			# A fitting the plate hangs in front of is covered, not met.
			if view_distance < piece.distance_m - piece.size_m.z * 0.5 - FRONT_M:
				continue
			others["dash piece %d" % index] = _box(piece.yaw_deg, piece.pitch_deg,
				Vector2(piece.size_m.x, piece.size_m.y), piece.distance_m)
		var map: CockpitMapMount = spec.map_mount
		others["map"] = _box(map.yaw_deg, map.pitch_deg, Vector2.ONE * map.size_m, map.distance_m)
		var climb: ClimbViewMount = ClimbViewMount.for_file(_path(cockpit))
		others["climb view"] = _box(climb.yaw_deg, climb.pitch_deg, Vector2.ONE * climb.size_m, climb.distance_m)
		for what: String in others:
			if mine.intersects(others[what]):
				return "%s: the pop-up meets the %s" % [cockpit, what]
	return ""
