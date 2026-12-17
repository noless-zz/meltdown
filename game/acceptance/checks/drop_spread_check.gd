extends RefCounted

## The `drop_spread` check (#2563, CRF-1, SLV-1, DEV-6, decision record 0005),
## lane-b's file under `acceptance/checks/`. In `suites/m4.json` it follows a
## flight in which the bot destroys a robot whose drop is several heaps and
## then flies through every heap:
##
##     {"id": "drop_spread", "replay": "res://acceptance/replays/drop_spread.replay",
##      "checks": ["final_hash", "no_script_errors", "drop_spread", "ship_alive"], ...}
##
## The final state holds no heap, so like `wall_bounced` this flies the step's
## replay again tick by tick. It notes where each heap settles, and passes when
## a drop of at least `MIN_HEAPS` heaps settled with every heap `min_gap_m`
## from the others of its drop and from the robot's spot, within `spread_m` of
## the spot, and every heap that dropped was taken by the end. It changes
## nothing, so the simulation never notices (the step's `final_hash`).

const CHECK: String = "drop_spread"
## Fewest heaps one drop must have for the flight to show a spread.
const MIN_HEAPS: int = 3
## Slack for float sums in the distances, metres.
const SLACK: float = 0.001


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func _judge(step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	if not runner.flown():
		return [AcceptanceReport.RESULT_FAIL, "no replay was flown"]
	return judge(Replay.load_file(step.replay_path), measurements)


## [result, why] for `replay` flown again, adding its measurements.
static func judge(replay: Replay, measurements: Dictionary) -> Array:
	if replay.error != "":
		return [AcceptanceReport.RESULT_FAIL, "the replay could not be read: %s" % replay.error]
	# `Replay.run` with no frames is the sim set up from the header, before its
	# first tick; the frames are put back at once and stepped here.
	var frames: Array[Array] = replay.frames
	replay.frames = []
	var sim: Sim = replay.run()
	replay.frames = frames
	if sim == null:
		return [AcceptanceReport.RESULT_FAIL, "the replay could not start: %s" % replay.run_error]
	if sim.component_rules == null or not sim.component_rules.spreads():
		return [AcceptanceReport.RESULT_FAIL, "the replay's drops do not spread"]
	var spread: DropSpread = sim.component_rules.spread
	# Each heap seen, to the spot it dropped on and, once it rests, its place.
	var spots: Dictionary[ComponentItem, Vector3] = {}
	var settled: Dictionary[ComponentItem, Vector3] = {}
	var taken: int = 0
	for frame: Array in frames:
		var inputs: Array[ShipInput] = []
		inputs.assign(frame)
		sim.step(inputs)
		for event: SimEvent in sim.last_events:
			if event.kind == SimEvent.Kind.COMPONENT_COLLECTED:
				taken += 1
		for item: ComponentItem in sim.components:
			if not spots.has(item):
				spots[item] = item.spread_from if item.spread_ticks > 0 else item.position
			if item.spread_ticks == 0 and not settled.has(item):
				settled[item] = item.position
	var drops: Dictionary[Vector3, Array] = {}
	for item: ComponentItem in settled:
		if not drops.has(spots[item]):
			drops[spots[item]] = []
		drops[spots[item]].append(settled[item])
	var largest: int = 0
	var smallest_gap: float = INF
	for spot: Vector3 in drops:
		var places: Array = drops[spot]
		largest = maxi(largest, places.size())
		for index: int in places.size():
			var place: Vector3 = places[index]
			var out: float = place.distance_to(spot)
			smallest_gap = minf(smallest_gap, out)
			if out > spread.spread_m + SLACK:
				return [AcceptanceReport.RESULT_FAIL, "a heap settled %.2f m from its spot, beyond %.2f m" % [
					out, spread.spread_m]]
			for other: int in index:
				smallest_gap = minf(smallest_gap, place.distance_to(places[other]))
	measurements["drops"] = drops.size()
	measurements["heaps"] = spots.size()
	measurements["largest_drop"] = largest
	measurements["smallest_gap"] = smallest_gap if smallest_gap < INF else 0.0
	measurements["taken"] = taken
	if largest < MIN_HEAPS:
		return [AcceptanceReport.RESULT_FAIL, "no drop of %d or more heaps settled; the largest had %d" % [
			MIN_HEAPS, largest]]
	if smallest_gap < spread.min_gap_m - SLACK:
		return [AcceptanceReport.RESULT_FAIL, "two heaps, or a heap and its spot, only %.2f m apart; want %.2f m" % [
			smallest_gap, spread.min_gap_m]]
	if not sim.components.is_empty() or taken != spots.size():
		return [AcceptanceReport.RESULT_FAIL, "%d of %d heaps taken, %d left" % [taken, spots.size(),
			sim.components.size()]]
	return [AcceptanceReport.RESULT_PASS, "%d drops, the largest %d heaps, at least %.2f m apart; all %d taken" % [
		drops.size(), largest, smallest_gap, taken]]
