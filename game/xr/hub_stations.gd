class_name HubStations
extends HubStationsBase

## The hub's pages on the stations of the home base room (#1299, CRW-2, CRF-3,
## CRF-4, RUN-8, decision record 0012), in place of the flat `HubPanel`. The
## pilot chooses a station with the right stick's left and right (wrapping) or
## by pointing the aim at it, and A uses it; inside, the stick and A act as
## `HubStationSteps` says (on the Workbench the stick flips pages and only the
## aim selects, #1771). Every press is a dev menu named action (decision record
## 0009, PLT-5); a held stick repeats at the template's pace (`HubStickRepeat`).
##
## The station in use shows its window of rows, the selected row's note (#1300)
## and its drawing: the Workbench's tree or Locker (#1367, #1413), the boards
## (#1368); the aim picks on it (`HubStationPoint`). The Fitting Bay has no
## screen: the ship and the dialog over its pins are it (`HubFitDialog`, #3089).
## It names no meta class and calls the hub text by method name (`HUB_METHODS`),
## writes no simulation state (MP-2), reads no comfort setting (ARC-3) and
## moves no camera (CMF-8; #1359, `HubStationScreen`). What it holds and
## shows (the ids, screens, drawings and their getters) is `HubStationsBase` (#2031).

const NODE_NAME: String = "HubStations"
## The hub text's methods the stations call.
const HUB_METHODS: Array[String] = ["lines", "selected_line", "selected", "press", "move", "choose_station",
	"leave_station", "rows_shown", "first_shown", "note"]
## How far the aim may pass from a screen's centre and point at it; screens stand 0.45 m apart.
const POINT_RADIUS_M: float = 0.2
## Longer than any screen takes to come forward or go back.
const SETTLE_SECONDS: float = 10.0
## The hub text's action that builds the selected Workbench upgrade.
const BUILD_ACTION: String = "craft"


## Puts a screen on each station of `room`; a room that was not built gives none.
func _init(room: HubRoom, look: Dictionary = HubPanelLook.load_file(),
		screen: Dictionary = HubScreenLook.load_file()) -> void:
	name = NODE_NAME
	visible = false
	_room = room
	_screen_look = screen
	stepper = HubStickRepeat.new(_template)
	aim_point = HubStationPoint.new(_template)
	if room == null or not room.is_built():
		return
	_icons = HubIcons.load_file()
	var points: Dictionary[String, Vector3] = room.station_points()
	door = HubDoorPanel.on(room, screen)
	for station: Dictionary in room.spec.stations:
		var id: String = station["id"]
		var mesh: Node3D = room.get_node_or_null("Station_%s/Screen" % id) as Node3D
		var elsewhere: bool = (id == HubDoorPanel.STATION and door != null) or HubRoomParts.is_free(station)
		if not points.has(id) or (mesh == null and not elsewhere):
			continue
		ids.append(id)
		_labels[id] = station["label"]
		_points[id] = points[id]
		if mesh == null:
			continue  # The hangar door's wall is its screen (#2753), or the ship is (#3089).
		_screens[id] = HubStationScreen.new(look, HubRoom.LAYER_BIT, screen)
		if HubRoomWallStation.is_open(station):
			_screens[id].stay_open()
		_screens[id].set_eye(HubScreenMeasure.in_space_of(mesh, room).affine_inverse() * Vector3.ZERO)
		mesh.add_child(_screens[id])
	signs = HubStationSigns.new(room, ids)
	billboard = HubLogBillboard.on(room, _icons, screen)
	var by_the_pilot: Array = _screens.values().filter(func(each: HubStationScreen) -> bool: return not each.stays_open)
	if not by_the_pilot.is_empty():  # Never the board in the tavern: what warms there is out of sight (#3065).
		keep = HubStationKeep.new(by_the_pilot[0], look, screen, _icons, HubRoom.LAYER_BIT)


func _process(delta: float) -> void:
	ViewPartTimes.begin()
	advance(delta)
	ViewPartTimes.lap(&"hub_stations")


## Moves every screen `seconds` on: the one in use forward, the others back.
func advance(seconds: float) -> void:
	stepper.advance(seconds)
	aim_point.advance(seconds)
	for id: String in _screens:
		_screens[id].advance(seconds)
	if keep != null:
		keep.advance(seconds)


