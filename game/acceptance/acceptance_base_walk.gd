class_name AcceptanceBaseWalk
extends RefCounted

## Walking the home base as a pilot would, for the checks that drive it
## (#1992): scripted stick, A and aiming-hand values go through the scene's own
## `apply_controls` and `advance_frame`, a frame at a time. Split from
## `AcceptanceCraftAndFitCheck`, which extends it, to keep that file short: the
## many base checks that call these as `AcceptanceCraftAndFitCheck.<name>` still
## reach them through it.

const FRAME: float = 1.0 / 72.0
## Stick moves and page turns tried before a row counts as missing.
const MAX_MOVES: int = 200
## More frames than the stations' opening walk takes at one drawing a frame (#1567).
const OPENING_FRAMES_MAX: int = 2000
## Frames a hop between two stations' places may take: both fades and a margin (#1772).
const HOP_FRAMES_MAX: int = 400
## Longer than any launch fade file's glow and fade out (`LaunchFade.RANGES`).
const LAUNCH_SECONDS: float = 7.0
const STICK_DOWN: Vector2 = Vector2(0.0, -1.0)
const STICK_RIGHT: Vector2 = Vector2(1.0, 0.0)
const STICK_LEFT: Vector2 = Vector2(-1.0, 0.0)
const STICK_UP: Vector2 = Vector2(0.0, 1.0)
const A: Dictionary = {DestroyedWiring.RESTART_BUTTON: true}


## In the room, goes back to choosing if a station is in use, steps the stick
## right until station `id` is highlighted and presses A. False when it is not
## reached or not taken into use.
static func choose_station(main: Node, hub: HubWiring, id: String) -> bool:
	if not hub.is_open() or hub.stations == null:
		return false
	wait_opened(main, hub)
	leave_station(main, hub)
	for i: int in hub.stations.ids.size():
		if hub.stations.highlighted_id() == id:
			break
		step_station(main, hub)
	if hub.stations.highlighted_id() != id:
		return false
	var pointing: bool = hub.walking.free_for(hub.hop)
	if pointing:  # The hand stays on the station while A is pressed: pointing no longer hops there (#1862).
		aim_at(hub, id)
	_tap(main, A, Vector2.ZERO)
	if pointing:
		AimHand.clear_scripted(hub.aiming.rig)
	wait_hopped(main, hub)
	return hub.stations.in_use == id


## Chooses the next station in the stick's order as the pilot would: stick
## right, or on presets 2 to 4, where that stick turns the walking pilot
## (#1774), by pointing the aiming hand at it for a frame.
static func step_station(main: Node, hub: HubWiring) -> void:
	if not hub.walking.free_for(hub.hop):
		_tap(main, {}, STICK_RIGHT)
		return
	var stations: HubStations = hub.stations
	var next: String = stations.ids[(stations.highlighted + 1) % stations.ids.size()]
	aim_away(main, hub)
	aim_at(hub, next)
	_frame(main, {}, Vector2.ZERO)
	AimHand.clear_scripted(hub.aiming.rig)


## Scripts the aiming hand at station `id` until `AimHand.clear_scripted`, headset too.
static func aim_at(hub: HubWiring, id: String) -> void:
	var hand_at: Vector3 = hub.room.transform * (hub.room.pilot_eye * Vector3(0.2, -0.4, -0.3))
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), AcceptanceAimProbe.aim(hand_at,
		hub.room.transform * hub.room.station_points()[id]), true)


## Points the aiming hand straight up from the pilot's eye for a frame, at no
## station and no node, as a hand coming up to a screen does. A station or node
## is chosen by the aim only when the aim newly reaches it, and the hub keeps
## what the aim was last on across visits, so a step after one that ended on
## the same node would otherwise point at it in vain (#1854). Scripted for the
## headset too (`AimHand.script_pose`), like every aim of these steps.
static func aim_away(main: Node, hub: HubWiring) -> void:
	var eye: Transform3D = hub.room.transform * hub.room.pilot_eye
	AimHand.script_pose(hub.aiming.rig, hub.aiming.hand(), Transform3D(Basis.looking_at(Vector3.UP, Vector3.BACK),
		eye.origin), true)
	_frame(main, {}, Vector2.ZERO)
	AimHand.clear_scripted(hub.aiming.rig)


