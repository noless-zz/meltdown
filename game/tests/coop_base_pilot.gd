class_name CoopBasePilot
extends RefCounted

## One pilot at the home base for tests that launch co-op from it and come home
## again (#2993): a hub, its Co-op station on 127.0.0.1 and the level start it
## launches through, stepped as the scene steps them. The announcement goes
## nowhere, and the profile and fitting stay in memory.

var hub: HubWiring = HubWiring.new()
var level_start: LevelStart = LevelStart.new()
var world: Node3D = Node3D.new()
## The level flown now; null at the base.
var session: LocalSession = null
## Every seed the pilot's own run was asked to pick, in order.
var picked: Array[int] = []


## A pilot whose own run `run_seed` waits at the base before its second level,
## and whose next runs get the seeds `next_seeds`, then -1.
func _init(run_seed: int, next_seeds: Array[int] = []) -> void:
	var pick: Callable = func() -> int:
		picked.append(next_seeds[picked.size()] if picked.size() < next_seeds.size() else -1)
		return picked[-1]
	var run: RunWiring = RunWiring.new(run_seed, null, pick)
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
