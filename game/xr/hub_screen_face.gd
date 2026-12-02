class_name HubScreenFace
extends RefCounted

## The flat parts of a home base station screen (#1299, #1359, CRW-2): its dark
## face and the frame round the screen box that marks the station the pilot
## would choose or is using. Split from `HubStationScreen` (#1669) so that file
## keeps to the words. Presentation only (ARC-3, MP-2).

## How far the back sheet stands behind the face.
const BACK_M: float = 0.0005
## The back sheet's node name, apart from the boards' and cues' own "Back".
const BACK_NAME: String = "FaceBack"


## The face, `size` metres, in the look file's screen colour.
static func face(size: Vector2, color: Color, layers: int) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = size
	return flat("Face", quad, color, layers)


## A sheet of the face's colour the size of the whole screen box, just behind
## the face, hidden until the screen leaves its box (#1713). The face is
## inset from the box's edge; at rest the box fills that strip, but a screen
## come forward leaves its box behind, and the stations behind showed their
## words through the strip between the face and the frame.
static func back(color: Color, layers: int) -> MeshInstance3D:
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(HubRoomParts.SCREEN_SIZE_M.x, HubRoomParts.SCREEN_SIZE_M.y)
	var made: MeshInstance3D = flat(BACK_NAME, quad, color, layers)
	made.position = Vector3(0.0, 0.0, -BACK_M)
	made.visible = false
	return made


## Four bars `width` wide round the screen box, just outside its edge, `lift`
## in front of the face; hidden until the screen marks itself.
static func frame(color: Color, width: float, lift: float, layers: int) -> Node3D:
	var made: Node3D = Node3D.new()
	made.name = "Frame"
	made.visible = false
	var box: Vector3 = HubRoomParts.SCREEN_SIZE_M
	var half: Vector2 = Vector2(box.x + width, box.y + width) * 0.5
	var bars: Array[Array] = [
		[Vector2(box.x + width * 2.0, width), Vector2(0.0, half.y)],
		[Vector2(box.x + width * 2.0, width), Vector2(0.0, -half.y)],
		[Vector2(width, box.y), Vector2(-half.x, 0.0)],
		[Vector2(width, box.y), Vector2(half.x, 0.0)],
	]
	for i: int in bars.size():
		var quad: QuadMesh = QuadMesh.new()
		quad.size = bars[i][0]
		var bar: MeshInstance3D = flat("Bar%d" % i, quad, color, layers)
		var at: Vector2 = bars[i][1]
		bar.position = Vector3(at.x, at.y, lift)
		made.add_child(bar)
	return made


## Unshaded, so the colour the pilot sees is the colour in the look file.
static func flat(part_name: String, mesh: Mesh, color: Color, layers: int) -> MeshInstance3D:
	var made: StandardMaterial3D = StandardMaterial3D.new()
	made.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	made.albedo_color = color
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = part_name
	instance.mesh = mesh
	instance.material_override = made
	instance.layers = layers
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance
