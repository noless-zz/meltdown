class_name CoopWatchWiring
extends RefCounted

## A co-op pilot who is out watches the others fly (#3198, decision record 0029,
## MP-1, MP-10, COOP-3, COOP-4, CMF-8): it joins the picture of a teammate's flight
## (`WatchPicture`) to the control room's screen (`WatchRoom`), and says when both
## come (`WatchFade`) and what the controls change (`WatchControls`).
##
## Out is a pilot who has escaped or whose ship is lost, in the game every headset
## agrees on; it comes only while somebody else still flies there. The ship watched
## is drawn where every other teammate is (`NetOthers`, record 0021), while its
## hull, its shield and who still flies are the agreed game's. It reads the session
## and writes nothing (MP-2), and the watcher's own view never moves: the room
## stands still round the head point, and what moves is on its screen.
##
## `DestroyedWiring` owns it, since its dark and the end screens' are one.
## Nothing of it is built before the first pilot is out, so never in solo.

## The light on the hands, under the rig; not every cockpit has one.
const COCKPIT_LAMP: String = "CockpitFrame/" + CockpitMaterials.LIGHT_NAME

var rules: Dictionary = WatchRules.load_file()
var fade: WatchFade = WatchFade.new(rules)
var controls: WatchControls = WatchControls.new(rules)
## Null until the room is first needed.
var room: WatchRoom = null
var picture: WatchPicture = null
## What the pilot's own eye draws while the room is whole (#3256).
var own_view: WatchOwnView = WatchOwnView.new()
## The number of the ship watched; -1 for none.
var watched: int = -1
## One of `WatchCameraLook.VIEWS`, kept from one ship to the next.
var view: String = WatchCameraLook.VIEWS[0]

## Whether somebody can be watched, as of the last frame.
var _due: bool = false
var _session: LocalSession = null
var _state: WatchRoomState = WatchRoomState.new()
## What stands in the level the picture was started among, to notice another.
var _solid: Array[RefCounted] = []


## Reads one frame's `values` after every menu and panel, `hand` the one that
## confirms, and returns them for flying: next to none while the room is up.
func read(values: Dictionary, hand: String) -> Dictionary:
	controls.read(values, hand)
	if not _due:
		return values
	if controls.pressed:
		fade.toggle()
	elif fade.room > 0.0 and fade.wanted:
		_choose(controls.step)
	return WatchControls.kept(values) if fade.up() else values


## Once a frame, once the end screens and the rig are placed and before
## `CombatWiring.update` first asks what is in view. `world`'s space is the
## simulation's; `head_point` is where the pilot's eye belongs in the rig's.
func update(world: Node3D, session: LocalSession, flight: CoopFlight, destroyed: DestroyedWiring,
		ships_view: OtherShipsView, head_point: Transform3D, at_base: bool, menu_open: bool, delta: float) -> void:
	if session != _session:
		drop()
		_session = session
		view = WatchCameraLook.VIEWS[0]
	if at_base or not pilot_is_out(session):
		drop()  # Also a pilot whose pod was towed home: their ship waits for nothing.
		return
	var flying: Array[int] = still_flying(session)
	_due = not flying.is_empty() and not CoopOutWiring.host_comes_first(flight)
	if not flying.is_empty() and not flying.has(watched):
		watched = next_of(flying, watched if watched >= 0 else session.own_ship, 1)
	fade.advance(delta, _due, not menu_open, destroyed.end_screen_up(), destroyed.screens_alpha())
	if fade.room <= 0.0:
		_put_away()
		return
	_show(world, session, ships_view, flying, head_point, delta)
	destroyed.stand_back()


## Takes everything away at once.
func drop() -> void:
	_due = false
	watched = -1
	fade.drop()
	_put_away()


## Whether the pilot of `session` is out of the mine, or lost, in a co-op game.
static func pilot_is_out(session: LocalSession) -> bool:
	if session.hosted == null or session.hosted.client == null or session.hosted.client.own_ship < 0:
		return false
	return not _flies(session.hosted.client.sim.ships[session.hosted.client.own_ship])


