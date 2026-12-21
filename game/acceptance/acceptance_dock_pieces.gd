class_name AcceptanceDockPieces
extends RefCounted

## Looks for the bay's pieces in the docking scene (#2653, CRW-2, CMF-8,
## DEV-6) for the `dock_scene` check: the cradle, the clamps and the bay doors
## (`DockScenePieces.REQUIRED_ROLES`) must be drawn while the scene plays, and
## stand at their end places when it ends, with the doors shut over the port.
##
## What to look for is read afresh from the shipped file, not from the scene
## under test: a scene that lost a piece has also lost it from its own list.
## A piece taken out of the file itself is found by counting: the check's own
## data (`acceptance/checks/dock_scene.json`, `bay_pieces`) says how many
## pieces of each role the bay has, and fewer reject the file (#2722). The
## doors are measured against the port as well. It reads nodes and changes nothing.

## How far, in metres, a piece may stand from its end place.
const PLACE_TOLERANCE_M: float = 0.005
const SIZE_TOLERANCE_M: float = 0.005
const DOOR_ROLE: String = "bay_door"
const COUNTS_FILE: String = "res://acceptance/checks/dock_scene.json"
const COUNTS_KEY: String = "bay_pieces"

## Why the shipped file could not be read, or "".
var error: String = ""
## The pieces looked for, as `DockScenePieces.parse` gives them.
var pieces: Array[Dictionary] = []


func _init(path: String = DockScene.DEFAULT_FILE, counts_path: String = COUNTS_FILE) -> void:
	var look: Dictionary = DockScene.load_file(path)
	error = str(look.get("error", ""))
	for piece: Dictionary in look["pieces"]:
		if DockScenePieces.REQUIRED_ROLES.has(str(piece["role"])):
			pieces.append(piece)
	if error == "":
		error = _too_few(path, load_counts(counts_path))


## How many pieces of each required role the bay has, from the check's data,
## or a line naming what that file gets wrong.
static func load_counts(path: String = COUNTS_FILE) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var counts: Variant = (parsed as Dictionary).get(COUNTS_KEY) if parsed is Dictionary else null
	if not counts is Dictionary:
		return "%s: \"%s\" must map each bay role to its count" % [path, COUNTS_KEY]
	var read: Dictionary[String, int] = {}
	for role: String in DockScenePieces.REQUIRED_ROLES:
		var count: Variant = (counts as Dictionary).get(role)
		if typeof(count) != TYPE_FLOAT or float(count) < 1.0 or float(count) != floorf(float(count)):
			return "%s: %s.%s must be a whole number above 0" % [path, COUNTS_KEY, role]
		read[role] = int(count)
	return read


## "" when the file lists at least `counts` pieces of each role, or a line
## naming the first role it is short of, with both counts.
func _too_few(path: String, counts: Variant) -> String:
	if counts is String:
		return counts
	for role: String in DockScenePieces.REQUIRED_ROLES:
		var found: int = DockScenePieces.named(pieces, role).size()
		var wanted: int = int((counts as Dictionary)[role])
		if found < wanted:
			return "%s has %d %s pieces, the bay has %d" % [path, found, role, wanted]
	return ""


## "" when `dock` draws every piece in full, or a line naming the first it does not.
func undrawn(dock: DockScene) -> String:
	if not dock.visible:
		return "the docking scene is hidden"
	for piece: Dictionary in pieces:
		var node: MeshInstance3D = _find(dock, piece)
		var why: String = "is missing" if node == null else _hidden(dock, node, piece)
		if why != "":
			return "%s '%s' %s" % [piece["role"], piece["name"], why]
	return ""


## "" when every piece of `dock` stands where its movement ends and the doors
## are shut, or a line naming the first that does not.
func misplaced(dock: DockScene) -> String:
	for piece: Dictionary in pieces:
		var node: MeshInstance3D = _find(dock, piece)
		if node == null:
			return "%s '%s' is missing" % [piece["role"], piece["name"]]
		var off: Vector3 = _in_scene(dock, node).origin - (piece["at_m"] as Vector3)
		if off.length() > PLACE_TOLERANCE_M:
			return "%s '%s' ended %.2f m from its place, off by %s" % [
				piece["role"], piece["name"], off.length(), off.snappedf(0.01)]
	return _open_port(dock)


## "" when the door leaves, each tall enough for the port, cover its width
## between them, or a line saying where they leave it open.
func _open_port(dock: DockScene) -> String:
	var half_w: float = float(dock.hangar_look["port_half_width_m"])
	var half_h: float = float(dock.hangar_look["port_half_height_m"])
	var spans: Array[Vector2] = []
	for node: MeshInstance3D in dock.bay_pieces():
		if not is_instance_valid(node) or str(node.get_meta("role", "")) != DOOR_ROLE or node.mesh == null:
			continue
		var box: AABB = _in_scene(dock, node) * node.get_aabb()
		if box.position.y <= -half_h and box.end.y >= half_h:
			spans.append(Vector2(box.position.x, box.end.x))
	spans.sort()
	var shut_to: float = -half_w
	for span: Vector2 in spans:
		if span.x > shut_to + PLACE_TOLERANCE_M:
			return _gap(shut_to, minf(span.x, half_w))
		shut_to = maxf(shut_to, span.y)
	return "" if shut_to >= half_w - PLACE_TOLERANCE_M else _gap(shut_to, half_w)


static func _gap(from: float, to: float) -> String:
	return "the bay doors leave the port open from %.2f to %.2f m" % [from, to]


## The node `dock` built for `piece`, by role and the name it was built with
## (a node renamed for a clash keeps it), or null when it is gone.
static func _find(dock: DockScene, piece: Dictionary) -> MeshInstance3D:
	for node: MeshInstance3D in dock.bay_pieces():
		if is_instance_valid(node) and dock.is_ancestor_of(node) and DigSceneHangar.kind_of(node) == piece["name"] \
				and str(node.get_meta("role", "")) == piece["role"]:
			return node
	return null


## Why `node` would not show, or "". The parents are walked by hand: the unit
## tests fly the game outside the scene tree, where `is_visible_in_tree` is false.
static func _hidden(dock: DockScene, node: MeshInstance3D, piece: Dictionary) -> String:
	var above: Node = node
	while above != dock:
		if above is Node3D and not (above as Node3D).visible:
			return "is hidden"
		above = above.get_parent()
	if node.layers & HubRoom.LAYER_BIT == 0:
		return "is on render layers %d, which the base's camera does not draw" % node.layers
	var material: StandardMaterial3D = node.material_override as StandardMaterial3D
	if material == null or material.albedo_color.a < 1.0:
		return "is see-through"
	var size: Vector3 = (_in_scene(dock, node) * node.get_aabb()).size if node.mesh != null else Vector3.ZERO
	if (size - (piece["size_m"] as Vector3)).length() > SIZE_TOLERANCE_M:
		return "is %s m in size, not %s" % [size.snappedf(0.01), piece["size_m"]]
	return ""


## Where `node` stands in `dock`, through the channel the clamps ride.
static func _in_scene(dock: DockScene, node: Node3D) -> Transform3D:
	var place: Transform3D = node.transform
	var above: Node = node.get_parent()
	while above != null and above != dock:
		if above is Node3D:
			place = (above as Node3D).transform * place
		above = above.get_parent()
	return place
