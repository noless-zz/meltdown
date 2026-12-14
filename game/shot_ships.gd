class_name ShotShips
extends RefCounted

## Every ship's pose and state for this frame, by ship number, as the bolt view
## reads them (#2402, CMB-1, MP-10). `ProjectileView` finds the muzzles and the
## weapon of a bolt by the number of the ship that fired it. Handing it only
## the local ship, as entry 0, served solo, where the local ship is ship 0; in
## co-op the local player is often another number, so its bolts found no pose
## and flew out of the pilot's eye, and ship 0's bolts took the local muzzles.
##
## The local ship sits at its own number, blended as the camera is; the others
## at theirs, blended as their ships are drawn (`NetOthers` in co-op,
## `OtherShips` in a solo game with more ships). A number that no copy fills
## yet, before a co-op game's first agreed tick, holds the local ship, so the
## arrays have no holes. Read only: nothing here writes simulation state (MP-2).

var poses: Array[Transform3D] = []
var ships: Array[ShipState] = []


## The ships of `session` at its current interpolation fraction. `own_pose` is
## the local ship's pose as the frame already blended it.
static func of(session: LocalSession, own_pose: Transform3D) -> ShotShips:
	var numbers: Array[int] = []
	if session.hosted != null:
		numbers = session.hosted.others.ships.duplicate()
	else:
		for index: int in session.current_others().size():
			numbers.append(index + 1)  # OtherShips flies ships 1 and up.
	return build(session.own_ship, own_pose, session.current_ship(), numbers,
		session.previous_others(), session.current_others(), session.interpolation_fraction)


## The arrays from the parts `of` reads, so a test can hand them in.
static func build(own: int, own_pose: Transform3D, own_ship: ShipState, numbers: Array[int],
		previous: Array[ShipState], current: Array[ShipState], fraction: float) -> ShotShips:
	var result: ShotShips = ShotShips.new()
	var size: int = own + 1
	for number: int in numbers:
		size = maxi(size, number + 1)
	result.poses.resize(size)
	result.ships.resize(size)
	result.poses.fill(own_pose)
	result.ships.fill(own_ship)
	for entry: int in mini(numbers.size(), mini(previous.size(), current.size())):
		var number: int = numbers[entry]
		if number == own or number < 0:
			continue
		result.poses[number] = ComfortWiring.interpolated_pose(previous[entry], current[entry], fraction)
		result.ships[number] = current[entry]
	return result
