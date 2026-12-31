class_name HubStationsBase
extends Node3D

## What the home base stations (`HubStations`, #1299, CRW-2, CRF-3, CRF-4)
## hold and show: the stations in the room's order, the one highlighted and
## the one in use, their screens and drawings, and the parts drawn whatever
## station is in use. Split from `HubStations` to keep that file short
## (#2031); `HubStations` is what the rig and the tests make and name, and
## it is what changes these. Writes no simulation state (MP-2) and reads no
## comfort setting (ARC-3).

var hub: Object = null
## Station ids in the room's order, the order the stick steps through.
var ids: Array[String] = []
## Every station of the room while only some are offered (#3293); else empty.
var _all_ids: Array[String] = []
## Index into `ids` of the station that A would use.
var highlighted: int = 0
## The place without a station (#3004), one more stop of the stick after `ids`
## while it is offered, or null; and whether the pilot chose it.
var stand: HubStand = null
var at_stand: bool = false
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
## Station id to its drawing (a `HubTreeView`, `HubBoardView`), made at its first drawing.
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


## The screen on station `id`, or null: the launch station has none, as the
## hangar door's wall is its screen (#2753), nor has the Fitting Bay (#3089).
func screen(id: String) -> HubStationScreen:
	return _screens.get(id, null)


## What stands for station `id` in the room, where its sounds come from: its
## screen, the hangar door's wall, or, with neither, its place in the room; null
## for an unknown one.
func front(id: String) -> Node3D:
	if _screens.has(id):
		return _screens[id]
	if stand != null and id == stand.id:
		return stand.sign
	if id == HubDoorPanel.STATION and ids.has(id):
		return door
	return _room.get_node_or_null("Station_%s" % id) as Node3D if ids.has(id) else null


## The station the ray from `origin` along `direction` (room space) is on, or
## "": the one whose point it passes nearest, else the launch station anywhere
## on the hangar door's wall (#2753), so a console in front of the wall wins.
func aimed(origin: Vector3, direction: Vector3) -> String:
	var points: Dictionary[String, Vector3] = _points
	if not _all_ids.is_empty():
		points = {}
		for offered: String in ids:
			points[offered] = _points[offered]
	var id: String = HubStationAim.pick(origin, direction, points, HubStations.POINT_RADIUS_M)
	if id == "" and stand != null and stand.aimed(origin, direction):
		return stand.id
	if id == "" and ids.has(HubDoorPanel.STATION) and HubDoorAim.landing(door, _room, origin, direction) != null:
		return HubDoorPanel.STATION
	return id


## The room the stations hang in, whose space the aim is given in.
func room() -> HubRoom:
	return _room


## The look the stations' screens are drawn in.
func screen_look() -> Dictionary:
	return _screen_look


## Offers only the stations `only` to the stick, the aim and the walk from now
## on, or every one again when it is empty. The others stay where they are,
## with their names on.
func offer_only(only: Array[String]) -> void:
	if _all_ids.is_empty():
		_all_ids = ids
	ids = _all_ids.filter(func(id: String) -> bool: return only.is_empty() or only.has(id))
	if only.is_empty():
		_all_ids = []


## Has the signs of stations whose rows come from outside the hub say what those
## stations say of themselves (`HubText.sign_words`, #3294); the others keep their names.
func _say_outside() -> void:
	if hub.has_method("sign_words"):
		for id: String in ids:
			signs.say(id, str(hub.call("sign_words", id)))


## Frees the pictures drawn for another pilot's base (`HubKept.forget_guests`).
func forget_guests() -> void:
	for drawn: Node3D in _views.values():
		if drawn is HubBoardView:
			(drawn as HubBoardView).forget_guests()


func has_stations() -> bool:
	return not ids.is_empty()


## The station A would use; "" at the stand, where there is none.
func highlighted_id() -> String:
	return ids[highlighted] if has_stations() and not at_stand else ""


## The stop the pilot chose: a station's id or the stand's.
func chosen_id() -> String:
	return stand.id if at_stand else highlighted_id()


## The chosen stop's number in the stick's circle.
func stop() -> int:
	return ids.size() if at_stand else highlighted


## Chooses the stop `by` steps further round the circle.
func step_stop(by: int) -> void:
	choose_stop(posmod(stop() + by, ids.size() + (1 if stand != null and stand.offered else 0)))


func choose_stop(number: int) -> void:
	at_stand = number == ids.size()
	if not at_stand:
		highlighted = number


## Offers `p_stand` as a stop from now on, or, with null, none (the presets
## that walk): the pilot who chose it is then back at the last station chosen,
## and true says so.
func offer_stand(p_stand: HubStand) -> bool:
	var left: bool = p_stand == null and at_stand
	if p_stand == null and stand != null:
		stand.offer(false, false)
		at_stand = false
	stand = p_stand
	if stand != null:
		stand.offer(true, in_use == "")
	return left


## The lines on the station in use (title first), or the titles while choosing.
func texts() -> Array[String]:
	if in_use == HubFitDialog.STATION and not _screens.has(in_use):
		return dialog().texts() if dialog() != null else [] as Array[String]
	if in_use != "":
		return _screens[in_use].texts() if _screens.has(in_use) else door.texts()
	var titles: Array[String] = []
	for id: String in ids:
		if _screens.has(id):
			titles.append_array(_screens[id].texts())
		else:
			titles.append(signs.sign_of(id).text)  # The hangar door's wall (#2753), the ship (#3089).
	return titles


## The refused press's reason on the station in use, or "".
func reason_text() -> String:
	return _reason


## Shows `reason` on the station in use from the next redraw until the next press,
## as a refused press's: for what was refused later (#3295).
func say_reason(reason: String) -> void:
	_reason = reason


## The confirm and back cues on station `id` (#1663), or null before it was first used.
func cues(id: String) -> HubStationCues:
	return HubStationCues.of(_screens.get(id, null))


## Whether station `id` is marked as the one chosen or in use: its screen's
## frame, the hangar door's wall's, or the dialog on the ship, which is framed.
func framed(id: String) -> bool:
	if _screens.has(id):
		return _screens[id].framed()
	if id == HubFitDialog.STATION:
		return dialog() != null and dialog().visible
	return door != null and id == HubDoorPanel.STATION and door.marks().framed()


## The dialog on the cradle ship (#3089), or null before it was first drawn.
func dialog() -> HubFitDialog:
	return HubFitDialog.of(_room)


## The tech tree view on station `id`, or null when none was drawn there.
func tree_view(id: String) -> HubTreeView:
	return _views.get(id, null) as HubTreeView


## The board view on station `id` (Crew Quarters, Logbook; #1368), or null.
func board_view(id: String) -> HubBoardView:
	return _views.get(id, null) as HubBoardView
