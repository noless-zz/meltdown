class_name HubShipHull
extends RefCounted

## What of the cradle ship can hide a mount's mark from the Fitting Bay's eye
## (#2531, `ShipLookSight`): the boxes of the ship's drawn pieces in its own
## space, sphere pieces (the canopy glass) kept apart as balls. Split from
## `HubShipMounts` when the middle slots' pieces were added (#2532).

## The drawn pieces' boxes, and the round pieces' boxes.
var boxes: Array[Transform3D] = []
var balls: Array[Transform3D] = []


## The hull of `ship`, leaving out `skip` (the mounts' own node), anything
## hidden, and the landing gear (#2565): its thin legs hide no mark, but as
## one mesh its box would fill the space under the ship.
static func of(ship: Node3D, skip: Node) -> HubShipHull:
	var made: HubShipHull = HubShipHull.new()
	made._gather(ship, ship, skip)
	return made


func _gather(node: Node, ship: Node3D, skip: Node) -> void:
	for child: Node in node.get_children():
		if child == skip or child.name == HubRoomShip.GEAR_NAME or (child is Node3D and not (child as Node3D).visible):
			continue
		var drawn: MeshInstance3D = child as MeshInstance3D
		if drawn != null and drawn.mesh != null:
			var box: Transform3D = ShipLookSight.box_of(drawn.mesh.get_aabb(), HubScreenMeasure.in_space_of(drawn, ship))
			if drawn.mesh is SphereMesh:
				balls.append(box)
			else:
				boxes.append(box)
		_gather(child, ship, skip)
