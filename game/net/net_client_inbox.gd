class_name NetClientInbox
extends RefCounted

## What a `NetClient` does with each message from the host: the answer to its
## hello, the inputs to step with, hashes, heads, and the agreed state after a
## rejoin or a difference (MP-2, MP-8, MP-11). It keeps nothing itself; what a message changes
## is the client's, so the two hold no reference to each other.


## Handles one packet, already past `NetClient.link`.
static func receive(client: NetClient, bytes: PackedByteArray) -> void:
	var message: Dictionary = NetMessages.decode(bytes)
	if message.has("error"):
		if not client.accepted and client.refusal.is_empty():
			client.refusal = "host refused: %s" % message["error"]
		else:
			client.error = "bad packet from host: %s" % message["error"]
		return
	if _is_repeat(client, message):
		return
	match int(message["type"]):
		NetMessages.TYPE_HELLO:
			client.host_build = message["build"]
			if message["protocol"] != client.protocol:
				client.refusal = "host refused: protocol version mismatch: host %d (build %s), this client %d" \
						% [message["protocol"], client.host_build, client.protocol]
			else:
				client.accepted = true
		NetMessages.TYPE_TICK:
			var problem: String = client.lockstep.store_tick(message)
			if not problem.is_empty():
				client.error = problem
			elif client.own_ship >= 0:
				client.lockstep.hear_wait(message["tick"], message["waits"][client.own_ship])
		NetSessionMessages.TYPE_WELCOME:
			client.own_ship = message["ship"]
			client.rejoin_token = message["token"]
			if client.prediction != null and not client.awaiting_state:
				client.prediction.own_ship = client.own_ship
		NetSessionMessages.TYPE_STATE:
			_take_state(client, message["tick"], message["state"])
		NetSessionMessages.TYPE_SHIP_LOST:
			client.lockstep.lose(message["tick"], message["ship"])
		NetMessages.TYPE_STATE_HASH:
			client.lockstep.hashes.host(message["tick"], message["hash"])
		NetSessionMessages.TYPE_CATCH_UP:
			if client.catch_up.take_answer(message["attempt"]):
				client.outbox.send_again(message["tick"], NetCatchUp.channel_of(message["attempt"]))
		NetSessionMessages.TYPE_NEXT:
			client.next_level = message  # The co-op run's next level (#2391); `CoopFlight` follows it.
		NetSessionMessages.TYPE_SHAFT_VOTES:
			client.shaft_votes = message
		NetSessionMessages.TYPE_SUSPENDED:
			client.run_suspended = true
		NetEscapeMessages.TYPE_TEAM:
			client.escape_team = message
		NetSessionMessages.TYPE_HEAD:
			client.heads.take(message["ship"], message["sequence"], message["direction"], message["map_held"],
				message["away"])


## Whether `message` is about a tick already flown: the host sent the missed ticks
## again after a cut, and the first copies came after all (`NetCatchUp`).
static func _is_repeat(client: NetClient, message: Dictionary) -> bool:
	return client.catch_up.answers > 0 and message["type"] in [NetMessages.TYPE_TICK,
			NetSessionMessages.TYPE_SHIP_LOST] and int(message["tick"]) < client.sim.tick


## The agreed state after a rejoin, or asked for because this client's differed
## (`NetResync`, #2931): everything before it is the host's.
static func _take_state(client: NetClient, tick: int, state: PackedByteArray) -> void:
	var resync: bool = client.resync.awaiting
	if not resync and (client.rejoin_ship < 0 or client.rejoined_at >= 0):
		client.error = "host sent a state this client did not ask for"
		return
	if resync:
		client.resync.answered(tick)
		if tick < client.sim.tick:
			return  # It came after ticks sent again (#3005): the next difference asks anew.
	var problem: String = client.lockstep.take_state(tick, state)
	if not problem.is_empty():
		client.error = problem
		return
	client.awaiting_state = false
	if not resync:
		client.rejoined_at = tick
	# Inputs already sent stand: the host keeps the first it gets for a tick.
	client.outbox.next_tick = maxi(client.outbox.next_tick, tick)
	if client.prediction != null:
		client.prediction.restart(client.sim, client.own_ship)
