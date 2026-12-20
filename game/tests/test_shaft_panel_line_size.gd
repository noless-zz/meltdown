extends RefCounted

## The three lines over a shaft card's gauges read from the seat (#2785, RUN-1,
## GFX-2, ARC-4, DEV-7): every shipped shaft, in every place a card can stand,
## pointed at or not and all through its picture's movement, shows each line
## at #1359's least size from the pilot's eye, on one line inside its card, and
## clear of the name, the gauges, the squares and the picture.
##
## The panel hangs at the head point (`ShaftPanel`), so the eye is the panel's
## origin. A line's size is taken at its middle, as the name's is in
## `test_shaft_panel_words.gd`.

const RUN_SEED: int = 12345
## Least gap between a line and its plate's edge, metres.
const EDGE_M: float = 0.005
## Times within a movement's longest round at which the picture is measured.
const MOMENTS: int = 24
const ROUND_SECONDS: float = 12.0


static func _offer() -> ShaftOffer:
	return RunWiring.new(RUN_SEED, null, func() -> int: return 77).shafts


## Every offer of `offer_max` shafts that puts each shipped shaft in each place once.
static func _offers(offer: ShaftOffer) -> Array[Array]:
	var kinds: Array[String] = []
	kinds.assign(offer.kinds)
	var offers: Array[Array] = []
	for place: int in offer.offer_max:
		for kind: String in kinds:
			var others: Array[String] = kinds.filter(func(other: String) -> bool: return other != kind)
			var shown: Array[String] = []
			shown.assign(others.slice(0, offer.offer_max - 1))
			shown.insert(place, kind)
			offers.append(shown)
	return offers


## The flat box `node` fills in its card's space, seen from the front.
static func _front(at: Transform3D, node: MeshInstance3D) -> Rect2:
	var space: AABB = at * node.mesh.get_aabb()
	return Rect2(space.position.x, space.position.y, space.size.x, space.size.y)


## The shown lines of `card`.
static func _lines_of(card: ShaftPanelCard) -> Array[Label3D]:
	var found: Array[Label3D] = []
	for child: Node in card.get_children():
		var line: Label3D = child as Label3D
		if line != null and line.visible and line.name.begins_with("GaugeLine"):
			found.append(line)
	return found


## What is wrong with the lines on `card`, or "".
static func _line_problem(card: ShaftPanelCard, shapes: ShaftPanelShapes, screen: Dictionary) -> String:
	var plate: Rect2 = Rect2(Vector2(-shapes.plate_size_m.x * 0.5, -shapes.lengths["plate_drop_m"]
		- shapes.plate_size_m.y * 0.5), shapes.plate_size_m)
	var lines: Array[Label3D] = _lines_of(card)
	if lines.size() != shapes.gauges.size():
		return "%d lines shown" % lines.size()
	for line: Label3D in lines:
		var box: Rect2 = ShaftPanelWords.box(line)
		var degrees: float = HubScreenMeasure.angle_deg(HubScreenMeasure.cap_height_m(line.font_size, line.pixel_size,
			screen["cap_height_ratio"]), (card.position + Vector3(box.get_center().x, box.get_center().y, 0.0)).length())
		var pixels: float = HubScreenMeasure.pixels(HubScreenMeasure.cap_height_m(line.font_size, line.pixel_size,
			screen["cap_height_ratio"]), (card.position + Vector3(box.get_center().x, box.get_center().y, 0.0)).length(),
			screen["vertical_fov_deg"], screen["eye_height_px"])
		if degrees < float(screen["min_text_deg"]) or pixels < float(screen["min_text_px"]):
			return "\"%s\" reads %.2f degrees and %.1f px; #1359 asks %s and %s" % [line.text, degrees, pixels,
				screen["min_text_deg"], screen["min_text_px"]]
		if not plate.grow(-EDGE_M).encloses(box):
			return "\"%s\" takes %s, its plate is %s" % [line.text, box, plate]
		if line.autowrap_mode != TextServer.AUTOWRAP_OFF or line.text.contains("\n"):
			return "\"%s\" may take a second line" % line.text
		for child: Node in card.get_children():
			var drawn: MeshInstance3D = child as MeshInstance3D
			if drawn != null and drawn.visible and drawn.name != "Plate" \
					and box.intersects(_front(drawn.transform, drawn)):
				return "\"%s\" lies over %s" % [line.text, drawn.name]
		var look: Node3D = card.get_node("Look") as Node3D
		for part: Node in look.get_children():
			var drawn: MeshInstance3D = part as MeshInstance3D
			if box.intersects(_front(look.transform * drawn.transform, drawn)):
				return "\"%s\" lies over the picture's %s" % [line.text, drawn.name]
	return ShaftPanelWords.overlap(card)


## The first problem over every offer, every card pointed in turn, and all
## through the pointed card's movement.
static func _first_problem(look: Dictionary, shapes: ShaftPanelShapes) -> String:
	var offer: ShaftOffer = _offer()
	var screen: Dictionary = HubScreenLook.load_file()
	var panel: ShaftPanel = ShaftPanel.new(look, shapes)
	var problem: String = ""
	for kinds: Array in _offers(offer):
		var shown: Array[String] = []
		shown.assign(kinds)
		var model: ShaftPanelModel = ShaftPanelModel.build(shown, offer, look, shapes)
		for pointed: int in model.shaft_count:
			model.highlight = pointed
			panel.show_model(model, true)
			var cards: Array[ShaftPanelCard] = panel.cards()
			for moment: int in MOMENTS:
				problem = _line_problem(cards[pointed], shapes, screen)
				if problem != "":
					break
				cards[pointed].play(ROUND_SECONDS / MOMENTS)
			for i: int in cards.size():
				if problem == "":
					problem = _line_problem(cards[i], shapes, screen)
				if problem != "":
					problem = "%s in place %d of %s: %s" % [shown[i], i, shown, problem]
					break
			panel.show_model(null, true)
			if problem != "":
				break
		if problem != "":
			break
	panel.free()
	return problem


func test_every_line_reads_from_the_seat_fits_its_card_and_lies_over_nothing() -> String:
	var offer: ShaftOffer = _offer()
	if _offers(offer).size() != offer.kinds.size() * offer.offer_max or offer.kinds.size() < 6:
		return "%d offers of %d shafts" % [_offers(offer).size(), offer.kinds.size()]
	return _first_problem(ShaftPanelLook.load_file(), ShaftPanelShapes.load_file())


func test_smaller_letters_longer_words_or_cramped_gauges_are_refused() -> String:
	var text: String = FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE)
	var shapes_text: String = FileAccess.get_file_as_string(ShaftPanelShapes.DEFAULT_FILE)
	var cases: Array[Array] = [
		[text.replace("\"font_size\": 37", "\"font_size\": 30"), shapes_text, "#1359 asks"],
		[text.replace("more rare finds +{percent}%", "more rare components +{percent}%"), shapes_text, "its plate is"],
		[text, shapes_text.replace("\"gauge_step_m\": 0.09", "\"gauge_step_m\": 0.06"), "lies over"],
	]
	for case: Array in cases:
		var look: Dictionary = ShaftPanelLook.parse(case[0])
		var shapes: ShaftPanelShapes = ShaftPanelShapes.parse(case[1])
		if (case[0] == text and case[1] == shapes_text) or look.has("error") or shapes.error != "":
			return "an edit is unchanged or was refused: %s %s" % [look.get("error", ""), shapes.error]
		var problem: String = _first_problem(look, shapes)
		if not problem.contains(case[2]):
			return "expected a problem saying \"%s\", got \"%s\"" % [case[2], problem]
	return ""
