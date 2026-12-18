extends RefCounted

## The pointed shaft's object moves slowly on its card (#2656, RUN-1, CMF-3,
## CMF-8, ARC-3, ARC-4, PRF-4): every shipped shaft has a movement from data,
## only the pointed card plays, nothing leaves its plate or changes colour,
## preset 1 is still, and no draw call is added.

const RUN_SEED: int = 12345
const FRAMES: int = 600
const STEP: float = 1.0 / 60.0
const EVERY_SHAFT: Array[Array] = [["steady", "deep", "hot"], ["sump", "crawl", "chute"]]
## Room for float rounding, metres.
const SLACK_M: float = 0.0001


static func _run() -> RunWiring:
	return RunWiring.new(RUN_SEED, null, func() -> int: return 77)


static func _model(kinds: Array, shapes: ShaftPanelShapes) -> ShaftPanelModel:
	var offered: Array[String] = []
	offered.assign(kinds)
	return ShaftPanelModel.build(offered, _run().shafts, ShaftPanelLook.FALLBACK, shapes)


static func _places(panel: ShaftPanel) -> Array[Array]:
	var places: Array[Array] = []
	for card: ShaftPanelCard in panel.cards():
		places.append(card.part_places())
	return places


static func _part_nodes(card: ShaftPanelCard) -> Array[MeshInstance3D]:
	var nodes: Array[MeshInstance3D] = []
	for node: Node in card.get_node("Look").get_children():
		nodes.append(node as MeshInstance3D)
	return nodes


## The box `node` fills in its card's space.
static func _box(card: ShaftPanelCard, node: MeshInstance3D) -> AABB:
	return (card.get_node("Look") as Node3D).transform * node.transform * node.mesh.get_aabb()


## Every drawn thing under `node` as its mesh and material, what decides its draw calls.
static func _drawn(node: Node, into: Array) -> Array:
	if node is GeometryInstance3D and (node as GeometryInstance3D).visible:
		into.append([node, (node as GeometryInstance3D).material_override,
			(node as MeshInstance3D).mesh if node is MeshInstance3D else null])
	for child: Node in node.get_children():
		_drawn(child, into)
	return into


func test_every_shipped_shaft_has_a_movement() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	if shapes.error != "":
		return "the shipped shapes were refused: %s" % shapes.error
	var offer: ShaftOffer = ShaftOffer.build(FileAccess.get_file_as_string("res://data/run/shafts.json"))
	for kind: String in offer.kinds:
		var moving: int = 0
		for part: Dictionary in shapes.looks[shapes.look_of(kind)]["parts"]:
			if not (part["move"] as Dictionary).is_empty():
				moving += 1
				if ShaftPanelMotion.at(part["at"], part["size"], part["move"], 0.0) \
						.is_equal_approx(part["at"]) == false:
					return "a part of %s does not start at its own place" % kind
		if moving == 0:
			return "shaft %s has no movement" % kind
	if shapes.moves_on(1) or not shapes.moves_on(2) or not shapes.moves_on(3) or not shapes.moves_on(4):
		return "the objects move on presets %s" % [shapes.move_on]
	return ""


func test_a_bad_movement_is_refused_with_its_field() -> String:
	var good: String = FileAccess.get_file_as_string(ShaftPanelShapes.DEFAULT_FILE)
	var fan: String = "\"move\": {\"kind\": \"turn\", \"seconds\": 10.0}"
	var level: String = "{\"kind\": \"fill\", \"seconds\": 12.0, \"low\": 0.4}"
	var lamp: String = "{\"kind\": \"sway\", \"seconds\": 12.0, \"by\": [-0.14, 0.0, 0.0]}"
	var cases: Dictionary[String, String] = {
		good.replace(fan, fan.replace("turn", "wobble")): "looks.vent.parts[1] move.kind must be one of",
		good.replace(fan, "\"move\": \"turn\""): "looks.vent.parts[1] move must be an object",
		good.replace(fan, fan.replace("10.0", "1.0")): "looks.vent.parts[1] move.seconds must be",
		good.replace(fan, fan.replace("10.0", "true")): "move.seconds must be",
		good.replace(fan, fan.replace("\"seconds\"", "\"low\": 0.5, \"seconds\"")): "unknown key \"low\" for a turn",
		good.replace(level, level.replace("0.4", "0.0")): "looks.sump.parts[1] move.low must be",
		good.replace(lamp, lamp.replace("[-0.14, 0.0, 0.0]", "[-0.14, 0.0]")): "looks.crawl.parts[6] move.by must be",
		good.replace(lamp, lamp.replace("-0.14", "-0.24")): "looks.crawl.parts[6] move reaches past",
		good.replace("\"phase\": 0.4", "\"phase\": 0.0"): "looks.drop.parts[6] move.phase must be",
		good.replace("\"custom\": false", "\"custom\": 0"): "\"move_on.custom\" must be true or false",
		good.replace("\"custom\": false", "\"5\": false"): "\"move_on.custom\" must be true or false",
	}
	for text: String in cases:
		var parsed: ShaftPanelShapes = ShaftPanelShapes.parse(text)
		if not parsed.error.contains(cases[text]) or not parsed.looks.is_empty():
			return "expected an error saying %s, got '%s'" % [cases[text], parsed.error]
	return ""


