extends "res://tests/net_soak.gd"

## A soak whose clients each fly through a `LocalSession`, as a headset does, and
## which counts, by kind, the own-ship events the pilot is shown and those the
## agreed game holds (#2961, MP-6). The ticks, links and sockets are those of
## `net_soak.gd`; set `level` to have something happen.

const TICK: float = ShipState.TICK_DT


## One client's end: a `HostedCoop` around a client the soak polls, its session,
## and what was shown and agreed of its own ship.
class ShownClient:
	extends HostedCoop
	var session: LocalSession = LocalSession.new()
	var shown: Dictionary[SimEvent.Kind, int] = {}
	var agreed: Dictionary[SimEvent.Kind, int] = {}
	## What the ship flown ahead guessed: all a pilot was shown before #2961.
	var guessed: Dictionary[SimEvent.Kind, int] = {}
	var _followed_by: Callable

	func _init(p_client: NetClient) -> void:
		client = p_client
		session.fly_hosted(self)
		_followed_by = client.agreed_tick
		client.agreed_tick = _count_agreed

	func tick() -> bool:
		var flown: bool = client.tick_local()
		if flown:
			_count(sim().last_events, guessed)
		return flown

	## One frame of one tick; false when it could not be flown.
	func fly() -> bool:
		var tick_before: int = client.prediction.local_tick
		session.advance(TICK)
		_count(session.frame_events(), shown)
		return client.prediction.local_tick != tick_before

	## Each kind of `LateEvents.KINDS` that was not shown as often as it was
	## agreed, nor once more.
	func differing() -> String:
		var parts: PackedStringArray = []
		for kind: SimEvent.Kind in LateEvents.KINDS:
			var more: int = shown.get(kind, 0) - agreed.get(kind, 0)
			if more < 0 or more > 1:
				parts.append("%s shown %d times, agreed %d" % [
						SimEvent.Kind.keys()[kind], shown.get(kind, 0), agreed.get(kind, 0)])
		return ", ".join(parts)

	## How many agreed events the guess never had, over the kinds made up for.
	func missed() -> int:
		var count: int = 0
		for kind: SimEvent.Kind in LateEvents.KINDS:
			count += maxi(agreed.get(kind, 0) - guessed.get(kind, 0), 0)
		return count

	func _count_agreed(p_client: NetClient) -> void:
		if _followed_by.is_valid():
			_followed_by.call(p_client)
		_count(p_client.sim.last_events, agreed)

	func _count(events: Array[SimEvent], counts: Dictionary[SimEvent.Kind, int]) -> void:
		for event: SimEvent in events:
			if event.ship == client.own_ship:
				counts[event.kind] = counts.get(event.kind, 0) + 1


var shown_clients: Array[ShownClient] = []


func _client(i: int) -> NetClient:
	var client: NetClient = super(i)
	shown_clients.append(ShownClient.new(client))
	return client


## No headset flies ahead of a game that waits for its players (#3095). Without this
## the first one in would be 60 ticks ahead for the whole level.
func _sample() -> void:
	if clients.size() == players and clients.all(func(client: NetClient) -> bool: return client.own_ship >= 0):
		super()


func _fly_tick(i: int) -> bool:
	return shown_clients[i].fly()


## The session holds its `HostedCoop` and the other way round; let go of both.
func stop() -> void:
	super()
	for client: ShownClient in shown_clients:
		client.session = null
