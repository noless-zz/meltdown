extends RefCounted

## Records the m2 step `flare_salvage` (#1729, CMB-5, LGT-1, SLV-1, DEV-6): a
## session built like the main scene's test tunnel, with the default ship and
## the shipped robot and weapon files, under the first run seed for which a
## tunnel robot's salvage table draws a flare. The bot fights; once a flare
## floats free it flies through it so it is pulled into the hold. Primary parts
## it takes first are slotted or dumped, and other secondaries left alone, so
## the hold is free for the flare. Shared by `test_m2_flare_salvage_step` and
## `test_salvage_table`.

const Main := preload("res://main.gd")
## Seeds tried, from 0, for one that drops a flare.
const SEED_LIMIT: int = 256
## Two minutes of flight at most.
const TICK_LIMIT: int = 7200
## Ticks flown on, idle, once the flare is in the hold, so the step ends settled.
const SETTLE_TICKS: int = 30


## The bot, except that it goes for a floating flare when one is free and clears
## any other part from the hold.
class FlareSource extends ShipInputSource:
	var sim: Sim = null
	var bot: BotPilot = null
	## Set once the flare is in the hold.
	var held: bool = false

	func next_input(tick: int) -> ShipInput:
		if sim == null:
			return ShipInput.new()
		var ship: ShipState = sim.ships[0]
		if not held:
			held = flare_in(sim, ship.hold)
		if held:
			return ShipInput.new()
		if not ship.hold.is_empty() and not ship.slot_was_held and ship.slot_choice_was == ShipInput.SLOT_CHOICE_NONE:
			return _clear_hold(ship)
		var target: SalvageItem = _flare_target()
		if target == null or not ship.hold.is_empty():
			var fight: ShipInput = bot.next_input(tick)
			fight.slot_held = false
			return fight
		var local: Vector3 = ship.orientation.inverse() * (target.position - ship.position)
		var thrust: float = 0.6 if local.normalized().z < -0.8 else 0.0
		return ShipInput.from_floats(Vector3(0.0, 0.0, -thrust), BotPilot.turn_towards(local), false)

	## A primary goes into a free slot, anything else is dumped.
	func _clear_hold(ship: ShipState) -> ShipInput:
		var input: ShipInput = ShipInput.new()
		var part: WeaponDef = sim.part(ship.hold[0])
		if part != null and not part.is_secondary() and ship.primary_slots.has(null):
			input.slot_held = true
		else:
			input.slot_choice = ShipInput.SLOT_CHOICE_DUMP
		return input

	static func flare_in(in_sim: Sim, ids: Array) -> bool:
		for id: Variant in ids:
			var weapon: WeaponDef = in_sim.part(str(id))
			if weapon != null and weapon.is_flare():
				return true
		return false

	func _flare_target() -> SalvageItem:
		for item: SalvageItem in sim.salvage:
			if item.ignored_ship < 0 and flare_in(sim, [item.part_id]):
				return item
		return null


## True when one of `ids` names a flare in `sim`'s part catalogue.
static func flare_in(sim: Sim, ids: Array) -> bool:
	return FlareSource.flare_in(sim, ids)


## The test tunnel's session, as the main scene builds it, under `run_seed`.
static func tunnel_session(run_seed: int, source: ShipInputSource = null) -> LocalSession:
	return LocalSession.new(run_seed, source, TestTunnel.interior_box(Main.TUNNEL_OFFSET),
		LocalSession.load_tuning(Main.SHIP_TUNING_PATH), LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH),
		null, LocalSession.load_parts()).use_salvage_rules(SpawnLoader.load_salvage_rules())


## The lowest run seed below SEED_LIMIT under which a tunnel robot's salvage
## draw is a flare, or -1. Read from the data, so a changed table moves it.
static func flare_seed() -> int:
	var session: LocalSession = tunnel_session(0)
	for run_seed: int in SEED_LIMIT:
		for robot: RobotState in session.sim.robots:
			var serial: int = session.sim.robot_serials.get(robot, -1)
			if flare_in(session.sim, [SalvageDrop.pick(robot.def, run_seed, serial)]):
				return run_seed
	return -1


## Flies the tunnel under `flare_seed()` with `FlareSource` until SETTLE_TICKS
## after the flare is held, the ship is lost, or TICK_LIMIT.
static func record() -> LocalSession:
	var source: FlareSource = FlareSource.new()
	var session: LocalSession = tunnel_session(flare_seed(), source)
	source.sim = session.sim
	source.bot = BotPilot.new(session.sim)
	var settled: int = 0
	while settled < SETTLE_TICKS and session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT:
		var tick: int = session.sim.tick
		session.advance(ShipState.TICK_DT)
		if session.sim.tick != tick and source.held:
			settled += 1
	return session