func test_a_look_with_no_movement_is_shown_still() -> String:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ShaftPanelShapes.DEFAULT_FILE))
	for part: Dictionary in data["looks"]["lift"]["parts"]:
		part.erase("move")
	var shapes: ShaftPanelShapes = ShaftPanelShapes.parse(JSON.stringify(data))
	if shapes.error != "":
		return "a look with no movement was refused: %s" % shapes.error
	var panel: ShaftPanel = ShaftPanel.new(ShaftPanelLook.FALLBACK, shapes)
	panel.show_model(_model(["steady", "deep"], shapes), true)
	var before: Array[Array] = _places(panel)
	panel.play(2.0, 3)
	var problem: String = "" if _places(panel) == before and panel.cards()[0].part_count() > 0 else "the still look moved"
	panel.free()
	return problem


## Ten seconds on each card of every shaft.
func test_only_the_pointed_card_moves_inside_its_plate_in_steady_colours() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	for kinds: Array in EVERY_SHAFT:
		for pointed: int in kinds.size():
			var model: ShaftPanelModel = _model(kinds, shapes)
			model.highlight = pointed
			var panel: ShaftPanel = ShaftPanel.new(ShaftPanelLook.FALLBACK, shapes)
			panel.show_model(model, true)
			var problem: String = _ten_seconds(panel, model, shapes)
			panel.free()
			if problem != "":
				return "%s pointed: %s" % [kinds[pointed], problem]
	return ""


static func _ten_seconds(panel: ShaftPanel, model: ShaftPanelModel, shapes: ShaftPanelShapes) -> String:
	var cards: Array[ShaftPanelCard] = panel.cards()
	var card: ShaftPanelCard = cards[model.highlight]
	var parts: Array[MeshInstance3D] = _part_nodes(card)
	var rest: Array[Array] = _places(panel)
	var plate: Rect2 = Rect2(-shapes.plate_size_m * 0.5 - Vector2(0.0, shapes.lengths["plate_drop_m"]), shapes.plate_size_m)
	# The words under the object: no moving part may run into them.
	var words_top: float = -shapes.lengths["object_drop_m"] - shapes.lengths["label_drop_m"] \
		+ float(ShaftPanelLook.FALLBACK["label_font_size"]) * float(ShaftPanelLook.FALLBACK["pixel_size"]) * 0.5
	var colors: Array[Color] = []
	var changes: Array[int] = []
	for part: MeshInstance3D in parts:
		colors.append((part.material_override as StandardMaterial3D).albedo_color)
		changes.append(0)
	var moved: bool = false
	for frame: int in FRAMES:
		panel.show_model(model, true)
		panel.play(STEP, 3)
		moved = moved or card.part_places() != rest[model.highlight]
		for i: int in parts.size():
			var box: AABB = _box(card, parts[i])
			var flat: Rect2 = Rect2(box.position.x, box.position.y, box.size.x, box.size.y)
			if not plate.grow(SLACK_M).encloses(flat):
				return "part %d is at %s, outside its plate %s" % [i, flat, plate]
			if flat.position.y < words_top - SLACK_M:
				return "part %d is at %s, in the words under it" % [i, flat]
			var color: Color = (parts[i].material_override as StandardMaterial3D).albedo_color
			if color != colors[i]:
				changes[i] += 1
				colors[i] = color
	if not moved:
		return "its object never moved"
	if changes.max() > 2 * roundi(FRAMES * STEP):
		return "a part changed colour %d times in ten seconds" % changes.max()
	var now: Array[Array] = _places(panel)
	for i: int in cards.size():
		if i != model.highlight and now[i] != rest[i]:
			return "card %d moved too" % i
	return ""


