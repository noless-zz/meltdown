class_name HubDoorAim
extends RefCounted

## What the aim is on at the hangar door's wall (#2752, #2546; CRW-2, RUN-8,
## PLT-5, ARC-3): Resume, Launch, one of the three shaft cards or Random, each
## named by its id in `HubDoor.buttons`. The action it gives is the one drawn
## there, which is the Launch station's row's. It reads `HubDoorPanel`'s nodes
## and writes nothing (MP-2).


## The id of the choice on `panel` the ray from `origin` along `direction`
## (room space) passes through, or "": the first mine's heading, the gaps and
## the door round them are no choice.
static func choice_at(panel: HubDoorPanel, room: Node, origin: Vector3, direction: Vector3) -> String:
	var landed: Variant = landing(panel, room, origin, direction)
	if landed == null:
		return ""
	for id: String in choices(panel):
		if rect_of(panel, id).has_point(landed):
			return id
	return ""


## Where the ray from `origin` along `direction` (room space) meets the door's
## whole face, as a `Vector2` in metres from its middle, or null when it misses.
static func landing(panel: HubDoorPanel, room: Node, origin: Vector3, direction: Vector3) -> Variant:
	if panel == null:
		return null
	var to_face: Transform3D = HubScreenMeasure.in_space_of(panel, room).affine_inverse()
	var from: Vector3 = to_face * origin
	var way: Vector3 = to_face.basis * direction
	if absf(way.z) < 0.000001 or -from.z / way.z <= 0.0:
		return null
	var hit: Vector3 = from + way * (-from.z / way.z)
	var at: Vector2 = Vector2(hit.x, hit.y)
	return at if Rect2(-panel.face_m * 0.5, panel.face_m).has_point(at) else null


## The ids of every choice drawn now, in the order the door draws them.
static func choices(panel: HubDoorPanel) -> Array[String]:
	var out: Array[String] = []
	for data: Dictionary in _drawn(panel):
		out.append(str(data["id"]))
	return out


## The action of choice `id` as drawn, or {}.
static func action_of(panel: HubDoorPanel, id: String) -> Dictionary:
	for data: Dictionary in _drawn(panel):
		if str(data["id"]) == id:
			return (data["action"] as Dictionary).duplicate()
	return {}


## Choice `id`'s plate on the door's face, metres from its middle (x right, y up).
static func rect_of(panel: HubDoorPanel, id: String) -> Rect2:
	var node: Node3D = node_of(panel, id)
	if node == null:
		return Rect2()
	var at: Vector3 = HubScreenMeasure.in_space_of(node, panel).origin
	var plate: Vector3 = (node.get_node(HubDoorPanel.PLATE) as Node3D).scale
	return Rect2(at.x - plate.x * 0.5, at.y - plate.y * 0.5, plate.x, plate.y)


## The button or card `id` drawn on `panel` now, or null.
static func node_of(panel: HubDoorPanel, id: String) -> Node3D:
	if panel.ids().has(id):
		return panel.button(id)
	return panel.cards().card(id) if panel.cards() != null else null


## The middle of choice `id` in the space of `room`.
static func place(panel: HubDoorPanel, room: Node, id: String) -> Vector3:
	var centre: Vector2 = rect_of(panel, id).get_center()
	return HubScreenMeasure.in_space_of(panel, room) * Vector3(centre.x, centre.y, 0.0)


## Every button and card drawn now that has an action, top to bottom.
static func _drawn(panel: HubDoorPanel) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for data: Dictionary in panel.shown:
		if data["selectable"]:
			out.append(data)
		out.append_array(data.get("cards", []))
	return out
