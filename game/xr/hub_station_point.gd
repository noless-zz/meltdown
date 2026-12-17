class_name HubStationPoint
extends RefCounted

## The aim inside the station in use (#1366, #1367, #1710; CRW-2, PLT-5): the
## drawing's `point_on` turns the ray into a point on its face, the hub text's
## `slot_at` names the slot or node nearest it (the closest winning), and a
## `HubPointHold` keeps the one selected until the aim is clearly on another.
## Only a slot the aim newly reaches is selected, so a still hand does not
## undo a stick step. On the Parts Locker the aim picks a tile (`tile_at`) and
## the hub text's `point_item` selects it (#1771). At the Fitting Bay a mount
## on the cradle ship (`HubShipMounts`, #1776) the aim passes is picked before
## the station's picture, and the hub text's `point_mount` selects its slot.
## At the Launch and Resume stations, which draw nothing of their own, the aim
## picks a first-mine card on the hangar door (#2546). Split from `HubStations`.

var hold: HubPointHold
## The slot the aim was last on, or "".
var pointed: String = ""
var _station: String = ""


func _init(template: Dictionary) -> void:
	hold = HubPointHold.new(template)


func advance(seconds: float) -> void:
	hold.advance(seconds)


## One frame of the aim from `origin` along `direction` (in the space of
## `room`) on `drawn`, the drawing of `hub`'s station `station`. Selects
## through the hub text's `point_slot` a slot the aim newly reaches and
## returns whether it did; `pointed` names the slot the aim is on.
func point(hub: Object, station: String, drawn: Node3D, room: Node, origin: Vector3, direction: Vector3) -> bool:
	if station != _station:
		hold.reset()
		pointed = ""
		_station = station
	if drawn == null and HubDoor.STATIONS.has(station) and hub is HubText:
		return _point_door(hub, room, origin, direction)
	var mounts: HubShipMounts = HubShipMounts.of(room) if hub.has_method("point_mount") else null
	var mounted: bool = mounts != null and mounts.can_point()
	var pictured: bool = drawn != null and drawn.call("can_point") and hub.has_method("point_slot")
	if not mounted and not pictured:
		pointed = ""
		return false
	var along: Vector3 = hold.look(direction)
	var on_mount: String = mounts.pick(origin, along, room) if mounted else ""
	if on_mount != "" or not pictured:
		var held: String = hold.keep(on_mount, mounts.miss_of(room, origin, along))
		var newly: bool = held != pointed and held != "" and str(hub.call("point_mount", held)) != ""
		pointed = held
		return newly
	var tiles: bool = drawn is HubTreeView and not (drawn as HubTreeView).tiles().is_empty()
	var near: String = (drawn as HubTreeView).tile_at(origin, along, room) if tiles else nearest(hub, drawn, room, origin, along)
	var slot: String = hold.keep(near, miss_of(drawn, room, origin, along))
	var selects: bool = slot != pointed and slot != ""
	if selects and tiles:
		hub.call("point_item", slot)  # A Parts Locker tile (#1771).
	elif selects:
		# Aimed straight at the slot kept, so the hub text's own pick lands on it.
		var at: Variant = drawn.call("point_on", origin, place(drawn, room, slot) - origin, room)
		if at != null:
			hub.call("point_slot", at)
	pointed = slot
	return selects


## At a door station (#2546): the aim on one of the first mine's cards on the
## hangar door selects the station's row with the card's action, so A flies it.
## A card is selected only when the aim newly reaches it, as a slot is.
func _point_door(hub: Object, room: Node, origin: Vector3, direction: Vector3) -> bool:
	var panel: HubDoorPanel = room.get_node_or_null(NodePath("Prop_%s/%s" % [HubDoorPanel.PROP,
		HubDoorPanel.NODE_NAME])) as HubDoorPanel if room != null else null
	var cards: HubDoorCards = panel.cards() if panel != null else null
	var on: String = cards.along(room, origin, hold.look(direction)) if cards != null else ""
	var newly: bool = on != pointed and on != "" and HubTextChoose.point_action(hub as HubText, cards.action_of(on))
	pointed = on
	return newly


## The slot or node `hub`'s pick finds nearest the ray on `drawn`, or "".
static func nearest(hub: Object, drawn: Node3D, room: Node, origin: Vector3, direction: Vector3) -> String:
	var at: Variant = drawn.call("point_on", origin, direction, room)
	return str(hub.call("slot_at", at)) if at is Vector2 else ""


## The drawn slots or tree nodes of `drawn`, by id.
static func spots(drawn: Node3D) -> Dictionary[String, Node3D]:
	if drawn is HubFittingView:
		return (drawn as HubFittingView).slot_nodes
	if drawn is HubTreeView:
		var tree: HubTreeView = drawn as HubTreeView
		return tree.nodes if not tree.nodes.is_empty() else tree.tiles()
	return {}


## Where slot `id` of `drawn` is, in the space of `room`.
static func place(drawn: Node3D, room: Node, id: String) -> Vector3:
	return HubScreenMeasure.in_space_of(spots(drawn)[id], room).origin


## A slot's angle in degrees off the ray from `origin` along `direction`;
## INF for one not drawn on `drawn`.
static func miss_of(drawn: Node3D, room: Node, origin: Vector3, direction: Vector3) -> Callable:
	return func(id: String) -> float:
		if not spots(drawn).has(id):
			return INF
		return rad_to_deg(direction.angle_to(place(drawn, room, id) - origin))
