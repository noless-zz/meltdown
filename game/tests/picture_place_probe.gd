extends SceneTree

## Run by `test_acceptance_picture.gd` as a game of its own, since the unit tests
## have no scene tree and Godot hands places over only inside one (#3204). It takes
## a picture in the frame that moved a node and prints where the renderer was told
## the node stands: `PLACE_LINE`, then before and after the picture.

const PLACE_LINE: String = "picture place"
const PLACE: Vector3 = Vector3(3.0, 1.0, -7.0)


## Godot's own nodes hand their place to the renderer on this same notification.
class Placed:
	extends Node3D

	var handed: Vector3 = Vector3.ZERO

	func _init() -> void:
		set_notify_transform(true)

	func _notification(what: int) -> void:
		if what == NOTIFICATION_TRANSFORM_CHANGED:
			handed = global_position


func _process(_delta: float) -> bool:
	var top: Node3D = Node3D.new()
	var cockpit: Node3D = Node3D.new()
	var placed: Placed = Placed.new()
	top.add_child(cockpit)
	cockpit.add_child(placed)
	root.add_child(top)
	placed.force_update_transform()
	cockpit.position = PLACE  # Only its parent moves, as a cockpit moves its bars.
	var before: Vector3 = placed.handed
	var runner: AcceptanceRunner = AcceptanceRunner.new()
	runner.main = top
	AcceptancePicture.take(runner, "picture_place", "moved.png")
	print("%s %s %s" % [PLACE_LINE, before, placed.handed])
	runner.free()
	top.free()
	return true
