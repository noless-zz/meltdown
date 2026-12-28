extends RefCounted

## The `coop_run_counts` check (#3112, RUN-1, COOP-5, CRW-1, decision record
## 0005), a part of the m5 step `coop_run`: what a co-op run takes from the
## scene's own pilot and what it leaves with them.
##
## The scene's pilot has `FINISHED` finished runs and a Surveyor. They host from
## the base's Co-op station and launch; a bot (`AcceptanceCoopRunPair`), who
## brings no profile and so no finished runs, joins. Scripted buttons then take
## the scene through level 1's escape and the shaft panel to level 2. The press on
## the escape screen must leave nobody behind (#3152): the screen stays until the bot
## has pressed too.
##
## - The panel's place in the run and both plans must have the levels the run file
##   gives the host's next solo run (#2996).
## - The saved profile must then count one start and one escape with what was
##   banked, and no win and no loss (#2997).
## - The held map must draw every box of level 2 from its first frame (#2995).
##
## The profile and fitting are scratch files, removed again; the player's are
## never read or written. It leaves the scene on a level whose game is closed, so
## it is the step's last check. It takes no picture.

const CHECK: String = "coop_run_counts"
const MENU_CHECK: GDScript = preload("res://acceptance/checks/menu_at_base_check.gd")
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const PROFILE_FILE: String = "user://meltdown_acceptance_coop_run_counts_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_coop_run_counts_fitting.json"
## The escape screen, the dig and the launch's fade take a few seconds each.
const WAIT_FRAMES: int = 1800
## Half a second in which the scene's press alone must lead nowhere.
const ALONE_FRAMES: int = 30
const FINISHED: int = 4
const SURVEYOR: String = "surveyor"
## The ids of the miners the pilot starts with; one rescued gets another.
const OWN_CREW: String = "check-"
## What the team brings out of level 1.
const HAUL: Dictionary = {"scrap_alloy": 3}
const MINERS: int = 2
## The team's run. Not the step's: the first miner out of its level 1 is a
## Surveyor, who would reveal level 2 without the pilot's own.
const TEAM_SEED: int = 3112


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var problem: String = fly(runner.main, [SURVEYOR], measurements)
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, problem]
	return [AcceptanceReport.RESULT_PASS, "a run of %d levels, one start and one escape counted, all %d boxes of level 2 on the map" % [
		measurements["run_levels"], measurements["level_two_boxes"]]]


## Flies the check with a crew of `crew` on the scene's pilot and puts the scene's
## run back; "" or what is wrong. The step's test leaves the Surveyor out.
static func fly(main: Node, crew: Array[String], measurements: Dictionary) -> String:
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	if level_start == null or hub == null or destroyed == null or level_start.run == null or not level_start.run.active():
		return "the scene flies no run"
	_remove_scratch()
	var own: RunWiring = level_start.run
	level_start.run = _pilots_run(crew)
	var before: ProfileStats = ProfileStore.new(PROFILE_FILE).load_profile().stats  # The solo run at the base counts a start.
	destroyed.reset()
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = _launch(main, pair)
	if problem == "":
		problem = _escape_and_choose(main, pair, measurements)
	if problem == "":
		problem = _judge_profile(before, measurements)
	if problem == "":
		problem = _judge_map(main, measurements)
	if problem == "":
		problem = pair.follow_on()
	if hub.is_open():
		hub.close()
	hub.coop = null  # The next opening makes the station with its shipped settings.
	pair.fly_host = Callable()
	pair.stop()
	for open_flight: CoopFlight in [level_start.coop, level_start.coop_flown]:
		if open_flight != null:
			open_flight.stop()  # Also one a failed check left before the pair had it.
	destroyed.reset()
	level_start.coop = null
	level_start.coop_flown = null
	level_start.run = own
	_remove_scratch()
	return problem


## The run waiting at the scene's base, with the pilot's profile saved in the scratch file.
static func _pilots_run(crew: Array[String]) -> RunWiring:
	var profile: Profile = Profile.new()
	profile.stats.runs_won = FINISHED
	for role: String in crew:
		profile.crew.append({Profile.CREW_ID: OWN_CREW + role, Profile.CREW_ROLE: role, Profile.CREW_RANK: 1})
	ProfileStore.new(PROFILE_FILE).save(profile)
	var run: RunWiring = RunWiring.new(TEAM_SEED, ProfileStore.new(PROFILE_FILE), func() -> int: return TEAM_SEED)
	run.ship.fittings = FittingStore.new(FITTING_FILE)
	return run


