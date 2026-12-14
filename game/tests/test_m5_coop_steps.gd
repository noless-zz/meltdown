extends RefCounted

## The m5 suite's in-scene co-op step (#2306 AC3, PRF-9): the scene's own
## session is hosted with three bot players over 127.0.0.1
## (`AcceptanceCoopHost`), the other ships are drawn and screenshotted, and the
## coop_hosting check judges it; the first bot talks and coop_voice checks
## the player hears it from that ship (#2310). `host_four_players` and the soak (#2311) are
## `test_m5_suite.gd`'s. The step is flown here through the runner in the main
## scene, so CI sees it pass everywhere but the screenshots, which only the
## device run gives.

## The replay is 3,000 ticks, flown once by each step off the headset; the
## runner flies one per frame.
const FRAME_LIMIT: int = 4000
const STEP_JSON: String = "{\"id\": \"x\", \"replay\": \"res://acceptance/replays/m5_hosting.replay\", \"checks\": [\"coop_hosting\"], %s}"


static func _shipped(suite_name: String, id: String) -> AcceptanceStep:
	var found: Array[AcceptanceSuite] = AcceptanceSuite.load_named(suite_name)
	if found.size() != 1 or found[0].error != "":
		return null
	for step: AcceptanceStep in found[0].steps:
		if step.id == id:
			return step
	return null


static func _parse(fields: String) -> String:
	var step: AcceptanceStep = AcceptanceStep.new()
	return AcceptanceStepParser.parse(JSON.parse_string(STEP_JSON % fields), "steps[0]", step)


func test_the_other_ships_step_hosts_four_players_and_takes_screenshots() -> String:
	var ships: AcceptanceStep = _shipped("m5", "coop_other_ships")
	if ships == null:
		return "m5 lacks the coop_other_ships step"
	if not ships.coop_host:
		return "the other-ships step does not host"
	if Replay.load_file(ships.replay_path).ship_count != 4:
		return "the hosting replay does not fly four players"
	if ships.screenshot_ticks.size() < 2:
		return "the other-ships step takes %d screenshots" % ships.screenshot_ticks.size()
	return ""


func test_a_bad_coop_field_is_named() -> String:
	var cases: Dictionary[String, String] = {
		"\"coop_host\": 1": "steps[0].coop_host",
		"\"coop_host\": true, \"seed\": 4": "steps[0].coop_host",
		"\"coop_link\": {\"latency_msec\": 150, \"loss\": 0.02}": "steps[0].coop_link",
		"\"coop_host\": true, \"coop_link\": {\"latency_msec\": 1500, \"loss\": 0.02}": "steps[0].coop_link.latency_msec",
		"\"coop_host\": true, \"coop_link\": {\"latency_msec\": 150, \"loss\": 0.9}": "steps[0].coop_link.loss",
		"\"coop_host\": true, \"coop_link\": {\"latency_msec\": 150}": "steps[0].coop_link",
	}
	for fields: String in cases:
		var problem: String = _parse(fields)
		if not problem.begins_with(cases[fields] + ":"):
			return "%s gave \"%s\"" % [fields, problem]
	if _parse("\"coop_host\": true, \"coop_link\": {\"latency_msec\": 150, \"loss\": 0.02}") != "":
		return "the gate's link was refused"
	return ""


func test_the_shipped_steps_pass_in_the_main_scene() -> String:
	var suite: AcceptanceSuite = AcceptanceSuite.new()
	suite.name = "m5"
	suite.steps.append(_shipped("m5", "coop_other_ships"))
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.quit_callback = func(_code: int) -> void: pass
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	main.get_node("XRRig").call("build")
	main.call("_ready")
	runner.setup(main, [suite] as Array[AcceptanceSuite], null)
	var frames: int = 0
	while not runner.finished and frames < FRAME_LIMIT:
		runner.process_frame()
		frames += 1
	var text: String = "\n".join(runner.messages)
	var hosted: int = 0
	var voiced: int = 0
	if not runner.reports.is_empty():
		for record: Dictionary in runner.reports[0].steps:
			var measured: Dictionary = record.get("measurements", {})
			if measured.get("players", 0) == 4 and measured.get("ships_drawn", 0) == 3 and measured.get("stalled_ticks", 1) == 0:
				hosted += 1
			if measured.get("voice_heard", 0) > 0:
				voiced += 1
	var crew: String = _crew_drawn(main)
	for path: String in runner.report_paths:
		DirAccess.remove_absolute(path)
	var code: int = runner.exit_code if runner.finished else -1
	if runner.main != null:
		runner.main.free()
	runner.free()
	if code != AcceptanceRunner.EXIT_PASS:
		return "the steps did not pass (exit %d): %s" % [code, text]
	if hosted != 1:
		return "the step did not host 4 players with 3 drawn and no stall"
	if voiced != 1:
		return "the step heard no voice from the talking bot"
	return crew


## "" when each other ship carries its pilot's marks and the last holds its map.
static func _crew_drawn(main: Node) -> String:
	var view: OtherShipsView = main.get_node_or_null(OtherShipsView.NODE_NAME) as OtherShipsView
	if view == null or not view.crew:
		return "the ship view draws no crew"
	for index: int in 3:
		var marks: CrewMarks = view.crew_of(index)
		if not marks.headlight().visible:
			return "ship %d's headlight is dark" % (index + 1)
		if marks.held_map().visible != (index == 2):
			return "ship %d's map shown %s" % [index + 1, marks.held_map().visible]
	return ""
