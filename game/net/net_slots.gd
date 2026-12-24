class_name NetSlots
extends RefCounted

## The host's record of each ship's player (#2303, MP-8): the token a client
## must show to take its ship back after a drop, which ships are waiting for
## their player, and which were lost because the player did not come back in
## time. Time is the host's tick, so the hold runs while the others play and
## stops with the game. No nodes or clock (ARC-1); the tokens are the one
## random thing, they never reach the simulation, and nothing is replayed
## from them.

## Five minutes at 60 Hz.
const REJOIN_TICKS: int = 5 * 60 * 60

## How long a dropped player's ship is kept for them, in ticks.
var hold_ticks: int = REJOIN_TICKS
## Ships lost because their player did not rejoin in time, in the order lost.
var lost: Array[int] = []

var _tokens: Array[int] = []
## Ship to the tick its player dropped, while waiting.
var _dropped: Dictionary[int, int] = {}


func _init(ship_count: int) -> void:
	# A secret, not game randomness: anyone who could guess a token could take
	# a dropped player's ship, so it comes from the system's secure source.
	var crypto: Crypto = Crypto.new()
	for ship: int in ship_count:
		_tokens.append(crypto.generate_random_bytes(4).decode_u32(0))


## Keeps the tokens of the level before in the next one (#2957), so each player
## proves with the token they hold which ship they flew.
func keep_tokens(before: NetSlots) -> void:
	_tokens = before._tokens.duplicate()


func token(ship: int) -> int:
	return _tokens[ship]


## The player of `ship` dropped at `tick`.
func drop(ship: int, tick: int) -> void:
	if not lost.has(ship):
		_dropped[ship] = tick


## True while the ship flies without its player: dropped and waiting, or lost.
func is_empty(ship: int) -> bool:
	return _dropped.has(ship) or lost.has(ship)


## Ships whose hold has run out by `tick`, each returned once; they are lost
## from then on.
func expire(tick: int) -> Array[int]:
	var expired: Array[int] = []
	for ship: int in _dropped.keys():
		if tick - _dropped[ship] >= hold_ticks:
			_dropped.erase(ship)
			lost.append(ship)
			expired.append(ship)
	return expired


## Ships without a player still flying in `sim` when no player who is there is:
## they would hold up the level's end for a team that is done (#2957, COOP-4).
## Empty while anyone who is there still flies.
func holding_up(sim: Sim) -> Array[int]:
	var idle: Array[int] = []
	for ship: int in sim.ships.size():
		if sim.ships[ship].is_destroyed() or sim.ships[ship].escaped:
			continue
		if not is_empty(ship):
			return []
		idle.append(ship)
	return idle


## "" if the player of `ship` may take it back with `given`; otherwise why not.
func check_rejoin(ship: int, given: int) -> String:
	if ship < 0 or ship >= _tokens.size():
		return "there is no ship %d" % ship
	if given != _tokens[ship]:
		return "the token for ship %d is wrong" % ship
	if lost.has(ship):
		return "ship %d was lost: its player did not come back within %d ticks" % [ship, hold_ticks]
	if not _dropped.has(ship):
		return "ship %d still has its player" % ship
	return ""


func rejoin(ship: int) -> void:
	_dropped.erase(ship)


## A ship whose player did not come back in time is lost: its hull goes to
## zero between ticks, through the one way damage reaches a ship. Host and
## clients call it at the same tick, so their hashes stay equal.
static func lose_ship(sim: Sim, ship: int) -> void:
	var state: ShipState = sim.ships[ship]
	state.apply_damage(state.shield + state.hull)
