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
##
## A client's `NetHeads` also builds the head that rides with the input of every
## due tick (`outgoing`); the host's keeps each one and builds its copy for the
## others (`relay`). Both ends only send the bytes, unsequenced, so a lost head
## is never waited for.

## Sent every this many ticks: ten times a second at 60 Hz.
const INTERVAL_TICKS: int = 6
## Each axis is sent as a signed 16-bit fraction of this.
const SCALE: int = 32767

## Ship to its newest head direction.
var directions: Dictionary[int, Vector3] = {}
## Messages taken, and those dropped as older than one already taken.
var taken: int = 0
var stale: int = 0
## Returns where this player looks, a `Vector3` in the ship's frame; unset sends none.
var source: Callable = Callable()
## Heads built for sending by `outgoing`.
var sent: int = 0

var _sequences: Dictionary[int, int] = {}


## Whether a head goes out with the input for `tick`.
static func due(tick: int) -> bool:
	return tick % INTERVAL_TICKS == 0


## Keeps `direction` for `ship` unless a newer one is already known. Returns
## whether it was kept.
func take(ship: int, sequence: int, direction: Vector3) -> bool:
	if _sequences.has(ship) and sequence <= _sequences[ship]:
		stale += 1
		return false
	_sequences[ship] = sequence
	directions[ship] = direction
	taken += 1
	return true


## This player's head for the input of `tick`, numbered by that tick so a late
## one is ignored; empty when none is due or there is no `source`. The host
## fills in the ship from the connection, so 0 is sent.
func outgoing(tick: int) -> PackedByteArray:
	if not source.is_valid() or not due(tick):
		return PackedByteArray()
	sent += 1
	return NetSessionMessages.encode_head(0, tick, source.call())


## Keeps the head `message` that came from `ship` (named by its connection) and
## returns it encoded for the other players; empty when it is stale.
func relay(ship: int, message: Dictionary) -> PackedByteArray:
	if not take(ship, message["sequence"], message["direction"]):
		return PackedByteArray()
	return NetSessionMessages.encode_head(ship, message["sequence"], message["direction"])


## The newest direction for `ship`, or straight ahead if none came yet.
func direction(ship: int) -> Vector3:
	return directions.get(ship, Vector3.FORWARD)


static func quantize(direction: Vector3) -> Vector3i:
	var unit: Vector3 = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	return Vector3i(roundi(unit.x * SCALE), roundi(unit.y * SCALE), roundi(unit.z * SCALE))


static func unquantize(q: Vector3i) -> Vector3:
	return (Vector3(q) / float(SCALE)).normalized()
