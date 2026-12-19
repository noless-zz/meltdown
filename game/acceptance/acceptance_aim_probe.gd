class_name AcceptanceAimProbe
extends RefCounted

## The places the `aim_ray_targets` check (#1520, CRW-2, RUN-1, PLT-5, DEV-6)
## points at, one hand mode at a time, on the real scene. In each place the
## pointing hand (`AimHand`) is scripted at an entry and the other hand at a
## different one; after one frame through the scene's own `apply_controls` and
## `advance_frame`, the selection must have picked the pointing hand's entry and
## the rig's aim ray (`XRRig.point_ray`, as the rig calls it every frame) must
## end with its dot across from that entry. Then the other hand's stick and
## lower button must do nothing there (#1496). Split from the check so each file
## stays short.
##
## It only scripts poses and controller values and reads what the scene drew;
## the only state it sets is what the pilot could, through the controls.

## How far the ray's end may sit from where it should, in metres.
const EPSILON_M: float = 0.001
const FRAME: float = 1.0 / 60.0
const DOWN: Vector2 = Vector2(0.0, -1.0)
const RIGHT_PUSH: Vector2 = Vector2(1.0, 0.0)
const LEFT_PUSH: Vector2 = Vector2(-1.0, 0.0)


static func other(hand: String) -> String:
	return AimHand.LEFT if hand == AimHand.RIGHT else AimHand.RIGHT


## The pointing hand sits right of the centre right-handed and left of it left-handed.
static func side(hand: String, metres: float) -> float:
	return -metres if hand == AimHand.LEFT else metres


## An aim pose at `from` looking at `target`.
static func aim(from: Vector3, target: Vector3) -> Transform3D:
	var along: Vector3 = (target - from).normalized()
	var up: Vector3 = Vector3.UP if absf(along.dot(Vector3.UP)) < 0.99 else Vector3.BACK
	return Transform3D(Basis.looking_at(along, up), from)


## One frame with `hand`'s stick at `stick` and, with `confirm`, its lower button down.
static func frame(main: Node, hand: String = AimHand.RIGHT, stick: Vector2 = Vector2.ZERO, confirm: bool = false) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values[AimHand.stick_name(hand)] = stick
	values["buttons"] = {AimHand.confirm_button(hand): true} if confirm else {}
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)


## One frame with `hand`'s trigger pulled fully, then one with it released (#1538).
static func pull(main: Node, hand: String) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values[hand + "_trigger"] = 1.0
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)
	frame(main)


## Draws the rig's ray for this frame's pose, then: "" when its dot shows on
## the ray across from `target` (in the rig's space), or why not.
static func ray_problem(rig: Node, target: Vector3, what: String) -> String:
	rig.call("point_ray")
	return ray_off(rig.call("aim_ray") as AimRay, AimHand.pose_on(rig)["aim"], target, what)


## "" when `ray`, drawn from `aimed`, shows its dot on the ray across from
## `target` (both in the ray's parent's space), or why not.
static func ray_off(ray: AimRay, aimed: Transform3D, target: Vector3, what: String) -> String:
	if ray == null or not ray.shows_dot():
		return "pointing at %s the ray shows no dot" % what
	var along: Vector3 = -aimed.basis.z.normalized()
	var end: Vector3 = ray.end_point()
	var off_ray: float = (end - aimed.origin).cross(along).length()
	var off_target: float = absf((target - end).dot(along))
	if off_ray > EPSILON_M or off_target > EPSILON_M:
		return "pointing at %s the ray ends at %s, not across from it at %s" % [what, end, target]
	return ""


