class_name HubCardPanel
extends Node3D

## The add-on panel under a home base station in use (#1709, playtest of
## gate #1304, CRW-2, CRF-3, ARC-4): a sheet of the screen's colour, framed
## like the screen, behind the item card and the confirm and back cues. The
## owner asked for the picture to have the whole screen and the card to move
## "somehow an add-on screen below"; the template's card and cue boxes now lie
## under the screen box, and this gives them a screen of their own to stand on
## instead of the room behind. Its box is `HubStationTemplate.panel_rect`, so
## moving the card in the template's data moves the panel too; nothing here
## names a station.
##
## Hung on the station's cues (`HubStationCues`), which show exactly while
## the station is in use, so it comes forward and grows with the screen.
## Presentation only (ARC-3, MP-2).

const NODE_NAME: String = "CardPanel"
## Behind the card's and the cues' words, which stand at the face's height.
const SHEET_Z_M: float = -0.0005

## The panel's box in the screen's metres.
var rect: Rect2 = Rect2()


func _init(template: Dictionary, screen: Dictionary, layers: int) -> void:
	name = NODE_NAME
	rect = HubStationTemplate.panel_rect(template)
	var quad: QuadMesh = QuadMesh.new()
	quad.size = rect.size
	var sheet: MeshInstance3D = HubScreenFace.flat("Sheet", quad, screen["screen_color"], layers)
	sheet.position = Vector3(rect.get_center().x, rect.get_center().y, SHEET_Z_M)
	add_child(sheet)
	add_child(_frame(screen["frame_color"], float(screen["frame_width_m"]), layers))


## Four bars `width` wide just outside the panel's edge, as the screen's own frame.
func _frame(color: Color, width: float, layers: int) -> Node3D:
	var made: Node3D = Node3D.new()
	made.name = "Frame"
	var middle: Vector2 = rect.get_center()
	var half: Vector2 = (rect.size + Vector2(width, width)) * 0.5
	var bars: Array[Array] = [
		[Vector2(rect.size.x + width * 2.0, width), Vector2(0.0, half.y)],
		[Vector2(rect.size.x + width * 2.0, width), Vector2(0.0, -half.y)],
		[Vector2(width, rect.size.y), Vector2(-half.x, 0.0)],
		[Vector2(width, rect.size.y), Vector2(half.x, 0.0)],
	]
	for i: int in bars.size():
		var quad: QuadMesh = QuadMesh.new()
		quad.size = bars[i][0]
		var bar: MeshInstance3D = HubScreenFace.flat("Bar%d" % i, quad, color, layers)
		var at: Vector2 = middle + (bars[i][1] as Vector2)
		bar.position = Vector3(at.x, at.y, SHEET_Z_M)
		made.add_child(bar)
	return made


## The panel hung on `cues`, or null.
static func of(cues: Node) -> HubCardPanel:
	return cues.get_node_or_null(NODE_NAME) as HubCardPanel if cues != null else null
