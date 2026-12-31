class_name CoopWatchSeat
extends RefCounted

## One headset of a co-op game with its end screens and its control room, run in the
## order of the main scene's frame (`MainFrame`), for the watching tests (#3198).

var world: Node3D = Node3D.new()
var rig: Node3D = Node3D.new()
var camera: Camera3D = Camera3D.new()
var ships_view: OtherShipsView = OtherShipsView.new()
var recentre: HeadRecentre = HeadRecentre.new()
var session: LocalSession = null
var destroyed: DestroyedWiring = null
var flight: CoopFlight = null
var menu_open: bool = false
## The dark over the eyes this frame, and what the controls left for flying.
var alpha: float = 0.0
var passed: Dictionary = {}
## Frames on which the pilot's own view had no mine in it, and the first on which it had
## one behind the whole room or none beside it, or "" (#3256).
var frames_without_mine: int = 0
var wrong_view: String = ""
var watch: CoopWatchWiring:
	get: return destroyed.watch


func _init(p_session: LocalSession, p_destroyed: DestroyedWiring = null) -> void:
	session = p_session
	rig.name = "XRRig"
	camera.name = "Camera"
	rig.add_child(camera)
	world.add_child(rig)
	world.add_child(ships_view)
	destroyed = p_destroyed
	if destroyed == null:
		destroyed = DestroyedWiring.new()
		destroyed.attach(rig, null, null)
		destroyed.escape.in_coop = true


## One frame after the session advanced. `updated` when the end screens were already.
func frame(values: Dictionary = {}, updated: bool = false) -> void:
	passed = watch.read(values, AimHand.RIGHT)
	if not updated:
		destroyed.read_buttons(passed.get("buttons", {}))
		destroyed.update(session, ShipState.TICK_DT, recentre, false)
	alpha = destroyed.fade_alpha()
	watch.update(world, session, flight, destroyed, ships_view, RigViews.head_point(recentre), false, menu_open,
		ShipState.TICK_DT)
	ships_view.show_ships(session.previous_others(), session.current_others(), session.interpolation_fraction)
	judge_view()


## Holds what the pilot's camera draws against the room as this frame is drawn.
func judge_view() -> void:
	var room: float = watch.room.opacity() if watch.room != null else 0.0
	var without: bool = camera.cull_mask == HubRoom.SHOWN_MASK
	frames_without_mine += 1 if without else 0
	if wrong_view == "" and (without != (room >= 1.0) or not without and camera.cull_mask != WatchPictureMask.ALL_LAYERS):
		wrong_view = "with the room at %.2f the pilot's camera draws layers %x" % [room, camera.cull_mask]


## `wrong_view`, or that the mine never left the view and nothing was shown by it.
func view_problem() -> String:
	return wrong_view if wrong_view != "" or frames_without_mine > 0 else "the mine was never out of the pilot's view"


## What the pilot has before them: "room", "dark" or "words".
func sees() -> String:
	if watch.room != null and watch.room.visible:
		return "room" if alpha >= 1.0 else "a room in a view %.2f dark" % alpha
	return "dark" if alpha >= 1.0 else "words"


func free_nodes() -> void:
	world.free()
