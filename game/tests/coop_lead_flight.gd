class_name CoopLeadFlight
extends RefCounted

## A host and its joiners, each a headset with a `LocalSession` of its own, for the
## tests of how far they fly ahead of the agreed game (#3095). The joiners' packets
## are held for the latency; the host's own player is on the same headset and waits
## for nothing. All time is the ticks', so a slow machine changes nothing.
##
## Every pilot flies flat out along a tunnel without an end, so whatever the view
## shows beside even flight is the netcode's.

const SEED: int = 3095
const FRAME: float = 1.0 / 90.0
const CONNECT_TRIES: int = 6000
## Real time for the loopback to deliver between two frames.
const PAUSE_USEC: int = 150


## The host's end of the slow links. Its own player's packets, the first stream, are not held.
class HostLink extends CutLink:
	func fate(stream: int, sequence: int) -> Dictionary:
		return {"delay_msec": 0, "tries": 1} if stream == 0 else super(stream, sequence)


## A link of which one stream can be cut: what is sent meanwhile comes once it is whole again.
class CutLink extends NetLink:
	var cut_stream: int = 0
	var whole_at: int = 0

	func fate(stream: int, sequence: int) -> Dictionary:
		var sent: Dictionary = super(stream, sequence)
		if stream == cut_stream:
			sent["delay_msec"] += maxi(whole_at - now_msec, 0)
		return sent


class Pilot extends ShipInputSource:
	func next_input(_tick: int) -> ShipInput:
		return ShipInput.new(Vector3i(0, 0, -ShipInput.SCALE))


## By ship: 0 is the host.
var games: Array[HostedCoop] = []
var sessions: Array[LocalSession] = []
## How far each drawn ship moved in the last frame.
var moved_m: Array[float] = []
## Seconds the host is not run from now on.
var host_frozen: float = 0.0
var latency_msec: int = 0

var _loss: float = 0.0
var _jitter_msec: int = 0
var _drawn: Array[Vector3] = []


## Opens the host for `players` with packets held for `one_way_msec`.
func open(players: int, one_way_msec: int, loss: float = 0.0, jitter_msec: int = 0) -> String:
	latency_msec = one_way_msec
	_loss = loss
	_jitter_msec = jitter_msec
	var game: HostedCoop = HostedCoop.new()
	var problem: String = game.open(header(players), Pilot.new(), "127.0.0.1")
	if problem == "":
		_add(game)
		game.host.link = HostLink.new(SEED, one_way_msec, loss, jitter_msec)
		game.links = [game.host.link]
	return problem


## One more headset joins and is let in.
func join() -> String:
	var ship: int = games.size()
	var game: HostedCoop = HostedCoop.new()
	var problem: String = game.join(header(games[0].host.sim.ships.size()), Pilot.new(), "127.0.0.1", games[0].port())
	if problem != "":
		return problem
	game.client.link = CutLink.new(SEED + ship, latency_msec, _loss, _jitter_msec)
	game.links = [game.client.link]
	_add(game)
	for tries: int in CONNECT_TRIES:
		if game.client.own_ship >= 0:
			return ""
		frame()
	return "ship %d was not let in: %s" % [ship, game.join_problem()]


func _add(game: HostedCoop) -> void:
	var session: LocalSession = LocalSession.new(SEED)
	session.fly_hosted(game)
	games.append(game)
	sessions.append(session)
	moved_m.append(0.0)
	_drawn.append(_place(session))


## One 90 Hz frame on every headset.
func frame() -> void:
	host_frozen -= FRAME
	for ship: int in games.size():
		if ship > 0 or host_frozen <= 0.0:
			sessions[ship].advance(FRAME)
		var place: Vector3 = _place(sessions[ship])
		moved_m[ship] = place.distance_to(_drawn[ship])
		_drawn[ship] = place
	OS.delay_usec(PAUSE_USEC)


func fly(seconds: float) -> void:
	for index: int in roundi(seconds / FRAME):
		frame()


## Cuts ship `ship`'s connection both ways for `msec`.
func cut(ship: int, msec: int) -> void:
	(games[0].host.link as CutLink).cut_stream = ship
	for link: CutLink in [games[0].host.link, games[ship].client.link]:
		link.whole_at = link.now_msec + msec


## Ticks ship `ship` is ahead of its agreed game.
func lead(ship: int) -> int:
	return games[ship].sim().tick - games[ship].client.sim.tick


func problems() -> String:
	var found: PackedStringArray = PackedStringArray()
	for game: HostedCoop in games:
		if game.problems() != "":
			found.append(game.problems())
		if game.client.hash_checks == 0:
			found.append("no hash was compared")
	return "; ".join(found)


func stop() -> void:
	for index: int in range(games.size() - 1, -1, -1):
		games[index].stop()


static func _place(session: LocalSession) -> Vector3:
	return session.previous_ship().position.lerp(session.current_ship().position, session.interpolation_fraction)


static func header(players: int) -> Replay:
	var level: Replay = Replay.new(SEED, players)
	level.set_box(Vector3i(-40000, -10000, -9000000), Vector3i(40000, 10000, 5000))
	for ship: int in players:
		level.set_start_pose(ship, Vector3(12 * ship - 18, 0, 0), Vector3.FORWARD)
	return level
