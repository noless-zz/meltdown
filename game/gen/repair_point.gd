class_name RepairPoint
extends RefCounted

## Where a co-op level's repair point goes (COOP-3, GEN-1, #2301): the level's
## start. A towed escape pod brought there restores its pilot's ship
## (`EscapePods`). The start is where every co-op ship begins and where the
## exit iris opens, so it is reachable from anywhere a ship can fly on a level
## the validators passed, and it is held by the walls with
## `LevelDef.CLEARANCE_M` to spare. A one-ship level places none.


## The repair point of `level` for `ships` players, or `Vector3.INF` for none.
static func of(level: LevelDef, ships: int) -> Vector3:
	if ships < 2 or level == null or level.error != "":
		return Vector3.INF
	return level.start_position()


## "" when `point` is a repair point a ship of `ship_radius` can use on `level`,
## or why not: it is held by the walls with the ship clear of them.
static func check(level: LevelDef, point: Vector3, ship_radius: float) -> String:
	if point == Vector3.INF:
		return "the level has no repair point"
	if not level.union.holds(point, ship_radius):
		return "the repair point at %s is not inside the level with a ship's radius clear" % point
	return ""
