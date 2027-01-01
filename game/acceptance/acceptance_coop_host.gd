class_name AcceptanceCoopHost
extends RefCounted

## A step's `coop_host` (#2311, PRF-9, MP-3, DEV-6): the headset hosts a co-op
## game over 127.0.0.1 for its own ship and the replay's other ships, each
## flown by a `NetBot` that keeps no sim, so the frames measured are those of
## a headset simulating for every player and predicting its own (`HostedCoop`).
## The bots look about and the last holds its map, so the drawn crew marks
## show (#2306). Ship 0 flies the replay's inputs or loops them, as any step.
##
## `coop_link` holds every packet into the host and into the player back as a
## slow, lossy link would (`HostedCoop.condition`, #2286): the G5 soak flies
## at `{"latency_msec": 150, "loss": 0.02}`.
##
## In a suite: `"coop_host": true`, with a replay of two ships or more and no
## `seed`, `level` or `controls`.

const KEY: String = "coop_host"
const KEY_LINK: String = "coop_link"
const MAX_LATENCY_MSEC: int = 1000
const MAX_LOSS: float = 0.5
## A step with this check has the first bot talk a tone the whole way (#2310).
const VOICE_CHECK: String = "coop_voice"
## Frames of tone the talking bot repeats: three seconds.
const VOICE_FRAMES: int = 150
## A step with this check has the first bot's pilot away from the start and
## takes the headset itself off at `OWN_AWAY_TICK` (#2394).
const AWAY_CHECK: String = "coop_away"
const OWN_AWAY_TICK: int = 400
const LOG_PREFIX: String = "Meltdown: acceptance:"
## How far and how slowly each bot's pilot looks about, in the ship's frame.
const LOOK_SWAY: float = 0.6
const LOOK_PERIOD_TICKS: float = 240.0


## Reads `coop_host` from a step's JSON into `step`; "" or the problem, with
## the field named.
static func parse_step(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY):
		return _parse_link(data, field, step)
	var where: String = "%s.%s" % [field, KEY]
	if typeof(data[KEY]) != TYPE_BOOL:
		return "%s: must be true or false" % where
	if data[KEY] and (step.replay_path == "" or step.controls_path != "" or step.level != ""
			or step.level_seed != AcceptanceStep.NO_SEED):
		return "%s: needs a replay and no seed, level or controls" % where
	step.coop_host = data[KEY]
	return _parse_link(data, field, step)


static func _parse_link(data: Dictionary, field: String, step: AcceptanceStep) -> String:
	if not data.has(KEY_LINK):
		return ""
	var where: String = "%s.%s" % [field, KEY_LINK]
	var link: Variant = data[KEY_LINK]
	if not step.coop_host:
		return "%s: only used with %s true" % [where, KEY]
	if typeof(link) != TYPE_DICTIONARY or link.size() != 2 or not link.has("latency_msec") or not link.has("loss"):
		return "%s: must be {\"latency_msec\": <0..%d>, \"loss\": <0..%s>}" % [where, MAX_LATENCY_MSEC, MAX_LOSS]
	var latency: Variant = link["latency_msec"]
	var loss: Variant = link["loss"]
	if not AcceptanceStepParser.is_whole(latency) or float(latency) < 0.0 or float(latency) > MAX_LATENCY_MSEC:
		return "%s.latency_msec: must be a whole number from 0 to %d" % [where, MAX_LATENCY_MSEC]
	if typeof(loss) not in [TYPE_INT, TYPE_FLOAT] or float(loss) < 0.0 or float(loss) > MAX_LOSS:
		return "%s.loss: must be a number from 0 to %s" % [where, MAX_LOSS]
	step.coop_link = {"latency_msec": int(latency), "loss": float(loss)}
	return ""


## The session the step flies: the replay's own (`ReplayInputSource.new_session`),
## or, with `coop_host`, one hosting the replay's ships. Hosting that cannot
## start says why and flies ship 0 alone, which the coop_hosting check fails.
static func new_session(step: AcceptanceStep, replay: Replay, source: ReplayInputSource) -> LocalSession:
	if not step.coop_host:
		return source.new_session()
	var session: LocalSession = LocalSession.new(replay.run_seed, source)
	var coop: HostedCoop = HostedCoop.new()
	var own: ShipInputSource = AcceptanceAwayAt.new(source, coop, OWN_AWAY_TICK) \
		if step.checks.has(AWAY_CHECK) else source
	var problem: String = "the replay flies one ship" if replay.ship_count < 2 else \
		coop.start(header_of(replay), own, _bots(replay, step.loop_replay), _looks(replay.ship_count - 1))
	if problem != "":
		coop.stop()
		print("%s hosting did not start: %s" % [LOG_PREFIX, problem])
		return session
	AcceptancePatientWatch.bear([coop])
	coop.bots[coop.bots.size() - 1].holds_map = true
	coop.bots[0].away = step.checks.has(AWAY_CHECK)
	if step.checks.has(VOICE_CHECK):
		var tone: Array[PackedByteArray] = VoiceTone.frames(VOICE_FRAMES)
		coop.bots[0].voice_source = func(frame: int) -> PackedByteArray: return tone[frame % tone.size()]
	if not step.coop_link.is_empty():
		coop.condition(step.coop_link["latency_msec"], step.coop_link["loss"], replay.run_seed)
	session.fly_hosted(coop)
	return session


## Finishes `source` and closes the hosted game's sockets once the step's
## replay has flown; its counts stay for the check.
static func finish(main: Node, source: ReplayInputSource) -> void:
	source.finish()
	var session: LocalSession = main.get("session") as LocalSession if main != null else null
	if session != null and session.hosted != null:
		session.hosted.stop()


## `replay` with its ticks left out: the level and ships it starts from.
static func header_of(replay: Replay) -> Replay:
	var frames: Array[Array] = replay.frames
	replay.frames = [] as Array[Array]
	var header: Replay = Replay.from_text(replay.to_text())
	replay.frames = frames
	return header


static func _bots(replay: Replay, looping: bool) -> Array[ShipInputSource]:
	var bots: Array[ShipInputSource] = []
	for ship: int in range(1, replay.ship_count):
		bots.append(ReplayInputSource.new(replay, looping, ship))
	return bots


## Each bot's pilot sways their look side to side, a quarter turn apart.
static func _looks(count: int) -> Array[Callable]:
	var looks: Array[Callable] = []
	for index: int in count:
		var phase: float = index * PI * 0.5
		looks.append(func(tick: int) -> Vector3:
			var angle: float = TAU * tick / LOOK_PERIOD_TICKS + phase
			return Vector3(sin(angle) * LOOK_SWAY, cos(angle) * LOOK_SWAY * 0.4, -1.0).normalized())
	return looks
