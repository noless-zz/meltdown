extends RefCounted

## The `ship_summary` check (#1357, CRF-4, CRW-1, CRW-2, DEV-6, decision record
## 0005), lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "ship_summary", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "profile": "res://acceptance/fittings/craft_and_fit_profile.json",
##      "checks": ["no_script_errors", "ship_summary"]}
##
## After the replay the hub opens on the run (`HubWiring.open_for`) with the
## profile and fitting in scratch files, and its arrival fade is waited out
## (`hub_room_check.gd`, #1425). Scripted stick and A presses build the
## engine upgrade the profile's bank pays for, then take the Fitting Bay into
## use: its screen must show the summary at stock; with the engine slot chosen
## on the ship (#1366) and the stick on the mount row (not yet pressed) the screen must show each attribute the part changes
## as before and after; once mounted the summary must read the new value
## against stock and the fitting file hold the part; the strip row must then
## empty the saved fitting and bring the summary back to stock. Whether the
## rows read well stays human-checked in the headset.
##
## With the hub file's bars (#1385) the summary row must draw the summary's
## bars in place of the ship, and the mount row one pair of bars, before and
## after, per attribute the part changes, its words beside them. Each is
## photographed after a few drawn frames (#2717): the screen, its title and the
## mounted part's card must not be one flat colour in a picture
## (`AcceptanceStationShot`); a headless display takes and judges none.