## The scene's pilot hosts from the base and launches; both fly level 1.
static func _launch(main: Node, pair: AcceptanceCoopRunPair) -> String:
	var level_start: LevelStart = main.get("level_start") as LevelStart
	var hub: HubWiring = main.get("hub") as HubWiring
	hub.level_start = level_start
	hub.coop = null
	if not hub.open_for(level_start.run):
		return "the hub did not open"
	# The nightly check neither registers a room nor announces its game.
	hub.coop.server_address = ""
	hub.coop.beacon_address = "127.0.0.1"
	hub.coop.beacon_port = 9
	var arrival: String = ROOM_CHECK.wait_for_arrival(main, hub)
	if arrival != "":
		return arrival
	pair.host_station = hub.coop
	pair.fly_host = _scene_flies.bind(main, pair)
	return pair.start(TEAM_SEED)


## Frames of the scene until the base's launch flies its level.
static func _scene_flies(main: Node, pair: AcceptanceCoopRunPair) -> String:
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if not _frames_until(main, pair, func() -> bool: return level_start.coop_flown != null):
		return "the base's launch flew no co-op level"
	return _take_scene(main, pair)


## The pair's host is the co-op level the scene flies now.
static func _take_scene(main: Node, pair: AcceptanceCoopRunPair) -> String:
	pair.host = (main.get("level_start") as LevelStart).coop_flown
	pair.host_session = main.get("session") as LocalSession
	return "" if pair.host.coop_run != null else "the scene's co-op level has no run"


## Both escape level 1; the scene's pilot presses on and votes for the first shaft,
## the bot votes for it too (#3151), and the scene is on level 2 one frame later.
static func _escape_and_choose(main: Node, pair: AcceptanceCoopRunPair, measurements: Dictionary) -> String:
	var destroyed: DestroyedWiring = main.get("destroyed") as DestroyedWiring
	var choice: ShaftChoiceWiring = destroyed.escape.choice
	var team: CoopRun = pair.host.coop_run
	var press: Dictionary = {"buttons": {destroyed.restart_button(): true}}
	_frame(main, pair)  # The scene sees the game under way before it ends.
	for sim: Sim in [pair.host.coop.host.sim, pair.host.agreed_sim(), pair.bot.agreed_sim()]:
		_escape(sim)
	pair.bot.coop_run.escape_for_choice({})
	if not _frames_until(main, pair, destroyed.escape.sequence.prompt_shown):
		return "the escape screen never offered its press"
	_frame(main, pair)
	_frame(main, pair, press)
	for waited: int in ALONE_FRAMES:
		_frame(main, pair)
	var told: Array[int] = pair.bot.escape_ready.ready
	measurements["pressed_first"] = "ships %s, %d s left" % [told, pair.bot.escape_ready.seconds_left]
	if choice.is_open() or told != [0]:
		return "one press alone went on (%s), or the bot was told that ships %s pressed" % [choice.is_open(), told]
	pair.bot.escape_ready.goes_on(true)  # The bot presses.
	if not _frames_until(main, pair, choice.is_open):
		return "the presses on the escape screen opened no shaft panel"
	if not _frames_until(main, pair, choice.choosing):
		return "the shaft panel never showed after the dig"
	_frame(main, pair)
	var levels: int = RunPlan.build(0, FileAccess.get_file_as_string(RunWiring.RUN_FILE), FINISHED).level_count()
	var marks: ShaftPanelProgress = choice.panel.progress()
	var place: String = marks.text()
	measurements["run_levels"] = levels
	measurements["panel_place"] = place
	if place != ShaftPanelProgress.words_for(marks.look, Vector3i(2, levels, team.state.current_depth())):
		return "the shaft panel says \"%s\", the run file gives the host %d levels" % [place, levels]
	var planned: Array[int] = [team.state.plan.level_count(), pair.bot.coop_run.state.plan.level_count()]
	if planned != [levels, levels]:
		return "the host and the bot plan %s levels, the run file gives the host %d" % [planned, levels]
	_frame(main, pair, press)
	if team.chose != "" or team.requested == "":
		return "A on the panel gave \"%s\" as this pilot's vote and took \"%s\"" % [team.requested, team.chose]
	pair.bot.coop_run.choose(team.requested)
	CoopNextLevel.follow(pair.bot)  # Sends the bot's vote.
	if not _frames_until(main, pair, func() -> bool: return team.chose != "") or not bool(main.get("level_build_held")):
		return "A on the panel took no shaft"
	_frame(main, pair)
	var level_start: LevelStart = main.get("level_start") as LevelStart
	if level_start.coop_flown == null or level_start.coop_flown.level_index != 1:
		return "the scene does not fly the run's level 2"
	return _take_scene(main, pair)


