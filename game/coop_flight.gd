class_name CoopFlight
extends RefCounted

## A co-op level launched from the base's Co-op station (#2297 part 4, MP-3,
## MP-4, MP-9): the hub hands it to `LevelStart`, which builds the level for
## this player alone (`level_path`) and then calls `fly`, which turns that
## session into the co-op game. The host opens the game on the network and
## launches the lobby with its port; a joiner joins the game at the address it
## reached the lobby on. Either way the session then flies through
## `LocalSession.fly_hosted`, so the view, the other ships and voice follow
## as they do for a hosted game. Lobby mutes go to the voice inbox by ship.
##
## A co-op launch from the base flies a run together (#2391, RUN-1, MP-1):
## every peer holds the same `CoopRun`, any player picks each next shaft and
## the host takes the first pick (decision record 0019, #2700), and
## `next_flight` is the flight of the level it leads to. The host opens that
## level's game and hands its players on from the old one (`CoopHandoff`); a
## joiner follows the host's next-level message (`follow_host`).
##
## It sits beside `main.gd` because it joins the station's lobby to the
## scene's session. It writes no simulation state (MP-2): the game's sims are
## built from the launch's header.

const LOG_PREFIX: String = "Meltdown: co-op:"
## How long the host waits for every launched player to reach the game. The
## launch goes to one joiner at a time, each connecting in well under a
## second, so this only runs out when one never comes.
const START_WAIT_MSEC: int = 20000
## A joiner waits this much longer, so a host that gave up has closed the
## game and the joiner reads that instead of its own timeout.
const JOINER_EXTRA_WAIT_MSEC: int = 5000
## How long a joiner waits, before that extra, for a run's next level to start.
## The host starts it far sooner, with whoever is there (`CoopHandoff`, #2957).
const NEXT_WAIT_MSEC: int = 120000

## The host's open lobby; null on a joiner.
var lobby_host: CoopLobbyHost = null
## A joiner's launch, from the host; null on the host.
var launched: CoopLaunch = null
## The host's address, as the joiner reached its lobby.
var address: String = ""
## The room-code relay a code-joined game passes through (#2297); null on
## this network. The game polls and closes it.
var relay: CoopRelay = null
## Ships whose voices this player muted in the lobby.
var muted_ships: Array[int] = []
var run_seed: int = 0
var level_seed: int = 0
## The game once `fly` has started it; null before or when it failed.
var coop: HostedCoop = null
## True once `bank` banked the level's end.
var banked: bool = false
## Why the level ended early for this pilot: a joiner's host was lost
## (MP-8), or the game never started; empty while it goes on.
var end_reason: String = ""
## Set on a dropped joiner's way back (#2393): it takes back its ship.
var rejoin: CoopRejoin = null
## The run the team flies (#2391); null for a launch of one level.
var coop_run: CoopRun = null
## The co-op run's level this flight flies, 0 for the first.
var level_index: int = 0
## What that level is flown with (#2933); null until `level_terms` first reads it.
var terms: CoopLevelTerms = null
## Every player's fitted ship in ship order, as launched (`CoopLaunch.ships`).
var ships: Array[String] = []
## Host: the game of the level before, until `fly` hands its players on.
var previous: HostedCoop = null
var _watch: CoopHostWatch = null
## The flight of the run's next level once it is chosen; null before.
var chosen_next: CoopFlight = null
## Joiner: the port the host's next-level message named; -1 before.
var next_port: int = -1
## Joiner: the ship flown in the run's level before and its token, which take the
## same ship in this one (#2957); -1 on a first level.
var kept_ship: int = -1
var kept_token: int = 0
## When `ended_early` first saw the game waiting for its players; -1 before.
var _wait_from_msec: int = -1


static func hosting(lobby: CoopLobbyHost, muted: Array[int]) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.lobby_host = lobby
	flight.muted_ships = muted
	return flight


