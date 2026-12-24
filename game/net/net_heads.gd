class_name NetHeads
extends RefCounted

## Where each player is looking (#2305, MP-10): the newest head direction known
## for every ship. It rides beside the simulation, never in it (MP-2): heads go
## in their own small unreliable message a few times a second, a lost one is
## simply replaced by the next, and an older one arriving after a newer is
## ignored by its sequence. Nothing here is hashed or stepped.
##
## A direction is a unit vector in the ship's own frame (forward is -Z), so a
## view can turn the pilot's head inside the canopy without the ship's pose.
## The same message says whether the pilot holds the map up (#2306), which is
## only ever drawn, never simulated.
##
## A client's `NetHeads` also builds the head that rides with the input of every
## due tick (`outgoing`); the host's keeps each one and builds its copy for the
## others (`relay`). Both ends only send the bytes, unsequenced, so a lost head
## is never waited for.

## Sent every this many ticks: ten times a second at 60 Hz.
const INTERVAL_TICKS: int = 6
## A pilot whose newest head is this many ticks older than the agreed game is
## shown as dropped out (#2393): heads come ten times a second while a player
## is connected, so a second and a half of none means it is gone.
const SILENT_TICKS: int = 90
## Each axis is sent as a signed 16-bit fraction of this.
const SCALE: int = 32767

## Ship to its newest head direction.
var directions: Dictionary[int, Vector3] = {}
## Ship to whether its pilot held the map up in that newest head.
var maps: Dictionary[int, bool] = {}
## Ship to whether its pilot's headset was off in that newest head (#2394).
var aways: Dictionary[int, bool] = {}
## Messages taken, and those dropped as older than one already taken.
var taken: int = 0
var stale: int = 0
## Returns where this player looks, a `Vector3` in the ship's frame; unset sends none.
var source: Callable = Callable()
## Returns whether this player holds the map up, sent with the head (#2306).
var map_source: Callable = Callable()
## Returns whether this player's headset is off, sent with the head (#2394).
var away_source: Callable = Callable()
## Heads built for sending by `outgoing`.
var sent: int = 0

var _sequences: Dictionary[int, int] = {}


## Whether a head goes out with the input for `tick`.
static func due(tick: int) -> bool:
	return tick % INTERVAL_TICKS == 0


## Keeps `direction` for `ship` unless a newer one is already known. Returns
## whether it was kept.
func take(ship: int, sequence: int, direction: Vector3, map_held: bool = false, away: bool = false) -> bool:
	if _sequences.has(ship) and sequence <= _sequences[ship]:
		stale += 1
		return false
	_sequences[ship] = sequence
	directions[ship] = direction
	maps[ship] = map_held
	aways[ship] = away
	taken += 1
	return true


## This player's head for the input of `tick`, numbered by that tick so a late
## one is ignored; empty when none is due or there is no `source`. The host
## fills in the ship from the connection, so 0 is sent.
func outgoing(tick: int) -> PackedByteArray:
	if not source.is_valid() or not due(tick):
		return PackedByteArray()
	sent += 1
	var map_up: bool = map_source.is_valid() and map_source.call()
	var off: bool = away_source.is_valid() and away_source.call()
	return NetSessionMessages.encode_head(0, tick, source.call(), map_up, off)


## Keeps the head `message` that came from `ship` (named by its connection) and
## returns it encoded for the other players; empty when it is stale.
func relay(ship: int, message: Dictionary) -> PackedByteArray:
	if not take(ship, message["sequence"], message["direction"], message["map_held"], message["away"]):
		return PackedByteArray()
	return NetSessionMessages.encode_head(ship, message["sequence"], message["direction"],
			message["map_held"], message["away"])


## Expects heads from each of `ship_count` ships from the first tick on (#2957),
## so a player who is missing from a run's next level is shown as gone there too.
func expect_all(ship_count: int) -> void:
	for ship: int in ship_count:
		if not _sequences.has(ship):
			_sequences[ship] = -1


## The newest direction for `ship`, or straight ahead if none came yet.
func direction(ship: int) -> Vector3:
	return directions.get(ship, Vector3.FORWARD)


## Whether `ship`'s heads stopped coming by `tick` (#2393, MP-8): its player
## dropped out and has not rejoined. False for a ship that never sent one, so a
## player without a head source is never shown as gone, unless `expect_all`.
func silent(ship: int, tick: int) -> bool:
	return _sequences.has(ship) and tick - _sequences[ship] > SILENT_TICKS


## Whether `ship`'s pilot has the headset off; false if no head came yet.
func away(ship: int) -> bool:
	return aways.get(ship, false)


## Whether `ship`'s pilot holds the map up; false if no head came yet.
func map_held(ship: int) -> bool:
	return maps.get(ship, false)


static func quantize(direction: Vector3) -> Vector3i:
	var unit: Vector3 = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	return Vector3i(roundi(unit.x * SCALE), roundi(unit.y * SCALE), roundi(unit.z * SCALE))


static func unquantize(q: Vector3i) -> Vector3:
	return (Vector3(q) / float(SCALE)).normalized()
