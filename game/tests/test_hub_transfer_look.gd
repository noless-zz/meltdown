extends RefCounted

## The transfer terminal's words, sizes and picture (#3337; COOP-8, CRW-2, ARC-4, PRF-2,
## DEV-7): a faulty file is refused with its field, the longest words fit the screen, and
## two full sides stay on the card, each kind told apart, at two draw calls a kind.

const LINES_MAX: int = 2


static func _words() -> HubTransferWords:
	return HubTransferWords.new(FileAccess.get_file_as_string(HubTransfer.DEFAULT_FILE))


func test_a_faulty_file_is_refused_with_its_field() -> String:
	if _words().error != "":
		return "the shipped file: %s" % _words().error
	var shipped: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(HubTransfer.DEFAULT_FILE))
	for case: Array in [["approve_wait_seconds", -1], ["approve_wait_seconds", "1"], ["tiles", []], ["words", 1]]:
		var data: Dictionary = shipped.duplicate(true)
		data[case[0]] = case[1]
		if not HubTransferWords.new(JSON.stringify(data)).error.contains(case[0]):
			return "%s is taken" % [case]
	for part: String in ["tiles", "words"]:
		for key: String in shipped[part]:
			var data: Dictionary = shipped.duplicate(true)
			data[part].erase(key)
			if not HubTransferWords.new(JSON.stringify(data)).error.contains(key):
				return "%s.%s may be missing" % [part, key]
	if shipped["words"].size() != HubTransferWords.WORDS.size():
		return "the file has words nobody says"
	var broken: HubTransferWords = HubTransferWords.new("[]")
	return "" if broken.error != "" and broken.say("approve") == "approve" else "a broken file says \"%s\"" % broken.say("approve")


## With the widest name a pilot can have, the longest kind and numbers of four digits.
func test_the_longest_words_fit_the_screen() -> String:
	var words: HubTransferWords = _words()
	var look: Dictionary = HubScreenLook.load_file()
	var screen: HubStationScreen = HubStationScreen.new(HubPanelLook.load_file(), 1, look)
	var across: float = screen.row_span().y - screen.row_span().x
	screen.free()
	var values: Dictionary = {"name": "Pilot Wilhelmina", "given": 1000, "have": 1000, "aside": 1000, "rank": 4,
		"kind": "Shield Technician", "most": 50}
	values["row"] = words.say("miner_row", values)
	for key: String in HubTransferWords.WORDS:
		var said: String = "> " + words.say(key, values)
		if said.contains("{"):
			return "\"%s\" has a gap nobody fills" % said
		var wide: float = HubCardWords.width(said, look, int(look["row_font_size"]))
		if wide > across * (LINES_MAX if not key.begins_with("ended_") and key != "just_changed" else 3) * 0.92:
			return "\"%s\" takes over %d lines" % [said, LINES_MAX]
	for end: String in CoopDealWords.ENDS:
		if HubCardWords.width(CoopDealWords.of(end, values["name"]), look, int(look["row_font_size"])) > across * 4.0 * 0.92:
			return "how a deal ended does not fit: %s" % end
	return ""


func test_two_full_sides_stay_on_the_card_and_cost_two_draws_a_kind() -> String:
	var look: Dictionary = HubScreenLook.load_file()
	var icons: HubIcons = HubIcons.load_file()
	var view: HubBoardView = HubBoardView.new(icons, look)
	var words: HubTransferWords = _words()
	var counts: Dictionary[String, int] = {"core_glass:0": 1200, "scrap_alloy:0": 50, "surveyor:4": 50, "surveyor:3": 50,
		"shield_tech:4": 50, "cargo_rigger:4": 50, "reactor_hand:4": 50, "reactor_hand:1": 50}
	var items: Array[Dictionary] = []
	for side: int in 2:
		items.append_array(HubTransferTiles._side(words, side, 2, 2, ["You give", "Undone: they changed it"], false, counts))
	view.show_drawing(HubTransferTiles._laid(words, items, 2), [], 0, Vector2(0.344, 0.224))
	var problem: String = ""
	var template: Dictionary = HubStationTemplate.load_file()
	var card: Rect2 = Rect2(Vector2(template["picture_left_m"], template["card_bottom_m"]), Vector2(
		float(template["picture_right_m"]) - float(template["picture_left_m"]), float(template["cue_bottom_m"]) - float(template["card_bottom_m"])))
	var taken: Array[Rect2] = []
	for id: String in view.items:
		if id.begins_with("plate:"):
			continue
		var spot: Node3D = view.items[id]
		if id.begins_with("goods:") and spot.get_child_count() != 2:
			problem = "%s has %d parts" % [id, spot.get_child_count()]
		var drawn: Rect2 = Rect2()
		for part: Node in spot.get_children():
			var box: Rect2 = _box(part, look)
			box.position += Vector2(spot.position.x, spot.position.y)
			drawn = box if drawn.size == Vector2.ZERO else drawn.merge(box)
		if problem == "" and not card.grow(0.0005).encloses(drawn):
			problem = "%s at %s leaves the card %s" % [id, drawn, card]
		for other: Rect2 in taken:
			if problem == "" and other.grow(-0.0005).intersects(drawn):
				problem = "%s at %s covers %s" % [id, drawn, other]
		taken.append(drawn)
	if problem == "" and taken.size() != 18:
		problem = "%d things are drawn" % taken.size()
	view.free()
	return problem


## The picture of a cell has the colours of its icon and of the rank's bars.
func test_a_cells_picture_is_its_icon_with_the_rank_mark() -> String:
	var look: Dictionary = HubScreenLook.load_file()
	var icons: HubIcons = HubIcons.load_file()
	var seen: Array[int] = []
	for rank: int in [0, 1, 4]:
		var spot: Node3D = Node3D.new()
		HubGoodsCell.fill(spot, {"icon": {"group": "crew", "id": "surveyor"}, "rank": rank, "count": "7", "selected": rank == 4,
			"icon_m": 0.027, "rank_m": 0.013, "font_size": 28, "height_m": 0.051}, 0.04, icons, look, 1)
		var mesh: Mesh = (spot.get_node(HubGoodsCell.PICTURE) as MeshInstance3D).mesh
		var colors: Dictionary = {}
		for color: Color in mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]:
			colors[color] = true
		seen.append(mesh.get_faces().size())
		var framed: bool = spot.get_node_or_null(HubGoodsCell.SELECTED) != null
		spot.free()
		if colors.size() < 2 or framed != (rank == 4):
			return "rank %d: %d colours, framed %s" % [rank, colors.size(), framed]
	return "" if seen[0] < seen[1] and seen[1] < seen[2] else "the marks of the ranks do not differ: %s" % [seen]


static func _box(part: Node, look: Dictionary) -> Rect2:
	var at: Vector3 = (part as Node3D).position
	if part is Label3D:
		var label: Label3D = part
		var size: Vector2 = Vector2(HubCardWords.width(label.text, look, label.font_size),
			float(label.font_size) * float(look["cap_height_ratio"]) * label.pixel_size)
		return Rect2(Vector2(at.x, at.y) - size * 0.5, size)
	if not part is MeshInstance3D:
		return Rect2(at.x, at.y, 0.0001, 0.0001)
	var box: AABB = (part as Node3D).transform * (part as MeshInstance3D).mesh.get_aabb()
	return Rect2(box.position.x, box.position.y, box.size.x, box.size.y)
