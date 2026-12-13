class_name CoopStart
extends RefCounted

## A one-ship level's replay header widened to every player's ship (MP-1,
## #2292). The host and each client build their sim from the same header, so
## they start from the same state (MP-2, ARC-2).
##
## Ship 0 keeps the level's start pose. The others start beside it, facing the
## same way, `SPACING` metres apart to its right and left in turn, so no two
## ships overlap and every one starts in the start room.

## Metres between neighbouring ships at the start.
const SPACING: float = 2.5


## A copy of `header`, which must have one ship and no ticks, for `players`
## ships; null when it cannot be.
static func header(source: Replay, players: int) -> Replay:
	if source == null or source.ship_count != 1 or not source.frames.is_empty() or players < 1:
		return null
	# Through the text, so every header line is copied and nothing is shared.
	var copy: Replay = Replay.from_text(source.to_text())
	if copy == null or copy.error != "":
		return null
	copy.ship_count = players
	var start: Vector3 = ReplayStartLine.position(source, 0)
	var facing: Basis = ReplayStartLine.orientation(source, 0)
	for ship: int in range(1, players):
		copy.set_start_pose(ship, start + facing.x * offset(ship), -facing.z)
	return copy


## How far to the right ship `ship` starts from ship 0: 0, +1, -1, +2, ... times `SPACING`.
static func offset(ship: int) -> float:
	var side: float = 1.0 if ship % 2 == 1 else -1.0
	return side * SPACING * float((ship + 1) / 2)
