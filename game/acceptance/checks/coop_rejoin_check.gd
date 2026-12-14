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
const ROOM_CHECK: GDScript = preload("res://acceptance/checks/hub_room_check.gd")
const SHIP_CHECK: GDScript = preload("res://acceptance/checks/fitting_ship_check.gd")


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	var level_start: LevelStart = runner.main.get("level_start") as LevelStart
	var hub: HubWiring = runner.main.get("hub") as HubWiring
	if level_start == null or hub == null or level_start.run == null or not level_start.run.active():
		return [AcceptanceReport.RESULT_FAIL, "the scene flies no run"]
	var pair: AcceptanceCoopRunPair = AcceptanceCoopRunPair.new()
	var problem: String = pair.start(step.run_seed)
	var offer: CoopRejoin = null
	if problem == "":
		offer = _drop(pair)
		problem = "the dropped bot was offered no Rejoin" if offer == null else ""
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, problem]
	if problem == "":
		STATION_CHECK._remove_scratch()
		level_start.run.store = ProfileStore.new(STATION_CHECK.PROFILE_FILE)
		level_start.run.ship.fittings = FittingStore.new(STATION_CHECK.FITTING_FILE)
		verdict = _look(runner, step.id, hub, level_start.run, offer, measurements)
		if verdict[0] == AcceptanceReport.RESULT_PASS:
			verdict = _rejoin(pair, offer)
		var written: bool = FileAccess.file_exists(STATION_CHECK.PROFILE_FILE) \
			or FileAccess.file_exists(STATION_CHECK.FITTING_FILE)
		STATION_CHECK._remove_scratch()
		if verdict[0] == AcceptanceReport.RESULT_PASS and written:
			verdict = [AcceptanceReport.RESULT_FAIL, "the Co-op station wrote the profile or the fitting"]
	pair.stop()
	return verdict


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


static func _look(runner: AcceptanceRunner, step_id: String, hub: HubWiring, run: RunWiring,
		offer: CoopRejoin, measurements: Dictionary) -> Array:
	if not hub.open_for(run):
		return [AcceptanceReport.RESULT_FAIL, "the hub did not open"]
	var verdict: Array = [AcceptanceReport.RESULT_FAIL, ROOM_CHECK.wait_for_arrival(runner.main, hub)]
	if verdict[1] == "":
		hub.coop.show_ended("the host went quiet")
		hub.coop.offer_rejoin(offer)
		verdict = _station(runner, step_id, hub, measurements)
	hub.coop.offer_rejoin(null)
	if hub.is_open():
		hub.close()
	return verdict


static func _station(runner: AcceptanceRunner, step_id: String, hub: HubWiring, measurements: Dictionary) -> Array:
	if hub.stations == null:
		return [AcceptanceReport.RESULT_FAIL, "the hub opened on the flat panel, not the stations"]
	if not AcceptanceBaseWalk.choose_station(runner.main, hub, STATION_CHECK.STATION):
		return [AcceptanceReport.RESULT_FAIL, "the stick and A did not take the Co-op station into use"]
	hub.stations.advance(HubStations.SETTLE_SECONDS)
	var shown: Array[String] = hub.stations.texts()
	measurements["rejoin_screen"] = shown
	measurements["screenshot_rejoin"] = SHIP_CHECK._screenshot(runner, step_id, "coop_rejoin")
	var first: Dictionary = {}
	for row: Dictionary in hub.coop.rows():
		if row["enabled"]:
			first = row
			break
	if first.get("action", "") != CoopStationRows.REJOIN or not str(first["text"]).contains("left"):
		return [AcceptanceReport.RESULT_FAIL, "the first row to select is %s" % first]
	if not STATION_CHECK._shows(shown, str(first["text"])):
		return [AcceptanceReport.RESULT_FAIL, "the station shows %s, not %s" % [shown, first["text"]]]
	return [AcceptanceReport.RESULT_PASS, ""]


## The bot flies back on its offer; PASS once it has ship 1, the host's state
## and two matching hashes, and the host marks it back.
static func _rejoin(pair: AcceptanceCoopRunPair, offer: CoopRejoin) -> Array:
	pair.bot = offer.flight()
	var problem: String = pair.bot.fly(AcceptanceCoopRunPair._session(pair.bot), ShipInputSource.new())
	if problem != "":
		return [AcceptanceReport.RESULT_FAIL, "the flight back did not start: %s" % problem]
	pair.bot.coop.client.heads.source = func() -> Vector3: return Vector3.FORWARD
	var back: NetClient = pair.bot.coop.client
	if not pair._until(func() -> bool: return back.rejoined_at >= 0 and back.hash_checks >= 2 \
			or not back.desyncs.is_empty() or back.error != ""):
		return [AcceptanceReport.RESULT_FAIL, "the rejoin never got the host's state: %s" % pair.bot.coop.problems()]
	if not back.desyncs.is_empty() or back.error != "" or back.own_ship != offer.ship:
		return [AcceptanceReport.RESULT_FAIL, "after the rejoin: ship %d, %s" % [back.own_ship, pair.bot.coop.problems()]]
	if not pair._until(func() -> bool: return pair.host.coop.others.dropped() == [false]):
		return [AcceptanceReport.RESULT_FAIL, "the host still marks the pilot dropped after the rejoin"]
	return [AcceptanceReport.RESULT_PASS, "the dropped bot was offered Rejoin and took ship %d back" % back.own_ship]
