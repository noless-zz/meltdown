extends RefCounted

## The `hub_icons` check (#1365, CRW-2, GFX-2, ARC-4, DEV-6, decision record
## 0012), lane-c's file under `acceptance/checks/`. In `suites/m6/base.json`:
##
##     {"id": "hub_icons", "run": 12345, "replay": "res://...craft_and_fit_idle.replay",
##      "checks": ["no_script_errors", "hub_icons"]}
##
## After the replay the hub opens on the run in the home base room and the
## arrival fade is waited out (`AcceptanceDrawnBase`, #1425, #2718). The shipped
## icon set must be read without error, and the whole set is drawn as a sheet on
## the first station's screen in place of its words: every icon of every group,
## none falling back to the plain marker. After a few drawn frames the screen is
## photographed from `EYE_M` in front of it as `<step id>_sheet.png` beside the
## replay screenshots, and must not be one flat colour there; a screenshot that
## cannot be taken is noted and never fails the step. The sheet goes as the step
## ends. Whether each icon can be told apart from the seat without its label
## stays human-checked in the headset.

const CHECK: String = "hub_icons"
const PROFILE_FILE: String = "user://meltdown_acceptance_hub_icons_profile.json"
const FITTING_FILE: String = "user://meltdown_acceptance_hub_icons_fitting.json"
const SHOT_FOLDER: String = "m6"
## In front of the screen box's face, past the words' own layer.
const FACE_M: float = 0.02
## Share of the screen's face the sheet may cover.
const FILL: float = 0.9
## How far in front of the screen the sheet is photographed, and how wide.
const EYE_M: float = 0.45
const SHOT_FOV_DEG: float = 40.0
const SHEET: String = "IconSheet"


static func judges() -> Dictionary[String, Callable]:
	return {CHECK: _judge}


static func frame_work() -> Dictionary[String, Callable]:
	return {CHECK: _start}


static func _start(step: AcceptanceStep, runner: AcceptanceRunner, frames: AcceptanceFrameHook) -> void:
	var base: AcceptanceDrawnBase = AcceptanceDrawnBase.open(CHECK, runner, frames, PROFILE_FILE, FITTING_FILE)
	base.run(frames, [_draw_sheet.bind(base, frames), _shoot.bind(base, step.id)] as Array[Callable])


static func _judge(_step: AcceptanceStep, runner: AcceptanceRunner, measurements: Dictionary) -> Array:
	return AcceptanceDrawnBase.judge(CHECK, runner, measurements)


static func _draw_sheet(base: AcceptanceDrawnBase, frames: AcceptanceFrameHook) -> String:
	var hub: HubWiring = base.hub
	var icons: HubIcons = HubIcons.load_file()
	if icons.error != "":
		return "the icon set was refused: %s" % icons.error
	if hub.stations == null or hub.stations.ids.is_empty():
		return "the room has no station screens"
	var id: String = hub.stations.ids[0]
	var screen: MeshInstance3D = hub.room.get_node_or_null("Station_%s/Screen" % id) as MeshInstance3D
	var words: HubStationScreen = hub.stations.screen(id)
	if screen == null or words == null:
		return "the %s station has no screen" % id
	var expected: int = 0
	for group: String in HubIcons.GROUPS:
		if icons.ids(group).is_empty():
			return "the icon set draws nothing for %s" % group
		expected += icons.ids(group).size()
	var size: Vector3 = HubRoomParts.SCREEN_SIZE_M
	var sheet: HubIconSheet = HubIconSheet.new(icons, size.x * FILL, size.y * FILL, screen.layers)
	sheet.name = SHEET
	sheet.position = Vector3(0.0, 0.0, FACE_M)
	words.visible = false
	screen.add_child(sheet)
	frames.on_end(_take_off.bind(screen, words))
	base.measured["station"] = id
	base.measured["icons"] = sheet.icon_count()
	base.measured["fallbacks"] = icons.fell_back.size()
	base.summary = "%d icons in %d groups drawn on the %s screen" % [expected, HubIcons.GROUPS.size(), id]
	return sheet_count_problem(expected, sheet.icon_count(), icons.fell_back)


static func _take_off(screen: MeshInstance3D, words: HubStationScreen) -> void:
	screen.get_node(SHEET).free()
	words.visible = true


static func _shoot(base: AcceptanceDrawnBase, step_id: String) -> String:
	var id: String = base.measured["station"]
	var room: HubRoom = base.hub.room
	var sheet: Node3D = room.get_node("Station_%s/Screen/%s" % [id, SHEET]) as Node3D
	var size: Vector3 = HubRoomParts.SCREEN_SIZE_M * FILL
	var path: String = base.runner.screenshots.dir.path_join(SHOT_FOLDER).path_join("%s_sheet.png" % step_id)
	# The words are off the screen, so their title is only handed on and not judged.
	var shot: Dictionary = AcceptanceBoardShot.take(base.runner, room, path, room.to_local(sheet.to_global(Vector3.BACK * EYE_M)),
		sheet, Vector2(size.x, size.y), base.hub.stations.screen(id).get_node("Title") as Label3D, SHOT_FOV_DEG)
	base.measured["screenshot"] = shot["shot"]
	if not shot.has("parts"):
		base.unjudged = "; the picture was not judged (%s)" % shot["shot"]
		return ""
	base.measured["picture"] = shot["parts"][AcceptanceBoardShot.BOARD]
	return AcceptanceBoardPicture.problem("the icon sheet", base.measured["picture"])


## "" when the sheet drew every icon of the set and none fell back.
static func sheet_count_problem(expected: int, drawn: int, fell_back: Array[String]) -> String:
	if not fell_back.is_empty():
		return "icons fell back to the plain marker: %s" % [fell_back]
	if drawn != expected:
		return "the sheet drew %d icons, the set has %d" % [drawn, expected]
	return ""
