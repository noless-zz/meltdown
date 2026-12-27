extends RefCounted

## A co-op team's votes and the seconds left on the shaft panel (#3155, decision
## record 0024, RUN-1, MP-1, CMF-3, CMF-8, ARC-4): a plate per pilot on the card
## voted for, this pilot's own in other colours, clear of everything else on the
## card and readable from the seat; nothing of it in a solo run or for the last
## pilot in the game.

const RUN_SEED: int = 3155
const FRAME: float = 1.0 / 60.0
const TEAM: int = 4
## Times within a movement's longest round at which the picture is measured.
const MOMENTS: int = 24
const ROUND_SECONDS: float = 12.0


## A shaft panel under its own rig, open on `run`'s offer, without the dig.
static func _open(run: RunWiring) -> ShaftChoiceWiring:
	var wiring: ShaftChoiceWiring = ShaftChoiceWiring.new()
	wiring.attach(Node3D.new())
	wiring.dig = null
	wiring.open(run, {})
	_frame(wiring, run)
	return wiring


static func _free(wiring: ShaftChoiceWiring) -> void:
	wiring.aiming.rig.free()


static func _frame(wiring: ShaftChoiceWiring, run: RunWiring, confirm: bool = false) -> bool:
	wiring.set("_actions", {DevMenuModel.CONFIRM: confirm})
	return wiring.update(run, false, Transform3D.IDENTITY, true, FRAME)


## Votes for row `row` through the panel; true when that closed or settled it.
static func _vote(wiring: ShaftChoiceWiring, run: RunWiring, row: int) -> bool:
	_frame(wiring, run)
	wiring.model.highlight = row
	return _frame(wiring, run, true)


static func _on_cards(wiring: ShaftChoiceWiring) -> Array[String]:
	var read: Array[String] = []
	for card: int in wiring.model.shaft_count:
		read.append(",".join(wiring.panel.votes().texts_on(card)))
	return read


static func _seconds(wiring: ShaftChoiceWiring) -> String:
	return wiring.panel.votes().seconds_text()


func test_the_cards_follow_the_votes_and_the_time_counts_down() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var wiring: ShaftChoiceWiring = _open(host)
	var problem: String = _follow_votes(wiring, host)
	_free(wiring)
	return problem


static func _follow_votes(wiring: ShaftChoiceWiring, host: CoopRun) -> String:
	var kinds: Array[String] = wiring.model.kinds
	host.count_votes([0, 1, 2], 0)
	_frame(wiring, host)
	if "".join(_on_cards(wiring)) != "" or _seconds(wiring) != "":
		return "before a vote the cards read %s and the time \"%s\"" % [_on_cards(wiring), _seconds(wiring)]
	host.take_vote(2, host.state.level_index, kinds[1])
	host.count_votes([0, 1, 2], 1000)
	_frame(wiring, host)
	if _on_cards(wiring).slice(0, 2) != ["", "P3"] or _seconds(wiring) != "10 s left" or wiring.panel.pick_text() != "":
		return "after the first vote the cards read %s and the time \"%s\"" % [_on_cards(wiring), _seconds(wiring)]
	var seconds_at: Vector3 = wiring.panel.votes().seconds_label().position
	if _vote(wiring, host, 1) or _on_cards(wiring)[1] != "P1,P3" or wiring.panel.pick_text() != "Your vote":
		return "after this pilot's vote the cards read %s" % [_on_cards(wiring)]
	if _vote(wiring, host, 0) or _on_cards(wiring).slice(0, 2) != ["P1", "P3"] or wiring.model.noted != 0:
		return "after a changed vote the cards read %s" % [_on_cards(wiring)]
	host.count_votes([0, 1, 2], 4500)
	_frame(wiring, host)
	var label: Label3D = wiring.panel.votes().seconds_label()
	if _seconds(wiring) != "7 s left" or label.position != seconds_at or label.horizontal_alignment != HORIZONTAL_ALIGNMENT_LEFT:
		return "after 3.5 s the time reads \"%s\" at %s" % [_seconds(wiring), label.position]
	host.count_votes([0, 1], 5000)  # The third pilot leaves, and their vote with them.
	_frame(wiring, host)
	return "" if _on_cards(wiring).slice(0, 2) == ["P1", ""] else "a pilot who left is still on %s" % [_on_cards(wiring)]


