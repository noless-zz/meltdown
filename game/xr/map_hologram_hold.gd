class_name MapHologramHold
extends Node3D

## Where the map hologram is held and which way it faces: in the hand that clicks
## `show_map` (MAP-1, #314), mounted in the cockpit (#1321), and turned against the
## ship while it follows it. `MapHologram` extends this; the holding sits apart so
## the map's drawing, markers and effects can grow without pushing the file past
## the line (#2077). It only moves this node, never simulation or comfort state (ARC-3).

## The map's centre from the controller: above and ahead, clear of the hand, gone when it drops.
const HAND_OFFSET: Vector3 = Vector3(0.0, 0.12, -0.08)

## The ship's orientation last handed to `set_ship_orientation` (a copy).
var _ship_turn: Basis = Basis.IDENTITY
## Whether the map turns against `_ship_turn` (`MapChoice.TURN_FOLLOWS`).
var _follows_ship: bool = false
## This node's scale: 1 in the hand, the mount's size over the look's in the cockpit.
var _mount_scale: float = 1.0


## Turns the map against the ship's orientation while `follows` (#1321), so
## the marker always points ahead; otherwise its level axes stay fixed to its holder.
func set_follows_ship(follows: bool) -> void:
	_follows_ship = follows
	_apply_basis()


func follows_ship() -> bool:
	return _follows_ship


## This node's scale: 1 in the hand, below 1 when mounted in a cockpit.
func mount_scale() -> float:
	return _mount_scale


## Hangs this map under `holder` (the cockpit frame, eye at its origin) with its
## centre at `at`, fitted into a cube of `edge_m`, not the look's `size_m` (#1321).
func mount_on(holder: Node3D, at: Vector3, edge_m: float) -> void:
	if get_parent() != holder:
		if get_parent() != null:
			get_parent().remove_child(self)
		holder.add_child(self)
	position = at
	_mount_scale = edge_m / maxf(_look_size_m(), 0.001)
	_apply_basis()


## The hand that clicks `show_map`, which holds the map: left unless left-handed mode or a remap.
static func hand_for(mapping: ThumbstickMapping) -> String:
	for control: String in mapping.physical_controls("show_map"):
		if control.begins_with("right_"):
			return "right"
	return "left"


## Hangs this map under the `LeftHand` or `RightHand` node of `rig`, as
## `hand_for` picks, at `HAND_OFFSET`. Returns false when the rig has no such hand.
func attach_to(rig: Node, mapping: ThumbstickMapping) -> bool:
	var node_name: String = "RightHand" if hand_for(mapping) == "right" else "LeftHand"
	var hand: Node3D = rig.get_node_or_null(node_name) as Node3D
	if hand == null:
		return false
	if get_parent() != null:
		get_parent().remove_child(self)
	hand.add_child(self)
	position = HAND_OFFSET
	_mount_scale = 1.0
	_apply_basis()
	return true


## The edge of the cube the look fits the map into; `MapHologram` answers from its look.
func _look_size_m() -> float:
	return 1.0


func _apply_basis() -> void:
	var turn: Basis = _ship_turn.inverse() if _follows_ship else Basis.IDENTITY
	basis = turn.scaled(Vector3.ONE * _mount_scale)
