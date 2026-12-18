extends RefCounted

## The flight of `two_guns.replay` (#2608, SLV-1, LOT-4, ARC-2): in the test
## tunnel with the shipped rolls table, the ship destroys the first four robots
## from one spot. The needler's gun drifts to it and fills the hold, so the
## drone's and the glider's guns stay floating. It then flies to a second spot
## from which both show side by side, clear of each other, and holds still.
##
## Built like the main scene's session; `test_m6_drop_compare_two_step.gd`
## records it and checks it.

const RolledDrop := preload("res://tests/test_m2_rolled_drop_step.gd")
const Main := preload("res://main.gd")
## The robots destroyed, in this order. The hauler and the warden behind them
## stay asleep, so nothing hits the ship while it looks.
const TARGETS: Array[String] = ["needler", "skimmer", "drone", "glider"]
## Where the ship fights from and where it looks from, metres. Found by trying
## several hundred pairs for the widest gap between the pop-up's ring on the
## nearer gun and the other gun.
const FIGHT_FROM: Vector3 = Vector3(0.6, 0.1, -7.5)
const LOOK_FROM: Vector3 = Vector3(-0.5, 0.2, -11.5)
const THRUST_GAIN: float = 0.25
## Ticks flown after the last robot: past its burst, and settled at LOOK_FROM.
const LOOK_TICKS: int = 110
## Half a minute of flight; the recording needs well under half of it.
const TICK_LIMIT: int = 1800


class Source extends ShipInputSource:
	var sim: Sim = null
	## Ticks flown since the last of TARGETS was destroyed.
	var looked: int = 0

	func next_input(_tick: int) -> ShipInput:
		if sim == null:
			return ShipInput.new()
		var ship: ShipState = sim.ships[0]
		var target: RobotState = _target()
		if target != null:
			var lead: Vector3 = BotPilot.lead_point(ship, target)
			var input: ShipInput = _hold_at(ship, FIGHT_FROM, lead)
			input.fire_primary = BotPilot.should_fire(ship, lead - ship.position)
			return input
		looked += 1
		var middle: Vector3 = Vector3.ZERO
		var guns: Array[SalvageItem] = _floating_guns()
		for gun: SalvageItem in guns:
			middle += gun.position / float(guns.size())
		return _hold_at(ship, LOOK_FROM, middle)

	func _target() -> RobotState:
		for id: String in TARGETS:
			for robot: RobotState in sim.robots:
				if robot.is_alive() and robot.def.id == id:
					return robot
		return null

	## Thrust to come to rest at `point` with the nose turning to `look_at`.
	func _hold_at(ship: ShipState, point: Vector3, look_at: Vector3) -> ShipInput:
		var to_ship: Basis = ship.orientation.transposed()
		var push: Vector3 = ((point - ship.position) * 2.0 - ship.velocity) * THRUST_GAIN
		return ShipInput.from_floats(to_ship * push.limit_length(1.0),
			BotPilot.turn_towards(to_ship * (look_at - ship.position)))

	func _floating_guns() -> Array[SalvageItem]:
		var guns: Array[SalvageItem] = []
		for item: SalvageItem in sim.salvage:
			var weapon: WeaponDef = sim.part(item.part_id)
			if weapon != null and weapon.slot_kind == WeaponDef.SLOT_PRIMARY:
				guns.append(item)
		return guns


## Flies it until LOOK_TICKS after the last robot, the ship is lost, or TICK_LIMIT.
static func record() -> LocalSession:
	var rolls: PrimaryRolls = RolledDrop.table()
	var source: Source = Source.new()
	var session: LocalSession = LocalSession.new(RolledDrop.rolling_seed(rolls), source,
		TestTunnel.interior_box(Main.TUNNEL_OFFSET), LocalSession.load_tuning(Main.SHIP_TUNING_PATH),
		LocalSession.load_spawns(Main.ROBOT_SPAWNS_PATH), null, LocalSession.load_parts()) \
		.use_salvage_rules(SpawnLoader.load_salvage_rules())
	session.sim.set_primary_rolls(rolls)
	session.replay.primary_rolls = rolls
	source.sim = session.sim
	while session.sim.ships[0].hull > 0.0 and session.sim.tick < TICK_LIMIT and source.looked < LOOK_TICKS:
		session.advance(ShipState.TICK_DT)
	return session