static func _escape(sim: Sim) -> void:
	for ship: ShipState in sim.ships:
		ship.escaped = true
	sim.collected.assign(HAUL)
	if sim.rescue == null:
		sim.rescue = MinerRescue.new()
	sim.rescue.carried.assign([MINERS, 0])


## The profile on disk after level 1: what it counted at the base, `before`, and
## the team's run with this one escape.
static func _judge_profile(before: ProfileStats, measurements: Dictionary) -> String:
	var saved: Profile = ProfileStore.new(PROFILE_FILE).load_profile()
	var want: ProfileStats = ProfileStats.from_dict(before.to_dict())
	want.record_run_start()
	want.record_escape(0, MINERS, HAUL)
	measurements["stats_before"] = JSON.stringify(before.to_dict(), "", true)
	measurements["stats"] = JSON.stringify(saved.stats.to_dict(), "", true)
	measurements["banked"] = saved.banked.duplicate()
	if not saved.stats.equals(want):
		return "after level 1 the profile counts %s, one start and one escape make %s" % [saved.stats.to_dict(), want.to_dict()]
	for kind: String in HAUL:
		if saved.count_of(kind) != HAUL[kind]:
			return "the profile holds %s, the team brought out %s" % [saved.banked, HAUL]
	var joined: Array[Dictionary] = saved.crew.filter(func(member: Dictionary) -> bool:
		return not str(member[Profile.CREW_ID]).begins_with(OWN_CREW))
	if joined.size() != MINERS:
		return "%d miners joined the crew, %d were brought out" % [joined.size(), MINERS]
	# One who joins now would reveal level 2 whatever the pilot's own crew does.
	if joined.any(func(member: Dictionary) -> bool: return str(member[Profile.CREW_ROLE]) == SURVEYOR):
		return "a miner rescued on level 1 is a Surveyor, so level 2's map says nothing about the pilot's own"
	return ""


## The scene's map after the first frame of level 2.
static func _judge_map(main: Node, measurements: Dictionary) -> String:
	var map: MapWiring = main.get("map") as MapWiring
	var session: LocalSession = main.get("session") as LocalSession
	var boxes: int = session.replay.walls().boxes.size()
	measurements["level_two_boxes"] = boxes
	measurements["map_start_boxes"] = map.start_boxes
	if not map.revealed or map.start_boxes != boxes:
		return "the map draws %d of level 2's %d boxes at its start" % [map.start_boxes, boxes]
	return ""


static func _frames_until(main: Node, pair: AcceptanceCoopRunPair, done: Callable) -> bool:
	for waited: int in WAIT_FRAMES:
		if done.call():
			return true
		_frame(main, pair)
	return done.call()


## One frame of the scene with the controls in `changes`, and one tick of the bot's
## game. The scene ticks the host's.
static func _frame(main: Node, pair: AcceptanceCoopRunPair, changes: Dictionary = {}) -> void:
	MENU_CHECK.frame(main, changes)
	if pair.bot != null and pair.bot.coop != null:
		CoopEscapeTogether.follow(pair.bot, 0)
		pair.bot.coop.tick()


static func _remove_scratch() -> void:
	for path: String in [PROFILE_FILE, FITTING_FILE]:
		for each: String in [path, SafeFileWrite.temp_path(path)]:
			if FileAccess.file_exists(each):
				DirAccess.remove_absolute(each)
