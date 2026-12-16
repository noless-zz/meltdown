extends RefCounted

## Launch while a run waits asks first, in two steps (#1547, RUN-7, RUN-8,
## CRW-2): at the Launch station Resume is the first and highlighted action;
## choosing Launch only asks "Start a new run?" over "Level N run will be lost"
## (the owner's question, in two lines of at most `max_row_chars`, #1300) with
## Resume selected beside it, and only a second confirm scraps
## the run. With no waiting run nothing is asked and one press launches.

const SHIP_PATH: String = "res://data/ships/default_ship.json"
const ROLES_PATH: String = "res://data/crew/roles.json"
const LEVEL: int = 4
const SEED: int = 5551212
const RUN_SEED: int = 12345
const OTHER_SEED: int = 4242
const SAVE_PATH: String = "user://t1547_hub_run.json"
const RESUME: Dictionary = {"action": HubText.ACTION_RESUME}
const ASK: Dictionary = {"action": HubText.ACTION_LAUNCH_ASK}
const LAUNCH: Dictionary = {"action": HubText.ACTION_LAUNCH}


static func _texts(dir: String) -> Dictionary:
	var texts: Dictionary = {}
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".json"):
			texts[file] = FileAccess.get_file_as_string(dir.path_join(file))
	return texts


## A hub text at the Launch station, with `save` waiting (null for none).
static func _station(save: RunSave) -> HubText:
	var model: HubModel = HubModel.create(
		HubConfig.load_shipped(),
		Profile.new(),
		CrewRoles.parse_json(FileAccess.get_file_as_string(ROLES_PATH)),
		ComponentList.parse(_texts(ComponentList.COMPONENTS_DIR)),
		UpgradeTree.parse(_texts(UpgradeTree.UPGRADES_DIR)),
		Fitting.new(),
		JSON.parse_string(FileAccess.get_file_as_string(SHIP_PATH)))
	model.set_waiting(save)
	var hub: HubText = HubText.new(model)
	hub.choose_station("launch")
	return hub


static func _save() -> RunSave:
	var save: RunSave = RunSave.new()
	save.run_seed = SEED
	save.next_level = LEVEL
	save.ship = "default_ship"
	return save


static func _words() -> HubWords:
	return HubConfig.load_shipped().words


## Every selectable row's action, top to bottom.
static func _actions(hub: HubText) -> Array[Dictionary]:
	var keep: int = hub.row
	var out: Array[Dictionary] = []
	hub.row = 0
	while hub.selected_line() > 0:
		out.append(hub.selected())
		hub.row += 1
	hub.row = keep
	return out


static func _select(hub: HubText, want: Dictionary) -> bool:
	hub.move(-1000)
	for i: int in hub.lines().size():
		if hub.selected() == want:
			return true
		hub.move(1)
	return false


func test_resume_is_the_first_and_highlighted_action_while_a_run_waits() -> String:
	var hub: HubText = _station(_save())
	if _actions(hub) != [RESUME, ASK]:
		return "the Launch station's actions are %s" % str(_actions(hub))
	if hub.selected() != RESUME:
		return "the station opens on %s, not Resume" % str(hub.selected())
	if hub.lines().has(_words().row("launch_ask_row")):
		return "the question shows before Launch was chosen: %s" % str(hub.lines())
	return ""


func test_one_press_of_launch_only_asks_and_selects_resume() -> String:
	var hub: HubText = _station(_save())
	if not _select(hub, ASK):
		return "no Launch row asks: %s" % str(_actions(hub))
	var reason: String = hub.press()
	if reason != "" or not hub.launched.is_empty() or not hub.resumed.is_empty() or not hub.model.run_waits():
		return "one press gave reason \"%s\", launched %s, resumed %s" % [reason, str(hub.launched), str(hub.resumed)]
	var question: String = _words().row("launch_ask_row")
	var lost: String = _words().row("launch_lost_row", {"level": LEVEL})
	if question != "Start a new run?" or lost != "Level %d run will be lost" % LEVEL:
		return "the question reads \"%s\" \"%s\"" % [question, lost]
	var lines: Array[String] = hub.lines()
	var at: int = lines.find(question)
	if at < 0 or lines.find(lost) != at + 1 or lines.find(_words().row("resume_row", {"level": LEVEL})) != at + 2:
		return "the question with Resume under it is not shown: %s" % str(lines)
	if _actions(hub) != [RESUME, LAUNCH] or hub.selected() != RESUME:
		return "after asking: actions %s, selected %s" % [str(_actions(hub)), str(hub.selected())]
	return ""


