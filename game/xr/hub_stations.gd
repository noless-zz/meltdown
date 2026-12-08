class_name HubStations
extends Node3D

## The hub's pages on the stations of the home base room (#1299, CRW-2, CRF-3,
## CRF-4, RUN-8, decision record 0012), in place of the flat `HubPanel`. The
## pilot chooses a station with the right stick's left and right (wrapping) or
## by pointing the aim at it, and A uses it; inside, the stick and A act as
## `HubStationSteps` says (on the Workbench the stick flips pages and only the
## aim selects, #1771). Every press is a dev menu named action (decision record
## 0009, PLT-5); a held stick repeats at the template's pace (`HubStickRepeat`).
##
## The station in use shows its window of rows, the selected row's note (#1300)
## and its drawing: the bay's ship (#1366), the Workbench's tree or Locker
## (#1367, #1413), the boards (#1368); the aim picks on it (`HubStationPoint`).
## It names no meta class and calls the hub text by method name (`HUB_METHODS`),
## writes no simulation state (MP-2), reads no comfort setting (ARC-3) and
## moves no camera (CMF-8; #1359, `HubStationScreen`).

const NODE_NAME: String = "HubStations"
## The hub text's methods the stations call.
const HUB_METHODS: Array[String] = ["lines", "selected_line", "selected", "press", "move", "choose_station",
	"leave_station", "rows_shown", "first_shown", "note"]
## How far the aim may pass from a screen's centre and point at it; screens stand 0.45 m apart.
const POINT_RADIUS_M: float = 0.2
## Longer than any screen takes to come forward or go back.
const SETTLE_SECONDS: float = 10.0

var hub: Object = null
## Station ids in the room's order, the order the stick steps through.
var ids: Array[String] = []
## Index into `ids` of the station that A would use.
var highlighted: int = 0
## The station in use, or "" while choosing.
var in_use: String = ""
## The named action the last `update` pressed, or "" (for `HubStationSounds`).
var last_acted: String = ""

var _labels: Dictionary[String, String] = {}
var _points: Dictionary[String, Vector3] = {}
var _screens: Dictionary[String, HubStationScreen] = {}
## Turns held actions into steps; time reaches it through `advance`.
var stepper: HubStickRepeat
var _reason: String = ""
var _pointed: String = ""
## The aim inside the station in use, held steady (#1710).
var aim_point: HubStationPoint
var _room: HubRoom
var _screen_look: Dictionary = {}
var _icons: HubIcons
## Station id to its drawing (a `HubFittingView`, `HubTreeView`, ...), made at its first drawing.
var _views: Dictionary[String, Node3D] = {}
## Draws every station once as the base opens (#1537); null without stations.
var keep: HubStationKeep = null
## The station template a list keeps to (`HubStationList`, #1669).
var _template: Dictionary = HubStationTemplate.load_file()
## The room's name signs, hidden while a station is in use (#1713).
var signs: HubStationSigns = HubStationSigns.new(null, [])
## The Logbook's wall billboard (#1773) and the hangar door's buttons (#1775), drawn whatever station is in use; null without.
var billboard: HubLogBillboard = null
var door: HubDoorPanel = null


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
	for station: Dictionary in room.spec.stations:
		var id: String = station["id"]
		var mesh: Node3D = room.get_node_or_null("Station_%s/Screen" % id) as Node3D
		if mesh == null or not points.has(id):
			continue
		ids.append(id)
		_labels[id] = station["label"]
		_points[id] = points[id]
		_screens[id] = HubStationScreen.new(look, HubRoom.LAYER_BIT, screen)
		_screens[id].set_eye(HubScreenMeasure.in_space_of(mesh, room).affine_inverse() * Vector3.ZERO)
		mesh.add_child(_screens[id])
	signs = HubStationSigns.new(room, ids)
	billboard = HubLogBillboard.on(room, _icons, screen)
	door = HubDoorPanel.on(room, screen)
	if has_stations():
		keep = HubStationKeep.new(_screens[ids[0]], look, screen, _icons, HubRoom.LAYER_BIT)


func _process(delta: float) -> void:
	advance(delta)


## Moves every screen `seconds` on: the one in use forward, the others back.
func advance(seconds: float) -> void:
	stepper.advance(seconds)
	aim_point.advance(seconds)
	for id: String in ids:
		_screens[id].advance(seconds)
	if keep != null:
		keep.advance(seconds)


## The screen on station `id`, or null.
func screen(id: String) -> HubStationScreen:
	return _screens.get(id, null)


## The room the stations hang in, whose space the aim is given in.
func room() -> HubRoom:
	return _room


