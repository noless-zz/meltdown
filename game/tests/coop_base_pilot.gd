class_name CoopBasePilot
extends RefCounted

## One pilot at the home base for tests that launch co-op from it and come home
## again (#2993): a hub, its Co-op station on 127.0.0.1 and the level start it
## launches through, stepped as the scene steps them. The announcement goes
## nowhere, and the fitting stays in memory, as the profile does without a store.

const TRIES: int = 6000

var hub: HubWiring = HubWiring.new()
var level_start: LevelStart = LevelStart.new()
var world: Node3D = Node3D.new()
## The level flown now; null at the base.
var session: LocalSession = null
## Every seed the pilot's own run was asked to pick, in order.
var picked: Array[int] = []


## A pilot whose own run `run_seed` waits at the base before its second level,
## and whose next runs get the seeds `next_seeds`, then -1. The profile is kept in `store`.
func _init(run_seed: int, next_seeds: Array[int] = [], store: ProfileStore = null) -> void:
	var pick: Callable = func() -> int:
		picked.append(next_seeds[picked.size()] if picked.size() < next_seeds.size() else -1)
		return picked[-1]
	var run: RunWiring = RunWiring.new(run_seed, store, pick)
	run.choose(run.escape_for_choice({})[0])
	run.escape_taken = false
	level_start.run = run
	hub.level_start = level_start
	hub.coop = CoopStation.new(hub.coop_ship)
	hub.coop.beacon_address = "127.0.0.1"
	hub.coop.beacon_port = 9
	hub.open_for(run)


## One frame: at the base its station is stepped, and a launch flies at once
## (the fade is not waited for); in the mine the level goes on.
func step() -> void:
	if not hub.is_open():
		session.advance(ShipState.TICK_DT)
		return
	hub.step_coop(ShipState.TICK_DT)
	if level_start.coop != null:
		hub.launch()
		session = level_start.fresh_session(world, ShipInputSource.new())


## Has `host` host and launch and `joiner` join, both from their bases, and
## flies until both have `ticks` agreed ticks; "" or why they did not get there.
static func fly_together(host: CoopBasePilot, joiner: CoopBasePilot, ticks: int) -> String:
	var both: Array[CoopBasePilot] = [host, joiner]
	var problem: String = launch_together(host, joiner)
	if problem != "":
		return problem
	var flown: bool = until(both, func() -> bool:
		return both.all(func(pilot: CoopBasePilot) -> bool:
			return pilot.flight() != null and pilot.flight().agreed_sim().tick >= ticks))
	return "" if flown else "the team did not fly %d ticks" % ticks


## Has `host` host, `joiner` join, both ready up and `host` press Launch, after the
## lobby rows in `chosen`.
static func launch_together(host: CoopBasePilot, joiner: CoopBasePilot, chosen: Array[String] = []) -> String:
	var both: Array[CoopBasePilot] = [host, joiner]
	if host.hub.coop.press(CoopStationRows.HOST) != "":
		return "the lobby did not open"
	joiner.hub.coop.press("%s127.0.0.1:%d" % [CoopStationRows.JOIN_LAN, host.hub.coop.lobby_host.port])
	if not until(both, func() -> bool: return joiner.hub.coop.screen() == CoopStationRows.LOBBY):
		return "the joiner never got in"
	joiner.hub.coop.press(CoopStationRows.READY)
	host.hub.coop.press(CoopStationRows.READY)
	if not until(both, func() -> bool: return host.hub.coop.lobby.launch_problem() == ""):
		return "the team was never ready"
	for action: String in chosen:
		host.hub.coop.press(action)
	return host.hub.coop.press(CoopStationRows.LAUNCH)


## Steps `pilots` until `done` answers true; false when it never does.
static func until(pilots: Array[CoopBasePilot], done: Callable) -> bool:
	for tries: int in TRIES:
		if done.call():
			return true
		for pilot: CoopBasePilot in pilots:
			pilot.step()
		OS.delay_msec(1)
	return false


## The co-op level flying now, or null.
func flight() -> CoopFlight:
	return level_start.coop_flown


## Escapes the level on this pilot's agreed sim and presses on from the end
## screen, which opens the base again. False when it stayed shut.
func come_home() -> bool:
	flight().agreed_sim().ships[0].escaped = true
	var opened: bool = hub.open_after(level_start, session)
	session = null
	return opened and hub.is_open()


## The run waiting at the base: its seed, level, shafts and the level it flies next.
func waiting_run() -> String:
	var state: RunState = level_start.run.state
	return "run %d level %d via %s, %s" % [state.plan.run_seed, state.current_depth(), state.chosen_so_far(),
		level_start.run.level_source()]


func stop() -> void:
	if flight() != null:
		flight().stop()
	if level_start.coop != null:
		level_start.coop.stop()
	hub.coop.stop()
	level_start.run.pick_seed = Callable()  # It holds this pilot, which holds the run.
	if hub.panel != null:
		hub.panel.free()
	world.free()
