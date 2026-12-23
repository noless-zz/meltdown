extends RefCounted

## A pod towed back to the repair point restores its ship on the host and on
## a client alike (#2392, COOP-3, ARC-2). Ship 1 is fitted as a ship that one
## wall hit destroys and flies into the start room's wall; ship 0 steers to the
## pod, takes it in tow and brings it back to the start, the repair point.
## Both peers build their own header from the seed, as `CoopFlight.fly` does.

const LEVEL_SEED: int = 2392
const TICKS: int = 600
const TIME_LIMIT_MSEC: int = 30000


## Steers ship 0 to the floating pod, then back to the repair point, from the
## sim it is handed; the inputs are what travel, so any peer's sim will do.
class TowPilot:
	extends ShipInputSource
	var sim: Sim = null

	func next_input(_tick: int) -> ShipInput:
		return TowPilot.steer(sim)

	static func steer(on: Sim) -> ShipInput:
		var ship: ShipState = on.ships[0]
		var target: Vector3 = on.pods.repair_point
		if not on.pods.pods.is_empty() and on.pods.pods[0].towed_by < 0:
			target = on.pods.pods[0].position
		var want: Vector3 = (target - ship.position) * 0.6 - ship.velocity * 0.5
		return ShipInput.from_floats((ship.orientation.inverse() * want).limit_length(1.0), Vector3.ZERO)


## Thrusts sideways into the start room's wall until restored once, then stops.
class WallPilot:
	extends ShipInputSource
	var sim: Sim = null

	func next_input(_tick: int) -> ShipInput:
		var spent: bool = sim != null and sim.pods.ejected[1] and not sim.ships[1].is_destroyed()
		return ShipInput.from_floats(Vector3.ZERO if spent else Vector3(1.0, 0.0, 0.0), Vector3.ZERO)


## The co-op header for two, with ship 1 lost to one wall hit.
static func _header() -> Replay:
	var problem: Array[String] = []
	var header: Replay = CoopStart.header(ServerMain.header_for(LEVEL_SEED, 1, problem), 2)
	var fragile: ShipTuning = ShipTuning.parse_json(FileAccess.get_file_as_string(ServerMain.SHIP_FILE))
	fragile.max_hull = 1.0
	fragile.max_shield = 0.0
	# The tower flies home over the repair point and nudges the restored ship
	# (#2743), so the usual 4 m/s still counts as a light touch.
	header.ship_tunings[1] = fragile
	return header


static func _kinds(events: Array[SimEvent]) -> Array[String]:
	var kinds: Array[String] = []
	for event: SimEvent in events:
		if event.kind in [SimEvent.Kind.POD_EJECTED, SimEvent.Kind.POD_TOWED, SimEvent.Kind.SHIP_RESTORED]:
			kinds.append("%s %d" % [SimEvent.Kind.keys()[event.kind], event.ship])
	return kinds


func test_towing_the_pod_home_restores_the_ship_with_one_hash_on_host_and_client() -> String:
	var host: Sim = _header().run()
	var client: Sim = Replay.from_text(_header().to_text()).run()
	var wall: WallPilot = WallPilot.new()
	wall.sim = host
	var seen: Array[String] = []
	for tick: int in TICKS:
		var inputs: Array[ShipInput] = [TowPilot.steer(host), wall.next_input(tick)]
		host.step(inputs)
		client.step(inputs)
		if SimHash.of(host) != SimHash.of(client):
			return "host and client differ at tick %d after %s" % [tick, seen]
		seen.append_array(_kinds(host.last_events))
		if seen.has("SHIP_RESTORED 1"):
			break
	if seen != ["POD_EJECTED 1", "POD_TOWED 0", "SHIP_RESTORED 1"]:
		return "pod events %s, expected ship 1's pod ejected, towed by ship 0 and restored" % [seen]
	var restored: ShipState = client.ships[1]
	if restored.is_destroyed() or restored.position.distance_to(client.pods.repair_point) > 0.001:
		return "the client's ship 1 is not back at the repair point: hull %f at %s" % [
				restored.hull, restored.position]
	return ""


func test_the_restore_holds_over_real_sockets() -> String:
	var coop: HostedCoop = HostedCoop.new()
	var tow: TowPilot = TowPilot.new()
	var wall: WallPilot = WallPilot.new()
	var bots: Array[ShipInputSource] = [wall]
	var problem: String = coop.start(_header(), tow, bots)
	if problem == "":
		tow.sim = coop.host.sim
		wall.sim = coop.host.sim
		problem = _fly_until_restored(coop)
	coop.stop()
	return problem


func _fly_until_restored(coop: HostedCoop) -> String:
	var deadline: int = Time.get_ticks_msec() + TIME_LIMIT_MSEC
	var restored_at: int = -1
	while coop.client.sim.tick < TICKS:
		if Time.get_ticks_msec() > deadline:
			return "%d ticks did not finish in time (host at %d)" % [TICKS, coop.host.sim.tick]
		if not coop.tick():
			OS.delay_usec(200)
		if restored_at < 0 and coop.host.sim.pods.ejected[1] and not coop.host.sim.ships[1].is_destroyed():
			restored_at = coop.host.sim.tick
		if restored_at >= 0 and coop.client.sim.tick > restored_at + 30:
			break
	if coop.problems() != "":
		return coop.problems()
	if restored_at < 0:
		return "ship 1 was never restored on the host"
	if coop.client.hash_checks == 0:
		return "the player's sim was never checked against the host's"
	var agreed: ShipState = coop.client.sim.ships[1]
	if agreed.is_destroyed() or not coop.client.sim.pods.ejected[1]:
		return "the player's agreed sim did not see ship 1 restored"
	return ""
