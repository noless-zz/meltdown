class_name CoopStart
extends RefCounted

## A one-ship level's replay header widened to every player's ship (MP-1,
## #2292). The host and each client build their sim from the same header, so
## they start from the same state (MP-2, ARC-2).
##
## Ship 0 keeps the level's start pose. The others start around it, facing the
## same way: one to its right, one to its left and one above it, `SPACING`
## metres away. All four in one row put the fourth ship's middle on the wall of
## a 10 m wide start room (#3027).

## Metres from ship 0 to each other ship at the start. Ships are 1 m in radius,
## so neighbours have half a metre of air between their hulls.
const SPACING: float = 2.5
## Where each ship starts, in `SPACING` steps to ship 0's right and up.
const PLACES: Array[Vector2i] = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i(0, 1)]


## A copy of `header`, which must have one ship and no ticks, for `players`
## ships; null when it cannot be, also for more ships than there are `PLACES`.
static func header(source: Replay, players: int) -> Replay:
	if source == null or source.ship_count != 1 or not source.frames.is_empty() or players < 1 \
			or players > PLACES.size():
		return null
	# Through the text, so every header line is copied and nothing is shared.
	var copy: Replay = Replay.from_text(source.to_text())
	if copy == null or copy.error != "":
		return null
	copy.ship_count = players
	var start: Vector3 = ReplayStartLine.position(source, 0)
	var facing: Basis = ReplayStartLine.orientation(source, 0)
	for ship: int in range(1, players):
		copy.set_start_pose(ship, start + facing * offset(ship), -facing.z)
	return copy


## Where ship `ship` starts from ship 0 in metres, as ship 0 sees it: x to its
## right, y up.
static func offset(ship: int) -> Vector3:
	return Vector3(PLACES[ship].x, PLACES[ship].y, 0.0) * SPACING