## The shaft choice: every offered shaft, then the other hand's stick and lower button.
static func shaft_problem(main: Node, rig: Node, choice: ShaftChoiceWiring, hand: String) -> String:
	var kinds: Array[String] = choice.model.kinds.slice(0, choice.model.shaft_count)
	var panel: ShaftPanel = choice.panel
	for i: int in kinds.size():
		var target: Vector3 = panel.transform * panel.entry_points()[kinds[i]]
		var decoy: Vector3 = panel.transform * panel.entry_points()[kinds[(i + 1) % kinds.size()]]
		AimHand.script_pose(rig, hand, aim(panel.transform * Vector3(side(hand, 0.15), -0.35, 0.6), target))
		AimHand.script_pose(rig, other(hand), aim(panel.transform * Vector3(side(hand, -0.15), -0.35, 0.6), decoy))
		frame(main)
		if choice.model.selected() != kinds[i]:
			return "pointing at shaft %s picked %s" % [kinds[i], choice.model.selected()]
		var problem: String = ray_problem(rig, target, "shaft %s" % kinds[i])
		if problem != "":
			return problem
	AimHand.clear_scripted(rig)
	var highlight: int = choice.model.highlight
	frame(main, other(hand), DOWN)
	frame(main)
	if choice.model.highlight != highlight:
		return "the other hand's stick moved the shaft highlight"
	frame(main, other(hand), Vector2.ZERO, true)
	frame(main)
	if not choice.is_open():
		return "the other hand's lower button took a shaft"
	return ""


## The base's stations: each station, then the other hand's stick and lower button.
static func stations_problem(main: Node, rig: Node, hub: HubWiring, hand: String) -> String:
	var stations: HubStations = hub.stations
	var room: HubRoom = hub.room
	var points: Dictionary[String, Vector3] = room.station_points()
	for i: int in stations.ids.size():
		var id: String = stations.ids[i]
		AcceptanceCraftAndFitCheck.wait_hopped(main, hub)  # The room moves at a hop's cut (#1772).
		# The launch station's ray lands on the hangar door's wall itself (#2753).
		var at: Vector3 = HubScreenMeasure.in_space_of(stations.door, room).origin if id == HubDoorPanel.STATION else points[id]
		var target: Vector3 = room.transform * at
		var decoy: Vector3 = room.transform * points[stations.ids[(i + 1) % stations.ids.size()]]
		AimHand.script_pose(rig, hand, aim(room.transform * Vector3(side(hand, 0.2), -0.4, -0.3), target))
		AimHand.script_pose(rig, other(hand), aim(room.transform * Vector3(side(hand, -0.2), -0.4, -0.3), decoy))
		frame(main)
		if stations.highlighted_id() != id:
			return "pointing at station %s highlighted %s" % [id, stations.highlighted_id()]
		var problem: String = ray_problem(rig, target, "station %s" % id)
		if problem != "":
			return problem
	AimHand.clear_scripted(rig)
	var highlighted: String = stations.highlighted_id()
	frame(main, other(hand), RIGHT_PUSH)
	frame(main)
	if stations.highlighted_id() != highlighted:
		return "the other hand's stick stepped the stations"
	frame(main, other(hand), Vector2.ZERO, true)
	frame(main)
	if stations.in_use != "":
		return "the other hand's lower button took %s into use" % stations.in_use
	return ""


## The Fitting Bay: pointed at and entered with the pointing hand (its lower
## button, or with `by_trigger` its trigger, #1538), then every slot it draws,
## then left with the pointing hand's stick. Returns the problem and how many
## slots were pointed at.
static func bay_problem(main: Node, rig: Node, hub: HubWiring, hand: String, by_trigger: bool = false) -> Array:
	var stations: HubStations = hub.stations
	var room: HubRoom = hub.room
	var bay: Vector3 = room.transform * room.station_points()[HubFitBay.STATION]
	AimHand.script_pose(rig, hand, aim(room.transform * Vector3(side(hand, 0.2), -0.4, -0.3), bay))
	frame(main)
	if by_trigger:
		pull(main, hand)
	else:
		frame(main, hand, Vector2.ZERO, true)
	AimHand.clear_scripted(rig)
	frame(main)
	if stations.in_use != HubFitBay.STATION:
		return ["the pointing hand's %s on the Fitting Bay took '%s' into use"
			% ["trigger" if by_trigger else "lower button", stations.in_use], 0]
	stations.advance(HubStations.SETTLE_SECONDS)  # Its screen comes forward, as frames in the tree would move it.
	var view: HubFittingView = stations.view(HubFitBay.STATION)
	if view == null or view.slot_nodes.is_empty():
		return ["the Fitting Bay draws no slots to point at", 0]
	var problem: String = ""
	for slot: String in view.slot_nodes:
		var at: Transform3D = HubScreenMeasure.in_space_of(view.slot_nodes[slot], room)
		var facing: Vector3 = at.basis.z.normalized()
		AimHand.script_pose(rig, hand, room.transform * aim(at.origin + facing * 0.6, at.origin))
		frame(main)
		var picked: String = picked_slot(hub)
		if picked != slot:
			problem = "pointing at slot %s in the Fitting Bay picked '%s'" % [slot, picked]
		else:
			problem = ray_problem(rig, room.transform * at.origin, "slot %s" % slot)
		if problem != "":
			break
	AimHand.clear_scripted(rig)
	frame(main, hand, LEFT_PUSH)
	frame(main)
	stations.advance(HubStations.SETTLE_SECONDS)
	if problem == "" and stations.in_use != "":
		problem = "the pointing hand's stick left did not leave the Fitting Bay"
	return [problem, view.slot_nodes.size()]


