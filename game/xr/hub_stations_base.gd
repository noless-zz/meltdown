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


## The screen on station `id`, or null.
func screen(id: String) -> HubStationScreen:
	return _screens.get(id, null)


## The room the stations hang in, whose space the aim is given in.
func room() -> HubRoom:
	return _room


func has_stations() -> bool:
	return not ids.is_empty()


func highlighted_id() -> String:
	return ids[highlighted] if has_stations() else ""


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
