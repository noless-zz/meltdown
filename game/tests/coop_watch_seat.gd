class_name CoopWatchSeat
extends RefCounted

## One headset of a co-op game with its end screens and its control room, run in the
## order of the main scene's frame (`MainFrame`), for the watching tests (#3198).

var world: Node3D = Node3D.new()
var rig: Node3D = Node3D.new()
var ships_view: OtherShipsView = OtherShipsView.new()
var recentre: HeadRecentre = HeadRecentre.new()
var session: LocalSession = null
var destroyed: DestroyedWiring = null
var flight: CoopFlight = null
var menu_open: bool = false
## The dark over the eyes this frame, and what the controls left for flying.
var alpha: float = 0.0
var passed: Dictionary = {}
var watch: CoopWatchWiring:
	get: return destroyed.watch


func _init(p_session: LocalSession, p_destroyed: DestroyedWiring = null) -> void:
	session = p_session
	rig.name = "XRRig"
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


## What the pilot has before them: "room", "dark" or "words".
func sees() -> String:
	if watch.room != null and watch.room.visible:
		return "room" if alpha >= 1.0 else "a room in a view %.2f dark" % alpha
	return "dark" if alpha >= 1.0 else "words"


func free_nodes() -> void:
	world.free()
