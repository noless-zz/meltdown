extends RefCounted

## Nothing of the shaft panel or an end screen shows over the open menu (#3302, CRW-2,
## CMF-8, RUN-1). A card's words are aligned left and begin beside the menu's plate, and a
## label knows how wide it is only once drawn, so they were left in sight. In solo and
## co-op, for host and joiner, whatever comes or changes while the menu is open is
## covered on that frame, and is there as it is now on the frame the menu closes.

## Its offer has three shafts, so the first card's words begin beside the plate and end behind it.
const RUN_SEED: int = 12345
const Probe: GDScript = preload("res://tests/menu_cover_probe.gd")
const FRAME: float = 1.0 / 60.0
## An entry of each of the menu's lists, whose plates are not equally wide.
const LISTS: Array[String] = ["comfort", "hands", "skin", "close"]

var _tree: SceneTree = null
var _rig: Node3D = null
var _menu: DevMenu = null
var _choice: ShaftChoiceWiring = null
## The rig's nodes the cover has been told of.
var _known: Dictionary[int, bool] = {}


## A rig with the menu and `run`'s panel.
func _open(run: RunWiring) -> void:
	_build()
	_choice = ShaftChoiceWiring.new()
	_choice.attach(_rig)
	_choice.dig = null
	_choice.sounds.enabled = false
	_choice.open(run, {})
	_panel_frame(run)
	_open_menu(DevMenuPlaces.SHAFT)


func _build() -> void:
	_tree = SceneTree.new()
	_rig = Node3D.new()
	var camera: Node3D = Node3D.new()
	camera.name = "Camera"
	_rig.add_child(camera)
	_menu = DevMenu.new()
	_rig.add_child(_menu)
	_known.clear()


func _open_menu(place: String) -> void:
	_menu.model.place = place
	_menu.place(Transform3D.IDENTITY)
	_menu.open("")
	_menu.update({})
	_menu.cover_behind()
	_known.clear()
	for node: Node in _rig.find_children("*", "", true, false):
		_known[node.get_instance_id()] = true
	_menu.cover._listen(_tree)  # The runner's nodes are in no tree, so `_cover` tells of the new ones in its place.


## The end of a frame. "" or what still shows over the menu.
func _cover() -> String:
	for node: Node in _rig.find_children("*", "", true, false):
		if not _known.has(node.get_instance_id()):
			_known[node.get_instance_id()] = true
			_tree.node_added.emit(node)
	_menu.cover_behind()
	return AcceptanceMenuCovers.problem(_menu)


func _done() -> void:
	_menu.close()
	_choice = null
	_rig.free()
	_tree.free()


func _panel_frame(run: RunWiring, confirm: bool = false) -> void:
	_choice.set("_actions", {DevMenuModel.CONFIRM: confirm})
	_choice.update(run, false, Transform3D.IDENTITY, true, FRAME)


## A frame with the menu open, in the scene's order: menu, panel, cover. "" or what shows.
func _frame(run: RunWiring) -> String:
	_menu.update({})
	_panel_frame(run)
	return _cover()


## "" when closing the menu gives everything on the rig its layers back at once.
func _closing_problem() -> String:
	_menu.close()
	for child: Node in _rig.find_children("*", "GeometryInstance3D", true, false):
		if (child as GeometryInstance3D).layers == 0:
			return "%s is still hidden with the menu closed" % child.name
	return "" if not _tree.node_added.is_connected(_menu.cover._on_node_added) else "the closed menu still hears of new nodes"


func test_no_word_of_a_solo_panel_shows_over_the_menu() -> String:
	var run: RunWiring = RunWiring.new(RUN_SEED)
	_open(run)
	var problem: String = AcceptanceMenuCovers.problem(_menu)
	var words: Label3D = _choice.panel.cards()[0].get_node("GaugeLine1") as Label3D
	if problem == "" and (_choice.model.shaft_count != 3 or not _menu.cover.is_hidden(words)):
		problem = "of %d shafts the first card's \"%s\" is not hidden" % [_choice.model.shaft_count, words.text]
	for kind: String in LISTS:
		if not DevMenuWalk.select(_menu.model, kind) and problem == "":
			problem = "the menu at the shaft choice has no %s" % kind
		for card: int in _choice.model.kinds.size():
			_choice.model.highlight = card
			if problem == "":
				problem = _frame(run)
	if problem == "":
		problem = _closing_problem()
	_done()
	return problem


func test_votes_and_the_seconds_are_covered_for_the_host() -> String:
	var host: CoopRun = CoopRun.new(RUN_SEED, true)
	_open(host)
	var kinds: Array[String] = _choice.model.kinds
	var problem: String = _frame(host)
	for ship: int in [1, 2] as Array[int]:
		host.take_vote(ship, host.state.level_index, kinds[ship - 1])
		host.count_votes([0, 1, 2], 1000 * ship)
		if problem == "":
			problem = _frame(host)
	if problem == "" and _choice.panel.votes().seconds_text() != "9 s left":
		problem = "the time reads \"%s\"" % _choice.panel.votes().seconds_text()
	if problem == "":
		problem = _hidden_problem(_choice.panel.votes().chips_on(1), true)
	if problem == "":
		problem = _closing_problem()
	if problem == "":
		problem = _hidden_problem(_choice.panel.votes().chips_on(1), false)
	_done()
	return problem


