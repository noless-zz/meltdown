extends RefCounted

## The last step of the `base_transfer` check (#3338; COOP-8, CRW-1, DEV-6): the launch
## after a deal, and what the two crews add to their ships in the level.


## Both are ready and the host launches from there; the level has each ship's new hold.
static func fly(base: AcceptanceDrawnBase, mate: AcceptanceBaseMate) -> String:
	var hub: HubWiring = base.hub
	var main: Node = base.runner.main
	var replayed: LocalSession = main.get("session")
	hub.level_start = main.get("level_start") as LevelStart  # As a run's end leaves it.
	var problem: String = mate.hub.coop.press(CoopStationRows.READY)
	if problem == "" and (not AcceptanceBaseWalk.choose_station(main, hub, "coop")
			or not AcceptanceBaseWalk.press_in_station(main, hub, AcceptanceBaseMate.row("coop", CoopStationRows.READY))):
		problem = "A on Ready did nothing"
	if problem == "" and not mate.fly(base, func() -> bool: return hub.coop.lobby.launch_problem() == ""):
		problem = "the team was never ready: %s" % hub.coop.lobby.launch_problem()
	if problem == "" and not AcceptanceBaseWalk.press_in_station(main, hub, AcceptanceBaseMate.row("coop", CoopStationRows.LAUNCH)):
		problem = "A on Launch did nothing"
	if problem == "" and not mate.fly(base, func() -> bool: return _ships(hub.level_start).size() == 2 \
			and _ships(mate.level_start).size() == 2):
		problem = "the launch flew no level with both"
	if problem == "":
		var holds: Array[int] = []
		for flown: LevelStart in [hub.level_start, mate.level_start]:
			for ship: ShipState in _ships(flown):
				holds.append(ship.hold_capacity - ShipState.HOLD_CAPACITY)
		base.measured["holds_flown"] = holds
		var wanted: Array[int] = [int(base.measured["own_hold"]) + 1, int(base.measured["mates_hold"]) - 1]
		if holds != wanted + wanted:
			problem = "the crews' slots in the level are %s on the two headsets, not %s" % [holds, wanted]
	for flight: CoopFlight in [hub.level_start.coop, hub.level_start.coop_flown]:
		if flight != null:
			problem = flight.end_reason if problem == "" else problem
			flight.stop()
	hub.level_start.coop = null
	hub.level_start.coop_flown = null
	main.set("session", replayed)  # The runner reads from it that the replay is over.
	base.summary = "two components went for a miner: both saves, both taverns and both ships in the level have it"
	return problem


static func _ships(level_start: LevelStart) -> Array[ShipState]:
	var flight: CoopFlight = level_start.coop_flown
	var sim: Sim = flight.agreed_sim() if flight != null else null
	return sim.ships if sim != null else [] as Array[ShipState]


## The things a pilot's crew lets the ship hold besides its own.
static func slots(hub: HubWiringBase) -> int:
	return RunLevelTerms.crew_bonus(hub.run).hold_slots
