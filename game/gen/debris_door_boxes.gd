class_name DebrisDoorBoxes
extends RefCounted

## The stateless box geometry of a failed blast door: which way a doorway runs,
## where its door sits, how big the slab is and how far a point is from it.
## Separate from `DebrisDoors` (#2151) so the door rules have room to grow
## without the file passing 300 lines as each theme brings its own doors
## (RUN-4, GEN-4); `DebrisDoors` extends it, so `DebrisDoors.centre_mm`,
## `DebrisDoors.through_axis` and `DebrisDoors._gap_squared` keep working for
## callers. Nothing here draws a random number (ARC-2).

## The slab's depth through the opening, millimetres (`doors.thickness`).
var thickness_mm: int = 500


## The axis a doorway box runs through: its shortest side, since it reaches
## `DOOR_DEPTH_MM` into each module (6 m in all) and every opening is wider.
static func through_axis(generator: MineGenerator, box: int) -> int:
	var extent: Vector3i = generator.max_mm[box] - generator.min_mm[box]
	var axis: int = 0
	for other: int in [1, 2]:
		if extent[other] < extent[axis]:
			axis = other
	return axis


## Where a door across doorway `box` is centred: on the plane the modules meet.
static func centre_mm(generator: MineGenerator, box: int) -> Vector3i:
	return (generator.min_mm[box] + generator.max_mm[box]) / 2


## A door's full size: the opening square across, `thickness_mm` through.
func size_mm(generator: MineGenerator, box: int) -> Vector3i:
	var extent: Vector3i = generator.max_mm[box] - generator.min_mm[box]
	extent[through_axis(generator, box)] = thickness_mm
	return extent


## Squared millimetres from `point` to the nearest point of the box around
## `centre` with half sizes `half`; 0 inside it.
static func _gap_squared(centre: Vector3i, half: Vector3i, point: Vector3i) -> int:
	var local: Vector3i = point - centre
	var outside: Vector3i = local - local.clamp(-half, half)
	return outside.x * outside.x + outside.y * outside.y + outside.z * outside.z


static func _squared(value: int) -> int:
	return value * value