## A joiner's flight from the host's `launch`, reached at `host_address`.
static func joining(launch: CoopLaunch, host_address: String, muted: Array[int]) -> CoopFlight:
	var flight: CoopFlight = CoopFlight.new()
	flight.launched = launch
	flight.address = host_address
	flight.muted_ships = muted
	flight.run_seed = launch.run_seed
	flight.level_seed = launch.level_seed
	flight.ships = launch.ships.duplicate()
	return flight


## Host: flies a run seeded `p_run_seed` together from its first level
## (#2391); without a run file the level is one drawn at random, as before.
func start_run(p_run_seed: int) -> void:
	run_seed = p_run_seed
	coop_run = CoopRun.new(run_seed, true)
	level_seed = coop_run.state.current_level_seed() if coop_run.active() else randi()
	if not coop_run.active():
		coop_run = null
	terms = null


func is_host() -> bool:
	return launched == null


## The level this player's session is built from, drawn the same on every
## headset: the launch's seed with the run's depth and the shaft's robot scale.
func level_path() -> String:
	return level_terms().source


## The terms of this flight's level, read once, before the run moves on. A
## joiner follows the host's run from here on when its first level was launched.
func level_terms() -> CoopLevelTerms:
	if terms == null:
		if coop_run == null and not is_host() and level_index == 0:
			var run: CoopRun = CoopRun.new(run_seed, false)
			coop_run = run if run.starts_at(level_seed) else null
		terms = CoopLevelTerms.of(self)
	return terms


## Turns `session`, built from `level_path` for this player alone, into the
## co-op game, `input` flying this player's ship. Returns "" or why not; on a
## problem nothing is left open and `session` flies alone.
func fly(session: LocalSession, input: ShipInputSource) -> String:
	var problem: Array[String] = []
	var header: Replay = level_terms().header(_host_launch() if is_host() else launched, problem)
	if header == null:
		stop()
		return problem[0] if not problem.is_empty() else "the co-op level could not be built"
	coop = HostedCoop.new()
	coop.relay = relay
	if rejoin != null:
		coop.rejoin_ship = rejoin.ship
		coop.rejoin_token = rejoin.token
	elif kept_ship >= 0:
		coop.take_ship(kept_ship, kept_token)
	var why: String = coop.open(header, input, "*", 0, previous) if is_host() else \
		coop.join(header, input, address, launched.game_port)
	if why == "" and is_host():
		if relay != null:
			if previous != null:
				relay.host.phases += 1  # Each seat moves on once more, to this level's game.
			relay.game_port = coop.port()  # Joiners move on to the game through their seats.
		if previous != null:
			coop.handoff = CoopHandoff.new(previous, NetSessionMessages.encode_next(level_index, coop_run.chose,
				level_seed, coop.port(), coop_run.chosen_by))
			previous = null
		elif lobby_host.launch(run_seed, level_seed, coop.port()) == null:
			why = lobby_host.lobby.refusal
		else:
			coop.lobby = lobby_host  # Hands the launch to each joiner in turn, then closes.
			lobby_host = null
	if why != "":
		stop()
		return why
	for ship: int in muted_ships:
		coop.client.voice.inbox.mute(ship, true)
	session.fly_hosted(coop)
	if coop_run != null:
		coop_run.begin_level()  # The handoff above read the shaft; this level's end starts fresh (#2413).
	print("%s %s seed %d for %d players" % [LOG_PREFIX, "hosting" if launched == null else "joined",
		level_seed, header.ship_count])
	return ""


## Banks the level's end into `profile`, once (COOP-4, COOP-5): an escape by
## any ship banks the components the crew carried out and the miners the
## escaped ships carry, the same for every pilot, so each saves the same crew
## from the shared run seed. A lost level banks nothing. `sim` is the agreed
## one (`agreed_sim`), never this headset's prediction. Returns "" or the
## problems; a second call does nothing.
func bank(profile: Profile, roles: CrewRoles, sim: Sim) -> String:
	if banked or sim == null or sim.outcome() != ExitRule.Outcome.ESCAPED:
		return ""
	banked = true
	var escape: Dictionary = {"level_index": level_index, "components": sim.collected.duplicate(),
		"rescued": RunLevelEnd.rescued_in(sim)}
	return CoopBanking.bank(profile, roles, run_seed, [escape])


