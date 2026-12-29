class_name NetHostTicks
extends RefCounted

## How a `NetHost` steps its sim in lockstep with its players' inputs (MP-2): which
## ticks are due, whom it waits for (#2928), which ships are lost first (#2303), and
## what every player is sent after a step (#2350, #3162). It keeps nothing itself; the
## inputs, the players and the sim are the host's.


## Steps every tick that has the inputs it waits for. Returns how many.
static func step_ready(host: NetHost) -> int:
	var stepped: int = 0
	# With every player away or quiet the game waits rather than racing ahead.
	while host.started and _is_flown(host):
		# A missing player's ship is lost when its hold runs out, or once it is all
		# that keeps the level from ending (#2957).
		for ship: int in host.slots.expire(host.sim.tick) + host.slots.holding_up(host.sim):
			host.send_all(host.sim.tick, NetSessionMessages.encode_ship_lost(host.sim.tick, ship))
			NetSlots.lose_ship(host.sim, ship)
		var missing: Array[int] = _missing_players(host)
		if not missing.all(host.quiet.is_quiet):
			if host.quiet.give_up_on(missing):
				continue
			break
		var applied: int = host.sim.tick
		# A ship without its player, or with a quiet one, flies idle: its slot is empty.
		var inputs: Array[ShipInput] = host.pending.take(applied)
		host.sim.step(inputs)
		stepped += 1
		host.quiet.stepped(missing)
		# One message per tick to each player, every ship's input in it (#2350).
		host.send_all(applied, NetMessages.encode_tick(applied, inputs, host.pending.waits(applied)))
		if host.sim.tick % NetHost.HASH_INTERVAL == 0:
			host.send_all(host.sim.tick, NetMessages.encode_state_hash(host.sim.tick, host.sim.state_hash()))
	return stepped


## True while some player is here and answering, who sets the game's pace.
static func _is_flown(host: NetHost) -> bool:
	return range(host.door.clients.size()).any(func(ship: int) -> bool:
			return host.door.clients[ship] != null and not host.quiet.is_quiet(ship))


## Ships with a player here whose input for the due tick has not come.
static func _missing_players(host: NetHost) -> Array[int]:
	return host.pending.missing(host.sim.tick).filter(func(ship: int) -> bool: return host.door.clients[ship] != null)
