extends RefCounted

## The flow for #2997 (RUN-1, COOP-5, MP-1): two pilots launch from their bases
## over 127.0.0.1 and fly a co-op run to its last level. Each profile on disk then
## holds one more start, one more win and the same escapes, and the next solo run
## and the next co-op run either of them hosts is one level longer. The escape is
## set on each pilot's agreed sim; the choice, the way on and home are the scene's.

const TEAM_SEED: int = 2997
const NEXT_SEED: int = 777
const LEVELS: int = 3
const FLOWN_TICKS: int = 60
const PATHS: Array[String] = ["user://t2997_host.json", "user://t2997_joiner.json"]
## Carried out of each level.
const CARRIED: Dictionary = {"scrap_alloy": 2}


func test_a_run_flown_to_its_end_counts_for_both_and_makes_the_next_longer() -> String:
	_clean()
	var host: CoopBasePilot = CoopBasePilot.new(1, [TEAM_SEED, NEXT_SEED, NEXT_SEED], ProfileStore.new(PATHS[0]))
	var joiner: CoopBasePilot = CoopBasePilot.new(2, [NEXT_SEED, NEXT_SEED], ProfileStore.new(PATHS[1]))
	var both: Array[CoopBasePilot] = [host, joiner]
	var before: Array[Dictionary] = [_on_disk(0), _on_disk(1)]
	var waiting: Array[String] = [host.waiting_run(), joiner.waiting_run()]
	var problem: String = CoopBasePilot.launch_together(host, joiner)
	for index: int in LEVELS:
		if problem == "":
			problem = _fly(both, index)
		if problem == "":
			problem = _started_once(before)
		if problem == "" and index < LEVELS - 1:
			problem = _go_deeper(host, joiner)
	if problem == "":
		problem = _go_home(both)
	if problem == "":
		problem = _counted(before)
	if problem == "" and waiting != [host.waiting_run(), joiner.waiting_run()]:
		problem = "the runs at the base were %s and are %s, %s" % [waiting, host.waiting_run(), joiner.waiting_run()]
	for pilot: CoopBasePilot in both:
		if problem == "":
			problem = _next_runs(pilot)
	host.stop()
	joiner.stop()
	_clean()
	return problem


## Flies until both have agreed ticks on level `index`, asking for the level change each frame.
static func _fly(both: Array[CoopBasePilot], index: int) -> String:
	var destroyed: Array[DestroyedWiring] = [DestroyedWiring.new(), DestroyedWiring.new()]
	var flown: bool = CoopBasePilot.until(both, func() -> bool:
		var there: int = 0
		for player: int in both.size():
			var flight: CoopFlight = both[player].flight()
			if flight == null or both[player].hub.is_open():
				continue
			LevelChange.due(both[player].hub, destroyed[player], both[player].level_start, both[player].session,
				HeadRecentre.new(), 0.0, false)
			if flight.level_index == index and flight.agreed_sim() != null and flight.agreed_sim().tick >= FLOWN_TICKS:
				there += 1
		return there == both.size())
	return "" if flown else "the team did not fly level %d" % (index + 1)


## Both escape, the host picks the first shaft and each goes on once it can.
static func _go_deeper(host: CoopBasePilot, joiner: CoopBasePilot) -> String:
	for pilot: CoopBasePilot in [host, joiner]:
		_escape(pilot)
		if pilot.flight().coop_run.escape_for_choice(CARRIED).is_empty():
			return "no shafts were offered"
	var run: CoopRun = host.flight().coop_run
	if not run.choose(run.state.offer()[0]):
		return "the host's pick was refused"
	var problem: String = _on(host)
	if problem != "":
		return problem
	var waiting: CoopFlight = joiner.flight()
	var heard: bool = CoopBasePilot.until([host, joiner], func() -> bool:
		CoopNextLevel.follow(waiting)
		return CoopNextLevel.of(waiting) != null)
	return _on(joiner) if heard else "the joiner never heard of the next level"


## The press that leads on, as the scene makes it.
static func _on(pilot: CoopBasePilot) -> String:
	if pilot.hub.open_after(pilot.level_start, pilot.session):
		return "the base opened in the middle of the run"
	pilot.session = pilot.level_start.fresh_session(pilot.world, ShipInputSource.new(), pilot.session)
	return "" if pilot.flight() != null else "the run's next level is no co-op level"


static func _go_home(both: Array[CoopBasePilot]) -> String:
	for pilot: CoopBasePilot in both:
		_escape(pilot)
	for pilot: CoopBasePilot in both:
		if not pilot.hub.open_after(pilot.level_start, pilot.session) or pilot.flight() != null:
			return "the base stayed shut after the last level"
	return ""


static func _escape(pilot: CoopBasePilot) -> void:
	var agreed: Sim = pilot.flight().agreed_sim()
	for ship: ShipState in agreed.ships:
		ship.escaped = true
	agreed.collected.assign(CARRIED)


static func _started_once(before: Array[Dictionary]) -> String:
	for player: int in PATHS.size():
		var started: int = int(_on_disk(player)["runs_started"]) - int(before[player]["runs_started"])
		if started != 1:
			return "in the run, player %d's profile on disk has %d more starts" % [player, started]
	return ""


static func _counted(before: Array[Dictionary]) -> String:
	for player: int in PATHS.size():
		var want: Dictionary = before[player].duplicate()
		want["runs_started"] += 1
		want["runs_won"] += 1
		want["levels_escaped"] += LEVELS
		want["deepest_level"] = LEVELS
		want["components_banked"] += LEVELS * int(CARRIED["scrap_alloy"])
		if _on_disk(player) != want:
			return "player %d's profile on disk has %s, expected %s" % [player, _on_disk(player), want]
	return ""


## `pilot` hosts another co-op run, and then starts a new solo one.
static func _next_runs(pilot: CoopBasePilot) -> String:
	for row: String in [CoopStationRows.HOST, CoopStationRows.READY, CoopStationRows.LAUNCH]:
		pilot.hub.coop.press(row)
	pilot.hub.step_coop(ShipState.TICK_DT)
	var flight: CoopFlight = pilot.level_start.coop
	if flight == null or flight.coop_run == null:
		return "hosting again left no run"
	pilot.level_start.run.start_new()
	var lengths: Array[int] = [flight.coop_run.state.plan.level_count(), pilot.level_start.run.state.plan.level_count()]
	return "" if lengths == [LEVELS + 1, LEVELS + 1] else "the next co-op and solo runs have %s levels" % [lengths]


static func _on_disk(player: int) -> Dictionary:
	return ProfileStore.new(PATHS[player]).load_profile().stats.to_dict()


static func _clean() -> void:
	for path: String in PATHS:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
