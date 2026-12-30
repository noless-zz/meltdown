class_name SimHash
extends RefCounted

## Hash of a whole `Sim`, compared by replay tests and network desync checks
## (ARC-2, MP-2). Split out of `Sim` to keep that file under its size limit.
## Projectiles, flares, robots, salvage, the part catalogue, the reactor, with the
## run's outcome, debris and components join only while there are any (for
## components, miner rescue, the alarm and co-op pods (with two ships or more): while their rules are set; the crew bonus: while above zero; the ships' own salvage slots: while they differ from the crew's (#3250); who drew fire early: while anyone did), so runs recorded before them keep
## their hashes.


static func of(sim: Sim) -> int:
	var parts: Array[int] = [sim.run_seed, sim.tick]
	for ship: ShipState in sim.ships:
		parts.append(ship.state_hash())
	if not sim.projectiles.is_empty():
		parts.append(hash("projectiles"))
		for projectile: Projectile in sim.projectiles:
			parts.append(projectile.state_hash())
	if not sim.flares.is_empty():
		parts.append(hash("flares"))
		for flare: Flare in sim.flares:
			parts.append(flare.state_hash())
	if not sim.robots.is_empty():
		parts.append(hash("robots"))
		for robot: RobotState in sim.robots:
			parts.append(robot.state_hash())
	if not sim.salvage.is_empty():
		parts.append(hash("salvage"))
		for item: SalvageItem in sim.salvage:
			parts.append(item.state_hash())
	var ids: Array[String] = sim.part_ids()
	if not ids.is_empty():
		parts.append(hash("parts"))
		for id: String in ids:
			parts.append(hash(id))
			parts.append(sim.part(id).values_hash())
	if sim.reactor != null:
		parts.append(hash("reactor"))
		parts.append(sim.reactor.state_hash())
		parts.append(ExitRule.state_hash(sim))
	if sim.debris != null:
		parts.append(sim.debris.state_hash())
	if sim.component_rules != null:
		parts.append(ComponentPickup.state_hash(sim))
	if sim.rescue != null:
		parts.append(MinerRescue.state_hash(sim))
	if sim.alarm != null:
		parts.append(Alarm.state_hash(sim))
	if sim.pods != null and sim.ships.size() > 1:
		parts.append(EscapePods.state_hash(sim))
	if sim.crew != null:
		parts.append(sim.crew.values_hash())
	var shared: int = ShipState.HOLD_CAPACITY + (sim.crew.hold_slots if sim.crew != null else 0)
	for index: int in sim.ships.size():
		if sim.ships[index].hold_capacity != shared:
			parts.append(hash(["hold_capacity", index, sim.ships[index].hold_capacity]))
	if sim.fire_drawn_by != 0:
		parts.append(hash(["fire_drawn_by", sim.fire_drawn_by]))
	return hash(parts)