func test_a_joiners_own_vote_shows_at_once_and_the_hosts_word_is_the_last() -> String:
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	joiner.own_ship = 1
	var wiring: ShaftChoiceWiring = _open(joiner)
	var kinds: Array[String] = wiring.model.kinds
	_vote(wiring, joiner, 0)
	var problem: String = ""
	if _on_cards(wiring)[0] != "P2" or _seconds(wiring) != "":
		problem = "before the host answered the cards read %s and the time \"%s\"" % [_on_cards(wiring), _seconds(wiring)]
	joiner.vote.hear({"votes": {1: kinds[0], 0: kinds[1]} as Dictionary[int, String], "seconds_left": 8})
	_frame(wiring, joiner)
	if problem == "" and (_on_cards(wiring).slice(0, 2) != ["P2", "P1"] or _seconds(wiring) != "8 s left"):
		problem = "the host's votes read %s and \"%s\"" % [_on_cards(wiring), _seconds(wiring)]
	joiner.take_host_choice(joiner.state.level_index, kinds[1], 0, true)
	var taken: bool = _frame(wiring, joiner)
	joiner.begin_level()  # Clears the run's votes; the panel keeps its own.
	_frame(wiring, joiner)
	if problem == "" and (not taken or wiring.panel.pick_text() != "Tie: drawn by lot" or wiring.model.noted != 1 \
			or _on_cards(wiring).slice(0, 2) != ["P2", "P1"] or _seconds(wiring) != ""):
		problem = "a drawn shaft reads \"%s\" on card %d with %s" % [wiring.panel.pick_text(), wiring.model.noted, _on_cards(wiring)]
	_free(wiring)
	return problem


func test_the_last_pilot_in_the_game_flies_on_without_a_count_or_a_time() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var wiring: ShaftChoiceWiring = _open(host)
	host.count_votes([0], 0)
	var drawn: int = _drawn(wiring.panel)
	var taken: bool = _vote(wiring, host, 1)
	var closed: bool = not wiring.is_open() and not wiring.panel.visible
	var same: bool = _drawn(wiring.panel) == drawn
	_free(wiring)
	return "" if taken and closed and same else "taken: %s, closed: %s, nothing added: %s" % [taken, closed, same]


## A solo panel makes no node for a vote, so it looks as it did.
func test_a_solo_panel_has_nothing_of_a_vote() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED)
	var wiring: ShaftChoiceWiring = _open(run)
	wiring.model.highlight = 1
	_frame(wiring, run)
	var made: int = wiring.panel.votes().get_child_count()
	var strip: bool = wiring.panel.picks().visible
	_free(wiring)
	return "" if made == 0 and not strip else "a solo panel has %d nodes of votes, a strip: %s" % [made, strip]


static func _drawn(node: Node) -> int:
	var count: int = 1 if node is GeometryInstance3D else 0
	for child: Node in node.get_children():
		count += _drawn(child)
	return count


## Four votes on one card, for every shipped shaft, pointed at and moving as on the
## presets that move it, and still as on the others.
func test_four_votes_stay_in_their_card_clear_of_it_all_and_read_from_the_seat() -> String:
	return _room_problem(ShaftPanelLook.load_file())


func test_votes_too_large_or_out_of_place_are_refused() -> String:
	var text: String = FileAccess.get_file_as_string(ShaftPanelLook.DEFAULT_FILE)
	var cases: Array[Array] = [
		["\"chip_step_m\": 0.058", "\"chip_step_m\": 0.07", "lies over"],
		["\"chip_position_m\": [-0.157, -0.032]", "\"chip_position_m\": [-0.18, -0.032]", "outside its card"],
		["\"chip_position_m\": [-0.157, -0.032]", "\"chip_position_m\": [-0.12, -0.032]", "lies over"],
		["\"chip_font_size\": 38", "\"chip_font_size\": 28", "#1359 asks"],
		["\"seconds_position_m\": [0.42, 0.3, -1.5]", "\"seconds_position_m\": [0.2, 0.3, -1.5]", "the title"],
	]
	for case: Array in cases:
		var look: Dictionary = ShaftPanelLook.parse(text.replace(case[0], case[1]))
		if not text.contains(case[0]) or look.has("error"):
			return "%s is not in the file, or was refused: %s" % [case[0], look.get("error", "")]
		var problem: String = _room_problem(look)
		if not problem.contains(case[2]):
			return "with %s expected \"%s\", got \"%s\"" % [case[1], case[2], problem]
	return ""