## True from the frame the level ends early for this pilot, with the reason
## in `end_reason`. Before the game starts: on the host, a launched player
## left or never reached the first level within `START_WAIT_MSEC` (a next level
## starts without them, `CoopHandoff`); on a joiner, it
## was refused, or the host closed the game or never started it. Once the
## game is under way, only a joiner's host can be lost (MP-8): its connection
## dropped or it went silent (`CoopHostWatch`). There is no host migration,
## so the level ends for this pilot. `now_msec` is the scene's clock.
func ended_early(now_msec: int) -> bool:
	if end_reason != "":
		return true
	if coop == null or coop.client == null:
		return false
	if coop.waiting():
		if _wait_from_msec < 0:
			_wait_from_msec = now_msec
		end_reason = _start_problem(now_msec - _wait_from_msec)
	elif not is_host() and coop.client.next_level.is_empty():  # Once the host moved on, its new game answers.
		if _watch == null:
			_watch = CoopHostWatch.new()
			_watch.start(coop.client, now_msec)
		elif _watch.observe(coop.client, now_msec, _level_ended()):
			end_reason = _watch.reason
	return end_reason != ""


## What a joiner reads while the host is quiet in flight (#2930), or "": the
## host itself, a game that has not started and one that has ended wait for no one.
func waiting_words() -> String:
	if _watch == null or end_reason != "" or coop == null or not coop.client.next_level.is_empty():
		return ""
	return _watch.silence.sign_text if _watch.sign_due() else ""


## Whether the agreed level has ended: from then on the host may be choosing
## the shaft and loading the next level, and be quiet for long (#2699), whether
## or not this pilot has pressed on from the escape screen yet.
func _level_ended() -> bool:
	var agreed: Sim = agreed_sim()
	return (agreed != null and agreed.outcome() != ExitRule.Outcome.RUNNING) \
		or (coop_run != null and coop_run.escape_taken)


## The sim every headset agrees on, or null before `fly` started the game.
func agreed_sim() -> Sim:
	return coop.client.sim if coop != null and coop.client != null else null


## Closes whatever is open: the lobby, the game.
func stop() -> void:
	if previous != null:
		previous.stop()
		previous = null
	if lobby_host != null:
		lobby_host.stop()
		lobby_host = null
	if coop != null:
		coop.stop()
		coop = null
	if relay != null:
		relay.stop()
		relay = null


## Why a game still waiting for its players after `waited_msec` will not
## start; "" while it still may.
func _start_problem(waited_msec: int) -> String:
	var wait_msec: int = START_WAIT_MSEC if level_index == 0 else NEXT_WAIT_MSEC
	if is_host():
		var lobby: CoopLobbyHost = coop.lobby
		var gone: String = lobby.left_before_launch if lobby != null else ""
		if gone != "":
			return "%s left before the level started" % gone
		if coop.host != null and coop.host.error != "":
			return "a player left before the level started"
		if level_index == 0 and waited_msec >= wait_msec:
			return "%s did not reach the game" % _first_missing()
		return ""
	var why: String = coop.join_problem()
	if why == "" and coop.client.disconnected:
		why = "the host closed the game before it started"
	if why == "" and waited_msec >= wait_msec + JOINER_EXTRA_WAIT_MSEC:
		why = "the host's game never started"
	return why


## The name of the first launched player not yet in the host's game.
func _first_missing() -> String:
	var lobby: CoopLobbyHost = coop.lobby
	var index: int = coop.host.client_count() if coop.host != null else 0
	if lobby != null and index < lobby.lobby.players.size():
		return lobby.lobby.players[index].name
	return "a player"


## The host's launch as it will be sent: the lobby's players' ships in order,
## or, on a run's next level, the ships the first level was launched with.
func _host_launch() -> CoopLaunch:
	if ships.is_empty() and lobby_host != null:
		for player: CoopLobbyPlayer in lobby_host.lobby.players:
			ships.append(player.ship)
	return CoopLaunch.new(run_seed, level_seed, ships)
