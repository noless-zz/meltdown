extends RefCounted

## The name on a shaft card (#2724, RUN-1, GFX-2, ARC-4): one line inside its
## card, clear of everything else on it, in the same place whether or not the
## card is pointed at, and large enough to read. Every shipped shaft is tried,
## so a later, longer name fails here and not in the headset.

const CHECK: GDScript = preload("res://acceptance/checks/shaft_words_check.gd")
const RUN_SEED: int = 12345
## Least gap between a name and its plate's edge, metres.
const EDGE_M: float = 0.01
## Two places this near are the same, metres.
const SAME_M: float = 0.0001
## Times within a movement's longest round at which the look is measured.
const MOMENTS: int = 48
const ROUND_SECONDS: float = 12.0


static func _kinds() -> Array[String]:
	var offer: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string("res://data/run/shafts.json"))
	var kinds: Array[String] = []
	kinds.assign(offer.kinds)
	return kinds


## A panel showing every shipped shaft, the caller's to free.
static func _panel(shapes: ShaftPanelShapes) -> ShaftPanel:
	return ShaftPanel.new(ShaftPanelLook.load_file(), shapes)


static func _model(shapes: ShaftPanelShapes) -> ShaftPanelModel:
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77)
	return ShaftPanelModel.build(_kinds(), run.shafts, ShaftPanelLook.load_file(), shapes)


static func _name_of(card: ShaftPanelCard) -> Label3D:
	return card.get_node("Label") as Label3D


## The flat box `node` fills in its card's space, seen from the front.
static func _front(at: Transform3D, node: MeshInstance3D) -> Rect2:
	var space: AABB = at * node.mesh.get_aabb()
	return Rect2(space.position.x, space.position.y, space.size.x, space.size.y)


## What is wrong with the name on `card`, or "".
static func _name_problem(card: ShaftPanelCard, shapes: ShaftPanelShapes) -> String:
	var name_label: Label3D = _name_of(card)
	var box: Rect2 = ShaftPanelWords.box(name_label)
	var plate: Rect2 = Rect2(Vector2(-shapes.plate_size_m.x * 0.5, -shapes.lengths["plate_drop_m"]
		- shapes.plate_size_m.y * 0.5), shapes.plate_size_m)
	if not plate.grow(-EDGE_M).encloses(box):
		return "\"%s\" takes %s, its plate is %s" % [name_label.text, box, plate]
	if name_label.autowrap_mode != TextServer.AUTOWRAP_OFF or name_label.text.contains("\n"):
		return "\"%s\" may take a second line" % name_label.text
	var overlap: String = ShaftPanelWords.overlap(card)
	if overlap != "":
		return overlap
	for child: Node in card.get_children():
		var drawn: MeshInstance3D = child as MeshInstance3D
		if drawn != null and drawn.visible and drawn.name != "Plate" and box.intersects(_front(drawn.transform, drawn)):
			return "\"%s\" lies over %s" % [name_label.text, drawn.name]
	var look: Node3D = card.get_node("Look") as Node3D
	for part: Node in look.get_children():
		var drawn: MeshInstance3D = part as MeshInstance3D
		if box.intersects(_front(look.transform * drawn.transform, drawn)):
			return "\"%s\" lies over the picture's %s" % [name_label.text, drawn.name]
	return ""


## The first problem over every shaft, marked and not, and all through the
## pointed card's movement.
static func _first_problem(shapes: ShaftPanelShapes) -> String:
	var model: ShaftPanelModel = _model(shapes)
	var panel: ShaftPanel = _panel(shapes)
	var problem: String = ""
	for pointed: int in model.shaft_count:
		model.highlight = pointed
		panel.show_model(model, true)
		for moment: int in MOMENTS:
			problem = _name_problem(panel.cards()[pointed], shapes)
			if problem != "":
				break
			panel.cards()[pointed].play(ROUND_SECONDS / MOMENTS)
		for card: ShaftPanelCard in panel.cards():
			if problem == "":
				problem = _name_problem(card, shapes)
		if problem != "":
			break
	panel.free()
	return problem


func test_every_name_fits_its_card_and_lies_over_nothing() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	if _model(shapes).looks.has("") or _model(shapes).shaft_count != _kinds().size():
		return "not every shipped shaft is drawn as a thing"
	return _first_problem(shapes)