## The slot the Fitting Bay's drawing shows selected, or "".
static func picked_slot(hub: HubWiring) -> String:
	var drawing: Dictionary = hub.text.drawing() if hub.text != null else {}
	for slot: Dictionary in drawing.get("slots", []):
		if bool(slot.get("selected", false)):
			return str(slot["slot"])
	return ""


## The open dev menu: every shown row of its top list, last first, so each
## move is the pointing hand's.
static func menu_problem(main: Node, rig: Node, menu: DevMenu, hand: String) -> String:
	var shown: int = menu.shown_rows().size()
	if shown == 0:
		return "the open menu shows no rows"
	for step: int in shown:
		var line: int = shown - 1 - step
		var decoy: int = (line + 1) % shown
		var target: Vector3 = menu.transform * Vector3(0.0, menu.shown_rows()[line].position.y, 0.0)
		var elsewhere: Vector3 = menu.transform * Vector3(0.0, menu.shown_rows()[decoy].position.y, 0.0)
		var aimed: Transform3D = aim(menu.transform * Vector3(side(hand, 0.15), -0.25, 0.3), target)
		AimHand.script_pose(rig, hand, aimed)
		AimHand.script_pose(rig, other(hand), aim(menu.transform * Vector3(side(hand, -0.15), -0.25, 0.3), elsewhere))
		frame(main)
		var want: int = menu.model.rows.visible_rows()[line]
		if menu.model.selected != want:
			return "pointing at menu line %d highlighted row %d, not %d" % [line, menu.model.selected, want]
		var landed: Variant = DevMenuPoint.hit(menu, aimed)
		if not landed is Vector3:
			return "the menu's own pick finds no row at line %d" % line
		var problem: String = ray_problem(rig, landed as Vector3, "menu line %d" % line)
		if problem != "":
			return problem
	AimHand.clear_scripted(rig)
	return ""


## Points at the open menu's Close row and pulls the pointing hand's trigger
## (#1538): "" once the menu has closed, else what went wrong. The other hand's
## trigger is pulled first and must close nothing. `pull_with`, when given, is
## `func(main, hand)` in place of `pull` here (the `trigger_selects` test).
static func menu_close_by_trigger(main: Node, rig: Node, menu: DevMenuWiring, hand: String,
		pull_with: Callable = Callable()) -> String:
	var pulling: Callable = pull_with if pull_with.is_valid() else pull
	var shown: int = menu.menu.shown_rows().size()
	for line: int in shown:
		var target: Vector3 = menu.menu.transform * Vector3(0.0, menu.menu.shown_rows()[line].position.y, 0.0)
		AimHand.script_pose(rig, hand, aim(menu.menu.transform * Vector3(side(hand, 0.15), -0.25, 0.3), target))
		frame(main)
		if menu.menu.model.kind() != DevMenuSpec.KIND_CLOSE:
			continue
		pulling.call(main, other(hand))
		if not menu.is_open():
			return "the other hand's trigger confirmed Close"
		pulling.call(main, hand)
		AimHand.clear_scripted(rig)
		return "" if not menu.is_open() else "the pointing hand's trigger on Close left the menu open"
	AimHand.clear_scripted(rig)
	return "the open menu shows no Close row to point at"
