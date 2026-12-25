class_name AimTargets
extends RefCounted

## Where the aim ray lands, found with the very pick the selection uses
## (#1451, CRW-2, RUN-1): `HubStations.pick` over the room's stations while the
## pilot chooses one, and `ShaftChoiceWiring.point_in` over the shaft panel's
## entries. The ray's end is the point on the aim ray nearest the entry that
## pick chose, so the hand, the ray and the highlight agree.
##
## It only reads the nodes the hub, the shaft choice and the dev menu hang
## under the rig; it writes nothing and reads no comfort setting (ARC-3, MP-2).
##
## The ray shows in three places only (#1508): at the home base while its room
## holds the camera (so the mine is not drawn), at the shaft choice, and while
## the dev menu is open. Everywhere else, which is flight, it reports nothing
## to show. The base needs the room to hold the camera, not only to be visible,
## because a room left visible without the camera would let the ray be drawn
## over the mine, which is what the owner saw (#1503). While the dev menu is
## open the ray ends on the row the menu's pick (`DevMenuPoint`) chooses, at
## the base, the shaft choice and in flight alike, and fades at its length
## when it picks none (#1519): the menu draws over everything and takes the
## controls, so a station or entry behind it is not what a press would choose.
## The open checklist board (#2260) takes the aim the same way: the ray ends on
## the button `ChecklistBoard.button_at` picks, wherever the pilot is, and
## fades when it picks none; pinned to one line or closed, it takes nothing.

const WHERE_BASE: String = "base"
const WHERE_SHAFT: String = "shaft"
const WHERE_MENU: String = "menu"
const WHERE_BOARD: String = "board"

## The shaft panel's pick radius comes from the same file the shaft choice reads.
var shaft_shapes: ShaftPanelShapes = ShaftPanelShapes.load_file()


## For the aim pose `aim` (in `rig`'s space): {"shown": true where the ray
## shows, "hit": the landing point in `rig`'s space, or null for none,
## "where": `WHERE_BASE`, `WHERE_SHAFT`, `WHERE_MENU`, `WHERE_BOARD`, or "" in
## flight}. The base and the shaft choice still name the place with the dev
## menu or the board open there, so their labels stay; the open menu (or else
## the open board) alone decides the landing point (#1519, #2260).
func find(rig: Node, aim: Transform3D) -> Dictionary:
	var none: Dictionary = {"shown": false, "hit": null, "where": ""}
	if rig == null:
		return none
	var menu: DevMenu = rig.get_node_or_null(DevMenu.NODE_NAME) as DevMenu
	var menu_open: bool = menu != null and menu.visible
	var page: ChecklistPage = rig.get_node_or_null(ChecklistPage.NODE_NAME) as ChecklistPage
	var board_open: bool = not menu_open and page != null and page.visible and not page.pinned
	# The menu or the board draws over everything and takes the controls (#1519, #2260).
	var over: bool = menu_open or board_open
	var over_hit: Variant = null
	if menu_open:
		over_hit = DevMenuPoint.hit(menu, aim)
	elif board_open:
		over_hit = page.button_point(aim)
	var stations: HubStations = rig.get_node_or_null(HubStations.NODE_NAME) as HubStations
	var room: HubRoom = rig.get_node_or_null(HubRoom.NODE_NAME) as HubRoom
	if stations != null and room != null and stations.visible and room.hides_mine():
		var at_station: Variant = over_hit if over else station_hit(stations, room, aim)
		return {"shown": true, "hit": at_station, "where": WHERE_BASE}
	var panel: ShaftPanel = rig.get_node_or_null(ShaftPanel.NODE_NAME) as ShaftPanel
	if panel != null and panel.visible:
		var at_entry: Variant = over_hit if over else shaft_hit(panel, aim, shaft_radius())
		return {"shown": true, "hit": at_entry, "where": WHERE_SHAFT}
	if over:
		return {"shown": true, "hit": over_hit, "where": WHERE_MENU if menu_open else WHERE_BOARD}
	return none


## True where pointing selects (the base's stations or the shaft choice), so
## their labels show; the dev menu or the board alone shows the ray but keeps
## flight's labels.
func selects(rig: Node) -> bool:
	return str(find(rig, Transform3D.IDENTITY)["where"]) in [WHERE_BASE, WHERE_SHAFT]


