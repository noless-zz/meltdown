extends RefCounted

## The `coop_rejoin` check (#2393, MP-8, MP-2, decision record 0005): a
## dropped player is offered Rejoin at the base's Co-op station and takes its
## own ship back. In `suites/m5.json`:
##
##     {"id": "coop_rejoin", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "coop_rejoin"]}
##
## After the replay a host and a bot joiner (`AcceptanceCoopRunPair`) fly the
## team's run in-process. The bot drops: its game is closed, and the host must
## mark its pilot as dropped. The scene's hub opens on the run with the bot's
## Rejoin offer on the Co-op station; scripted stick and A presses take the
## station into use, its first row must be Rejoin with the five minutes shown,
## and one screenshot is saved. The bot's flight back then takes ship 1 again,
## gets the host's state and two matching hashes, and the host no longer marks
## it dropped. No profile or fitting is written. Screenshots are skipped on a
## headless display; whether Rejoin is easy to find stays a headset check (G5).

const CHECK: String = "coop_rejoin"
const STATION_CHECK: GDScript = preload("res://acceptance/checks/coop_station_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


## In steps with drawn frames between, so the picture has its words (#3232).
static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var hub: HubWiring = runner.main.get("hub") as HubWiring
	frames.on_end(func() -> void:
		if hub != null and hub.coop != null:
			hub.coop.offer_rejoin(null)
		pair.stop())
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, STATION_CHECK.PROFILE_FILE,
		STATION_CHECK.FITTING_FILE)
	var steps: Array[Callable] = AcceptancePicture.show_and_take(base, SHIP_CHECK.SHOT_FOLDER, "%s_coop_rejoin.png" % step.id,
		"screenshot_rejoin", _offered.bind(base, pair, step.run_seed))
	steps.append(_taken.bind(base, pair))
	base.run(frames, steps)


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


## The bot drops, and the scene's Co-op station shows its offer.
static func _offered(base: AcceptanceDrawnBase, pair: AcceptanceCoopRunPair, run_seed: int) -> String:
	var problem: String = pair.start(run_seed)
	if problem != "":
		return problem
	var offer: CoopRejoin = _drop(pair)
	if offer == null:
		return "the dropped bot was offered no Rejoin"
	pair.bear_long_frames()  # The host's own player must not go too while the offer is drawn.
	var hub: HubWiring = base.hub
	hub.coop.show_ended("the host went quiet")
	hub.coop.offer_rejoin(offer)
	if hub.stations == null:
		return "the hub opened on the flat panel, not the stations"
	if not AcceptanceBaseWalk.choose_station(base.runner.main, hub, STATION_CHECK.STATION):
		return "the stick and A did not take the Co-op station into use"
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	base.measured["rejoin_screen"] = hub.stations.texts()
	return ""


## Judges what the station shows, closes the base and flies the bot back.
static func _taken(base: AcceptanceDrawnBase, pair: AcceptanceCoopRunPair) -> String:
	var hub: HubWiring = base.hub
	var shown: Array[String] = base.measured["rejoin_screen"]
	var first: Dictionary = {}
	for row: Dictionary in hub.coop.rows():
		if row["enabled"]:
			first = row
			break
	if first.get("action", "") != CoopStationRows.REJOIN or not str(first["text"]).contains("left"):
		return "the first row to select is %s" % first
	if not STATION_CHECK._shows(shown, str(first["text"])):
		return "the station shows %s, not %s" % [shown, first["text"]]
	var offer: CoopRejoin = hub.coop.rejoin
	hub.coop.offer_rejoin(null)
	hub.close()
	var problem: String = _rejoin(pair, offer)
	if problem != "":
		return problem
	base.summary = "the dropped bot was offered Rejoin and took ship %d back" % pair.bot.coop.client.own_ship
	return STATION_CHECK.written()


## Closes the bot's game the way a lost connection does; the bot's offer, or
## null when the host never marked the pilot dropped.
static func _drop(pair: AcceptanceCoopRunPair) -> CoopRejoin:
	pair.host.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	pair.bot.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	var seen: NetHeads = pair.host.coop.client.heads
	if not pair._until(func() -> bool: return seen.directions.has(1) and pair.host.coop.others.dropped() == [false]):
		return null  # The host never heard the bot's head, so it could not tell it went.
	pair.bot.end_reason = "the host went quiet"  # As the bot's host watch says on a drop.
	var offer: CoopRejoin = CoopRejoin.after(pair.bot, 0.0)
	pair.bot.stop()
	pair.bot = null
	if offer == null or not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [true]):
		return null
	return offer


## The bot flies back on its offer; "" once it has ship 1, the host's state
## and two matching hashes, and the host marks it back.
static func _rejoin(pair: AcceptanceCoopRunPair, offer: CoopRejoin) -> String:
	pair.bot = offer.flight()
	var problem: String = pair.bot.fly(AcceptanceCoopRunPair._session(pair.bot), ShipInputSource.new())
	if problem != "":
		return "the flight back did not start: %s" % problem
	pair.bot.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	var back: NetClient = pair.bot.coop.client
	if not pair._until(func() -> bool: return back.rejoined_at >= 0 and back.hash_checks >= 2 \
			or not back.desyncs.is_empty() or back.error != ""):
		return "the rejoin never got the host's state: %s" % pair.bot.coop.problems()
	if not back.desyncs.is_empty() or back.error != "" or back.own_ship != offer.ship:
		return "after the rejoin: ship %d, %s" % [back.own_ship, pair.bot.coop.problems()]
	if not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [false]):
		return "the host still marks the pilot dropped after the rejoin"
	return ""
