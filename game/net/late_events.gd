class_name LateEvents
extends RefCounted

## What happened to the player's own ship in the agreed co-op game and was never
## shown (#2961, MP-6). The view hears and feels what the ship flown ahead
## guesses (`ClientPrediction`), so a kill or a hit that only the host's answer
## holds would pass in silence. This hands each such event to the view once,
## with the next tick flown after it is agreed.
##
## An agreed event counts as shown when the guess had one of its kind within
## `match_seconds` of it, before or after. Each shown event answers for one
## agreed event, so a kind is shown as often as it is agreed, or more often
## where a guess was wrong: that has been seen and cannot be taken back. A guess that
## only moved by some ticks when it was put right is not shown a second time (#3104).
##
## It only reads the two sims (MP-2), and counts in ticks, not by a clock (ARC-1).

const FILE: String = "res://data/coop/late_events.json"
const KEY: String = "match_seconds"
## Used when the file is rejected, so a bad file never stops a game.
const DEFAULT_SECONDS: float = 0.5
const MOST_SECONDS: float = 2.0
## The kinds made up for. Not wall hits and bumps: a late thud is worse than none.
const KINDS: Array[SimEvent.Kind] = [SimEvent.Kind.SHIP_HIT, SimEvent.Kind.SHIP_DESTROYED,
	SimEvent.Kind.ROBOT_DESTROYED, SimEvent.Kind.SALVAGE_COLLECTED,
	SimEvent.Kind.COMPONENT_COLLECTED, SimEvent.Kind.MINER_RESCUED,
	SimEvent.Kind.REACTOR_DESTROYED]

## How far apart, in ticks, a shown and an agreed event may be and still be one.
var window_ticks: int = 0

## Events shown that no agreed event has been matched with yet, and their ticks.
var _shown: Array[SimEvent] = []
var _shown_ticks: Array[int] = []
## Agreed events never shown, for the next tick flown.
var _late: Array[SimEvent] = []


func _init(file: String = FILE) -> void:
	var seconds: float = parse(FileAccess.get_file_as_string(file))
	if seconds < 0.0:
		push_warning("%s needs exactly %s, above 0 and at most %s; using %s" % [
				file, KEY, MOST_SECONDS, DEFAULT_SECONDS])
		seconds = DEFAULT_SECONDS
	window_ticks = roundi(seconds / ShipState.TICK_DT)


## Follows the agreed ticks of `client`, after whoever does so already
## (`NetOthers`). The client keeps what this returns alive: a co-op game goes on
## between two levels without its session, and the others must still be followed.
static func follow(client: NetClient) -> LateEvents:
	var late: LateEvents = LateEvents.new()
	var followed_by: Callable = client.agreed_tick
	client.agreed_tick = func(stepped: NetClient) -> void:
		if followed_by.is_valid():
			followed_by.call(stepped)
		late.agree(stepped.sim.last_events, stepped.own_ship, stepped.sim.tick)
	return late


## The seconds in `text`, or -1 when they are missing, out of range or not alone.
static func parse(text: String) -> float:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return -1.0
	var data: Dictionary = json.data
	var value: Variant = data.get(KEY)
	if data.size() != 1 or typeof(value) != TYPE_FLOAT:
		return -1.0
	var seconds: float = value
	return seconds if seconds > 0.0 and seconds <= MOST_SECONDS else -1.0


## What the view is shown for a tick flown ahead: the late events, then
## `guessed`, the events of that tick, which ended at `tick`. `expected` is all the
## guess now holds of the own ship in the window up to it, `guessed` too.
func shown_with(guessed: Array[SimEvent], own_ship: int, tick: int, expected: Array[SimEvent]) -> Array[SimEvent]:
	var events: Array[SimEvent] = _late
	_late = []
	for event: SimEvent in guessed:
		if _is_own(event, own_ship):
			if _shown_already(event, tick, expected):
				continue
			_shown.append(event)
			_shown_ticks.append(tick)
		events.append(event)
	return events


## Takes the events of the agreed tick that ended at `tick`: each is matched
## with one already shown, or kept for `shown_with`.
func agree(agreed: Array[SimEvent], own_ship: int, tick: int) -> void:
	var hit_from: Vector3 = Vector3.ZERO
	for event: SimEvent in agreed:
		if event.kind == SimEvent.Kind.ROBOT_HIT and event.ship == own_ship:
			hit_from = event.vector
		if not _is_own(event, own_ship):
			continue
		var match_index: int = _nearest_shown(event, tick)
		if match_index >= 0:
			_forget(match_index)
		elif event.kind == SimEvent.Kind.ROBOT_DESTROYED:
			# A kill says nothing of where: it is heard where its ROBOT_HIT was, and that
			# one is not handed on. So it takes the shot's direction, or it would sound
			# inside the own ship.
			_late.append(SimEvent.new(event.kind, event.ship, event.magnitude, hit_from))
		else:
			_late.append(event)
	for index: int in range(_shown.size() - 1, -1, -1):
		if _shown_ticks[index] < tick - window_ticks:
			_forget(index)


## Whether as many of the kind of `event` were shown in the window up to `tick` as
## the guess now holds there. Then one shown before was taken back when the guess was
## put right, and `event` is most likely that one, a few ticks on (#3104).
func _shown_already(event: SimEvent, tick: int, expected: Array[SimEvent]) -> bool:
	var left: int = 0
	for other: SimEvent in expected:
		left += int(_alike(other, event))
	for index: int in _shown.size():
		if _shown_ticks[index] >= tick - window_ticks:
			left -= int(_alike(_shown[index], event))
	return left <= 0


static func _alike(one: SimEvent, other: SimEvent) -> bool:
	return one.kind == other.kind and one.component == other.component


static func _is_own(event: SimEvent, own_ship: int) -> bool:
	return event.ship == own_ship and KINDS.has(event.kind)


## The shown event of the same kind nearest in time to `event`, agreed at
## `tick`, or -1 when none is within the window. The earlier one wins a tie.
func _nearest_shown(event: SimEvent, tick: int) -> int:
	var best: int = -1
	var best_apart: int = window_ticks + 1
	for index: int in _shown.size():
		var apart: int = absi(_shown_ticks[index] - tick)
		if apart < best_apart and _alike(_shown[index], event):
			best = index
			best_apart = apart
	return best


func _forget(index: int) -> void:
	_shown.remove_at(index)
	_shown_ticks.remove_at(index)