## Stick left until no station is in use: the Workbench flips back through
## its pages first (#1771), the Fitting Bay steps back to its ship.
static func leave_station(main: Node, hub: HubWiring) -> void:
	for i: int in HubStationSelect.FLIPS_MOST:
		if not hub.is_open() or hub.stations == null or hub.stations.in_use == "":
			return
		_tap(main, {}, STICK_LEFT)


## Inside the station in use, moves the stick from the top row down until the
## selected row does `want` and presses A on it. False when no row does. A fit
## or move in the Fitting Bay's ship (#1366) first takes its slot, as a pilot
## would, and steps back to the ship if the slot does not offer it.
static func press_in_station(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	if AcceptanceBenchPick.applies(hub):  # The Workbench: flip its pages, point at the node (#1771).
		return AcceptanceBenchPick.press(main, hub, want)
	if _press_from_top(main, hub, want):
		return true
	var slot: Dictionary = {"action": HubFitBay.ACTION_SLOT, "slot": want.get("slot", "")}
	if not want.has("slot") or not _press_from_top(main, hub, slot):
		return false
	if _press_from_top(main, hub, want):
		return true
	_tap(main, {}, STICK_LEFT)  # Back to the ship, still in the station.
	return false


static func _press_from_top(main: Node, hub: HubWiring, want: Dictionary) -> bool:
	for i: int in MAX_MOVES:
		var before: int = hub.text.selected_line()
		_tap(main, {}, STICK_UP)
		if hub.text.selected_line() == before:
			break
	for i: int in MAX_MOVES:
		if not hub.is_open():
			return false
		if hub.text.selected() == want:
			_tap(main, A, Vector2.ZERO)
			_finish_launch(main, hub)
			return true
		var line: int = hub.text.selected_line()
		_tap(main, {}, STICK_DOWN)
		if hub.text.selected_line() == line:
			return false
	return false


## A pressed launch leaves once its glow and fade out are over (#1396): flies
## frames until it has, so a press on the launch row returns with the hub left.
static func _finish_launch(main: Node, hub: HubWiring) -> void:
	for i: int in ceili(LAUNCH_SECONDS / FRAME):
		if not hub.launching.is_launching():
			return
		_frame(main, {}, Vector2.ZERO)


## A frame with nothing held, then one with `buttons` and `stick` held.
static func _tap(main: Node, buttons: Dictionary, stick: Vector2) -> void:
	_frame(main, {}, Vector2.ZERO)
	_frame(main, buttons, stick)


## Flies idle frames until the pilot stands at the chosen station's place and
## the hop's cover is clear (#1772), as the pilot waits. True once it is. The
## first frame is always flown: on presets 2 to 4 the hop starts after A (#1862).
static func wait_hopped(main: Node, hub: HubWiring) -> bool:
	_frame(main, {}, Vector2.ZERO)
	for i: int in HOP_FRAMES_MAX:
		if hub.hop == null or (not hub.hop.hopping() and hub.launching.cover <= 0.0):
			return true
		_frame(main, {}, Vector2.ZERO)
	return false


## Flies idle frames while the stations' pictures are still being built as
## the base opens (#1567), and while the room is still covered by the docking
## scene and its fade in (#1826): the stick and A do nothing until then, as
## for the pilot. True once they would.
static func wait_opened(main: Node, hub: HubWiring) -> bool:
	for i: int in OPENING_FRAMES_MAX:
		if not _opening(hub):
			return true
		_frame(main, {}, Vector2.ZERO)
	return not _opening(hub)


static func _opening(hub: HubWiring) -> bool:
	return (hub.stations != null and hub.stations.opening()) or hub.launching.holding()


static func _frame(main: Node, buttons: Dictionary, stick: Vector2) -> void:
	var values: Dictionary = ControllerSampler.idle_values()
	values["buttons"] = buttons
	values["right_stick"] = stick
	main.call("apply_controls", values)
	main.call("advance_frame", FRAME)

