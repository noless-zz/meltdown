class_name LocalSession
extends LocalSessionFrames

## Runs one `Sim` at a fixed 60 Hz from variable frame times, for a single
## local ship (MP-3), plus any ships a replay flies beside it (`fly_ships`).
## The headset, the desktop and later the host all fly through this.
##
## Time arrives only through `advance`; nothing here reads the clock, nodes or
## input devices (ARC-1). The view reads the copies `LocalSessionFrames` keeps
## (`previous_ship()`, `current_ship()`, `current_projectiles()`, the robots and
## the floating parts) and `interpolation_fraction`, and never writes
## simulation state (MP-2).

## A long hitch (a loading stall, the headset taken off) would otherwise make
## the next frame run hundreds of ticks, take longer than a frame, and fall
## further behind each frame. Beyond this many ticks the time is dropped.
const MAX_TICKS_PER_ADVANCE: int = 5
## Frame times summed in floating point land a hair short of a whole tick
## (90 frames of 1/90 s), which would lose one tick per second. Time within this
## margin of a whole tick counts as the whole tick.
const TICK_EPSILON: float = 1.0e-6
## Forwards to `SpawnLoader`, which reads the data files (#296).
const WEAPON_DIR: String = SpawnLoader.WEAPON_DIR
const ROBOT_DIR: String = SpawnLoader.ROBOT_DIR
const ROBOT_WEAPON_DIR: String = SpawnLoader.ROBOT_WEAPON_DIR

var sim: Sim
## Every input fed to `sim`, in order; running it reproduces `sim` (ARC-2).
var replay: Replay
## Where the current position lies between the previous and current tick,
## 0..1. The view blends the poses of `previous_ship()` and `current_ship()`
## by this amount.
var interpolation_fraction: float = 0.0
## Ships 1 and up when the session flies more than one (`fly_ships`); null otherwise.
var other_ships: OtherShips = null
## The co-op game this headset hosts (`fly_hosted`, #2311); null otherwise.
var hosted: HostedCoop = null
## Total frame time thrown away by the tick cap, in seconds.
var dropped_seconds: float = 0.0
## Ticks run by the most recent `advance` call.
var ticks_last_advance: int = 0
## The headset lost focus (PLT-7); `paused` sets and clears this reason.
const PAUSE_FOCUS: String = "focus"
## The dev menu is open in solo play (#1245, `DevMenuPause.hold`).
const PAUSE_MENU: String = "menu"

## Solo pause (PLT-7). True while any pause reason holds. While true, a solo
## `advance` runs nothing and throws the frame time away (a co-op one goes on,
## #2699), so the view holds the last
## pose. When the last reason clears, a one-frame limit is armed, so the frame
## that spans the pause cannot run catch-up ticks. Setting it sets the focus
## reason only, which is what the focus callbacks always meant (#1245).
var paused: bool:
	get:
		return not _pause_reasons.is_empty()
	set(value):
		set_paused(PAUSE_FOCUS, value)

## The reasons holding the pause, each kept separately so that clearing one
## leaves the others in force: the headset put back on while the menu is
## still open stays paused until the menu closes, and the other way round.
var _pause_reasons: Dictionary[String, bool] = {}

var _input_source: ShipInputSource
var _accumulator: float = 0.0
var _resuming: bool = false
## Events of every tick run by the latest `advance`, in tick order.
var _frame_events: Array[SimEvent] = []


## Builds the replay and sim from data; see `SessionLoader.build` for what
## each argument does (CMB-1, CMB-3, SLV-1, DEV-6, ARC-2).
func _init(run_seed: int = 0, input_source: ShipInputSource = null, bounds: BoxBounds = null,
		tuning: ShipTuning = null, robots: Array[RobotSpawn] = [], loadout: ShipLoadout = null,
		parts: Dictionary[String, WeaponDef] = {}) -> void:
	SessionLoader.build(self, run_seed, bounds, tuning, robots, loadout, parts)
	_input_source = input_source if input_source != null else ShipInputSource.new()
	_take_start_snapshots(sim)


