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

## Sent every this many ticks: ten times a second at 60 Hz.
const INTERVAL_TICKS: int = 6
## Each axis is sent as a signed 16-bit fraction of this.
const SCALE: int = 32767

## Ship to its newest head direction.
var directions: Dictionary[int, Vector3] = {}
## Ship to whether its pilot held the map up in that newest head.
var maps: Dictionary[int, bool] = {}
## Messages taken, and those dropped as older than one already taken.
var taken: int = 0
var stale: int = 0

var _sequences: Dictionary[int, int] = {}


## Whether a head goes out with the input for `tick`.
static func due(tick: int) -> bool:
	return tick % INTERVAL_TICKS == 0


## Keeps `direction` for `ship` unless a newer one is already known. Returns
## whether it was kept.
func take(ship: int, sequence: int, direction: Vector3, map_held: bool = false) -> bool:
	if _sequences.has(ship) and sequence <= _sequences[ship]:
		stale += 1
		return false
	_sequences[ship] = sequence
	directions[ship] = direction
	maps[ship] = map_held
	taken += 1
	return true


## The newest direction for `ship`, or straight ahead if none came yet.
func direction(ship: int) -> Vector3:
	return directions.get(ship, Vector3.FORWARD)


## Whether `ship`'s pilot holds the map up; false if no head came yet.
func map_held(ship: int) -> bool:
	return maps.get(ship, false)


static func quantize(direction: Vector3) -> Vector3i:
	var unit: Vector3 = direction.normalized() if direction.length_squared() > 0.0 else Vector3.FORWARD
	return Vector3i(roundi(unit.x * SCALE), roundi(unit.y * SCALE), roundi(unit.z * SCALE))


static func unquantize(q: Vector3i) -> Vector3:
	return (Vector3(q) / float(SCALE)).normalized()
