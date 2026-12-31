extends RefCounted

## What a level's end earned is on disk even when the base cannot open after it,
## because its data file is refused (#3102, COOP-5, CRF-2, RUN-7): after a co-op level
## and after a solo run. With a good file it is written just as often.

const TEAM_SEED: int = 3102
const OWN_SEED: int = 12345
const NEXT_SEED: int = 777
const LEVELS: int = 3
const SCRAP: int = 4
const MINERS: int = 2
const PATH: String = "user://t3102_profile.json"


## A store on disk that counts its writes.
class CountingStore extends ProfileStore:
	var saves: int = 0

	func save(profile: Profile) -> bool:
		saves += 1
		return super.save(profile)


func test_a_co_op_escape_is_on_disk_when_the_base_cannot_open() -> String:
	return _co_op(false)


func test_a_co_op_escape_is_written_once_when_the_base_opens() -> String:
	return _co_op(true)


## The solo run moves on in the restart that follows a base that stayed shut, and saves there.
func test_a_solo_run_leaves_the_same_profile_whether_or_not_the_base_opens() -> String:
	for escaped: bool in [true, false]:
		var opened: Array = _solo(true, escaped)
		var shut: Array = _solo(false, escaped)
		var what: String = "the last level escaped" if escaped else "the ship lost"
		for result: Array in [opened, shut]:
			if str(result[0]) != "":
				return "%s: %s" % [what, result[0]]
		if opened.slice(1) != shut.slice(1):
			return "%s: with a base %s, without %s" % [what, opened.slice(1), shut.slice(1)]
	return ""


static func _co_op(base_opens: bool) -> String:
	_clean()
	var store: CountingStore = CountingStore.new(PATH)
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(OWN_SEED, store)
	var before: Dictionary = _on_disk().stats.to_dict()
	var team: CoopRun = CoopRun.new(TEAM_SEED, false, LEVELS)
	var flight: CoopFlight = CoopFlight.joining(CoopLaunch.new(TEAM_SEED, team.state.current_level_seed(), [], LEVELS),
		"127.0.0.1", [])
	flight.coop_run = team
	flight.level_index = LEVELS - 1
	level_start.coop_flown = flight
	var session: LocalSession = LocalSession.new(TEAM_SEED, ShipInputSource.new())
	_end(session.sim, true)
	var saves: int = store.saves
	var problem: String = _after(level_start, session, base_opens)
	if problem == "" and store.saves != saves + 1:
		problem = "the profile was written %d times" % (store.saves - saves)
	if problem == "":
		problem = _earned(before)
	_clean()
	return problem


## [problem, writes, profile on disk] after a solo run's last level.
static func _solo(base_opens: bool, escaped: bool) -> Array:
	_clean()
	var store: CountingStore = CountingStore.new(PATH)
	store.draw_seed = func() -> int: return TEAM_SEED  # The same miners' stories in every profile.
	store.draw_number = store.draw_seed
	var level_start: LevelStart = LevelStart.new()
	level_start.run = RunWiring.new(OWN_SEED, store, func() -> int: return NEXT_SEED)
	var run: RunWiring = level_start.run
	while not run.on_last_level():
		run.choose(run.escape_for_choice({})[0])
		run.escape_taken = false
	level_start.source = run.level_source()
	var before: Dictionary = _on_disk().stats.to_dict()
	var session: LocalSession = LocalSession.new(OWN_SEED, ShipInputSource.new())
	_end(session.sim, escaped)
	session.advance(ShipState.TICK_DT)  # The ship the end is read from is a copy made each tick.
	var saves: int = store.saves
	var problem: String = _after(level_start, session, base_opens)
	if problem == "" and not base_opens:
		var world: Node3D = Node3D.new()
		level_start.fresh_session(world, ShipInputSource.new(), session)  # The restart the press then asks for.
		world.free()
	if problem == "" and escaped:
		problem = _earned(before, 1)
	elif problem == "" and _on_disk().stats.to_dict()["runs_lost"] != before["runs_lost"] + 1:
		problem = "the loss is not on disk"
	var result: Array = [problem, store.saves - saves, _on_disk().to_json()]
	_clean()
	return result


static func _end(sim: Sim, escaped: bool) -> void:
	if not escaped:
		sim.ships[0].hull = 0.0
		return
	sim.ships[0].escaped = true
	sim.collected = {"scrap_alloy": SCRAP}
	sim.rescue = MinerRescue.new()
	sim.rescue.carried = [MINERS]
	sim.rescue.rescued = MINERS


## Presses on from the end screen, with the hub file good or refused; "" when the base
## then is as `base_opens` says and the co-op game is left.
static func _after(level_start: LevelStart, session: LocalSession, base_opens: bool) -> String:
	if not base_opens:
		HubShipped._config = HubConfig.parse_json("{}")
	var hub: HubWiring = HubWiring.new()
	var opened: bool = hub.open_after(level_start, session)
	HubShipped.forget()
	if hub.coop != null:
		hub.coop.stop()
	if hub.panel != null:
		hub.panel.free()
	if opened != base_opens or hub.is_open() != base_opens:
		return "the base %s" % ("opened on a refused file" if opened else "stayed shut")
	return "" if level_start.coop_flown == null else "the co-op game was not left"


## "" when the profile on disk has the components, the miners and the won run, once.
## `starts` runs were started since.
static func _earned(before: Dictionary, starts: int = 0) -> String:
	var saved: Profile = _on_disk()
	if saved.count_of("scrap_alloy") != SCRAP or saved.crew.size() != MINERS:
		return "on disk are %s and %d miners" % [saved.banked, saved.crew.size()]
	var want: Dictionary = before.duplicate()
	want["runs_started"] += starts
	want["runs_won"] += 1
	want["levels_escaped"] += 1
	want["deepest_level"] = LEVELS
	want["components_banked"] += SCRAP
	want["miners_rescued"] += MINERS
	return "" if saved.stats.to_dict() == want else "the statistics on disk are %s, expected %s" % [saved.stats.to_dict(), want]


static func _on_disk() -> Profile:
	return ProfileStore.new(PATH).load_profile()


static func _clean() -> void:
	for each: String in [PATH, SafeFileWrite.temp_path(PATH)]:
		if FileAccess.file_exists(each):
			DirAccess.remove_absolute(each)