## Adds `delta_seconds` of frame time and runs every whole tick that fits, up to
## `MAX_TICKS_PER_ADVANCE`. Returns the number of ticks run.
func advance(delta_seconds: float) -> int:
	ticks_last_advance = 0
	_frame_events = []
	# Paused time is not owed to the simulation; keeping it would replay the
	# pause as a burst of ticks on resume. The fraction stays put so the rig
	# shows the same pose every paused frame (CMF-8).
	# A co-op game is shared and its connection must keep answering, so a
	# pause (the dev menu, the checklist page) never stops it (#2699): the
	# menu takes the ship's input away instead (`DevMenuWiring.read`).
	if paused and hosted == null:
		return 0
	# A negative or non-finite frame time can only come from a broken clock;
	# feeding it in would run time backwards or poison the accumulator.
	if is_finite(delta_seconds) and delta_seconds > 0.0:
		var frame_time: float = delta_seconds
		# The first frame after a pause can report the whole time the headset
		# was off; only one tick of it may count.
		if _resuming:
			frame_time = minf(frame_time, ShipState.TICK_DT)
		_accumulator += frame_time
	_resuming = false
	while _accumulator >= ShipState.TICK_DT - TICK_EPSILON:
		if ticks_last_advance >= MAX_TICKS_PER_ADVANCE:
			_drop_whole_ticks()
			break
		_run_tick()
		ticks_last_advance += 1
	interpolation_fraction = clampf(_accumulator / ShipState.TICK_DT, 0.0, 1.0)
	return ticks_last_advance


## Holds the pause for `reason` or lets it go. Only the last reason to go
## resumes, and only then is the next frame limited to one tick.
func set_paused(reason: String, held: bool) -> void:
	var was_paused: bool = paused
	if held:
		_pause_reasons[reason] = true
	else:
		_pause_reasons.erase(reason)
	if was_paused and not paused:
		_resuming = true


## Whether the game holds still on this headset: paused, and solo. A co-op
## game goes on through a pause (#2699), so the view keeps showing its motion
## while `paused` still holds the ship's input and the menus' own state.
func holds_still() -> bool:
	return paused and hosted == null


## Whether `reason` is one of the reasons holding the pause now.
func paused_by(reason: String) -> bool:
	return _pause_reasons.has(reason)


## The data loaders below forward to `SpawnLoader` and `SessionLoader`, which
## build sessions without the local tick (#1156); callers keep these names.
static func load_tuning(path: String, weapon_dir: String = WEAPON_DIR) -> ShipTuning:
	return SpawnLoader.load_tuning(path, weapon_dir)


static func load_parts(weapon_dir: String = WEAPON_DIR) -> Dictionary[String, WeaponDef]:
	return SpawnLoader.load_parts(weapon_dir)


static func load_spawns(path: String, robot_dir: String = ROBOT_DIR,
		weapon_dir: String = ROBOT_WEAPON_DIR) -> Array[RobotSpawn]:
	return SpawnLoader.load_spawns(path, robot_dir, weapon_dir)


static func for_level(level: LevelDef, run_seed: int = 0, input_source: ShipInputSource = null,
		tuning: ShipTuning = null, robot_dir: String = ROBOT_DIR,
		weapon_dir: String = WEAPON_DIR, robot_weapon_dir: String = ROBOT_WEAPON_DIR) -> LocalSession:
	return SessionLoader.for_level(level, run_seed, input_source, tuning, robot_dir, weapon_dir,
		robot_weapon_dir)


## Gives the run `rules` for picking up, pulling and dropping parts and records
## them in the replay (#600). Before the first tick only; null keeps the
## defaults. Sessions in a level get the shipped file from `for_level`.
## Returns this session, so a field can be built and given rules in one line.
func use_salvage_rules(rules: SalvageRules) -> LocalSession:
	if rules != null and sim.set_salvage_rules(rules) == "":
		replay.salvage_rules = rules
	return self


