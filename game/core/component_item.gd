class_name ComponentItem
extends RefCounted

## A heap of one component kind left where a robot was destroyed (CRF-1),
## until a ship flies through it (`ComponentPickup`). Plain data owned by
## `Sim`, like a salvage part, so the server simulates it and the view can draw
## it from the same state (MP-2). A heap may burst a little way out of the
## robot's spot when dropped (`DropSpread`, #2563) and then stays put:
## `velocity` is kept so a later pull, like the salvage one, changes no file
## format.

## Component kind id: a file in `ComponentList.COMPONENTS_DIR`.
var kind_id: String = ""
## How many of the kind the heap holds, 1..`ComponentDrop.COUNT_MAX`.
var count: int = 1
var position: Vector3 = Vector3.ZERO
## Metres per second; zero for every item dropped so far.
var velocity: Vector3 = Vector3.ZERO
## While a heap spreads out of its robot's spot (`DropSpread`): where it
## started, where it settles, the ticks the move takes and the ticks gone.
## `spread_ticks` 0 means it is at rest; hashed only while it is not.
var spread_from: Vector3 = Vector3.ZERO
var spread_to: Vector3 = Vector3.ZERO
var spread_ticks: int = 0
var spread_tick: int = 0


func _init(p_kind_id: String = "", p_count: int = 1, p_position: Vector3 = Vector3.ZERO,
		p_velocity: Vector3 = Vector3.ZERO) -> void:
	kind_id = p_kind_id
	count = p_count
	position = p_position
	velocity = p_velocity


## Tagged fields, so a value moving from one field to another changes the hash.
## The spread joins only while a heap moves, so every earlier replay keeps its hash.
func state_hash() -> int:
	var parts: Array = ["kind", kind_id, "count", count, "position", position, "velocity", velocity]
	if spread_ticks > 0:
		parts.append_array(["spread", spread_from, spread_to, spread_ticks, spread_tick])
	return hash(parts)
