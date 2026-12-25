class_name CoopRejoinWay
extends RefCounted

## The way back for a dropped player who may have been left behind (#2963,
## MP-8, MP-4, RUN-1). The team flies on without a dropped player (#2957), to a
## new game on a new port for every level, so the offer's own port and level
## may be gone. Pressing Rejoin asks the run's door on the host's lobby port
## (`CoopRunAsk`); a player who came in by room code asks through a new seat in
## the same room (`CoopRelay`), whose first phase reaches that port as it once
## reached the lobby, and whose next carries the game.
##
## On the door's answer: the same level as the drop flies back as before
## (`CoopRejoin.flight`); a later one brings the player's run up to the team's
## (`CoopRunCatchUp`) and joins that level's game in their own ship, as a
## player who was slow to follow does (`HostedCoop.take_ship`). Otherwise
## `problem` says why the offer can no longer work, in words read at a glance.
## Runs only when polled; it sits beside `main.gd` with `CoopRejoin`.

const ROOM_CLOSED: String = "the team's room has closed"
const OUT_OF_STEP: String = "your run no longer matches the team's"

var offer: CoopRejoin = null
## The flight back once the door has answered; null before or on a problem.
var flight: CoopFlight = null
## Why there is no way back; "" while asking or once `flight` is set.
var problem: String = ""

var _ask: CoopRunAsk = CoopRunAsk.new()
## A room-code rejoin's new seat; handed to `flight`.
var _relay: CoopRelay = null


## Whether `offer` asks the run's door first: it knows where the door is.
static func asks(p_offer: CoopRejoin) -> bool:
	return p_offer != null and (p_offer.lobby_port > 0 or p_offer.room_code != "")


func _init(p_offer: CoopRejoin) -> void:
	offer = p_offer


## Asks the door; `problem` is set at once when the question cannot go.
func start() -> void:
	var address: String = offer.address
	var port: int = offer.lobby_port
	if offer.room_code != "":
		_relay = CoopRelay.joining(offer.server_address, offer.server_port, offer.room_code)
		if _relay.problem() != "":
			_fail(ROOM_CLOSED, _relay.problem())
			return
		address = CoopStation.LOCAL_ADDRESS
		port = _relay.local_port()
	var why: String = _ask.start(address, port, offer.ship, offer.token)
	if why != "":
		_fail(CoopRunAsk.CLOSED, why)


## Moves the question on at the station's clock `now`; true once `flight` or
## `problem` is set.
func poll(now: float) -> bool:
	if flight != null or problem != "":
		return true
	if _relay != null:
		_relay.poll()
		if _relay.problem() != "":
			_fail(ROOM_CLOSED, _relay.problem())
			return true
	_ask.poll(now)
	if _ask.problem != "":
		_fail(_ask.problem, "")
		return true
	if not _ask.done():
		return false
	# Leaves the door at once: waiting for a graceful close could take the ask's
	# whole fallback time. A code rejoin's seat moves on to the game once its
	# bridge has seen the door's connection go.
	_ask.stop()
	if _relay != null and _relay.join.has_local():
		return false
	flight = _flight(_ask.answer)
	return true


func stop() -> void:
	_ask.stop()
	if _relay != null:
		_relay.stop()
		_relay = null


func _flight(answer: Dictionary) -> CoopFlight:
	var level: int = answer["level_index"]
	var back: CoopFlight = null
	if level == offer.level_index:
		back = offer.flight()  # The team still flies the level of the drop (#2393).
	else:
		var why: String = CoopRunCatchUp.take(offer.run, answer)
		if why != "":
			_fail(OUT_OF_STEP, why)
			return null
		var launch: CoopLaunch = CoopLaunch.new(offer.launch.run_seed, answer["level_seed"], offer.launch.ships,
			offer.launch.levels)
		launch.game_port = answer["port"]
		back = CoopFlight.joining(launch, offer.address, offer.muted)
		back.coop_run = offer.run
		back.level_index = level
		back.kept_ship = offer.ship  # Their own ship, as a player slow to follow takes it (#2957).
		back.kept_token = offer.token
		back.lobby_port = offer.lobby_port
	if _relay != null:
		back.launched = _through_seat(back.launched)
		back.address = CoopStation.LOCAL_ADDRESS
		back.relay = _relay
		_relay = null
	print("%s rejoining on level index %d (seed %d), the drop was on %d" % [CoopFlight.LOG_PREFIX, level,
		answer["level_seed"], offer.level_index])
	return back


## `launch` joined through the new seat: its game is reached at the seat's local port.
func _through_seat(launch: CoopLaunch) -> CoopLaunch:
	var copy: CoopLaunch = CoopLaunch.new(launch.run_seed, launch.level_seed, launch.ships, launch.levels)
	copy.game_port = _relay.local_port()
	return copy


func _fail(reason: String, detail: String) -> void:
	problem = reason
	print("%s Rejoin is gone: %s%s" % [CoopFlight.LOG_PREFIX, reason, " (%s)" % detail if detail != "" else ""])
	stop()
