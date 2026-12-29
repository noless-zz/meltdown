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
## every peer holds the same `CoopRun`, the team votes for each next shaft
## (decision record 0024, #3151), and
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
## Joiner: the host's lobby port, where the run's door answers after a drop (#2963); 0 when unknown.
var lobby_port: int = 0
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
## What `bank` put into the profile: the miners who joined and the components (#2997).
var banked_miners: int = 0
var banked_components: Dictionary = {}
## Why the level ended early for this pilot: a joiner's host was lost
## (MP-8), or the game never opened or started; empty while it goes on.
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
## Host: whether players' shots hit each other, from the lobby (#2744), for the whole run.
var friendly_fire: bool = false
## Host: the game of the level before, until `fly` hands its players on.
var previous: HostedCoop = null
## Host: the port its game listens on, 0 for any free one. Only tests set it, to one in use.
var listen_port: int = 0
## Joiner: the watch on the host once the game flies (MP-8); null before.
var watch: CoopHostWatch = null
## Who has pressed on this level's escape screen (`CoopEscapeTogether`, #3152).
var escape_ready: CoopEscapeReady = CoopEscapeReady.new()
## The flight of the run's next level once it is chosen; null before.
var chosen_next: CoopFlight = null
## Joiner: the port the host's next-level message named; -1 before.
var next_port: int = -1
## Joiner: the ship flown in the run's level before and its token, which take the
## same ship in this one (#2957); -1 on a first level.
var kept_ship: int = -1
var kept_token: int = 0
## Why the game, waiting for its players, will not start.
var _start_wait: CoopStartWait = CoopStartWait.new()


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
	flight.level_index = launch.start_index
	return flight


## Host: flies a run seeded `p_run_seed` together from its first level
## (#2391), as long as the host's next solo run after `finished_runs` finished
## ones (#2996); without a run file the level is one drawn at random, as before.
func start_run(p_run_seed: int, finished_runs: int = 0) -> void:
	run_seed = p_run_seed
	coop_run = CoopRun.new(run_seed, true, CoopRun.levels_after(finished_runs))
	level_seed = coop_run.state.current_level_seed() if coop_run.active() else randi()
	if not coop_run.active():
		coop_run = null
	terms = null


func is_host() -> bool:
	return launched == null


## The level this player's session is built from, drawn the same on every
## headset: the launch's seed with the run's depth, the ships and the shaft's robot scale.
func level_path() -> String:
	return level_terms().source


## The terms of this flight's level, read once, before the run moves on. A
## joiner follows the host's run from here on when a level of it was launched,
## the first or a later one (`CoopRunRelaunch`, #3207), planning the levels the launch names, never its own count (#2996).
func level_terms() -> CoopLevelTerms:
	if terms == null:
		if coop_run == null and not is_host() and level_index == launched.start_index and launched.levels > 0:
			coop_run = CoopRunRelaunch.joined(launched)
		terms = CoopLevelTerms.of(self)
	return terms


## Turns `session`, built from `level_path` for this player alone, into the
## co-op game, `input` flying this player's ship. Returns "" or why not; on a
## problem nothing is left open, the team's game before included, so its players
## read that the host closed it, and the caller brings the pilot home (#3100).
func fly(session: LocalSession, input: ShipInputSource) -> String:
	var problem: Array[String] = []
	var header: Replay = level_terms().header(_host_launch() if is_host() else launched, problem)
	if header == null:
		stop()
		return problem[0] if not problem.is_empty() else "the co-op level could not be built"
	coop = HostedCoop.new()
	coop.relay = relay
	_start_wait.count_seats(relay)
	if rejoin != null:
		coop.rejoin_ship = rejoin.ship
		coop.rejoin_token = rejoin.token
	elif kept_ship >= 0:
		coop.take_ship(kept_ship, kept_token)
	var why: String = coop.open(header, input, "*", listen_port, previous) if is_host() else \
		coop.join(header, input, address, launched.game_port)
	if why == "" and is_host():
		coop.where = CoopRunCatchUp.where(self)  # What the run's door tells a dropped player (#2963).
		if relay != null:
			if previous != null:
				relay.host.phases += 1  # Each seat moves on once more, to this level's game.
			relay.game_port = coop.port()  # Joiners move on to the game through their seats.
		if previous != null:
			coop.handoff = CoopHandoff.new(previous, NetSessionMessages.encode_next(level_index, coop_run.chose,
				level_seed, coop.port(), coop_run.chosen_by, coop_run.vote.tied))
			previous = null
		elif lobby_host.launch(run_seed, level_seed, coop.port(), _levels()) == null:
			why = lobby_host.lobby.refusal
		else:
			CoopRunRelaunch.name_level(lobby_host.lobby.launched, coop_run)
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
	coop.client.resync.level_source = level_terms().source  # Named when out of step (#3028).
	print("%s %s level %s for %d players, drop stream %d" % [LOG_PREFIX, "hosting" if launched == null else
		"joined", level_terms().source, header.ship_count, header.run_seed])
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
	var components: Dictionary = sim.collected.duplicate()
	var miners: int = RunLevelEnd.rescued_in(sim)
	# One at a time, so a refusal of one does not hide that the other was banked.
	var refused: String = CoopBanking.bank(profile, roles, run_seed, [{"level_index": level_index, "components": components}])
	var turned_away: String = CoopBanking.bank(profile, roles, run_seed, [{"level_index": level_index, "rescued": miners}])
	banked_components = components if refused == "" else {}
	banked_miners = miners if turned_away == "" else 0
	return "\n".join([refused, turned_away].filter(func(problem: String) -> bool: return problem != ""))


## True from the frame the level ends early for this pilot, with the reason
## in `end_reason`. Before the game starts: on the host, a launched player
## left or never reached the first level within `START_WAIT_MSEC`, or its room-code
## relay failed (a next level starts without them, `CoopHandoff`); on a joiner, it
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
		end_reason = _start_wait.problem(self, now_msec)
	elif not is_host() and coop.client.next_level.is_empty() and not CoopEscapeTogether.leaving(self):
		# Once the host moved on, its new game answers.
		if watch == null:
			watch = CoopHostWatch.new()
			watch.start(coop.client, now_msec)
		elif watch.observe(coop.client, now_msec, _level_ended()):
			end_reason = watch.reason
	return end_reason != ""


## What a joiner reads while the host is quiet in flight (#2930), or "": the
## host itself, a game that has not started and one that has ended wait for no one.
func waiting_words() -> String:
	if watch == null or end_reason != "" or coop == null or not coop.client.next_level.is_empty():
		return ""
	return watch.silence.sign_text if watch.sign_due() else ""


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


## The ships launched (COOP-1, #3019). A player who drops keeps their seat, so
## every level of the run is built for the same count.
func ship_count() -> int:
	return (_host_launch() if is_host() else launched).ships.size()


## The host's launch as it will be sent: the lobby's players' ships in order,
## or, on a run's next level, the ships the first level was launched with.
func _host_launch() -> CoopLaunch:
	if ships.is_empty() and lobby_host != null:
		for player: CoopLobbyPlayer in lobby_host.lobby.players:
			ships.append(player.ship)
		friendly_fire = lobby_host.lobby.friendly_fire
	return CoopLaunch.new(run_seed, level_seed, ships, _levels(), friendly_fire)


## The levels of the team's run, for the launch; 0 for a level of no run.
func _levels() -> int:
	return coop_run.state.plan.level_count() if coop_run != null else 0