## Takes the ship's snapshots again from the sim. Call it after moving the ship
## before the first tick (a start pose), so the view does not draw it gliding
## from where it was built.
func reset_ship_snapshots() -> void:
	_take_ship_snapshots(sim)


## The `SimEvent`s of every tick run by the latest `advance`, in order; empty
## when it ran none. `Sim.last_events` holds only the last tick, so a frame
## that runs two ticks would otherwise lose the first tick's wall impact. A
## copy of the list: changing it leaves the session as it was.
func frame_events() -> Array[SimEvent]:
	return _frame_events.duplicate()


## Flies every ship of `header`, a replay with no ticks yet: ship 0 from this
## session's source, ship 1 and up from `sources`, one each, with no network
## (#1354, PRF-8). The sim is the header's own run, so the session flies
## exactly what the replay records (ARC-2). Returns why it cannot, or "".
func fly_ships(header: Replay, sources: Array[ShipInputSource]) -> String:
	if not header.frames.is_empty() or sources.size() != header.ship_count - 1:
		return "%d ships need %d more sources and no ticks yet" % [header.ship_count, header.ship_count - 1]
	var built: Sim = header.run()
	if built == null:
		return header.run_error
	replay = header
	sim = built
	other_ships = OtherShips.new(sources, sim)
	_take_start_snapshots(sim)
	return ""


## Flies the player's ship in `coop`, a co-op game this headset already
## hosts (#2311, PRF-9): each local tick runs the host, the player's predicting
## client and any bots, and the view draws the player's predicted sim. The
## session records no replay; the host's own sim is the record (ARC-2).
func fly_hosted(coop: HostedCoop) -> void:
	hosted = coop
	sim = coop.sim()
	rolls_back = true  # The prediction's replays make new projectile objects every tick.
	own_ship = maxi(coop.client.own_ship, 0)
	_take_start_snapshots(sim)


## Ships 1 and up, before and after the latest tick, as `OtherShips` or the
## hosted game's `NetOthers` hands them; empty when the session flies only the
## local ship.
func previous_others() -> Array[ShipState]:
	var none: Array[ShipState] = []
	if hosted != null:
		return hosted.others.previous()
	return other_ships.previous() if other_ships != null else none


func current_others() -> Array[ShipState]:
	var none: Array[ShipState] = []
	if hosted != null:
		return hosted.others.current()
	return other_ships.current() if other_ships != null else none


func _run_tick() -> void:
	if hosted != null:
		_run_hosted_tick()
		return
	var inputs: Array[ShipInput] = [_input_source.next_input(sim.tick)]
	if other_ships != null:
		inputs.append_array(other_ships.inputs_at(sim.tick))
	sim.step(inputs)
	_frame_events.append_array(sim.last_events)
	replay.add_tick(inputs)
	_accumulator -= ShipState.TICK_DT
	if other_ships != null:
		other_ships.take(sim)
	_take_tick_snapshots(sim)


## A tick the agreed sim is too far behind to fly is still spent, so a stall
## shows as a held pose rather than a burst of catch-up ticks later.
func _run_hosted_tick() -> void:
	_accumulator -= ShipState.TICK_DT
	if hosted.tick():
		own_ship = maxi(hosted.client.own_ship, 0)
		_frame_events.append_array(sim.last_events)
		_take_tick_snapshots(sim)


## Drops the whole ticks left in the accumulator and keeps the fraction, so the
## interpolation stays smooth across the hitch.
func _drop_whole_ticks() -> void:
	var whole_ticks: float = floorf((_accumulator + TICK_EPSILON) / ShipState.TICK_DT)
	var dropped: float = whole_ticks * ShipState.TICK_DT
	dropped_seconds += dropped
	_accumulator = maxf(_accumulator - dropped, 0.0)