static func _room_problem(look: Dictionary) -> String:
	var shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()
	var offer: ShaftOffer = RunWiring.new(RUN_SEED, null, func() -> int: return 77).shafts
	var panel: ShaftPanel = ShaftPanel.new(look, shapes)
	var problem: String = ""
	for first: int in offer.kinds.size():
		var shown: Array[String] = []
		for place: int in offer.offer_max:
			shown.append(offer.kinds[(first + place) % offer.kinds.size()])
		var model: ShaftPanelModel = ShaftPanelModel.build(shown, offer, look, shapes)
		model.own_ship = 1
		model.seconds_left = 10
		for card: int in model.shaft_count:
			for ship: int in TEAM:
				model.votes[ship] = shown[card]
			model.highlight = card
			model.put_note(shown[card], look["picks"]["own_text"])
			panel.show_model(model, true)
			for moment: int in MOMENTS:
				if problem == "":
					problem = _card_problem(panel, card, shapes, look)
				panel.cards()[card].play(ROUND_SECONDS / MOMENTS)
			if problem == "":
				problem = _seconds_problem(panel)
			if problem != "":
				break
		if problem != "":
			break
	panel.free()
	return problem


static func _card_problem(panel: ShaftPanel, index: int, shapes: ShaftPanelShapes, look: Dictionary) -> String:
	var card: ShaftPanelCard = panel.cards()[index]
	var at: Vector2 = Vector2(card.position.x, card.position.y)
	var plate: Rect2 = Rect2(at + Vector2(-shapes.plate_size_m.x * 0.5, -shapes.lengths["plate_drop_m"]
		- shapes.plate_size_m.y * 0.5), shapes.plate_size_m)
	var chips: Array[Array] = panel.votes().chips_on(index)
	if chips.size() != TEAM:
		return "%d of %d votes show" % [chips.size(), TEAM]
	var taken: Array[Rect2] = []
	for child: Node in card.get_children():
		if child is Label3D and (child as Label3D).visible:
			var words: Rect2 = ShaftPanelWords.box(child as Label3D)
			taken.append(Rect2(words.position + at, words.size))
		elif child is MeshInstance3D and (child as MeshInstance3D).visible and child.name != "Plate":
			taken.append(_front(card.transform * (child as Node3D).transform, child as MeshInstance3D))
	var picture: Node3D = card.get_node("Look") as Node3D
	for part: Node in picture.get_children():
		taken.append(_front(card.transform * picture.transform * (part as Node3D).transform, part as MeshInstance3D))
	for ship: int in chips.size():
		var chip: MeshInstance3D = chips[ship][0]
		var label: Label3D = chips[ship][1]
		var box: Rect2 = _front(chip.transform, chip)
		if not plate.encloses(box):
			return "%s at %s is outside its card %s" % [label.text, box, plate]
		if not box.encloses(ShaftPanelWords.box(label)):
			return "%s takes %s, its plate is %s" % [label.text, ShaftPanelWords.box(label), box]
		for other: Rect2 in taken:
			if box.intersects(other):
				return "%s at %s lies over what is at %s" % [label.text, box, other]
		taken.append(box)
		var own: bool = ship == 1
		if ((chip.material_override as StandardMaterial3D).albedo_color == look["picks"]["own_chip_color"]) != own:
			return "%s is marked as this pilot's: %s" % [label.text, not own]
		var screen: Dictionary = HubScreenLook.load_file()
		var degrees: float = HubScreenMeasure.angle_deg(HubScreenMeasure.cap_height_m(label.font_size, label.pixel_size,
			screen["cap_height_ratio"]), label.position.length())
		if degrees < float(screen["min_text_deg"]):
			return "%s reads %.2f degrees; #1359 asks %s" % [label.text, degrees, screen["min_text_deg"]]
	return ""


## The flat box `node` fills at `at`, seen from the front.
static func _front(at: Transform3D, node: MeshInstance3D) -> Rect2:
	var space: AABB = at * node.mesh.get_aabb()
	return Rect2(space.position.x, space.position.y, space.size.x, space.size.y)


## The seconds stand clear of the title and of every card's strip.
static func _seconds_problem(panel: ShaftPanel) -> String:
	var box: Rect2 = ShaftPanelWords.box(panel.votes().seconds_label())
	if box.intersects(ShaftPanelWords.box(panel.get_node("Title") as Label3D)):
		return "the seconds at %s lie over the title" % box
	return "the seconds at %s lie over the strip" % box if box.intersects(panel.picks().boxes()[1]) else ""
