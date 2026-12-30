extends RefCounted

## How the co-op suspend row and the joiner's line look on the shaft panel (#3210, RUN-8,
## ARC-4, CMF-8): the words are data, and in every state they stay inside the cards'
## width and clear of the cards, the votes of four pilots, the prompt and the level marks.

const RUN_SEED: int = 12345
const FRAME: float = 1.0 / 60.0
const TEAM: int = 4
## The row's label and detail in each state.
const STATES: Array[Array] = [["row_text", "detail_text"], ["ask_text", "ask_detail_text"],
	["ask_replace_text", "ask_detail_text"], ["leaving_text", "leaving_detail_text"],
	["refused_text", "refused_detail_text"], ["refused_newer_text", "refused_detail_text"]]


static func _open(run: RunWiring) -> ShaftChoiceWiring:
	var wiring: ShaftChoiceWiring = ShaftChoiceWiring.new()
	wiring.attach(Node3D.new())
	wiring.dig = null
	wiring.open(run, {})
	wiring.update(run, false, Transform3D.IDENTITY, true, FRAME)
	return wiring


## A panel shown with four votes on its first card and the seconds left.
static func _show(wiring: ShaftChoiceWiring) -> void:
	var model: ShaftPanelModel = wiring.model
	for ship: int in TEAM:
		model.votes[ship] = model.kinds[0]
	model.own_ship = 1
	model.seconds_left = 10
	model.put_note(model.kinds[0], wiring.look["picks"]["own_text"])
	wiring.panel.show_model(model, true)


func test_the_hosts_row_fits_in_every_state() -> String:
	return _host_problem(CoopSuspendRow.load_words())


func test_a_longer_question_is_refused() -> String:
	var words: Dictionary = CoopSuspendRow.FALLBACK.duplicate()
	words["ask_text"] = "Everyone in the team goes home, and you keep the run for another day"
	var problem: String = _host_problem(words)
	return "" if problem.contains("wider") else "expected it to be too wide, got \"%s\"" % problem


func test_the_joiners_line_fits_and_is_no_entry() -> String:
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	joiner.own_ship = 1
	var wiring: ShaftChoiceWiring = _open(joiner)
	_show(wiring)
	var problem: String = _fit_problem(wiring)
	if problem == "" and (wiring.panel.aside_text() != wiring.team_row.words["joiner_text"] \
			or wiring.panel.entry_points().size() != wiring.model.shaft_count):
		problem = "it reads \"%s\", with %d entries" % [wiring.panel.aside_text(), wiring.panel.entry_points().size()]
	wiring.aiming.rig.free()
	return problem


func test_a_solo_panel_has_neither() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED)
	run.saves = RunSaveStore.new("user://t3210_solo.json")
	var wiring: ShaftChoiceWiring = _open(run)
	var words: Dictionary = RunSuspend.FALLBACK
	var problem: String = ""
	if wiring.panel.shaft_texts() != PackedStringArray([words["row_text"]]) \
			or wiring.panel.detail_texts() != PackedStringArray([words["detail_text"]]):
		problem = "the solo row reads %s, %s" % [wiring.panel.shaft_texts(), wiring.panel.detail_texts()]
	elif wiring.panel.aside_text() != "" or wiring.panel.has_node("Aside"):
		problem = "a solo panel has a joiner's line"
	wiring.aiming.rig.free()
	return problem


func test_pressing_the_row_sounds_like_a_choice_and_a_refusal_like_one() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	var wiring: ShaftChoiceWiring = _open(host)
	wiring.team_row.store = CoopRunSaveStore.new("user://t3210_none.json")
	wiring.model.highlight = wiring.model.kinds.find(RunSuspend.ROW_KIND)
	var heard: Array[Array] = []
	for press: int in 2:  # The second is refused: there is no game to end.
		wiring.sounds.opened()
		for held: bool in [false, true]:
			wiring.set("_actions", {DevMenuModel.CONFIRM: held})
			wiring.update(host, false, Transform3D.IDENTITY, true, 1.0)
		heard.append(wiring.sounds.requested.duplicate())
	wiring.aiming.rig.free()
	return "" if heard == [[ShaftSoundTable.SELECT], [ShaftSoundTable.REFUSED]] else "heard %s" % [heard]


func test_the_words_come_from_data() -> String:
	if CoopSuspendRow.load_words() != CoopSuspendRow.FALLBACK:
		return "the shipped words differ from the built-in ones"
	var text: String = FileAccess.get_file_as_string(RunSuspend.WORDS_FILE)
	var mine: Dictionary = CoopSuspendRow.load_words(text.replace("The run is kept", "Kept"))
	if mine["leaving_text"] != "Kept":
		return "a changed word was not read"
	for broken: String in ["{}", "[]", text.replace("The run is kept", " "), text.replace("leaving_text", "leaving_txt")]:
		if CoopSuspendRow.load_words(broken) != CoopSuspendRow.FALLBACK:
			return "a broken file was used: %s" % broken
	return ""


static func _host_problem(words: Dictionary) -> String:
	var wiring: ShaftChoiceWiring = _open(CoopRun.new(RUN_SEED, true))
	var row: int = wiring.model.kinds.find(RunSuspend.ROW_KIND)
	wiring.model.highlight = row  # The mark before it makes it widest.
	var problem: String = "" if row == wiring.model.shaft_count else "the row is not the first under the shafts"
	for state: Array in STATES:
		wiring.model.labels[row] = words[state[0]]
		wiring.model.details[row] = words[state[1]]
		_show(wiring)
		if problem == "":
			problem = _fit_problem(wiring)
	wiring.aiming.rig.free()
	return problem


## "" when every word of the panel outside the cards is clear of every other and of the
## cards, and none is wider than the cards together.
static func _fit_problem(wiring: ShaftChoiceWiring) -> String:
	var size: Vector2 = wiring.shapes.plate_size_m
	var cards: Rect2 = Rect2()
	for card: ShaftPanelCard in wiring.panel.cards():
		var middle: Vector2 = Vector2(card.position.x, card.position.y - wiring.shapes.lengths["plate_drop_m"])
		var plate: Rect2 = Rect2(middle - size * 0.5, size)
		cards = plate if cards.size == Vector2.ZERO else cards.merge(plate)
	var taken: Dictionary[String, Rect2] = {"the cards": cards}
	var progress: Vector2 = Vector2(wiring.panel.progress().position.x, wiring.panel.progress().position.y)
	for parent: Node in [wiring.panel, wiring.panel.progress(), wiring.panel.votes()]:
		for child: Node in parent.get_children():
			var word: Label3D = child as Label3D
			if word == null or not word.visible or word.text == "" or word.name.begins_with("ChipName"):
				continue
			var box: Rect2 = ShaftPanelWords.box(word)
			if parent == wiring.panel.progress():
				box.position += progress
			if box.size.x > cards.size.x:
				return "\"%s\" is %.2f m, wider than the cards' %.2f m" % [word.text, box.size.x, cards.size.x]
			for other: String in taken:
				if box.intersects(taken[other]):
					return "\"%s\" at %s lies over %s at %s" % [word.text, box, other, taken[other]]
			taken["\"%s\"" % word.text] = box
	return "" if taken.size() > 5 else "only %s was measured" % [taken.keys()]
