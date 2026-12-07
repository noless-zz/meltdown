class_name SkinFaceUV
extends RefCounted

## Where a skin pack's picture lies on a flat face of a box (#1945, SKN-1,
## GFX-2): the rule of `skin_face_uv.gdshaderinc` in GDScript, so tests can
## check it and other view code can ask which way a picture lies. Change both
## together. View only: nothing here reads or writes simulation state (ARC-3).
##
## Seen from the side the face's normal points to (a room's inside), the
## picture reads the right way up and unmirrored. On a wall the picture's top
## is up; on a floor or ceiling it points to `FLAT_UP`, +Z, the home base's
## back wall with the hangar door. `u` grows to the viewer's right and `v` down
## the picture, as an image's rows run, both in metres.
##
## The mine walls (`level_wall.gdshader`, #1955) follow the rule in the
## level's own space, where a face's normal points into the tunnel or room;
## there `FLAT_UP` is a fixed direction of the whole mine.

const SHADER_INCLUDE: String = "res://view/skin_face_uv.gdshaderinc"
## Where the picture's top points on a floor or ceiling.
const FLAT_UP: Vector3 = Vector3(0.0, 0.0, 1.0)


## The face's axis normal and the picture's up on it, as the shader picks
## them from `normal`: {"face": Vector3, "up": Vector3, "right": Vector3}.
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


## The picture's (u, v) in metres at point `p` on a face of normal `normal`,
## both in the part's own space.
static func uv(p: Vector3, normal: Vector3) -> Vector2:
	var picked: Dictionary = axes(normal)
	return Vector2(p.dot(picked["right"]), -p.dot(picked["up"]))