func test_a_longer_name_or_a_larger_size_is_refused() -> String:
	var text: String = FileAccess.get_file_as_string(ShaftPanelShapes.DEFAULT_FILE)
	var cases: Dictionary[String, String] = {
		text.replace("\"Coolant sump\"", "\"Deep coolant sump\""): "its plate is",
		text.replace("\"name_font_size\": 42", "\"name_font_size\": 60"): "its plate is",
	}
	for edited: String in cases:
		var shapes: ShaftPanelShapes = ShaftPanelShapes.parse(edited)
		if edited == text or shapes.error != "":
			return "the edited file is unchanged or was refused: %s" % shapes.error
		var problem: String = _first_problem(shapes)
		if problem == "" or not problem.contains(cases[edited]):
			return "expected a problem saying \"%s\", got \"%s\"" % [cases[edited], problem]
	for size: String in ["4", "\"big\"", "true"]:
		var refused: String = ShaftPanelShapes.parse(text.replace("\"name_font_size\": 42", "\"name_font_size\": " + size)).error
		if not refused.contains("name_font_size"):
			return "a name size of %s gave the error \"%s\"" % [size, refused]
	return ""


func test_the_name_stays_where_it_is_when_the_pointer_comes_and_goes() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	var model: ShaftPanelModel = _model(shapes)
	var panel: ShaftPanel = _panel(shapes)
	var mark: String = ShaftPanelLook.load_file()["mark_text"]
	var problem: String = ""
	for i: int in model.shaft_count:
		var boxes: Array[Rect2] = []
		var sizes: Array[int] = []
		for pointed: int in [(i + 1) % model.shaft_count, i, (i + 1) % model.shaft_count]:
			model.highlight = pointed
			panel.show_model(model, true)
			var name_label: Label3D = _name_of(panel.cards()[i])
			var box: Rect2 = ShaftPanelWords.box(name_label)
			if name_label.text.begins_with(mark) != (pointed == i):
				problem = "\"%s\" is marked wrongly" % name_label.text
			if pointed == i:  # Only the name itself, without the mark before it.
				var name_m: float = ShaftPanelWords.width_m(name_label, name_label.text.trim_prefix(mark))
				box = Rect2(box.end.x - name_m, box.position.y, name_m, box.size.y)
			boxes.append(box)
			sizes.append(name_label.font_size)
		for later: int in [1, 2]:
			if sizes[later] != sizes[0] or (boxes[later].position - boxes[0].position).length() > SAME_M \
					or (boxes[later].size - boxes[0].size).length() > SAME_M:
				problem = "%s goes from %s at size %d to %s at size %d" % [model.kinds[i], boxes[0], sizes[0],
					boxes[later], sizes[later]]
	for card: ShaftPanelCard in panel.cards():
		if _name_of(card).font_size != _name_of(panel.cards()[0]).font_size:
			problem = "the cards' names differ in size"
	panel.free()
	return problem


func test_the_names_letters_are_large_enough_at_the_panels_distance() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	var screen: Dictionary = HubScreenLook.load_file()
	var run: RunWiring = RunWiring.new(RUN_SEED, null, func() -> int: return 77)
	var shown: int = 0
	# As many side by side as a run ever offers: the outer ones are the furthest.
	var offered: Array[String] = _kinds().slice(0, run.shafts.offer_max)
	var panel: ShaftPanel = _panel(shapes)
	panel.show_model(ShaftPanelModel.build(offered, run.shafts, ShaftPanelLook.load_file(), shapes), true)
	var problem: String = ""
	for card: ShaftPanelCard in panel.cards():
		var name_label: Label3D = _name_of(card)
		var cap_m: float = HubScreenMeasure.cap_height_m(name_label.font_size, name_label.pixel_size,
			screen["cap_height_ratio"])
		var degrees: float = HubScreenMeasure.angle_deg(cap_m, (card.position + name_label.position).length())
		shown += 1
		if degrees < float(screen["min_text_deg"]):
			problem = "\"%s\" is %.2f degrees tall, at least %s wanted" % [name_label.text, degrees, screen["min_text_deg"]]
	panel.free()
	return problem if shown == offered.size() else "%d cards shown" % shown


func test_the_acceptance_step_fails_on_words_over_each_other() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED)
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	var rig: Node3D = Node3D.new()
	choice.attach(rig)
	choice.dig = null  # Drives the panel alone, without the dig before it (#1959).
	choice.open(run, {})
	choice.update(run, false, Transform3D.IDENTITY, true)
	var clear: Array = CHECK.judge_open(choice, run.shafts, {})
	# The name as it was: wrapped to a second line when it ran out of width.
	var name_label: Label3D = _name_of(choice.panel.cards()[0])
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_label.width = ShaftPanelWords.width_m(name_label, name_label.text) / name_label.pixel_size - 1.0
	var wrapped: Array = CHECK.judge_open(choice, run.shafts, {})
	rig.free()
	if clear[0] != AcceptanceReport.RESULT_PASS:
		return "the shipped cards fail: %s" % [clear]
	if wrapped[0] != AcceptanceReport.RESULT_FAIL or not str(wrapped[1]).contains("overlap"):
		return "a name over the robots line passed: %s" % [wrapped]
	return ""
