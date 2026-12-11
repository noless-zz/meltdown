class_name MineGeneratorBoxes
extends RefCounted

## The boxes a `MineGenerator` builds a level from, and the stateless box and
## connector geometry it places them with: doorways, overlap and turned
## connectors. Separate from `MineGenerator` (#2075) so the generator's choices
## have room to grow without the file passing 300 lines; `MineGenerator` extends
## it, so `MineGenerator.overlaps`, `MineGenerator.door_for`,
## `MineGenerator.placed_connector` and `MineGenerator.DOOR_DEPTH_MM` keep
## working for callers. Nothing here draws a random number (ARC-2).

## How far a doorway box reaches into each of the two modules it joins. Above
## `LevelDef.MIN_OVERLAP_M`, so the doorway counts as joined to both.
const DOOR_DEPTH_MM: int = 3000

## The level's boxes in metres, in placement order: each module's boxes, then
## its doorway.
var union: BoxUnion = BoxUnion.new()
## The same boxes' corners in millimetres, for exact checks.
var min_mm: Array[Vector3i] = []
var max_mm: Array[Vector3i] = []


## A module's connector `index`, turned by `turn` and moved by `offset_mm`.
static func placed_connector(module: ModuleDef, index: int, turn: int, offset_mm: Vector3i) -> ModuleConnector:
	var source: ModuleConnector = module.connectors[index]
	return ModuleConnector.new(
			ModuleTurns.apply(turn, source.position_mm) + offset_mm,
			ModuleTurns.axis_name(ModuleTurns.apply(turn, ModuleTurns.outward(source))),
			source.size_class)


## True if two boxes share some volume; boxes that only touch do not. Per
## axis, the smaller high must be above the larger low, written out as its
## four comparisons so no call is made (#919).
static func overlaps(a_min: Vector3i, a_max: Vector3i, b_min: Vector3i, b_max: Vector3i) -> bool:
	return a_max.x > a_min.x and a_max.x > b_min.x and b_max.x > a_min.x and b_max.x > b_min.x \
			and a_max.y > a_min.y and a_max.y > b_min.y and b_max.y > a_min.y and b_max.y > b_min.y \
			and a_max.z > a_min.z and a_max.z > b_min.z and b_max.z > a_min.z and b_max.z > b_min.z


## The doorway box for an opening: its square across the axis, `DOOR_DEPTH_MM`
## either side of the face along it.
static func door_for(connector: ModuleConnector) -> Array[Vector3i]:
	var half: int = connector.size_mm() / 2
	var low: Vector3i = connector.position_mm - Vector3i(half, half, half)
	var high: Vector3i = connector.position_mm + Vector3i(half, half, half)
	low[connector.axis()] = connector.position_mm[connector.axis()] - DOOR_DEPTH_MM
	high[connector.axis()] = connector.position_mm[connector.axis()] + DOOR_DEPTH_MM
	return [low, high]


## Appends a box to the level, in millimetres and in `union`.
func add_box(low: Vector3i, high: Vector3i) -> void:
	min_mm.append(low)
	max_mm.append(high)
	var scale: float = float(RobotSpawn.SCALE)
	union.boxes.append(BoxBounds.new(Vector3(low) / scale, Vector3(high) / scale))