## The numbers of the ships still flying in the agreed game but the pilot's own, lowest first.
static func still_flying(session: LocalSession) -> Array[int]:
	var found: Array[int] = []
	var ships: Array[ShipState] = session.hosted.client.sim.ships
	for index: int in ships.size():
		if index != session.hosted.client.own_ship and _flies(ships[index]):
			found.append(index)
	return found


## The one of `flying` that comes after `from`, or before it with `by` -1, round
## and round; `from` need not be one of them.
static func next_of(flying: Array[int], from: int, by: int) -> int:
	var order: Array[int] = flying.duplicate()
	if by < 0:
		order.reverse()
	for index: int in order:
		if (index - from) * by > 0:
			return index
	return order[0]


static func _flies(ship: ShipState) -> bool:
	return not ship.escaped and not ship.is_destroyed()


## To the side is another view, up or down another pilot.
func _choose(step: Vector2i) -> void:
	if step.x != 0:
		var views: Array[String] = WatchCameraLook.VIEWS
		view = views[posmod(views.find(view) + step.x, views.size())]
	elif step.y != 0:
		watched = next_of(still_flying(_session), watched, step.y)


func _show(world: Node3D, session: LocalSession, ships_view: OtherShipsView, flying: Array[int],
		head_point: Transform3D, delta: float) -> void:
	var rig: Node3D = world.get_node("XRRig") as Node3D
	if room == null:
		room = WatchRoom.new(WatchRoomLook.load_file())
		rig.add_child(room)
		WatchOwnView.keep(room)
		var away: Node = rig.get_node_or_null("Camera/" + AwayOverlay.NODE_NAME)
		if away != null:
			WatchOwnView.keep(away)  # Its words are read over the room too (PLT-7).
		picture = WatchPicture.new()
		world.add_child(picture)
	var sim: Sim = session.hosted.client.sim
	var solid: Array[RefCounted] = [sim.walls, sim.lips, sim.debris, sim.reactor]
	if not picture.is_watching() or solid != _solid:
		_solid = solid
		picture.start(world, rig, WatchCameraRoom.new(sim.walls, sim.lips, sim.debris, sim.reactor,
			float(WatchCameraLook.load_file()["clearance_m"])))
	var at: int = session.hosted.others.ships.find(watched)
	# As a level ends nobody flies any more: the last picture stays while the room goes.
	if at >= 0 and flying.has(watched):
		var before: Array[ShipState] = session.previous_others()
		var now: Array[ShipState] = session.current_others()
		var models: Array[ShipModel] = ships_view.models() if ships_view != null else [] as Array[ShipModel]
		picture.follow(watched, OtherShipsView.pose_between(before[at], now[at], session.interpolation_fraction),
			view, delta, models[at] if at < models.size() else null)
		_state = state_of(sim, watched, flying.size(), view)
	room.transform = head_point
	room.show_room(picture.texture(), _state, fade.room)
	own_view.follow(rig.get_node_or_null("Camera") as Camera3D, fade.room >= 1.0,
		rig.get_node_or_null(COCKPIT_LAMP) as Light3D)


## What the room's panel says of ship `ship` of the agreed `sim`.
static func state_of(sim: Sim, ship: int, ships_left: int, p_view: String) -> WatchRoomState:
	var state: WatchRoomState = WatchRoomState.new()
	var seen: ShipState = sim.ships[ship]
	state.pilot_number = ship + 1
	state.hull = seen.hull / seen.max_hull if seen.max_hull > 0.0 else 0.0
	state.shield = seen.shield / seen.max_shield if seen.max_shield > 0.0 else 0.0
	if sim.reactor != null and sim.reactor.destroyed:
		state.seconds_left = MeltdownWiring.seconds_left(sim.reactor)
	state.ships_left = ships_left
	state.view = p_view
	return state


## Hides the room and gives the mine back to the pilot's own eye.
func _put_away() -> void:
	own_view.release()
	if room != null and is_instance_valid(room) and room.visible:
		room.show_room(null, _state, 0.0)
	if picture != null and is_instance_valid(picture) and picture.is_watching():
		picture.stop()