## A stream starts over by shrinking away and growing back: where its part jumps, it is all but gone.
func test_nothing_jumps_between_two_frames() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	for key: String in shapes.looks:
		for part: Dictionary in shapes.looks[key]["parts"]:
			var move: Dictionary = part["move"]
			if move.is_empty():
				continue
			var last: Transform3D = part["at"]
			for frame: int in range(1, ceili(float(move["seconds"]) / STEP) + 2):
				var now: Transform3D = ShaftPanelMotion.at(part["at"], part["size"], move, frame * STEP)
				var size: float = maxf(now.basis.get_scale().x, last.basis.get_scale().x)
				if now.origin.distance_to(last.origin) > 0.001 and size > 0.1:
					return "a %s of %s jumps %s m at size %s" % [move["kind"], key, now.origin.distance_to(last.origin), size]
				last = now
	return ""


func test_preset_1_is_still_and_the_wiring_reads_the_preset() -> String:
	var run: RunWiring = _run()
	var rig: Node3D = Node3D.new()
	var choice: ShaftChoiceWiring = ShaftChoiceWiring.new()
	choice.attach(rig)
	choice.comfort = ComfortWiring.new(LatestInputSource.new(), ThumbstickMapping.new())
	choice.comfort.number = 1  # So the first places read are the file's own.
	choice.open(run, {})
	var problem: String = ""
	for frame: int in 3600:
		if choice.choosing():
			break
		_frame(choice, run)
	if not choice.choosing():
		problem = "the panel never took a press"
	_frame(choice, run)
	var rest: Array[Array] = _places(choice.panel)
	var state: String = str([run.state.level_index, run.state.offer(), run.state.current_level_seed()])
	for number: int in [1, ComfortPresetFiles.CUSTOM_NUMBER]:
		choice.comfort.number = number
		for frame: int in FRAMES:
			_frame(choice, run)
		if problem == "" and _places(choice.panel) != rest:
			problem = "an object moved on preset %d" % number
	choice.comfort.number = 3
	for frame: int in 60:
		_frame(choice, run, true)
	if problem == "" and _places(choice.panel) != rest:
		problem = "an object moved while paused"
	for frame: int in 60:
		_frame(choice, run)
	if problem == "" and _places(choice.panel) == rest:
		problem = "nothing moved on preset 3"
	if problem == "" and state != str([run.state.level_index, run.state.offer(), run.state.current_level_seed()]):
		problem = "the movement changed the run"
	var card: ShaftPanelCard = choice.panel.cards()[choice.model.highlight]
	choice.close()
	if problem == "" and card.part_places() != rest[0]:
		problem = "closing the panel did not put the object back"
	rig.free()
	return problem


func test_a_card_that_loses_the_pointer_stops_where_it_is() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	var model: ShaftPanelModel = _model(["steady", "deep"], shapes)
	var panel: ShaftPanel = ShaftPanel.new(ShaftPanelLook.FALLBACK, shapes)
	panel.show_model(model, true)
	panel.play(2.0, 3)
	var stopped: Array[Transform3D] = panel.cards()[0].part_places()
	model.highlight = 1
	panel.show_model(model, true)
	panel.play(1.0, 3)
	var problem: String = "" if panel.cards()[0].part_places() == stopped else "the card left moved on"
	panel.free()
	return problem


func test_a_moving_card_draws_no_more_than_a_still_one() -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	for kinds: Array in EVERY_SHAFT:
		var model: ShaftPanelModel = _model(kinds, shapes)
		var panel: ShaftPanel = ShaftPanel.new(ShaftPanelLook.FALLBACK, shapes)
		panel.show_model(model, true)
		var before: Array = _drawn(panel, [])
		for frame: int in FRAMES:
			panel.show_model(model, true)
			panel.play(STEP, 3)
		var after: Array = _drawn(panel, [])
		panel.free()
		if before.size() != after.size() or str(before) != str(after):
			return "the panel draws %d things still and %d moving" % [before.size(), after.size()]
	return ""


static func _frame(choice: ShaftChoiceWiring, run: RunWiring, paused: bool = false) -> void:
	choice.read(ControllerSampler.idle_values())
	choice.update(run, paused, Transform3D.IDENTITY, false, STEP)
