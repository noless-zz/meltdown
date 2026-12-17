extends RefCounted

## Keeps `view/hub_room_spec.gd` under 260 lines (#2114), since every station
## or prop the base gets adds to it (CRW-2, decision record 0012), and checks
## that the constants and fields moved to `HubRoomSpecFields` are still reached
## through `HubRoomSpec`. A file of its own so `test_hub_room.gd` keeps its
## tests as they were.

const MAX_LINES: int = 260
const PATH: String = "res://view/hub_room_spec.gd"


func test_hub_room_spec_stays_under_260_lines() -> String:
	var text: String = FileAccess.get_file_as_string(PATH)
	if text == "":
		return "could not read %s" % PATH
	var lines: int = text.split("\n").size()
	if text.ends_with("\n"):
		lines -= 1
	if lines > MAX_LINES:
		return "%s is %d lines, over %d" % [PATH, lines, MAX_LINES]
	return ""


func test_hub_room_spec_still_answers_for_its_constants() -> String:
	if not (HubRoomSpec.new() is HubRoomSpecFields):
		return "HubRoomSpec no longer extends HubRoomSpecFields"
	if HubRoomSpec.DEFAULT_FILE != "res://data/hub/room.json":
		return "DEFAULT_FILE is not reached through HubRoomSpec"
	if HubRoomSpec.STATION_IDS.size() != 6 or not HubRoomSpec.STATION_IDS.has("launch"):
		return "STATION_IDS is not reached through HubRoomSpec"
	if not HubRoomSpec.PROP_SHAPES.has("frame") or HubRoomSpec.SHAPES.has("frame"):
		return "SHAPES and PROP_SHAPES are not reached through HubRoomSpec"
	if HubRoomSpec.SURFACES != (["walls", "floor", "ceiling"] as Array[String]):
		return "SURFACES is not reached through HubRoomSpec"
	if HubRoomSpec.MAX_LIGHTS != 8 or HubRoomSpec.MAX_DETAILS != 96:
		return "the light and detail limits are not reached through HubRoomSpec"
	if HubRoomSpec.REQUIRED.size() != 5 or not HubRoomSpec.DEFAULTS.has("floor_areas"):
		return "REQUIRED and DEFAULTS are not reached through HubRoomSpec"
	if not HubRoomSpec.MATERIAL_DEFAULTS.has("panel_m"):
		return "MATERIAL_DEFAULTS is not reached through HubRoomSpec"
	if HubRoomSpec.DEFAULT_SCREEN != "screen" or HubRoomSpec.DEFAULT_CONSOLE != "console":
		return "the station material defaults are not reached through HubRoomSpec"
	return ""


func test_the_shipped_room_still_fills_its_fields() -> String:
	var spec: HubRoomSpec = HubRoomSpec.load_shipped()
	if spec.error != "":
		return "the shipped room no longer loads: %s" % spec.error
	if spec.size == Vector3.ZERO or spec.materials.is_empty() or spec.surfaces.size() != 3:
		return "the room's size, materials or surfaces were not filled"
	if spec.stations.size() != HubRoomSpec.STATION_IDS.size() or spec.lights.is_empty():
		return "the room's stations or lights were not filled"
	if spec.props.is_empty():
		return "the room's props were not filled"
	return ""