## Shows `p_hub` (an object with every method in `HUB_METHODS`), choosing a
## station from the first. A button held while it opens counts only once let
## go and pressed again, so the press that opened the hub cannot act in it.
## With `spread`, the stations' pictures are built over the next frames, one
## `build_on` each (#1567), and the stick, A and the aim do nothing until they
## are (`opening`); otherwise all at once, here.
func open(p_hub: Object, spread: bool = false) -> void:
	for method: String in HUB_METHODS:
		assert(p_hub.has_method(method), "the hub stations need a hub text with %s()" % method)
	hub = p_hub
	hub.call("leave_station")
	in_use = ""
	highlighted = 0
	at_stand = false
	_reason = ""
	_pointed = ""
	stepper.hold_all()
	visible = true
	if keep == null:
		_refresh()
	elif spread:
		keep.begin(self, _views.values(), _refresh, _refresh_row)  # Under the arrival fade: nothing is made once the pilot looks.
	else:
		keep.prepare(self, _views.values(), _refresh)
		_refresh()


## Whether the stations' pictures are still being built as the base opens;
## the arrival fade waits for it (`HubLaunch.advance`).
func opening() -> bool:
	return keep != null and keep.walking()


## One frame of the opening walk, within the look's budget. True once it is
## done: the stations show choosing, and a button held through the walk
## counts only once let go and pressed again.
func build_on() -> bool:
	if not opening():
		return true
	if not keep.walk():
		return false
	stepper.hold_all()
	_refresh()
	return true


## Shows the hub text of another base, or the pilot's own again, in place of
## the one shown (#3293): choosing, at the stop `chosen` or the first, among the
## stations `only` (all when empty). Draws nothing; the caller redraws.
func change_hub(p_hub: Object, only: Array[String], chosen: String = "") -> void:
	hub.call("leave_station")
	hub = p_hub
	in_use = ""
	_reason = ""
	_pointed = ""
	stepper.hold_all()
	offer_only(only)
	var to_stand: bool = stand != null and stand.offered and chosen == stand.id
	choose_stop(ids.size() if to_stand else maxi(ids.find(chosen), 0))
	if not only.is_empty():
		for drawn: Node3D in _views.values():
			if drawn is HubBoardView:
				(drawn as HubBoardView).mark_guests()


func close() -> void:
	if keep != null:
		keep.stop()
	visible = false
	in_use = ""
	if dialog() != null:
		dialog().visible = false
	if hub != null:
		hub.call("leave_station")
	for id: String in _screens:
		_screens[id].show_title(_labels[id], false)
	for drawn: Node3D in _views.values():
		drawn.visible = false
	signs.show_for("")
	advance(SETTLE_SECONDS)  # Reopened, every screen starts at rest.


## One frame of named actions, as `HubPanel.update`, through the stepper: a push counts on
## its frame, a held step repeats (never stick left's way back, nor a page flip); the act
## and result are `HubStationSteps.act`'s. A frame with no press reads one set a build left stale (#1993).
func update(held: Dictionary) -> Dictionary:
	if not visible or hub == null or not has_stations() or opening():
		return {}
	var acted: String = stepper.read(held, HubPanel.ROW_STEPS.keys() if in_use != "" else HubPanel.PAGE_STEPS.keys())
	last_acted = acted
	if acted == "":
		if hub.has_method("renew_next"):
			hub.call("renew_next")
		return {}
	var result: Dictionary = HubStationSteps.act(self, acted)
	_reason = str(result.get("reason", ""))  # Any input clears the last refusal.
	if _reason == "" and str((result.get("pressed", {}) as Dictionary).get("action", "")) == BUILD_ACTION:
		_refresh_row()  # A build changes none of the room's shared pictures (#2585).
	else:
		_refresh()
	return result


## The aim ray in the room's space, from `origin` along `direction`, while choosing: the station it
## newly points at becomes highlighted, so a still hand does not undo a stick step; the station or "".
## Inside a station it picks what it points at (a mount, #1776, or a choice at it, #3039) and returns that.
func point(origin: Vector3, direction: Vector3) -> String:
	if opening():
		return ""
	if visible and in_use != "":
		return _point_in_station(origin, direction)
	if not visible:
		return ""
	var id: String = aimed(origin, direction)
	if at_stand:
		_pointed = id
		return ""  # There the hand means miners: only the stick leads back, not a station behind the wall.
	if id != _pointed and id != "":
		choose_stop(ids.find(id) if ids.has(id) else ids.size())
		_refresh()
	_pointed = id
	return id


## `HubStationAim.pick`, under the name the aim's callers know.
static func pick(origin: Vector3, direction: Vector3, points: Dictionary[String, Vector3], radius: float) -> String:
	return HubStationAim.pick(origin, direction, points, radius)