func test_votes_and_the_taken_shaft_are_covered_for_a_joiner() -> String:
	var joiner: CoopRun = CoopRun.new(RUN_SEED, false)
	joiner.own_ship = 1
	_open(joiner)
	var kinds: Array[String] = _choice.model.kinds
	_choice.model.aside = "The host can keep the run for another day"
	var problem: String = _frame(joiner)
	for left: int in [8, 7] as Array[int]:
		joiner.vote.hear({"votes": {1: kinds[0], 0: kinds[1]} as Dictionary[int, String], "seconds_left": left})
		if problem == "":
			problem = _frame(joiner)
	joiner.take_host_choice(joiner.state.level_index, kinds[1], 0, true)
	if problem == "":
		problem = _frame(joiner)
	if problem == "" and _choice.panel.pick_text() != "Tie: drawn by lot":
		problem = "the taken shaft reads \"%s\"" % _choice.panel.pick_text()
	if problem == "":
		problem = _closing_problem()
	_done()
	return problem


## The other tests tell the cover of new nodes themselves; here the running tree must.
func test_a_running_tree_tells_the_cover_of_a_vote() -> String:
	var output: Array = []
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"-s", Probe.resource_path], output, true)
	var said: String = "".join(PackedStringArray(output))
	for line: String in said.split("\n"):
		if line.begins_with(Probe.COVER_LINE):
			return line.trim_prefix(Probe.COVER_LINE).strip_edges()
	return "the probe said nothing of the cover: %s" % said.right(600)


## `chips` as `ShaftPanelVotes.chips_on` gives them: made while the menu was open.
func _hidden_problem(chips: Array[Array], hidden: bool) -> String:
	if chips.is_empty():
		return "no vote stands on the middle card"
	for part: GeometryInstance3D in chips[0]:
		if (part.layers == 0) != hidden:
			return "%s is hidden: %s, expected %s" % [part.name, not hidden, hidden]
	return ""


func test_the_end_screens_are_covered_as_their_rows_change() -> String:
	var lists: EndScreenLists = EndScreenLists.load_shipped()
	var problem: String = ""
	for escaped: bool in [true, false] as Array[bool]:
		_build()
		var escape: EscapeScreen = EscapeScreen.new(EscapeScreenLook.load_file(), lists) if escaped else null
		var lost: DestroyedScreen = null if escaped else DestroyedScreen.new(lists)
		_rig.add_child(escape if escaped else lost)
		for count: int in [1, 3, 12] as Array[int]:
			var haul: Dictionary = {"cell_salts": count, "scrap_alloy": count}
			if escaped:
				escape.show_state(true, true, 30.0, true, false, "x", "", lists.escape_rows(haul, count, 1))
			else:
				lost.show_state(true, true, true, "x", "", lists.destroyed_rows({}, haul, count))
			if count == 1:
				_open_menu(DevMenuPlaces.END)
				if _menu.cover.hidden().is_empty():
					problem = "the end screen is nowhere behind the menu, so nothing was judged"
			var shows: String = _cover()
			if problem == "":
				problem = shows
		if problem == "":
			problem = _closing_problem()
		_done()
		if problem != "":
			return "%s screen: %s" % ["escape" if escaped else "lost", problem]
	return ""


## A new node the cover is not told of and hides was found by a walk.
func test_only_the_frame_that_opens_the_menu_walks_the_scene() -> String:
	_build()
	_open_menu(DevMenuPlaces.SHAFT)
	var late: Label3D = ShaftPanelWords.label("Late", 40.0, 0.001, HORIZONTAL_ALIGNMENT_CENTER)
	late.text = "Late"
	late.position = Vector3(0.0, 0.0, -2.0)
	_rig.add_child(late)
	_menu.cover_behind()
	var walked: bool = late.layers == 0
	_tree.node_added.emit(late)
	_menu.cover_behind()
	_menu.cover_behind()
	var told: bool = late.layers == 0
	var measured: int = (_menu.cover.get("_boxes") as DevMenuCoverBox).measured
	_done()
	return "" if not walked and told and measured == 1 else "a second walk: %s, hidden once told: %s, measured %d times" % [
		walked, told, measured]


func test_words_are_measured_from_where_they_are_aligned() -> String:
	var label: Label3D = Label3D.new()
	label.text = "faster alarm +30%"
	var problem: String = ""
	var wide: float = ShaftPanelWords.width_m(label, label.text)
	for case: Array in [[HORIZONTAL_ALIGNMENT_LEFT, 0.0], [HORIZONTAL_ALIGNMENT_CENTER, -0.5], [HORIZONTAL_ALIGNMENT_RIGHT, -1.0]]:
		label.horizontal_alignment = case[0]
		var box: AABB = DevMenuCoverBox.of_words(label)
		if absf(box.position.x - wide * float(case[1])) > 0.001 or absf(box.size.x - wide) > 0.001 \
				or absf(box.get_center().y) > 0.001 or box.size.y <= 0.0:
			problem = "aligned %d the words take %s, %.3f m wide" % [case[0], box, wide]
	var boxes: DevMenuCoverBox = DevMenuCoverBox.new()
	var before: float = boxes.of(label).size.x
	boxes.of(label)
	label.text += " and more"
	if problem == "" and (boxes.of(label).size.x <= before or boxes.measured != 2):
		problem = "longer words are %.3f m after %.3f m, measured %d times" % [boxes.of(label).size.x, before, boxes.measured]
	label.free()
	return problem
