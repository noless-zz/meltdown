class_name EscapePod
extends RefCounted

## One pod a destroyed co-op ship left behind (COOP-3). It holds that ship's
## pilot until a teammate tows it to a repair point. See `EscapePods`.

## Index of the destroyed ship whose pod this is.
var owner: int = -1
var position: Vector3 = Vector3.ZERO
## Index of the ship towing it, or -1 while it floats where it was left.
var towed_by: int = -1


func _init(p_owner: int = -1, p_position: Vector3 = Vector3.ZERO) -> void:
	owner = p_owner
	position = p_position


func state_hash() -> int:
	return hash([owner, position, towed_by])