## Draws every screen again from the hub text and the hand mode, as a press would.
func redraw() -> void:
	if visible and hub != null and not opening():
		_refresh()


## `HubStationPoint` picks, holds and selects; a new selection is drawn.
func _point_in_station(origin: Vector3, direction: Vector3) -> String:
	if aim_point.point(hub, in_use, _views.get(in_use, null), _room, origin, direction):
		_refresh()
	return aim_point.pointed


func _refresh() -> void:
	signs.show_for(in_use)
	_say_outside()
	HubLogBillboard.draw_from(billboard, hub)
	_draw_door()
	HubShipMounts.draw_in(_room, hub, _screen_look)  # The slots' mounts on the cradle ship (#1776).
	HubFitFloat.draw_in(_room, hub, _screen_look)  # What fits the slot chosen, under its mount (#3039).
	HubFitDialog.draw_in(self, str(_labels.get(HubFitDialog.STATION, "")), _reason, AimHand.hand_on(get_parent()), _screen_look,
		_template)  # What it holds beside its replacement, over the mount (#3089).
	for id: String in _screens:
		if id != in_use:
			var chosen: bool = in_use == "" and id == highlighted_id()
			if not HubStationDraw.at_rest(_views, _screens[id], id, _labels[id], chosen, hub, _template, _icons, _screen_look):
				_screens[id].show_title(_labels[id], chosen)
				if _views.has(id):
					_views[id].visible = false
			if HubStationCues.of(_screens[id]) != null:
				HubStationCues.of(_screens[id]).hide_cues()
	_refresh_in_use()


## The hangar door's wall, the launch station's screen (#2753): its buttons, its
## frame and cue words as a console's, and the sign over it naming the run that waits.
func _draw_door() -> void:
	HubDoorPanel.draw_from(door, hub, _reason)
	if door == null:
		return
	signs.say(HubDoorPanel.STATION, door.main_text())
	if door.main_text() == "":
		signs.hide_sign(HubDoorPanel.STATION)  # Another pilot's door offers nothing (#3293).
	var used: bool = in_use == HubDoorPanel.STATION
	door.marks().show_for(in_use == "" and highlighted_id() == HubDoorPanel.STATION, used, AimHand.hand_on(get_parent()))


## The opening walk's drawing of a station's later rows (#2463), and a build's
## (#2585). Neither a Workbench row (its tree or Parts Locker) nor a build
## changes what the room's shared pictures or the other stations show, so only
## the Workbench is drawn; a Fitting Bay row moves the cradle ship's selected
## mount and its dialog, and a launch or resume row the
## door's selected button, so those still draw everything.
func _refresh_row() -> void:
	if _views.get(in_use, null) is HubTreeView:
		_refresh_in_use()
	else:
		_refresh()


## Draws only the station in use: its rows, note, drawing and cues.
func _refresh_in_use() -> void:
	if not _screens.has(in_use):
		return
	var id: String = in_use
	var first: int = hub.call("first_shown")
	var drawing: Dictionary = hub.call("drawing") if hub.has_method("drawing") else {}
	_screens[id].text_floor_m = float(drawing.get("text_floor_m", -INF))
	var face: Vector2 = HubStationList.lay_rows(_screens[id], drawing, _template)  # A list keeps to the template (#1669).
	if HubTreePicture.fills(drawing):  # The tree quiets the rows at once: list and lay none (#2509).
		_screens[id].show_rows(_labels[id], [], -1, "", _reason)
	else:
		var lines: Array[String] = []
		lines.assign(hub.call("lines"))
		var rows: Array[String] = HubStationDraw.rows_for(drawing, lines.slice(1 + first, 1 + first + int(hub.call("rows_shown"))))
		var chosen: int = int(hub.call("selected_line")) - 1 - first
		_screens[id].show_rows(_labels[id], rows, chosen, HubStationList.note_for(drawing, str(hub.call("note"))), _reason)
	if HubCrewPicture.fills(drawing) and str(drawing.get("opening", "")) != "":
		_screens[id].show_heading(drawing["opening"])  # Under the title; the figures hide the rows (#2530).
	HubStationDraw.draw(_views, _screens[id], id, first, drawing, face, _template, _icons, _screen_look)
	# The confirm and back cues, in the template's one place; the rig above holds the hand mode (#1663).
	HubStationCues.on(_screens[id], _template, _screen_look, HubRoom.LAYER_BIT).show_for(AimHand.hand_on(get_parent()))
