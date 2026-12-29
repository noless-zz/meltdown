extends CoopTeamFlights

## A `CoopTeamFlights` on slow links (#3022, MP-6, MP-8, RUN-1): in every level's
## game each joiner is 150 ms one way from the host with 2% loss, each way. The
## host's own player is on the same headset and waits for nothing. A bot flies each
## ship through the level, so the hashes compare a level in use.
##
## Time is the ticks', so a slow machine changes nothing. `NetLink` sits behind
## ENet: the lobby is not held back, nor is a game's connect handshake, which on a
## real link takes one round trip more.

const LATENCY_MSEC: int = 150
const LOSS: float = 0.02
const JITTER_MSEC: int = 20
## With `short_waits`: how long the team's vote and the wait for a missing player take.
const SHORT_VOTE_MSEC: int = 500
const SHORT_ARRIVE_MSEC: int = 2000


## The host's end. A player who has left for the next level closed the old game's
## connection at once, but what they sent before is still held here: nobody is
## there to answer, so it is dropped, as ENet would have.
class HostLink extends CoopLeadFlight.HostLink:
	func take_due() -> Array[Dictionary]:
		return super().filter(func(packet: Dictionary) -> bool:
			var peer: ENetPacketPeer = packet["peer"]
			return peer.is_active())


var link_seed: int = 0
## Every link of every level flown, and 60 Hz ticks passed so far.
var links: Array[NetLink] = []
var ticks: int = 0
## Ticks from the host taking a shaft to the last player there flying, by level change.
var changes: Array[int] = []
## What went wrong as a flight was left or begun; empty while nothing has.
var problem: String = ""
## Cuts the game's 10 s for a vote and 30 s for a missing player short, for CI.
var short_waits: bool = false


func _init(p_link_seed: int, p_short_waits: bool = false) -> void:
	link_seed = p_link_seed
	short_waits = p_short_waits


func tick() -> void:
	ticks += 1
	super()


## `picker` picks a shaft for the team and everyone there moves on to the level it
## leads to, all at once. The player in `cut`, if any, has left the old game and is
## loading the new level when their connection goes for good.
func change_level(picker: int, cut: int = -1) -> String:
	var refused: String = pick_from(picker)
	if refused != "":
		return refused
	var from: int = ticks
	var behind: Array = range(1, flights.size()).filter(func(player: int) -> bool: return not idle.has(player))
	var flown: bool = _until(func() -> bool:
		for player: int in behind.duplicate():
			if follow(player):
				behind.erase(player)
				if player == cut:
					idle.append(player)
		return problem != "" or (behind.is_empty() and everyone_flies()))
	changes.append(ticks - from)
	if problem == "" and not flown:
		return "the level never started for everyone: %s" % _said()
	return problem


## Everyone there flies `count` agreed ticks of the run's level index `level`
## without a hash that differs, in their own ship, on the level the pick led to.
func fly_level(level: int, count: int) -> String:
	var wrong: String = fly_in_step(count)
	if wrong != "" or problem != "":
		return wrong if wrong != "" else problem
	var run: RunState = flights[0].coop_run.state
	for player: int in flights.size():
		if idle.has(player):
			continue
		var flight: CoopFlight = flights[player]
		var state: RunState = flight.coop_run.state
		if flight.level_index != level or flight.level_seed != run.current_level_seed() \
				or (level > 0 and state.current_shaft() != run.current_shaft()):
			return "player %d flies level index %d, seed %d by %s; the host's run is at %d, seed %d by %s" % [player,
				flight.level_index, flight.level_seed, state.current_shaft(), level, run.current_level_seed(),
				run.current_shaft()]
		if flight.coop.client.own_ship != player:
			return "player %d flies ship %d" % [player, flight.coop.client.own_ship]
	var away: Array[int] = flights[0].coop.host.door.away_ships()
	return "" if away == idle else "ships %s are without a player, not %s" % [away, idle]


## Notes a difference in the game being left: `fly_in_step` sees only the new one.
func follow(player: int) -> bool:
	var left: NetClient = flights[player].coop.client
	var followed: bool = super(player)
	if followed and not left.desyncs.is_empty():
		problem = "player %d left a game out of step: %s" % [player, left.desyncs[0]]
	if flights[player].end_reason != "":
		problem = "player %d's run ended: %s" % [player, flights[player].end_reason]
	return followed


func lost() -> int:
	return links.reduce(func(sum: int, link: NetLink) -> int: return sum + link.lost, 0)


func _said() -> String:
	var said: PackedStringArray = []
	for player: int in flights.size():
		var coop: HostedCoop = flights[player].coop
		if coop != null:
			said.append("player %d at tick %d %s %s" % [player, coop.client.sim.tick, coop.problems(), coop.join_problem()])
	return "; ".join(said)


func _fly(player: int, flight: CoopFlight) -> String:
	var refused: String = super(player, flight)
	if refused != "":
		problem = "player %d could not fly: %s" % [player, refused]
		return refused
	var game: HostedCoop = flight.coop
	# Before the first joiner's packet: a joiner connects only once it is ticked.
	var at_seed: int = hash([link_seed, flight.level_index, player])
	if flight.is_host():
		game.host.link = HostLink.new(at_seed, LATENCY_MSEC, LOSS, JITTER_MSEC)
		game.links = [game.host.link]
		if short_waits:
			flight.coop_run.vote.wait.wait_msec = SHORT_VOTE_MSEC
			if game.handoff != null:
				game.handoff.arrive_msec = SHORT_ARRIVE_MSEC
	else:
		game.client.link = NetLink.new(at_seed, LATENCY_MSEC, LOSS, JITTER_MSEC)
		game.links = [game.client.link]
	links.append_array(game.links)
	game.client.set_input_source(BotPilot.new(game.sim(), player, LevelSwitch.load_level(flight.level_path())))
	return ""
