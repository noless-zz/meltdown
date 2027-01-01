class_name AcceptancePatientWatch
extends CoopHostWatch

## The stand-in joiner's watch on the stand-in host beside it (#3376, DEV-6, MP-8).
##
## Both games of an `AcceptanceCoopRunPair` run in one process, so the host says nothing
## while a frame is drawn. The first drawn frames may compile shaders for longer than the
## game waits for a host, who was then lost though he never went quiet. Here one look at
## the host, a frame after the last, adds at most `MOST_MSEC` of silence, however long
## that frame took. A host who stays quiet over many frames is still waited for and then
## lost, after as much silence as in the game.
##
## ENet counts for itself and drops a connection after such a frame too: `bear` lets the
## connections between games of one process stand one, also where the scene hosts or joins
## and there is no pair. How long a player's own game waits is unchanged.

## More than a frame takes once its shaders are there, on a software renderer too.
const MOST_MSEC: int = 100
## Longer than any step may take.
const CONNECTION_MSEC: int = 3600000

## The longest time between two looks, for what a step measures.
var longest_msec: int = 0

var _looked_msec: int = 0
## The time this watch has counted so far, which is what the game's rules are held to.
var _counted_msec: int = 0


## Puts `flight`, a joiner's that flies, under such a watch.
static func over(flight: CoopFlight) -> void:
	flight.watch = AcceptancePatientWatch.new()
	flight.watch.start(flight.coop.client, Time.get_ticks_msec())


## Keeps the connections of `games`, a host's with its players and bots and theirs with
## it, through a long frame. Call it once they stand: each end sets its own as it connects.
static func bear(games: Array[HostedCoop]) -> void:
	var rules: ConnectionRules = ConnectionRules.new()
	rules.timeout_min_msec = CONNECTION_MSEC
	rules.timeout_max_msec = CONNECTION_MSEC
	var peers: Array[ENetPacketPeer] = []
	for game: HostedCoop in games:
		peers.append(game.client.outbox.host)
		if game.host != null:
			peers.append_array(game.host.door.clients)
		for bot: NetBot in game.bots:
			peers.append(bot._host)
	for peer: ENetPacketPeer in peers:
		if peer != null and peer.is_active():
			rules.apply(peer)


func start(client: NetClient, now_msec: int) -> void:
	_looked_msec = now_msec
	_counted_msec = now_msec
	super(client, _counted_msec)


func observe(client: NetClient, now_msec: int, level_ended: bool = false) -> bool:
	var gone: int = maxi(now_msec - _looked_msec, 0)
	longest_msec = maxi(longest_msec, gone)
	_looked_msec = now_msec
	_counted_msec += mini(gone, MOST_MSEC)
	return super(client, _counted_msec, level_ended)