## The point on `aim`'s ray (in the room's parent's space) at the station the
## stations' own pick chooses, in that space; null when it points at none.
## Inside a station it is the slot or tree node the station's drawing picks
## (`slot_hit`, #1470).
static func station_hit(stations: HubStations, room: HubRoom, aim: Transform3D) -> Variant:
	var to_room: Transform3D = room.transform.affine_inverse()
	var origin: Vector3 = to_room * aim.origin
	var direction: Vector3 = to_room.basis * -aim.basis.z
	if stations.in_use != "":
		var landed: Variant = slot_hit(stations, room, origin, direction)
		return room.transform * (landed as Vector3) if landed is Vector3 else null
	var id: String = stations.aimed(origin, direction)
	if id == "":
		return null
	var on_wall: Variant = HubDoorAim.landing(stations.door, room, origin, direction) if id == HubDoorPanel.STATION else null
	if on_wall is Vector2:  # The hangar door's wall is the launch station's screen (#2753).
		return room.transform * HubScreenMeasure.in_space_of(stations.door, room) * Vector3(on_wall.x, on_wall.y, 0.0)
	return room.transform * on_ray(origin, direction, room.station_points()[id])


## Inside the station in use: the point on the ray from `origin` along
## `direction` (in the room's space) nearest the cradle ship's mount it passes
## (#1776), or the choice floating round the mount chosen (`HubFitFloat`, #3039),
## or else the tree node that the station's own pick chooses,
## as `HubStations.point` picks it (the drawing's `point_on`, then the hub
## text's `slot_at`), in the room's space; null when it picks none or the
## station draws nothing to point at.
static func slot_hit(stations: HubStations, room: HubRoom, origin: Vector3, direction: Vector3) -> Variant:
	var choices: HubFitFloat = HubFitFloat.of(room)
	if choices != null and choices.can_point():
		var key: String = stations.aim_point.hold.choice(choices.pick(origin, direction, room),
			choices.miss_of(room, origin, direction))
		return on_ray(origin, direction, choices.at(key, room)) if key != "" and choices.spots.has(key) else null
	var mounts: HubShipMounts = HubShipMounts.of(room)
	if mounts != null and mounts.can_point():  # A mount on the cradle ship (#1776) comes before the picture.
		var mount: String = stations.aim_point.hold.choice(mounts.pick(origin, direction, room),
			mounts.miss_of(room, origin, direction))
		if mount != "" and mounts.marks.has(mount):
			return on_ray(origin, direction, mounts.place(mount, room))
	var drawn: HubTreeView = stations.tree_view(stations.in_use)
	if drawn == null or not drawn.call("can_point") or stations.hub == null or not stations.hub.has_method("slot_at"):
		return null
	var at: Variant = drawn.call("point_on", origin, direction, room)
	if not at is Vector2:
		return null
	# On the slot the stations hold (#1710), so the dot does not flick to a neighbour the selection ignores.
	var slot: String = stations.aim_point.hold.choice(str(stations.hub.call("slot_at", at)),
		HubStationPoint.miss_of(drawn, room, origin, direction))
	var spots: Dictionary[String, Node3D] = HubStationPoint.spots(drawn)
	if slot == "" or not spots.has(slot):
		return null
	return on_ray(origin, direction, HubScreenMeasure.in_space_of(spots[slot], room).origin)


## The point on `aim`'s ray at the entry `ShaftChoiceWiring.point_in` picks on
## `panel`, in the panel's parent's space; null when it picks none.
static func shaft_hit(panel: ShaftPanel, aim: Transform3D, radius: float) -> Variant:
	var kind: String = ShaftChoiceWiring.point_in(panel, aim, radius)
	if kind == "":
		return null
	var to_panel: Transform3D = panel.transform.affine_inverse()
	var landed: Vector3 = on_ray(to_panel * aim.origin, to_panel.basis * -aim.basis.z, panel.entry_points()[kind])
	return panel.transform * landed


## The point on the ray from `origin` along `direction` nearest `point`.
static func on_ray(origin: Vector3, direction: Vector3, point: Vector3) -> Vector3:
	var along: Vector3 = direction.normalized()
	return origin + along * maxf((point - origin).dot(along), 0.0)


## The shaft choice's pick radius, as `ShaftChoiceWiring._point` reads it.
func shaft_radius() -> float:
	return shaft_shapes.lengths.get("point_radius_m", 0.0) if shaft_shapes.error == "" else 0.0