func has_stations() -> bool:
	return not ids.is_empty()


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
	_reason = ""
	_pointed = ""
	stepper.hold_all()
	visible = true
	if keep == null:
		_refresh()
	elif spread:
		keep.begin(self, _views.values(), _refresh)  # Under the arrival fade: nothing is made once the pilot looks.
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


func close() -> void:
	if keep != null:
		keep.stop()
	visible = false
	in_use = ""
	if hub != null:
		hub.call("leave_station")
	for id: String in ids:
		_screens[id].show_title(_labels[id], false)
	for drawn: Node3D in _views.values():
		drawn.visible = false
	signs.show_for("")
	advance(SETTLE_SECONDS)  # Reopened, every screen starts at rest.


func highlighted_id() -> String:
	return ids[highlighted] if has_stations() else ""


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
	_refresh()
	return result


## The aim ray in the room's space, from `origin` along `direction`, while choosing: the station it
## newly points at becomes highlighted, so a still hand does not undo a stick step; the station or "".
## Inside a station it picks the slot (or mount, #1776) it points at and returns that.
func point(origin: Vector3, direction: Vector3) -> String:
	if opening():
		return ""
	if visible and in_use != "":
		return _point_in_station(origin, direction)
	if not visible:
		return ""
	var id: String = pick(origin, direction, _points, POINT_RADIUS_M)
	if id != _pointed and id != "":
		highlighted = ids.find(id)
		_refresh()
	_pointed = id
	return id


## `HubStationAim.pick`, under the name the aim's callers know.
static func pick(origin: Vector3, direction: Vector3, points: Dictionary[String, Vector3], radius: float) -> String:
	return HubStationAim.pick(origin, direction, points, radius)


## The lines on the station in use (title first), or the titles while choosing.
func texts() -> Array[String]:
	if in_use != "":
		return _screens[in_use].texts()
	var titles: Array[String] = []
	for id: String in ids:
		titles.append_array(_screens[id].texts())
	return titles


## The refused press's reason on the station in use, or "".
func reason_text() -> String:
	return _reason


## Draws every screen again from the hub text and the hand mode, as a press would.
func redraw() -> void:
	if visible and hub != null and not opening():
		_refresh()


## The confirm and back cues on station `id` (#1663), or null before it was first used.
func cues(id: String) -> HubStationCues:
	return HubStationCues.of(_screens.get(id, null))


## The Fitting Bay view on station `id`, or null when none was drawn there.
func view(id: String) -> HubFittingView:
	return _views.get(id, null) as HubFittingView


## The tech tree view on station `id`, or null when none was drawn there.
func tree_view(id: String) -> HubTreeView:
	return _views.get(id, null) as HubTreeView


## The board view on station `id` (Crew Quarters, Logbook; #1368), or null.
func board_view(id: String) -> HubBoardView:
	return _views.get(id, null) as HubBoardView


## `HubStationPoint` picks, holds and selects; a new selection is drawn.
func _point_in_station(origin: Vector3, direction: Vector3) -> String:
	if aim_point.point(hub, in_use, _views.get(in_use, null), _room, origin, direction):
		_refresh()
	return aim_point.pointed


func _refresh() -> void:
	signs.show_for(in_use)
	HubLogBillboard.draw_from(billboard, hub)
	HubDoorPanel.draw_from(door, hub)
	HubShipMounts.draw_in(_room, hub, _screen_look)  # The slots' mounts on the cradle ship (#1776).
	for id: String in ids:
		if id != in_use:
			_screens[id].show_title(_labels[id], in_use == "" and id == highlighted_id())
			if _views.has(id):
				_views[id].visible = false
			if HubStationCues.of(_screens[id]) != null:
				HubStationCues.of(_screens[id]).hide_cues()
			continue
		var lines: Array[String] = []
		lines.assign(hub.call("lines"))
		var first: int = hub.call("first_shown")
		var drawing: Dictionary = hub.call("drawing") if hub.has_method("drawing") else {}
		var rows: Array[String] = HubFittingPicture.rows_for(drawing, lines.slice(1 + first, 1 + first + int(hub.call("rows_shown"))))
		var chosen: int = int(hub.call("selected_line")) - 1 - first
		_screens[id].text_floor_m = float(drawing.get("text_floor_m", -INF))
		var face: Vector2 = HubStationList.lay_rows(_screens[id], drawing, _template)  # A list keeps to the template (#1669).
		_screens[id].show_rows(_labels[id], rows, chosen, HubStationList.note_for(drawing, str(hub.call("note"))), _reason)
		HubStationDraw.draw(_views, _screens[id], id, first, drawing, face, _template, _icons, _screen_look)
		# The confirm and back cues, in the template's one place; the rig above holds the hand mode (#1663).
		HubStationCues.on(_screens[id], _template, _screen_look, HubRoom.LAYER_BIT).show_for(AimHand.hand_on(get_parent()))