func test_pressing_twice_in_a_row_resumes_rather_than_scraps() -> String:
	var hub: HubText = _station(_save())
	_select(hub, ASK)
	hub.press()
	hub.press()
	if not hub.launched.is_empty() or hub.resumed != {"resume": true}:
		return "two presses launched %s, resumed %s" % [str(hub.launched), str(hub.resumed)]
	return ""


func test_the_second_confirm_launches() -> String:
	var hub: HubText = _station(_save())
	_select(hub, ASK)
	hub.press()
	if not _select(hub, LAUNCH) or hub.selected_row()["text"] != _words().row("launch_confirm_row"):
		return "no confirm row after asking: %s" % str(hub.lines())
	var reason: String = hub.press()
	if reason != "" or hub.launched.is_empty() or hub.launched != hub.model.launch():
		return "the confirm gave reason \"%s\", launched %s" % [reason, str(hub.launched)]
	return ""


func test_no_waiting_run_means_no_question() -> String:
	var hub: HubText = _station(null)
	if _actions(hub) != [LAUNCH] or hub.selected() != LAUNCH:
		return "with no waiting run the station acts %s" % str(_actions(hub))
	var reason: String = hub.press()
	if reason != "" or hub.launched.is_empty() or hub.model.launch_asking:
		return "one press gave reason \"%s\", launched %s, asking %s" % [reason, str(hub.launched), hub.model.launch_asking]
	return ""


func test_leaving_the_station_or_a_new_waiting_run_asks_again() -> String:
	var hub: HubText = _station(_save())
	_select(hub, ASK)
	hub.press()
	hub.leave_station()
	hub.choose_station("launch")
	if hub.model.launch_asking or _actions(hub) != [RESUME, ASK]:
		return "back at the station the hub still asks: %s" % str(_actions(hub))
	_select(hub, ASK)
	hub.press()
	hub.model.set_waiting(_save())
	if hub.model.launch_asking:
		return "a new waiting run keeps the old question"
	return ""


func test_the_launch_row_has_no_old_discard_note() -> String:
	var hub: HubText = _station(_save())
	_select(hub, ASK)
	if hub.note() != "" or not _words().row("launch_discard_note").is_empty():
		return "the launch row's note is \"%s\"" % hub.note()
	return ""


## Through the hub wiring (the flat panel), as the game presses it: one confirm
## on Launch leaves the save on disk and starts no launch; the second does.
func test_a_single_confirm_never_scraps_the_saved_run() -> String:
	_clean()
	var hub: HubWiring = HubWiring.new()
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(RUN_SEED, null, func() -> int: return OTHER_SEED)
	level_start.run.saves = RunSaveStore.new(SAVE_PATH)
	level_start.source = level_start.run.level_source()
	level_start.run.escape_for_choice({}, 0)
	RunLevelEnd.suspend(level_start.run)
	hub.open_after(level_start, null)
	var result: String = ""
	if not hub.is_open() or not hub.text.model.run_waits():
		result = "the hub did not open on the waiting run"
	if result == "":
		while hub.text.page_id() != HubConfig.FIT:
			hub.text.turn_page(1)
		hub.text.move(1000)  # The last row: Launch.
		if hub.text.selected() != ASK:
			result = "the last row acts %s" % str(hub.text.selected())
	if result == "":
		_confirm(hub)
		if hub.launching.is_launching() or not level_start.run.saves.has_save() or not hub.is_open():
			result = "one confirm: launching %s, save left %s, hub open %s" % [hub.launching.is_launching(),
				level_start.run.saves.has_save(), hub.is_open()]
	if result == "":
		hub.text.move(1000)  # The confirm row, under Resume.
		if hub.text.selected() != LAUNCH:
			result = "after asking the last row acts %s" % str(hub.text.selected())
	if result == "":
		_confirm(hub)
		if not hub.launching.is_launching():
			result = "the second confirm did not start the launch"
	if hub.panel != null:
		hub.panel.free()
	_clean()
	return result


## Lets A go, presses it and lets it go again: the panel counts no button held
## from its opening.
static func _confirm(hub: HubWiring) -> void:
	for down: bool in [false, true, false]:
		hub.set("_actions", {DevMenuModel.CONFIRM: down})
		hub.update(false, Transform3D.IDENTITY, 0.0)


static func _clean() -> void:
	for each: String in [SAVE_PATH, SafeFileWrite.temp_path(SAVE_PATH)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(each)