const CHECK: String = "ship_summary"
const PROFILE_FILE: String = "user://meltdown_acceptance_ship_summary_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_ship_summary_fitting.json"
const SLOT: String = "engine"
const SUMMARY: String = "summary"
const Helper: GDScript = preload("res://acceptance/acceptance_craft_and_fit_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(_step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_summary.bind(base), _shoot.bind(base, SUMMARY),
		_offer.bind(base), _shoot.bind(base, "before_after"), _fit_and_strip.bind(base)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The engine part built and the bay taken into use, on its summary at stock.
static func _summary(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var measurements: Dictionary = base.measured
	var model: HubModel = hub.text.model
	var engine: String = _first_engine(model)
	measurements["crafted"] = engine
	if engine == "" or not Helper.press_row(main, hub, {"action": HubText.ACTION_CRAFT, "id": engine}):
		return Helper.no_row(hub, engine if engine != "" else "an engine part from the profile's bank")
	var mount: Dictionary = {"action": HubText.ACTION_FIT, "slot": SLOT, "id": engine}
	var changes: Array[Dictionary] = model.preview(mount)
	if changes.is_empty():
		return "mounting %s changes no attribute" % engine
	var stat: String = changes[0]["stat"]
	if not Helper.choose_station(main, hub, "fit"):
		return "the stick and A did not take the Fitting Bay into use"
	var stock: String = _value_line(model, stat)
	if not _scroll_to(main, hub, {}, stock):
		return "the Fitting Bay never shows \"%s\": %s" % [stock, hub.text.lines()]
	measurements["stock"] = stock
	if not HubFitBoard.shows(model):
		return ""
	var board: HubBoardView = _board(hub)
	if board == null or not board.visible or board.fills.is_empty() or board.marks.size() != board.fills.size():
		return "the summary row draws no bars against stock"
	measurements["summary_bars"] = board.fills.size()
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## The engine slot chosen and the stick on the part's mount row, not yet pressed.
static func _offer(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var model: HubModel = hub.text.model
	var mount: Dictionary = {"action": HubText.ACTION_FIT, "slot": SLOT, "id": base.measured["crafted"]}
	var changes: Array[Dictionary] = model.preview(mount)
	var before_after: String = HubSummaryRows.change_text(model.config.words, changes[0])
	base.measured["changed"] = changes[0]["stat"]
	base.measured["before_after"] = before_after
	var slot_row: Dictionary = {"action": HubFitBay.ACTION_SLOT, "slot": SLOT}
	if not Helper.press_in_station(main, hub, slot_row) or not _scroll_to(main, hub, mount, before_after):
		return "with the mount row selected the screen does not show \"%s\": %s" % [before_after, hub.stations.texts()]
	if not HubFitBoard.shows(model):
		return ""
	var board: HubBoardView = _board(hub)
	if board.befores.size() != changes.size() or board.befores.size() != board.fills.size():
		return "the mount draws %s for %d changes" % [board.items.keys(), changes.size()]
	base.measured["before_after_pairs"] = board.befores.size()
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	return ""


## A on the mount row, then the strip row: each saved and read by the summary.
static func _fit_and_strip(base: AcceptanceDrawnBase) -> String:
	var main: Node = base.runner.main
	var hub: HubWiring = base.hub
	var model: HubModel = hub.text.model
	var engine: String = base.measured["crafted"]
	var stat: String = base.measured["changed"]
	var stock: String = base.measured["stock"]
	Helper._tap(main, Helper.A, Vector2.ZERO)
	if FittingStore.new(FITTING_FILE).load_fitting().parts[SLOT] != engine:
		return "mounting %s was not saved to the fitting" % engine
	var fitted: String = _value_line(model, stat)
	base.measured["fitted"] = fitted
	if fitted == stock or not hub.text.lines().has(fitted):
		return "after the mount the summary does not read \"%s\"" % fitted
	if not Helper.press_in_station(main, hub, {"action": HubText.ACTION_STRIP}):
		return "no Fitting Bay row strips the ship to stock"
	if not FittingStore.new(FITTING_FILE).load_fitting().is_empty() or _value_line(model, stat) != stock:
		return "after the strip the fitting is %s and the summary reads \"%s\"" % [
			FittingStore.new(FITTING_FILE).load_fitting().to_json(), _value_line(model, stat)]
	var drawn: String = "; %d summary bars, %d before and after pairs" % [base.measured["summary_bars"],
		base.measured["before_after_pairs"]] if base.measured.has("summary_bars") else ""
	base.summary = "summary read \"%s\", mount showed \"%s\", then \"%s\", strip went back to stock%s" % [
		stock, base.measured["before_after"], fitted, drawn]
	return ""


## Photographs the bay's screen as `what`; the problem with the picture, or "".
## The summary row selects no item, so no card stands under it.
static func _shoot(base: AcceptanceDrawnBase, what: String) -> String:
	return AcceptanceStationShot.shoot(base, CHECK, "%s_%s.png" % [CHECK, what], HubFitBay.STATION, what, what != SUMMARY)


## The bay's bars, or null on the flat panel.
static func _board(hub: HubWiring) -> HubBoardView:
	return hub.stations.view(HubFitBay.STATION).board if hub.stations != null else null


## The first engine upgrade the profile can build now, or "".
static func _first_engine(model: HubModel) -> String:
	for id: String in model.craftable():
		if model.tree.get_upgrade(id).kind == SLOT:
			return id
	return ""


## The summary row's words for attribute `stat` as the model stands.
static func _value_line(model: HubModel, stat: String) -> String:
	for entry: Dictionary in model.summary():
		if entry["stat"] == stat:
			return HubSummaryRows.value_text(model.config.words, entry)
	return ""


## From the top of the station in use, moves the stick down until the selected
## row's action is `want` and the station's screen shows `line`, without
## pressing. False when the foot is reached first.
static func _scroll_to(main: Node, hub: HubWiring, want: Dictionary, line: String) -> bool:
	for i: int in Helper.MAX_MOVES:
		var before: int = hub.text.selected_line()
		Helper._tap(main, {}, Helper.STICK_UP)
		if hub.text.selected_line() == before:
			break
	for i: int in Helper.MAX_MOVES:
		if hub.text.selected() == want and _shows(hub, line):
			return true
		var at: int = hub.text.selected_line()
		Helper._tap(main, {}, Helper.STICK_DOWN)
		if hub.text.selected_line() == at:
			return false
	return false


## Whether the station's screen shows `line`, plain or as the marked selected
## row (picking a slot on the bay's ship leaves room for one row, #1366), or
## beside a bar the bay draws (#1385).
static func _shows(hub: HubWiring, line: String) -> bool:
	var texts: Array[String] = hub.stations.texts()
	var view: HubFittingView = hub.stations.view(HubFitBay.STATION)
	if view != null and view.board.visible:
		for id: String in view.board.items:
			texts.append_array(view.board.item_texts(id))
	return texts.has(line) or texts.has(str(HubPanelLook.load_file()["mark_text"]) + line)
