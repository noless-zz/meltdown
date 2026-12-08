class_name SkinObjectUV
extends RefCounted

## Where a skin pack's picture lies on an object seen from outside (#1984,
## part 3a of #1945; SKN-1, proposed SKN-6, GFX-2): the rule of
## `skin_object_uv.gdshaderinc` in GDScript, so tests can check it. Change both
## together. View only: nothing here reads or writes simulation state (ARC-3).
##
## The layout `SkinFaceUV` gives a room's inside, turned outward: in the
## object's own space, in metres, a face's normal points out of the object. On
## a side face the picture's top is the object's up and it reads unmirrored
## from outside; on the top and the bottom its top points to `FLAT_UP`, the
## object's forward (-Z, as `RobotState.forward()`). `u` grows to the viewer's
## right and `v` down the picture, as an image's rows run.

const SHADER_INCLUDE: String = "res://view/skin_object_uv.gdshaderinc"
## Where the picture's top points on the top and the bottom: the object's forward.
const FLAT_UP: Vector3 = Vector3(0.0, 0.0, -1.0)


## The face's axis normal and the picture's up and right on it, as the shader
## picks them from `normal`: {"face": Vector3, "up": Vector3, "right": Vector3}.
static func axes(normal: Vector3) -> Dictionary:
	var a: Vector3 = normal.abs()
	var face: Vector3
	var up: Vector3
	if a.y >= a.x and a.y >= a.z:
		face = Vector3(0.0, signf(normal.y), 0.0)
		up = FLAT_UP
	else:
		face = Vector3(signf(normal.x), 0.0, 0.0) if a.x >= a.z else Vector3(0.0, 0.0, signf(normal.z))
		up = Vector3.UP
	return {"face": face, "up": up, "right": up.cross(face)}


## The picture's (u, v) in metres at point `p` (metres from the object's
## centre) where the outward normal is `normal`, both in the object's frame.
static func uv(p: Vector3, normal: Vector3) -> Vector2:
	var picked: Dictionary = axes(normal)
	return Vector2(p.dot(picked["right"]), -p.dot(picked["up"]))
